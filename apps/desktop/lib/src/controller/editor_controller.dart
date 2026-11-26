import 'dart:async';
import 'dart:io';

import 'package:editing_core/editing_core.dart';
import 'package:flutter/foundation.dart';
import 'package:local_storage/local_storage.dart';
import 'package:media_core/media_core.dart';
import 'package:path/path.dart' as p;

import '../logger/editor_logger.dart';

/// Active timeline interaction tool.
enum ToolMode {
  select,
  razor,
}

/// Workspace layout preset (Spec §3.2).
enum LayoutPreset {
  editing,
  review,
  audio,
  focusTimeline,
}

/// Central state manager orchestrating the desktop UI, timeline interactions,
/// preview playback, media ingestion, and editing transactions.
class EditorController extends ChangeNotifier {
  final MediaLibraryService mediaLibrary;

  /// Rebuildable recent-project cache; null keeps the controller in-memory only.
  final ProjectIndexDatabase? indexDatabase;

  EditingService _editingService;

  // Timeline State
  int _playheadTicks = 0;
  bool _isPlaying = false;
  Timer? _playbackTimer;
  double _pixelsPerSecond = 50.0;
  ToolMode _toolMode = ToolMode.select;
  String? _selectedClipId;
  String? _selectedTrackId;
  bool _showSafeArea = true;
  LayoutPreset _layoutPreset = LayoutPreset.editing;

  // Persistence State
  String? _currentProjectPath;
  bool _isSaving = false;
  DateTime? _lastSaveTime;
  String? _statusMessage;

  /// Revision captured by the last successful open/save.
  int _savedRevision;

  /// Central diagnostic and event logger.
  final EditorLogger logger;

  EditorController({
    required EditingService editingService,
    required this.mediaLibrary,
    this.indexDatabase,
    String? initialProjectPath,
    EditorLogger? logger,
  })  : _editingService = editingService,
        _currentProjectPath = initialProjectPath,
        _savedRevision = editingService.revision,
        logger = logger ?? EditorLogger.instance {
    this.logger.info(
          'Editor loaded project: ${initialProjectPath ?? "Untitled.ssproj"} (Rev ${editingService.revision})',
          category: LogCategory.editor,
        );
  }

  /// The active editing service. Replaced by [newProject]; read it through the
  /// getter rather than caching it, since project lifecycle methods swap it.
  EditingService get editingService => _editingService;

  // Getters
  int get playheadTicks => _playheadTicks;
  bool get isPlaying => _isPlaying;
  double get pixelsPerSecond => _pixelsPerSecond;
  ToolMode get toolMode => _toolMode;
  String? get selectedClipId => _selectedClipId;
  String? get selectedTrackId => _selectedTrackId;
  bool get showSafeArea => _showSafeArea;
  LayoutPreset get layoutPreset => _layoutPreset;
  String? get currentProjectPath => _currentProjectPath;
  bool get isSaving => _isSaving;
  DateTime? get lastSaveTime => _lastSaveTime;
  String? get statusMessage => _statusMessage;

  /// True when the document has changed since the last open/save.
  bool get hasUnsavedChanges => _editingService.revision != _savedRevision;

  /// Recent projects, newest first. Empty when no index database is attached.
  List<ProjectIndexEntry> get recentProjects =>
      indexDatabase?.getAll() ?? const <ProjectIndexEntry>[];

  ProjectDocument get document => editingService.currentDocument;
  int get revision => editingService.revision;
  bool get canUndo => editingService.canUndo;
  bool get canRedo => editingService.canRedo;

  /// Returns total project timeline duration in integer ticks.
  int get totalDurationTicks {
    int maxTicks = 0;
    for (final track in document.tracks) {
      for (final clip in track.clips) {
        if (clip.timelineEndTicks > maxTicks) {
          maxTicks = clip.timelineEndTicks;
        }
      }
    }
    return maxTicks > 0 ? maxTicks : 10000000; // default minimum 10s
  }

  // Playhead and Navigation
  void seek(int ticks) {
    _playheadTicks = ticks.clamp(0, totalDurationTicks);
    notifyListeners();
  }

