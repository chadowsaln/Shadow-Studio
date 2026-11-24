import 'dart:convert';
import 'dart:math';

import 'package:local_storage/local_storage.dart';

import '../commands/edit_command.dart';
import '../error/shadow_error.dart';
import '../invariants/document_invariants.dart';
import '../model/effect.dart';
import '../model/param.dart';
import '../model/project_document.dart';
import '../model/range_ticks.dart';
import '../model/render_graph.dart';
import '../model/render_graph_clip.dart';
import '../model/render_graph_track.dart';
import '../model/text_layer.dart';
import '../model/track.dart';
import '../model/transition.dart';
import '../transaction/edit_outcome.dart';
import '../transaction/edit_transaction.dart';
import '../uuid/uuid_v7.dart';
import 'editing_service.dart';

class _UndoEntry {
  final String transactionId;
  final String? description;
  final List<EditCommand> inverseCommands;
  final List<EditCommand> forwardCommands;

  const _UndoEntry({
    required this.transactionId,
    this.description,
    required this.inverseCommands,
    required this.forwardCommands,
  });
}

/// Standard in-memory implementation of [EditingService].
///
/// Guarantees:
/// - Atomic all-or-nothing transaction execution.
/// - Invariant enforcement with EDIT_INVALID_OPERATION before state commit.
/// - Optimistic concurrency via expectedRevision with EDIT_REVISION_MISMATCH.
/// - Append-only revision incrementing.
/// - Full undo/redo symmetry.
/// - Durable project file persistence on top of [ProjectFileStorage].
class DefaultEditingService implements EditingService {
  int _revision;
  ProjectDocument _currentDocument;
  String? _projectFilePath;
  final ProjectFileStorage _storage;

  final List<_UndoEntry> _undoStack = [];
  final List<_UndoEntry> _redoStack = [];
  final List<StoredEditOp> _committedOps = [];

  DefaultEditingService({
    required ProjectDocument initialDocument,
    int initialRevision = 0,
    String? projectFilePath,
    ProjectFileStorage storage = const ProjectFileStorage(),
  })  : _currentDocument = initialDocument,
        _revision = initialRevision,
        _projectFilePath = projectFilePath,
        _storage = storage {
    // Ensure initial document passes invariant checks
    DocumentInvariants.validate(_currentDocument);
  }

  /// Opens an existing project file at [path] and returns an initialized [DefaultEditingService].
  static Future<DefaultEditingService> open(
    String path, {
    ProjectFileStorage storage = const ProjectFileStorage(),
  }) async {
    final (projectData, ops) = await storage.openProjectFile(path);
    final docMap = jsonDecode(projectData.documentJson) as Map<String, dynamic>;
    final doc = ProjectDocument.fromJson(docMap);
    DocumentInvariants.validate(doc);

    final service = DefaultEditingService(
      initialDocument: doc,
      initialRevision: projectData.revision,
      projectFilePath: path,
      storage: storage,
    );
    service._committedOps.addAll(ops);
    return service;
  }

  @override
  int get revision => _revision;

  @override
  ProjectDocument get currentDocument => _currentDocument;

  @override
  String? get projectFilePath => _projectFilePath;

  /// Internal access to ops log for testing and verification.
  List<StoredEditOp> get committedOps => List.unmodifiable(_committedOps);

  @override
  bool get canUndo => _undoStack.isNotEmpty;

  @override
  bool get canRedo => _redoStack.isNotEmpty;

  int get undoStackDepth => _undoStack.length;

  int get redoStackDepth => _redoStack.length;