  void stepFrame(int frameDelta) {
    final fpsNum = document.timebase.fpsNum;
    final fpsDen = document.timebase.fpsDen;
    final currentFrame = TimeTicks.ticksToFrame(
      ticks: _playheadTicks,
      fpsNum: fpsNum,
      fpsDen: fpsDen,
    );
    final targetFrame = (currentFrame + frameDelta).clamp(0, 1000000);
    final targetTicks = TimeTicks.frameToTicks(
      frame: targetFrame,
      fpsNum: fpsNum,
      fpsDen: fpsDen,
    );
    seek(targetTicks);
  }

  void togglePlayPause() {
    if (_isPlaying) {
      pause();
    } else {
      play();
    }
  }

  void play() {
    if (_isPlaying) return;
    _isPlaying = true;
    _playbackTimer?.cancel();

    // 30 fps playback tick interval (approx 33.3 ms)
    const intervalMs = 33;
    const ticksPerStep = 33333; // 33.3 ms in ticks

    _playbackTimer =
        Timer.periodic(const Duration(milliseconds: intervalMs), (_) {
      if (_playheadTicks >= totalDurationTicks) {
        pause();
        _playheadTicks = 0;
      } else {
        _playheadTicks += ticksPerStep;
      }
      notifyListeners();
    });
    notifyListeners();
  }

  void pause() {
    if (!_isPlaying) return;
    _isPlaying = false;
    _playbackTimer?.cancel();
    _playbackTimer = null;
    notifyListeners();
  }

  // Zoom and View Controls
  void setPixelsPerSecond(double pps) {
    _pixelsPerSecond = pps.clamp(5.0, 500.0);
    notifyListeners();
  }

  void zoomIn() => setPixelsPerSecond(_pixelsPerSecond * 1.25);
  void zoomOut() => setPixelsPerSecond(_pixelsPerSecond / 1.25);

  void fitToTimeline(double viewportWidth) {
    if (totalDurationTicks <= 0 || viewportWidth <= 0) return;
    final durationSeconds = totalDurationTicks / 1000000.0;
    final calculated = viewportWidth / durationSeconds;
    setPixelsPerSecond(calculated);
  }

  // Tools and Selection
  void setToolMode(ToolMode mode) {
    _toolMode = mode;
    notifyListeners();
  }

  void selectClip(String? clipId, {String? trackId}) {
    _selectedClipId = clipId;
    _selectedTrackId = trackId;
    notifyListeners();
  }

  void toggleSafeArea() {
    _showSafeArea = !_showSafeArea;
    notifyListeners();
  }

  void setLayoutPreset(LayoutPreset preset) {
    _layoutPreset = preset;
    notifyListeners();
  }

  // Editing Commands
  Future<void> undo() async {
    pause();
    final result = await editingService.undo(expectedRevision: revision);
    if (result.isSuccess) {
      _selectedClipId = null;
      logger.command('Undo executed (Restored Rev $revision)');
      notifyListeners();
    }
  }

  Future<void> redo() async {
    pause();
    final result = await editingService.redo(expectedRevision: revision);
    if (result.isSuccess) {
      _selectedClipId = null;
      logger.command('Redo executed (Advanced to Rev $revision)');
      notifyListeners();
    }
  }

  /// Appends an asset to the primary video or audio track at playhead or end.
  Future<bool> addAssetToTimeline(ImportedMediaAsset imported) async {
    pause();
    final isAudio = imported.kind == MediaKind.audio;
    final targetKind = isAudio ? TrackKind.audio : TrackKind.video;

    // Find or create suitable track
    Track? targetTrack;
    for (final track in document.tracks) {
      if (track.kind == targetKind) {
        targetTrack = track;
        break;
      }
    }

    if (targetTrack == null) {
      // Add track first
      final trackId = 'track_${targetKind.name}_${document.tracks.length + 1}';
      final addTrack = AddTrackCommand(
        Track(
          id: trackId,
          kind: targetKind,
          position: document.tracks.length,
          name: '${targetKind.name.toUpperCase()} 1',
        ),
      );
      final trackTx = EditTransaction(
        id: UuidV7.generate(),
        description: 'Add ${targetKind.name} track',
        commands: [addTrack],
      );
      final trackRes =
          await editingService.apply(trackTx, expectedRevision: revision);
      if (trackRes.isFailure) return false;
      targetTrack = editingService.currentDocument.tracks
          .firstWhere((t) => t.id == trackId);
    }

    // Add asset to document assets if not registered
    final assetId = imported.id;
    final commands = <EditCommand>[];

    if (!document.assets.containsKey(assetId)) {
      commands.add(
        AddAssetCommand(
          Asset(
            id: assetId,
            kind: AssetKind.fromWireName(imported.kind.wireName),
            uri: imported.sourceUri,
            durationTicks: imported.durationTicks,
            hash: imported.blake3Hash,
          ),
        ),
      );
    }

    // Calculate start ticks (snap to end of track clips or playhead)
    int startTicks = _playheadTicks;
    for (final c in targetTrack.clips) {
      if (c.timelineEndTicks > startTicks) {
        startTicks = c.timelineEndTicks;
      }
    }

    final clipId = 'clip_${UuidV7.generate()}';
    commands.add(
      AddClipCommand(
        trackId: targetTrack.id,
        clip: Clip(
          id: clipId,
          assetId: assetId,
          kind: targetKind == TrackKind.video
              ? ClipKind.video
              : targetKind == TrackKind.audio
                  ? ClipKind.audio
                  : ClipKind.video,
          timelineStartTicks: startTicks,
          durationTicks: imported.durationTicks,
          sourceInTicks: 0,
          label: imported.sourcePath.split(Platform.pathSeparator).last,
        ),
      ),
    );

    final tx = EditTransaction(
      id: UuidV7.generate(),
      description: 'Add clip to ${targetTrack.id}',
      commands: commands,
    );

    final result = await editingService.apply(tx, expectedRevision: revision);
    if (result.isSuccess) {
      selectClip(clipId, trackId: targetTrack.id);
      seek(startTicks + imported.durationTicks);
      return true;
    }
    return false;
  }

  /// Splits clip at the current playhead position using [SplitClipCommand].
  Future<bool> splitClipAtPlayhead(String trackId, String clipId) async {
    pause();
    final track = document.tracks.firstWhere((t) => t.id == trackId);
    final clip = track.clips.firstWhere((c) => c.id == clipId);

    if (_playheadTicks <= clip.timelineStartTicks ||
        _playheadTicks >= clip.timelineEndTicks) {
      return false; // playhead outside clip bounds
    }

    final newSecondClipId = 'clip_${UuidV7.generate()}';
    final splitCmd = SplitClipCommand(
      trackId: trackId,
      clipId: clipId,
      splitAtTick: _playheadTicks,
      newClipId: newSecondClipId,
    );

    final tx = EditTransaction(
      id: UuidV7.generate(),
      description: 'Split clip at playhead',
      commands: [splitCmd],
    );

    final result = await editingService.apply(tx, expectedRevision: revision);
    if (result.isSuccess) {
      selectClip(newSecondClipId, trackId: trackId);
      logger.command('Split clip $clipId at playhead (Rev $revision)');
      return true;
    }
    return false;
  }

  /// Deletes the currently selected clip.
  Future<bool> deleteSelectedClip() async {
    if (_selectedClipId == null || _selectedTrackId == null) return false;
    final targetClipId = _selectedClipId!;
    final targetTrackId = _selectedTrackId!;
    pause();

    final removeCmd = RemoveClipCommand(
      trackId: targetTrackId,
      clipId: targetClipId,
    );

    final tx = EditTransaction(
      id: UuidV7.generate(),
      description: 'Delete clip $targetClipId',
      commands: [removeCmd],
    );

    final result = await editingService.apply(tx, expectedRevision: revision);
    if (result.isSuccess) {
      _selectedClipId = null;
      _selectedTrackId = null;
      logger.command('Deleted clip $targetClipId (Rev $revision)');
      notifyListeners();
      return true;
    }
    return false;
  }