  @override
  Future<EditOutcome> apply(
    EditTransaction transaction, {
    required int expectedRevision,
  }) async {
    // 1. Check revision match (Spec §9.2 rule 3 & §14.3)
    if (expectedRevision != _revision) {
      return EditOutcome.failure(
        ShadowError.revisionMismatch(
          expected: expectedRevision,
          actual: _revision,
        ),
      );
    }

    // 2. Execute commands sequentially on draft document
    var draftDoc = _currentDocument;
    final executedInverses = <EditCommand>[];

    for (final command in transaction.commands) {
      try {
        final result = command.execute(draftDoc);
        draftDoc = result.document;
        executedInverses.add(result.inverse);
      } on ShadowError catch (e) {
        return EditOutcome.failure(e);
      } catch (e) {
        return EditOutcome.failure(
          ShadowError.invalidOperation(
            'Command ${command.name} failed: $e',
          ),
        );
      }
    }

    // 3. Enforce document invariants
    try {
      DocumentInvariants.validate(draftDoc);
    } on ShadowError catch (e) {
      return EditOutcome.failure(e);
    } catch (e) {
      return EditOutcome.failure(
        ShadowError.invalidOperation('Invariant check failed: $e'),
      );
    }

    // 4. Commit state transition atomically
    _currentDocument = draftDoc;
    _revision++;

    final now = DateTime.now().toUtc().toIso8601String();
    for (var i = 0; i < transaction.commands.length; i++) {
      final cmd = transaction.commands[i];
      final inv = executedInverses[i];
      _committedOps.add(
        StoredEditOp(
          projectId: _currentDocument.id,
          revision: _revision,
          batchId: transaction.id,
          opType: cmd.name,
          payloadJson: jsonEncode({'command': cmd.toString()}),
          inverseJson: jsonEncode({'inverse': inv.toString()}),
          origin: transaction.origin,
          createdAt: now,
        ),
      );
    }

    _undoStack.add(
      _UndoEntry(
        transactionId: transaction.id,
        description: transaction.description,
        inverseCommands: executedInverses.reversed.toList(),
        forwardCommands: transaction.commands.toList(),
      ),
    );

    // New edit clears redo stack (Spec §3.5.3)
    _redoStack.clear();

    return EditOutcome.success(
      document: _currentDocument,
      revision: _revision,
    );
  }

  @override
  Future<EditOutcome> undo({required int expectedRevision}) async {
    if (expectedRevision != _revision) {
      return EditOutcome.failure(
        ShadowError.revisionMismatch(
          expected: expectedRevision,
          actual: _revision,
        ),
      );
    }

    if (_undoStack.isEmpty) {
      return EditOutcome.failure(
        ShadowError.invalidOperation('Cannot undo: history is empty'),
      );
    }

    final entry = _undoStack.removeLast();
    var draftDoc = _currentDocument;
    final redoInverses = <EditCommand>[];

    for (final cmd in entry.inverseCommands) {
      try {
        final result = cmd.execute(draftDoc);
        draftDoc = result.document;
        redoInverses.add(result.inverse);
      } on ShadowError catch (e) {
        _undoStack.add(entry);
        return EditOutcome.failure(e);
      } catch (e) {
        _undoStack.add(entry);
        return EditOutcome.failure(
          ShadowError.invalidOperation('Undo failed executing ${cmd.name}: $e'),
        );
      }
    }

    try {
      DocumentInvariants.validate(draftDoc);
    } on ShadowError catch (e) {
      _undoStack.add(entry);
      return EditOutcome.failure(e);
    } catch (e) {
      _undoStack.add(entry);
      return EditOutcome.failure(
        ShadowError.invalidOperation('Undo invariant check failed: $e'),
      );
    }

    _currentDocument = draftDoc;
    _revision++;

    _redoStack.add(
      _UndoEntry(
        transactionId: entry.transactionId,
        description: entry.description,
        inverseCommands: redoInverses.reversed.toList(),
        forwardCommands: entry.inverseCommands.toList(),
      ),
    );

    return EditOutcome.success(
      document: _currentDocument,
      revision: _revision,
    );
  }

  @override
  Future<EditOutcome> redo({required int expectedRevision}) async {
    if (expectedRevision != _revision) {
      return EditOutcome.failure(
        ShadowError.revisionMismatch(
          expected: expectedRevision,
          actual: _revision,
        ),
      );
    }

    if (_redoStack.isEmpty) {
      return EditOutcome.failure(
        ShadowError.invalidOperation('Cannot redo: history is empty'),
      );
    }

    final entry = _redoStack.removeLast();
    var draftDoc = _currentDocument;
    final undoInverses = <EditCommand>[];

    for (final cmd in entry.inverseCommands) {
      try {
        final result = cmd.execute(draftDoc);
        draftDoc = result.document;
        undoInverses.add(result.inverse);
      } on ShadowError catch (e) {
        _redoStack.add(entry);
        return EditOutcome.failure(e);
      } catch (e) {
        _redoStack.add(entry);
        return EditOutcome.failure(
          ShadowError.invalidOperation('Redo failed executing ${cmd.name}: $e'),
        );
      }
    }

    try {
      DocumentInvariants.validate(draftDoc);
    } on ShadowError catch (e) {
      _redoStack.add(entry);
      return EditOutcome.failure(e);
    } catch (e) {
      _redoStack.add(entry);
      return EditOutcome.failure(
        ShadowError.invalidOperation('Redo invariant check failed: $e'),
      );
    }

    _currentDocument = draftDoc;
    _revision++;

    _undoStack.add(
      _UndoEntry(
        transactionId: entry.transactionId,
        description: entry.description,
        inverseCommands: undoInverses.reversed.toList(),
        forwardCommands: entry.inverseCommands.toList(),
      ),
    );

    return EditOutcome.success(
      document: _currentDocument,
      revision: _revision,
    );
  }