  /// Ripple deletes the currently selected clip, sliding subsequent clips left to close the gap.
  Future<bool> rippleDeleteSelectedClip({bool allTracks = false}) async {
    if (_selectedClipId == null || _selectedTrackId == null) return false;
    final targetClipId = _selectedClipId!;
    pause();

    final cmd = RippleDeleteClipCommand(
      trackId: _selectedTrackId!,
      clipId: targetClipId,
      rippleAllTracks: allTracks,
    );

    final tx = EditTransaction(
      id: UuidV7.generate(),
      description: 'Ripple delete clip $targetClipId',
      commands: [cmd],
    );

    final result = await editingService.apply(tx, expectedRevision: revision);
    if (result.isSuccess) {
      _selectedClipId = null;
      _selectedTrackId = null;
      logger.command('Ripple deleted clip $targetClipId (Rev $revision)');
      notifyListeners();
      return true;
    }
    return false;
  }

  /// Trims clip boundaries in an atomic transaction.
  Future<bool> trimClip({
    required String trackId,
    required String clipId,
    required int newTimelineStartTicks,
    required int newDurationTicks,
    required int newSourceInTicks,
  }) async {
    pause();
    final trimCmd = TrimClipCommand(
      trackId: trackId,
      clipId: clipId,
      newTimelineStartTicks: newTimelineStartTicks,
      newDurationTicks: newDurationTicks,
      newSourceInTicks: newSourceInTicks,
    );

    final tx = EditTransaction(
      id: UuidV7.generate(),
      description: 'Trim clip $clipId',
      commands: [trimCmd],
    );

    final result = await editingService.apply(tx, expectedRevision: revision);
    if (result.isSuccess) {
      logger.command('Trimmed clip $clipId (Rev $revision)');
    }
    return result.isSuccess;
  }

  /// Toggles the enabled state of a track (mute/unmute or hide/show).
  Future<bool> toggleTrackEnabled(String trackId) async {
    final track = _trackById(trackId);
    if (track == null) return false;
    final cmd = SetTrackAudioCommand(
      trackId: trackId,
      enabled: !track.enabled,
    );
    final tx = EditTransaction(
      id: UuidV7.generate(),
      description: 'Toggle track $trackId',
      commands: [cmd],
    );
    final result = await editingService.apply(tx, expectedRevision: revision);
    if (result.isSuccess) {
      logger.command(
        'Toggled track $trackId enabled to ${!track.enabled} (Rev $revision)',
      );
      notifyListeners();
      return true;
    }
    return false;
  }

  /// Ticks in a single frame of the current sequence.
  ///
  /// Drag edits are quantized to whole frames so the timeline never produces
  /// clips shorter than one frame or partially-offset start points.
  int get frameTicks {
    final timebase = document.timebase;
    final ticks =
        (timebase.ticksPerSecond * timebase.fpsDen) ~/ timebase.fpsNum;
    return ticks < 1 ? 1 : ticks;
  }

  Track? _trackById(String trackId) {
    for (final track in document.tracks) {
      if (track.id == trackId) return track;
    }
    return null;
  }

  Clip? _clipById(Track track, String clipId) {
    for (final clip in track.clips) {
      if (clip.id == clipId) return clip;
    }
    return null;
  }

  /// Free horizontal band around [clip] on [track], bounded by its neighbours.
  ///
  /// [lower] is the end of the previous clip (or 0); [upperExclusive] is the
  /// start of the next clip (or null when the clip is last on the track).
  ({int lower, int? upperExclusive}) _freeGap(Track track, Clip clip) {
    final ordered = List<Clip>.of(track.clips)
      ..sort((a, b) => a.timelineStartTicks.compareTo(b.timelineStartTicks));
    final index = ordered.indexWhere((candidate) => candidate.id == clip.id);
    if (index < 0) return (lower: 0, upperExclusive: null);
    final lower = index > 0 ? ordered[index - 1].timelineEndTicks : 0;
    final upperExclusive = index < ordered.length - 1
        ? ordered[index + 1].timelineStartTicks
        : null;
    return (lower: lower, upperExclusive: upperExclusive);
  }

  int _quantizeTicks(int ticks) {
    final frame = frameTicks;
    final quantized = (ticks / frame).round() * frame;
    return quantized < 0 ? 0 : quantized;
  }

  /// Moves a clip along its track to [newStartTicks].
  ///
  /// The request is quantized to frames and clamped into the gap between the
  /// neighbouring clips, because the document invariant forbids overlap. When
  /// the gap cannot hold the clip, or the move is a no-op, this returns false.
  Future<bool> moveClip({
    required String trackId,
    required String clipId,
    required int newStartTicks,
  }) async {
    final track = _trackById(trackId);
    if (track == null) return false;
    final clip = _clipById(track, clipId);
    if (clip == null) return false;

    final gap = _freeGap(track, clip);
    final upperExclusive = gap.upperExclusive;
    final maxStart =
        upperExclusive == null ? null : upperExclusive - clip.durationTicks;
    if (maxStart != null && maxStart < gap.lower) return false;

    var target = _quantizeTicks(newStartTicks);
    if (target < gap.lower) target = gap.lower;
    if (maxStart != null && target > maxStart) target = maxStart;
    if (target == clip.timelineStartTicks) return false;

    pause();
    final tx = EditTransaction(
      id: UuidV7.generate(),
      description: 'Move clip $clipId',
      commands: [
        MoveClipCommand(
          clipId: clipId,
          fromTrackId: trackId,
          toTrackId: trackId,
          newTimelineStartTicks: target,
        ),
      ],
    );

    final result = await editingService.apply(tx, expectedRevision: revision);
    if (result.isSuccess) {
      selectClip(clipId, trackId: trackId);
    }
    return result.isSuccess;
  }

  /// Trims the head of a clip to [newStartTicks] by dragging its left edge.
  ///
  /// Start, duration, and source-in move together so the visible frames stay
  /// anchored, clamped by the previous clip, the available source handle, and a
  /// one-frame minimum duration.
  Future<bool> trimClipStart({
    required String trackId,
    required String clipId,
    required int newStartTicks,
  }) async {
    final track = _trackById(trackId);
    if (track == null) return false;
    final clip = _clipById(track, clipId);
    if (clip == null) return false;

    final gap = _freeGap(track, clip);
    final earliestBySource = clip.timelineStartTicks - clip.sourceInTicks;
    final latestStart =
        clip.timelineStartTicks + clip.durationTicks - frameTicks;

    var target = _quantizeTicks(newStartTicks);
    if (target < gap.lower) target = gap.lower;
    if (target < earliestBySource) target = earliestBySource;
    if (target > latestStart) target = latestStart;

    final delta = target - clip.timelineStartTicks;
    if (delta == 0) return false;

    return trimClip(
      trackId: trackId,
      clipId: clipId,
      newTimelineStartTicks: target,
      newDurationTicks: clip.durationTicks - delta,
      newSourceInTicks: clip.sourceInTicks + delta,
    );
  }

  /// Trims the tail of a clip to [newEndTicks] by dragging its right edge.
  ///
  /// Clamped by the next clip, the remaining source material, and a one-frame
  /// minimum duration.
  Future<bool> trimClipEnd({
    required String trackId,
    required String clipId,
    required int newEndTicks,
  }) async {
    final track = _trackById(trackId);
    if (track == null) return false;
    final clip = _clipById(track, clipId);
    if (clip == null) return false;

    final gap = _freeGap(track, clip);
    final earliestEnd = clip.timelineStartTicks + frameTicks;
    var latestEnd = gap.upperExclusive;

    final assetId = clip.assetId;
    final assetDurationTicks =
        assetId == null ? 0 : document.assets[assetId]?.durationTicks ?? 0;
    if (assetDurationTicks > 0) {
      final remainingSource = assetDurationTicks - clip.sourceInTicks;
      if (remainingSource > 0) {
        final assetEnd = clip.timelineStartTicks +
            (remainingSource * clip.speedDen) ~/ clip.speedNum;
        if (latestEnd == null || assetEnd < latestEnd) latestEnd = assetEnd;
      }
    }

    var target = _quantizeTicks(newEndTicks);
    if (target < earliestEnd) target = earliestEnd;
    if (latestEnd != null && target > latestEnd) target = latestEnd;

    final duration = target - clip.timelineStartTicks;
    if (duration <= 0 || duration == clip.durationTicks) return false;

    return trimClip(
      trackId: trackId,
      clipId: clipId,
      newTimelineStartTicks: clip.timelineStartTicks,
      newDurationTicks: duration,
      newSourceInTicks: clip.sourceInTicks,
    );
  }