  @override
  Future<ProjectDocument> openProject(String path) async {
    try {
      final (projectData, ops) = await _storage.openProjectFile(path);
      final docMap =
          jsonDecode(projectData.documentJson) as Map<String, dynamic>;
      final doc = ProjectDocument.fromJson(docMap);
      DocumentInvariants.validate(doc);

      _currentDocument = doc;
      _revision = projectData.revision;
      _projectFilePath = path;
      _undoStack.clear();
      _redoStack.clear();
      _committedOps.clear();
      _committedOps.addAll(ops);

      return _currentDocument;
    } on StorageError catch (e) {
      throw ShadowError(
        code: e.code,
        category: e.category,
        retryable: e.retryable,
        message: e.message,
        details: e.details,
      );
    }
  }

  @override
  Future<void> save() async {
    final path = _projectFilePath;
    if (path == null) {
      throw ShadowError.invalidOperation(
        'Cannot save: no project file path specified',
      );
    }
    await saveTo(path);
  }

  /// Saves the project to [targetPath] atomically and updates [projectFilePath].
  Future<void> saveTo(String targetPath) async {
    try {
      final now = DateTime.now().toUtc().toIso8601String();
      final projectData = ProjectFileData(
        projectId: _currentDocument.id,
        name: _currentDocument.name,
        schemaVersion: SchemaMigrations.currentVersion,
        revision: _revision,
        documentJson: jsonEncode(_currentDocument.toJson()),
        createdAt: now,
        updatedAt: now,
      );

      // A save rewrites the whole project file, so every known op is written
      // again. Dedupe first: reopening a project loads its ops back into
      // `_committedOps`, and a repeated or interrupted save must never append a
      // second copy of the same history entry to the new file.
      await _storage.saveProjectFile(
        targetPath,
        projectData,
        ops: _dedupeOps(_committedOps),
      );
      _projectFilePath = targetPath;
    } on StorageError catch (e) {
      throw ShadowError(
        code: e.code,
        category: e.category,
        retryable: e.retryable,
        message: e.message,
        details: e.details,
      );
    }
  }

  @override
  RenderGraph resolveGraph({
    required int revision,
    required RangeTicks range,
  }) {
    if (revision != _revision) {
      throw ShadowError.revisionMismatch(
        expected: revision,
        actual: _revision,
      );
    }

    if (range.startTicks < 0 || range.durationTicks <= 0) {
      throw ShadowError.invalidOperation(
        'Invalid range: start=${range.startTicks}, duration=${range.durationTicks}',
      );
    }

    final rangeStart = range.startTicks;
    final rangeEnd = range.endTicks;

    // Sequence ID must be a valid UUIDv7
    final sequenceId = UuidV7.ensureValid(_currentDocument.sequenceId);

    final resolvedTracks = <RenderGraphTrack>[];

    // Maintain tracks in position order 0..n-1
    final sortedTracks = _currentDocument.tracks.toList()
      ..sort((a, b) => a.position.compareTo(b.position));

    for (var trackPos = 0; trackPos < sortedTracks.length; trackPos++) {
      final track = sortedTracks[trackPos];
      final trackId = UuidV7.ensureValid(track.id);

      if (track.kind == TrackKind.video) {
        final resolvedClips = <RenderGraphVideoClip>[];
        final clipById = <String, RenderGraphVideoClip>{};

        for (final clip in track.clips) {
          // Check intersection with range
          if (clip.timelineEndTicks <= rangeStart ||
              clip.timelineStartTicks >= rangeEnd) {
            continue;
          }

          final clipId = UuidV7.ensureValid(clip.id);
          final asset = clip.assetId != null
              ? _currentDocument.assets[clip.assetId]
              : null;
          final assetId =
              clip.assetId != null ? UuidV7.ensureValid(clip.assetId!) : null;

          // Slicing to range window
          final effectiveStart = max(clip.timelineStartTicks, rangeStart);
          final effectiveEnd = min(clip.timelineEndTicks, rangeEnd);
          final effectiveDuration = effectiveEnd - effectiveStart;
          if (effectiveDuration <= 0) continue;

          final startOffsetTicks = effectiveStart - clip.timelineStartTicks;
          final sourceInOffsetTicks =
              (startOffsetTicks * clip.speedNum) ~/ clip.speedDen;
          final effectiveSourceIn = clip.sourceInTicks + sourceInOffsetTicks;

          // Filter keyframes on effects that fall outside sliced clip bounds [effectiveStart, effectiveEnd)
          final filteredEffects = <Effect>[];
          for (final effect in clip.effects) {
            final effectId = UuidV7.ensureValid(effect.id);
            final filteredParams = <Param>[];
            for (final param in effect.params) {
              final filteredKfs = param.keyframes
                  .where((kf) =>
                      kf.atTicks >= effectiveStart && kf.atTicks < effectiveEnd)
                  .toList();
              filteredParams.add(
                Param(
                  name: param.name,
                  type: param.type,
                  value: param.value,
                  keyframes: filteredKfs,
                ),
              );
            }
            filteredEffects.add(
              Effect(
                id: effectId,
                effectKey: effect.effectKey,
                enabled: effect.enabled,
                params: filteredParams,
              ),
            );
          }

          final resolvedClip = RenderGraphVideoClip(
            id: clipId,
            assetId: assetId,
            kind: clip.kind,
            sourceUri: asset?.uri,
            sourceHash: asset?.hash,
            streamIndex: clip.streamIndex >= 0 ? clip.streamIndex : 0,
            timelineStartTicks: effectiveStart,
            durationTicks: effectiveDuration,
            sourceInTicks: effectiveSourceIn,
            speedNum: clip.speedNum,
            speedDen: clip.speedDen,
            opacityPpm: clip.opacityPpm,
            enabled: clip.enabled,
            label: clip.label,
            transform: clip.transform,
            effects: filteredEffects,
          );

          resolvedClips.add(resolvedClip);
          clipById[clip.id] = resolvedClip;
          clipById[clipId] = resolvedClip;
        }

        // Filter transitions: endpoints must exist, cut must be intact, and transition window inside range
        final resolvedTransitions = <Transition>[];
        for (final transition in track.transitions) {
          final fromClip = clipById[transition.fromClipId];
          final toClip = clipById[transition.toClipId];
          if (fromClip == null || toClip == null) continue;

          final cut = fromClip.timelineEndTicks;
          if (transition.atTicks != cut) continue;
          if (toClip.timelineStartTicks != cut) continue;

          // Check handle duration constraint (duration * 2 <= min(fromClip.duration, toClip.duration))
          final shortest = min(fromClip.durationTicks, toClip.durationTicks);
          if (transition.durationTicks * 2 > shortest) continue;

          // Transition window [at_ticks, at_ticks + duration_ticks) must fit within range
          if (transition.atTicks < rangeStart ||
              transition.atTicks + transition.durationTicks > rangeEnd) {
            continue;
          }

          resolvedTransitions.add(
            Transition(
              id: UuidV7.ensureValid(transition.id),
              kind: transition.kind,
              atTicks: transition.atTicks,
              durationTicks: transition.durationTicks,
              fromClipId: fromClip.id,
              toClipId: toClip.id,
            ),
          );
        }

        resolvedTracks.add(
          RenderGraphTrack(
            id: trackId,
            kind: TrackKind.video,
            position: trackPos,
            name: track.name,
            enabled: track.enabled,
            clips: resolvedClips,
            transitions: resolvedTransitions,
          ),
        );
      } else if (track.kind == TrackKind.audio) {
        final resolvedAudioClips = <RenderGraphAudioClip>[];

        for (final clip in track.clips) {
          if (clip.timelineEndTicks <= rangeStart ||
              clip.timelineStartTicks >= rangeEnd) {
            continue;
          }

          final clipId = UuidV7.ensureValid(clip.id);
          final asset = clip.assetId != null
              ? _currentDocument.assets[clip.assetId]
              : null;
          final assetId =
              clip.assetId != null ? UuidV7.ensureValid(clip.assetId!) : null;

          final effectiveStart = max(clip.timelineStartTicks, rangeStart);
          final effectiveEnd = min(clip.timelineEndTicks, rangeEnd);
          final effectiveDuration = effectiveEnd - effectiveStart;
          if (effectiveDuration <= 0) continue;

          final startOffsetTicks = effectiveStart - clip.timelineStartTicks;
          final sourceInOffsetTicks =
              (startOffsetTicks * clip.speedNum) ~/ clip.speedDen;
          final effectiveSourceIn = clip.sourceInTicks + sourceInOffsetTicks;

          // Clamp fades if sliced
          var fadeIn = clip.fadeInTicks;
          var fadeOut = clip.fadeOutTicks;
          if (fadeIn + fadeOut > effectiveDuration) {
            final scale = effectiveDuration / (fadeIn + fadeOut);
            fadeIn = (fadeIn * scale).toInt();
            fadeOut = effectiveDuration - fadeIn;
          }

          resolvedAudioClips.add(
            RenderGraphAudioClip(
              id: clipId,
              assetId: assetId,
              sourceUri: asset?.uri,
              sourceHash: asset?.hash,
              streamIndex: clip.streamIndex >= 0 ? clip.streamIndex : 0,
              timelineStartTicks: effectiveStart,
              durationTicks: effectiveDuration,
              sourceInTicks: effectiveSourceIn,
              speedNum: clip.speedNum,
              speedDen: clip.speedDen,
              gainMb: clip.gainMb,
              fadeInTicks: fadeIn,
              fadeOutTicks: fadeOut,
              enabled: clip.enabled,
            ),
          );
        }

        resolvedTracks.add(
          RenderGraphTrack(
            id: trackId,
            kind: TrackKind.audio,
            position: trackPos,
            name: track.name,
            enabled: track.enabled,
            gainMb: track.gainMb ?? 0,
            panPpm: track.panPpm ?? 0,
            audioClips: resolvedAudioClips,
          ),
        );
      } else if (track.kind == TrackKind.overlay) {
        final resolvedTextLayers = <TextLayer>[];

        for (final layer in track.textLayers) {
          // The wire format carries rasters only (§أ.8): a layer whose text has
          // not been rasterized yet cannot be expressed, so it is skipped here
          // and handled by the render pre-pass / Flutter preview instead.
          if (!layer.isRenderable) continue;

          // Layer must be within range
          if (layer.startTicks < rangeStart || layer.endTicks > rangeEnd) {
            continue;
          }

          resolvedTextLayers.add(
            TextLayer(
              id: UuidV7.ensureValid(layer.id),
              rasterUri: layer.rasterUri,
              rasterHash: layer.rasterHash,
              rasterWidth: layer.rasterWidth,
              rasterHeight: layer.rasterHeight,
              startTicks: layer.startTicks,
              durationTicks: layer.durationTicks,
              opacityPpm: layer.opacityPpm,
              transform: layer.transform,
              animationIn: layer.animationIn,
              animationOut: layer.animationOut,
            ),
          );
        }

        resolvedTracks.add(
          RenderGraphTrack(
            id: trackId,
            kind: TrackKind.overlay,
            position: trackPos,
            name: track.name,
            enabled: track.enabled,
            textLayers: resolvedTextLayers,
          ),
        );
      }
    }

    return RenderGraph(
      graphSchema: 'shadow.rendergraph/1',
      sequenceId: sequenceId,
      projectRevision: _revision,
      timebase: _currentDocument.timebase,
      profile: _currentDocument.profile,
      range: range,
      backgroundRgba: _currentDocument.backgroundRgba,
      tracks: resolvedTracks,
    );
  }

  /// Removes byte-identical duplicates from an op log while preserving order.
  ///
  /// Ops loaded from disk keep their `seq`; ops appended during this session do
  /// not. Two records are the same entry only when every persisted field matches,
  /// so distinct commands that share a revision and batch are still preserved.
  static List<StoredEditOp> _dedupeOps(Iterable<StoredEditOp> ops) {
    final seen = <String>{};
    final unique = <StoredEditOp>[];
    for (final op in ops) {
      final key = [
        op.projectId,
        op.revision,
        op.batchId,
        op.opType,
        op.payloadJson,
        op.inverseJson,
        op.origin,
        op.createdAt,
      ].join('\u0000');
      if (seen.add(key)) unique.add(op);
    }
    return unique;
  }
}