  /// Refreshes UI state after a non-UI caller (the AI agent) changed the
  /// document through [EditingService]. Clears a selection that no longer
  /// exists and stops playback so the timeline does not advance over stale
  /// frame data.
  void refreshAfterExternalEdit() {
    if (_isPlaying) {
      _isPlaying = false;
      _playbackTimer?.cancel();
      _playbackTimer = null;
    }
    final clipId = _selectedClipId;
    if (clipId != null) {
      var found = false;
      for (final track in document.tracks) {
        if (track.clips.any((clip) => clip.id == clipId)) {
          found = true;
          break;
        }
      }
      if (!found) {
        _selectedClipId = null;
        _selectedTrackId = null;
      }
    }
    _statusMessage = 'Project updated by AI';
    notifyListeners();
  }

  /// Saves the current project state atomically to disk.
  ///
  /// Returns false when there is no path yet; call [saveProjectAs] from the UI
  /// in that case.
  Future<bool> saveProject({String? path}) async {
    final savePath = path ?? _currentProjectPath;
    if (savePath == null) return false;

    _isSaving = true;
    notifyListeners();

    try {
      if (editingService is DefaultEditingService) {
        await (editingService as DefaultEditingService).saveTo(savePath);
      } else {
        await editingService.save();
      }
      _currentProjectPath = savePath;
      _lastSaveTime = DateTime.now();
      _savedRevision = editingService.revision;
      _statusMessage = 'Project saved';
      logger.info(
        'Project saved to $savePath (Rev $_savedRevision)',
        category: LogCategory.storage,
      );
      _recordRecentProject();
      return true;
    } catch (e) {
      _statusMessage = 'Save failed: $e';
      logger.error('Failed to save project',
          category: LogCategory.storage, error: e);
      return false;
    } finally {
      _isSaving = false;
      notifyListeners();
    }
  }

  /// Saves to [path], making it the project's new home ("Save As").
  Future<bool> saveProjectAs(String path) => saveProject(path: path);

  /// Loads the project file at [path] into this controller.
  ///
  /// Playhead and selection reset because they identify positions in the old
  /// document. Returns false and keeps the current project on failure.
  Future<bool> openProject(String path) async {
    pause();
    try {
      await editingService.openProject(path);
      _currentProjectPath = path;
      _playheadTicks = 0;
      _selectedClipId = null;
      _selectedTrackId = null;
      _savedRevision = editingService.revision;
      _statusMessage = 'Opened ${p.basename(path)}';
      _recordRecentProject();
      notifyListeners();
      return true;
    } catch (e) {
      _statusMessage = 'Open failed: $e';
      notifyListeners();
      return false;
    }
  }

  /// Replaces the document with an empty, unsaved project.
  ///
  /// A fresh [DefaultEditingService] is created so undo/redo and the edit log
  /// do not leak across projects.
  void newProject({String name = 'Untitled'}) {
    pause();
    final previous = document;
    final blank = ProjectDocument(
      name: name,
      profile: previous.profile,
      timebase: previous.timebase,
      tracks: [
        Track(
            id: 'track_v1',
            kind: TrackKind.video,
            position: 0,
            name: 'V1 (Video)'),
        Track(
            id: 'track_a1',
            kind: TrackKind.audio,
            position: 1,
            name: 'A1 (Audio)'),
      ],
      assets: const {},
    );
    _editingService = DefaultEditingService(initialDocument: blank);
    _currentProjectPath = null;
    _playheadTicks = 0;
    _selectedClipId = null;
    _selectedTrackId = null;
    _savedRevision = 0;
    _statusMessage = 'New project: $name';
    notifyListeners();
  }

  final MontageScienceService _montageService = const MontageScienceService();

  /// Pure montage science service for analysis, ducking, color grading, and templates.
  MontageScienceService get montageService => _montageService;

  /// Loads a rich template project onto the editor canvas.
  void loadTemplateProject(TemplateDefinition template, {String? projectName}) {
    pause();
    final doc = template.createProjectDocument(projectName: projectName);
    _editingService = DefaultEditingService(initialDocument: doc);
    _currentProjectPath = null;
    _playheadTicks = 0;
    _selectedClipId = null;
    _selectedTrackId = null;
    _savedRevision = 0;
    _statusMessage = 'Loaded template: ${template.name}';
    logger.info(
      'Loaded template: ${template.name} (${template.aspectRatio.label})',
      category: LogCategory.editor,
    );
    notifyListeners();
  }

  /// Applies a template's tracks and configuration to the current project timeline.
  Future<bool> applyTemplate(
    TemplateDefinition template, {
    String? projectName,
  }) async {
    pause();
    final newDoc = _montageService.applyTemplate(
      document,
      template,
      newProjectName: projectName,
    );

    final commands = <EditCommand>[];
    for (final oldTrack in document.tracks) {
      commands.add(RemoveTrackCommand(trackId: oldTrack.id));
    }
    for (final newTrack in newDoc.tracks) {
      commands.add(AddTrackCommand(newTrack));
    }

    final tx = EditTransaction(
      id: UuidV7.generate(),
      description: 'Apply template: ${template.name}',
      commands: commands,
    );

    final result = await editingService.apply(tx, expectedRevision: revision);
    if (result.isSuccess) {
      _statusMessage = 'Applied template: ${template.name}';
      notifyListeners();
    }
    return result.isSuccess;
  }

  /// Inserts a motion graphic element into an overlay track.
  Future<bool> addMotionElement(MotionElement element) async {
    pause();
    var overlayTrack = document.tracks.firstWhere(
      (t) => t.kind == TrackKind.overlay,
      orElse: () => Track(
        id: 'track_overlay_motion',
        kind: TrackKind.overlay,
        position: document.tracks.length,
        name: 'V${document.tracks.length + 1} (Motion Graphics)',
      ),
    );

    final commands = <EditCommand>[];
    if (!document.tracks.any((t) => t.id == overlayTrack.id)) {
      commands.add(AddTrackCommand(overlayTrack));
    }

    commands.add(
      AddTextLayerCommand(
        trackId: overlayTrack.id,
        layer: element.toTextLayer(),
      ),
    );

    final tx = EditTransaction(
      id: UuidV7.generate(),
      description: 'Add motion: ${element.title}',
      commands: commands,
    );

    final result = await editingService.apply(tx, expectedRevision: revision);
    if (result.isSuccess) {
      _statusMessage = 'Added motion: ${element.title}';
      notifyListeners();
    }
    return result.isSuccess;
  }

  /// Applies a cinematic Color Grading preset across video tracks.
  Future<bool> applyColorGrade(ColorGradePreset preset) async {
    if (preset == ColorGradePreset.none) return false;
    pause();

    final gradedDoc = _montageService.applyColorGrade(document, preset);
    final commands = <EditCommand>[];

    for (final track in gradedDoc.tracks) {
      if (track.kind != TrackKind.video) continue;
      for (final clip in track.clips) {
        commands.add(
          AddClipEffectCommand(
            trackId: track.id,
            clipId: clip.id,
            effect: preset.toEffects().first,
          ),
        );
      }
    }

    if (commands.isEmpty) return false;

    final tx = EditTransaction(
      id: UuidV7.generate(),
      description: 'Color grade: ${preset.labelEn}',
      commands: commands,
    );

    final result = await editingService.apply(tx, expectedRevision: revision);
    if (result.isSuccess) {
      _statusMessage = 'Applied grade: ${preset.labelEn}';
      notifyListeners();
    }
    return result.isSuccess;
  }

  /// Applies audio ducking to background music tracks.
  Future<bool> applyAudioDucking({int duckGainMb = -18000}) async {
    pause();
    final ducked = _montageService.applyAudioDucking(
      document,
      duckGainMb: duckGainMb,
    );

    final commands = <EditCommand>[];
    for (final track in ducked.tracks) {
      if (track.kind == TrackKind.audio && track.gainMb == duckGainMb) {
        commands.add(
          SetTrackAudioCommand(
            trackId: track.id,
            gainMb: duckGainMb,
          ),
        );
      }
    }

    if (commands.isEmpty) return false;

    final tx = EditTransaction(
      id: UuidV7.generate(),
      description: 'Audio ducking ($duckGainMb mB)',
      commands: commands,
    );

    final result = await editingService.apply(tx, expectedRevision: revision);
    if (result.isSuccess) {
      _statusMessage = 'Applied audio ducking';
      notifyListeners();
    }
    return result.isSuccess;
  }

  /// Reframes the canvas aspect ratio.
  Future<bool> reframeCanvas(CanvasAspectRatio ratio) async {
    pause();
    final reframed = _montageService.reframeCanvas(document, ratio);

    final commands = <EditCommand>[];
    for (final track in reframed.tracks) {
      if (track.kind == TrackKind.video) {
        for (final clip in track.clips) {
          commands.add(
            TrimClipCommand(
              trackId: track.id,
              clipId: clip.id,
              newTimelineStartTicks: clip.timelineStartTicks,
              newDurationTicks: clip.durationTicks,
              newSourceInTicks: clip.sourceInTicks,
            ),
          );
        }
      }
    }

    // Update document profile
    final updatedDoc = document.copyWith(
      profile: ProjectProfile(
        width: ratio.defaultWidth,
        height: ratio.defaultHeight,
      ),
    );
    _editingService = DefaultEditingService(initialDocument: updatedDoc);

    if (commands.isNotEmpty) {
      final tx = EditTransaction(
        id: UuidV7.generate(),
        description: 'Reframe canvas to ${ratio.label}',
        commands: commands,
      );
      await editingService.apply(tx, expectedRevision: revision);
    }

    _statusMessage = 'Canvas reframed to ${ratio.label}';
    notifyListeners();
    return true;
  }

  /// Automatically cuts silence gaps across clips.
  Future<bool> autoCutSilence({
    String? trackId,
    int minSilenceTicks = 600000,
  }) async {
    pause();
    final tx = _montageService.detectAndCutSilence(
      document,
      trackId: trackId,
      minSilenceTicks: minSilenceTicks,
    );

    if (tx.commands.isEmpty) {
      _statusMessage = 'No silence gaps detected';
      notifyListeners();
      return false;
    }

    final result = await editingService.apply(tx, expectedRevision: revision);
    if (result.isSuccess) {
      _statusMessage = 'Auto-cut applied (${tx.commands.length} jump cuts)';
      notifyListeners();
    }
    return result.isSuccess;
  }

  /// Generates synchronized subtitles on an overlay track.
  Future<bool> generateSubtitles(
    String transcript, {
    int wordsPerChunk = 4,
  }) async {
    pause();
    final withSubs = _montageService.generateSubtitles(
      document,
      transcript,
      startTicks: playheadTicks,
      wordsPerChunk: wordsPerChunk,
    );

    final subTrack = withSubs.tracks.firstWhere(
      (t) => t.kind == TrackKind.overlay && t.textLayers.any((l) => l.subtitle),
    );

    final commands = <EditCommand>[];
    if (!document.tracks.any((t) => t.id == subTrack.id)) {
      commands.add(AddTrackCommand(subTrack));
    } else {
      for (final layer in subTrack.textLayers) {
        commands.add(AddTextLayerCommand(trackId: subTrack.id, layer: layer));
      }
    }

    final tx = EditTransaction(
      id: UuidV7.generate(),
      description: 'Generate subtitles',
      commands: commands,
    );

    final result = await editingService.apply(tx, expectedRevision: revision);
    if (result.isSuccess) {
      _statusMessage =
          'Generated ${subTrack.textLayers.length} subtitle chunks';
      notifyListeners();
    }
    return result.isSuccess;
  }

  /// Audits the montage rhythm, cut frequency, and pacing.
  MontageAuditReport auditMontage() => _montageService.auditMontage(document);

  /// Writes the current project into the recent-project index.
  void _recordRecentProject() {
    final db = indexDatabase;
    final path = _currentProjectPath;
    if (db == null || path == null) return;
    try {
      final now = DateTime.now().toUtc();
      final existing = db.get(document.id);
      db.upsert(
        ProjectIndexEntry(
          projectId: document.id,
          name: document.name,
          filePath: path,
          revision: revision,
          durationTicks: totalDurationTicks,
          lastModifiedMs: now.millisecondsSinceEpoch,
          createdAt: existing?.createdAt ?? now.toIso8601String(),
          updatedAt: now.toIso8601String(),
        ),
      );
    } catch (e) {
      // The index is a rebuildable cache; never fail a save because of it.
      debugPrint('EditorController: recent-project index update failed: $e');
    }
  }

  @override
  void dispose() {
    _playbackTimer?.cancel();
    super.dispose();
  }
}
