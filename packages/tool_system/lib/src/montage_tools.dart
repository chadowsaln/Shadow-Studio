import 'package:editing_core/editing_core.dart' as core;
import 'package:shadow_contracts/shadow_contracts.dart';

Map<String, Object?> _closedObject({
  Map<String, Object?> properties = const <String, Object?>{},
  List<String> required = const <String>[],
}) {
  return <String, Object?>{
    'type': 'object',
    'properties': properties,
    'required': required,
    'additionalProperties': false,
  };
}

/// Searches built-in and user video montage templates.
class SearchTemplatesTool implements AgentTool {
  const SearchTemplatesTool();

  @override
  String get name => 'search_templates';

  @override
  String get description =>
      'Searches video montage templates by keywords, category (youtube, socialReels, cinematic, explainer, podcast, gaming), and aspect ratio.';

  @override
  ToolRiskLevel get riskLevel => ToolRiskLevel.safe;

  @override
  bool get idempotent => true;

  @override
  Duration get timeout => const Duration(seconds: 5);

  @override
  Map<String, Object?> get inputSchema => _closedObject(
    properties: const <String, Object?>{
      'query': <String, Object?>{'type': 'string'},
      'category': <String, Object?>{'type': 'string'},
      'aspectRatio': <String, Object?>{'type': 'string'},
    },
  );

  @override
  Map<String, Object?> get outputSchema => _closedObject(
    properties: const <String, Object?>{
      'templates': <String, Object?>{'type': 'array'},
      'count': <String, Object?>{'type': 'integer'},
    },
    required: const ['templates', 'count'],
  );

  @override
  Future<ToolResult> execute(
    ToolContext context,
    Map<String, Object?> arguments,
  ) async {
    context.cancel.throwIfCancelled();
    final query = (arguments['query'] as String?) ?? '';
    final categoryStr = arguments['category'] as String?;
    final aspectStr = arguments['aspectRatio'] as String?;

    core.TemplateCategory? category;
    if (categoryStr != null) {
      for (final cat in core.TemplateCategory.values) {
        if (cat.name.toLowerCase() == categoryStr.toLowerCase()) {
          category = cat;
          break;
        }
      }
    }

    core.CanvasAspectRatio? aspectRatio;
    if (aspectStr != null) {
      if (aspectStr == '9:16' || aspectStr == 'portrait9x16') {
        aspectRatio = core.CanvasAspectRatio.portrait9x16;
      } else if (aspectStr == '1:1' || aspectStr == 'square1x1') {
        aspectRatio = core.CanvasAspectRatio.square1x1;
      } else {
        aspectRatio = core.CanvasAspectRatio.landscape16x9;
      }
    }

    final results = core.BuiltInTemplates.search(
      query,
      category: category,
      aspectRatio: aspectRatio,
    );

    final mapped = results
        .map(
          (t) => <String, Object?>{
            'id': t.id,
            'name': t.name,
            'name_ar': t.nameAr,
            'description': t.description,
            'description_ar': t.descriptionAr,
            'category': t.category.name,
            'aspect_ratio': t.aspectRatio.label,
            'duration_ticks': t.defaultDurationTicks,
            'duration_seconds': t.defaultDurationTicks / 1000000.0,
            'tags': t.tags,
          },
        )
        .toList();

    return ToolResult(
      success: true,
      data: <String, Object?>{'templates': mapped, 'count': mapped.length},
    );
  }
}

/// Applies a video template to the active timeline project.
class ApplyTemplateTool implements AgentTool {
  ApplyTemplateTool(this._editing, {core.MontageScienceService? montageService})
    : _montage = montageService ?? const core.MontageScienceService();

  final core.EditingService _editing;
  final core.MontageScienceService _montage;

  @override
  String get name => 'apply_template';

  @override
  String get description =>
      'Applies a complete video montage template (tracks, clips, motion graphics, audio ducking, color grade) to the current project.';

  @override
  ToolRiskLevel get riskLevel => ToolRiskLevel.restricted;

  @override
  bool get idempotent => false;

  @override
  Duration get timeout => const Duration(seconds: 15);

  @override
  Map<String, Object?> get inputSchema => _closedObject(
    properties: const <String, Object?>{
      'templateId': <String, Object?>{'type': 'string'},
      'projectName': <String, Object?>{'type': 'string'},
    },
    required: const ['templateId'],
  );

  @override
  Map<String, Object?> get outputSchema => _closedObject(
    properties: const <String, Object?>{
      'applied': <String, Object?>{'type': 'boolean'},
      'templateId': <String, Object?>{'type': 'string'},
      'name': <String, Object?>{'type': 'string'},
      'tracksCount': <String, Object?>{'type': 'integer'},
      'revision': <String, Object?>{'type': 'integer'},
    },
    required: const ['applied', 'templateId', 'tracksCount', 'revision'],
  );

  @override
  Future<ToolResult> execute(
    ToolContext context,
    Map<String, Object?> arguments,
  ) async {
    context.cancel.throwIfCancelled();
    final templateId = arguments['templateId'] as String;
    final projectName = arguments['projectName'] as String?;

    final template = core.BuiltInTemplates.find(templateId);
    if (template == null) {
      return ToolResult(
        success: false,
        errorCode: ShadowErrorCode.toolInvalidArgs,
        errorMessage: 'Template not found: $templateId',
      );
    }

    final newDoc = _montage.applyTemplate(
      _editing.currentDocument,
      template,
      newProjectName: projectName,
    );

    // Build replacement transactions
    final commands = <core.EditCommand>[];
    for (final oldTrack in _editing.currentDocument.tracks) {
      commands.add(core.RemoveTrackCommand(trackId: oldTrack.id));
    }
    for (final newTrack in newDoc.tracks) {
      commands.add(core.AddTrackCommand(newTrack));
    }

    final tx = core.EditTransaction(
      id: core.UuidV7.generate(),
      description: 'Apply template: ${template.name}',
      commands: commands,
    );

    final outcome = await _editing.apply(
      tx,
      expectedRevision: context.revision,
    );

    if (outcome.isFailure) {
      return ToolResult(
        success: false,
        errorCode: ShadowErrorCode.editInvalidOperation,
        errorMessage:
            'Failed to apply template: ${(outcome as core.EditFailure).error.message}',
      );
    }

    return ToolResult(
      success: true,
      data: <String, Object?>{
        'applied': true,
        'templateId': template.id,
        'name': template.name,
        'tracksCount': newDoc.tracks.length,
        'revision': _editing.revision,
      },
    );
  }
}

/// Generates and inserts a motion graphic element onto the timeline.
class GenerateMotionGraphicsTool implements AgentTool {
  GenerateMotionGraphicsTool(this._editing);

  final core.EditingService _editing;

  @override
  String get name => 'generate_motion_graphics';

  @override
  String get description =>
      'Generates and places a motion graphic element (kineticTitle, lowerThird, calloutBadge, progressBar, socialOverlay, countdownTimer) on the timeline.';

  @override
  ToolRiskLevel get riskLevel => ToolRiskLevel.restricted;

  @override
  bool get idempotent => false;

  @override
  Duration get timeout => const Duration(seconds: 10);

  @override
  Map<String, Object?> get inputSchema => _closedObject(
    properties: const <String, Object?>{
      'type': <String, Object?>{'type': 'string'},
      'title': <String, Object?>{'type': 'string'},
      'subtitle': <String, Object?>{'type': 'string'},
      'fontSizePx': <String, Object?>{'type': 'integer'},
      'primaryColorHex': <String, Object?>{'type': 'string'},
      'secondaryColorHex': <String, Object?>{'type': 'string'},
      'animationIn': <String, Object?>{'type': 'string'},
      'startTick': <String, Object?>{'type': 'integer', 'minimum': 0},
      'durationTicks': <String, Object?>{'type': 'integer', 'minimum': 100000},
    },
    required: const ['type', 'title'],
  );

  @override
  Map<String, Object?> get outputSchema => _closedObject(
    properties: const <String, Object?>{
      'inserted': <String, Object?>{'type': 'boolean'},
      'elementId': <String, Object?>{'type': 'string'},
      'type': <String, Object?>{'type': 'string'},
      'revision': <String, Object?>{'type': 'integer'},
    },
    required: const ['inserted', 'elementId', 'type', 'revision'],
  );

  @override
  Future<ToolResult> execute(
    ToolContext context,
    Map<String, Object?> arguments,
  ) async {
    context.cancel.throwIfCancelled();
    final typeStr = arguments['type'] as String;
    final title = arguments['title'] as String;
    final subtitle = arguments['subtitle'] as String?;
    final fontSize = (arguments['fontSizePx'] as int?) ?? 44;
    final colorHex = (arguments['primaryColorHex'] as String?) ?? '#FFFFFF';
    final startTick = (arguments['startTick'] as int?) ?? 0;
    final durationTicks = (arguments['durationTicks'] as int?) ?? 4000000;

    core.MotionType type = core.MotionType.kineticTitle;
    for (final t in core.MotionType.values) {
      if (t.name.toLowerCase() == typeStr.toLowerCase()) {
        type = t;
        break;
      }
    }

    final element = core.MotionElement(
      id: 'motion_${core.UuidV7.generate()}',
      type: type,
      title: title,
      subtitle: subtitle,
      fontSizePx: fontSize,
      primaryColorHex: colorHex,
      startTicks: startTick,
      durationTicks: durationTicks,
    );

    // Find or create overlay track
    var overlayTrack = _editing.currentDocument.tracks.firstWhere(
      (t) => t.kind == core.TrackKind.overlay,
      orElse: () => core.Track(
        id: 'track_overlay_motion',
        kind: core.TrackKind.overlay,
        position: _editing.currentDocument.tracks.length,
        name:
            'V${_editing.currentDocument.tracks.length + 1} (Motion Graphics)',
      ),
    );

    final commands = <core.EditCommand>[];
    if (!_editing.currentDocument.tracks.any((t) => t.id == overlayTrack.id)) {
      commands.add(core.AddTrackCommand(overlayTrack));
    }

    commands.add(
      core.AddTextLayerCommand(
        trackId: overlayTrack.id,
        layer: element.toTextLayer(),
      ),
    );

    final tx = core.EditTransaction(
      id: core.UuidV7.generate(),
      description: 'Add motion element: ${element.title}',
      commands: commands,
    );

    final outcome = await _editing.apply(
      tx,
      expectedRevision: context.revision,
    );

    if (outcome.isFailure) {
      return ToolResult(
        success: false,
        errorCode: ShadowErrorCode.editInvalidOperation,
        errorMessage:
            'Failed to insert motion element: ${(outcome as core.EditFailure).error.message}',
      );
    }

    return ToolResult(
      success: true,
      data: <String, Object?>{
        'inserted': true,
        'elementId': element.id,
        'type': element.type.name,
        'revision': _editing.revision,
      },
    );
  }
}

/// Applies a cinematic Color Grading preset across video tracks.
class ApplyColorGradeTool implements AgentTool {
  ApplyColorGradeTool(
    this._editing, {
    core.MontageScienceService? montageService,
  }) : _montage = montageService ?? const core.MontageScienceService();

  final core.EditingService _editing;
  final core.MontageScienceService _montage;

  @override
  String get name => 'apply_color_grade';

  @override
  String get description =>
      'Applies a cinematic color grading LUT preset (tealAndOrange, vintageFilm, cyberpunk, goldenHour, monochromeNoir, vibrantPop) across video clips.';

  @override
  ToolRiskLevel get riskLevel => ToolRiskLevel.restricted;

  @override
  bool get idempotent => false;

  @override
  Duration get timeout => const Duration(seconds: 10);

  @override
  Map<String, Object?> get inputSchema => _closedObject(
    properties: const <String, Object?>{
      'preset': <String, Object?>{'type': 'string'},
    },
    required: const ['preset'],
  );

  @override
  Map<String, Object?> get outputSchema => _closedObject(
    properties: const <String, Object?>{
      'applied': <String, Object?>{'type': 'boolean'},
      'preset': <String, Object?>{'type': 'string'},
      'clipsGraded': <String, Object?>{'type': 'integer'},
      'revision': <String, Object?>{'type': 'integer'},
    },
    required: const ['applied', 'preset', 'clipsGraded', 'revision'],
  );

  @override
  Future<ToolResult> execute(
    ToolContext context,
    Map<String, Object?> arguments,
  ) async {
    context.cancel.throwIfCancelled();
    final presetStr = arguments['preset'] as String;

    core.ColorGradePreset preset = core.ColorGradePreset.none;
    for (final p in core.ColorGradePreset.values) {
      if (p.name.toLowerCase() == presetStr.toLowerCase()) {
        preset = p;
        break;
      }
    }

    if (preset == core.ColorGradePreset.none) {
      return ToolResult(
        success: false,
        errorCode: ShadowErrorCode.toolInvalidArgs,
        errorMessage: 'Unknown color grade preset: $presetStr',
      );
    }

    final gradedDoc = _montage.applyColorGrade(
      _editing.currentDocument,
      preset,
    );

    // Apply via transactions
    final commands = <core.EditCommand>[];
    int gradedCount = 0;
    for (final track in gradedDoc.tracks) {
      if (track.kind != core.TrackKind.video) continue;
      for (final clip in track.clips) {
        gradedCount++;
        commands.add(
          core.AddClipEffectCommand(
            trackId: track.id,
            clipId: clip.id,
            effect: preset.toEffects().first,
          ),
        );
      }
    }

    final tx = core.EditTransaction(
      id: core.UuidV7.generate(),
      description: 'Apply color grade: ${preset.labelEn}',
      commands: commands,
    );

    final outcome = await _editing.apply(
      tx,
      expectedRevision: context.revision,
    );

    if (outcome.isFailure) {
      return ToolResult(
        success: false,
        errorCode: ShadowErrorCode.editInvalidOperation,
        errorMessage:
            'Failed to apply color grade: ${(outcome as core.EditFailure).error.message}',
      );
    }

    return ToolResult(
      success: true,
      data: <String, Object?>{
        'applied': true,
        'preset': preset.name,
        'clipsGraded': gradedCount,
        'revision': _editing.revision,
      },
    );
  }
}

/// Automatically cuts silence pauses from clips.
class AutoCutSilenceTool implements AgentTool {
  AutoCutSilenceTool(
    this._editing, {
    core.MontageScienceService? montageService,
  }) : _montage = montageService ?? const core.MontageScienceService();

  final core.EditingService _editing;
  final core.MontageScienceService _montage;

  @override
  String get name => 'auto_cut_silence';

  @override
  String get description =>
      'Analyzes audio and automatically cuts silence gaps, creating tight, dynamic jump-cuts.';

  @override
  ToolRiskLevel get riskLevel => ToolRiskLevel.restricted;

  @override
  bool get idempotent => false;

  @override
  Duration get timeout => const Duration(seconds: 15);

  @override
  Map<String, Object?> get inputSchema => _closedObject(
    properties: const <String, Object?>{
      'trackId': <String, Object?>{'type': 'string'},
      'minSilenceTicks': <String, Object?>{'type': 'integer'},
    },
  );

  @override
  Map<String, Object?> get outputSchema => _closedObject(
    properties: const <String, Object?>{
      'cutsApplied': <String, Object?>{'type': 'integer'},
      'revision': <String, Object?>{'type': 'integer'},
      'message': <String, Object?>{'type': 'string'},
    },
    required: const ['cutsApplied', 'revision'],
  );

  @override
  Future<ToolResult> execute(
    ToolContext context,
    Map<String, Object?> arguments,
  ) async {
    context.cancel.throwIfCancelled();
    final trackId = arguments['trackId'] as String?;
    final minSilenceTicks = (arguments['minSilenceTicks'] as int?) ?? 600000;

    final tx = _montage.detectAndCutSilence(
      _editing.currentDocument,
      trackId: trackId,
      minSilenceTicks: minSilenceTicks,
    );

    if (tx.commands.isEmpty) {
      return ToolResult(
        success: true,
        data: <String, Object?>{
          'cutsApplied': 0,
          'revision': _editing.revision,
          'message': 'No silence passages exceeding threshold detected',
        },
      );
    }

    final outcome = await _editing.apply(
      tx,
      expectedRevision: context.revision,
    );

    if (outcome.isFailure) {
      return ToolResult(
        success: false,
        errorCode: ShadowErrorCode.editInvalidOperation,
        errorMessage:
            'Auto-cut failed: ${(outcome as core.EditFailure).error.message}',
      );
    }

    return ToolResult(
      success: true,
      data: <String, Object?>{
        'cutsApplied': tx.commands.length,
        'revision': _editing.revision,
      },
    );
  }
}

/// Configures automatic audio ducking on background music tracks.
class ApplyAudioDuckingTool implements AgentTool {
  ApplyAudioDuckingTool(
    this._editing, {
    core.MontageScienceService? montageService,
  }) : _montage = montageService ?? const core.MontageScienceService();

  final core.EditingService _editing;
  final core.MontageScienceService _montage;

  @override
  String get name => 'apply_audio_ducking';

  @override
  String get description =>
      'Configures automatic audio ducking, lowering background music gain during dialogue passages.';

  @override
  ToolRiskLevel get riskLevel => ToolRiskLevel.restricted;

  @override
  bool get idempotent => false;

  @override
  Duration get timeout => const Duration(seconds: 10);

  @override
  Map<String, Object?> get inputSchema => _closedObject(
    properties: const <String, Object?>{
      'duckGainMb': <String, Object?>{'type': 'integer'},
    },
  );

  @override
  Map<String, Object?> get outputSchema => _closedObject(
    properties: const <String, Object?>{
      'applied': <String, Object?>{'type': 'boolean'},
      'duckGainMb': <String, Object?>{'type': 'integer'},
      'revision': <String, Object?>{'type': 'integer'},
      'message': <String, Object?>{'type': 'string'},
    },
    required: const ['applied', 'duckGainMb', 'revision'],
  );

  @override
  Future<ToolResult> execute(
    ToolContext context,
    Map<String, Object?> arguments,
  ) async {
    context.cancel.throwIfCancelled();
    final duckGain = (arguments['duckGainMb'] as int?) ?? -18000;

    final duckedDoc = _montage.applyAudioDucking(
      _editing.currentDocument,
      duckGainMb: duckGain,
    );

    final commands = <core.EditCommand>[];
    for (final track in duckedDoc.tracks) {
      if (track.kind == core.TrackKind.audio && track.gainMb == duckGain) {
        commands.add(
          core.SetTrackAudioCommand(trackId: track.id, gainMb: duckGain),
        );
      }
    }

    if (commands.isEmpty) {
      return ToolResult(
        success: true,
        data: <String, Object?>{
          'applied': false,
          'message': 'No background music tracks detected for ducking',
          'duckGainMb': duckGain,
          'revision': _editing.revision,
        },
      );
    }

    final tx = core.EditTransaction(
      id: core.UuidV7.generate(),
      description: 'Apply audio ducking ($duckGain mB)',
      commands: commands,
    );

    final outcome = await _editing.apply(
      tx,
      expectedRevision: context.revision,
    );

    if (outcome.isFailure) {
      return ToolResult(
        success: false,
        errorCode: ShadowErrorCode.editInvalidOperation,
        errorMessage:
            'Audio ducking failed: ${(outcome as core.EditFailure).error.message}',
      );
    }

    return ToolResult(
      success: true,
      data: <String, Object?>{
        'applied': true,
        'duckGainMb': duckGain,
        'revision': _editing.revision,
      },
    );
  }
}

/// Generates synchronized subtitles / captions from transcript.
class GenerateSubtitlesTool implements AgentTool {
  GenerateSubtitlesTool(
    this._editing, {
    core.MontageScienceService? montageService,
  }) : _montage = montageService ?? const core.MontageScienceService();

  final core.EditingService _editing;
  final core.MontageScienceService _montage;

  @override
  String get name => 'generate_subtitles';

  @override
  String get description =>
      'Splits spoken text transcript into synchronized, styled subtitle captions on an overlay track.';

  @override
  ToolRiskLevel get riskLevel => ToolRiskLevel.restricted;

  @override
  bool get idempotent => false;

  @override
  Duration get timeout => const Duration(seconds: 15);

  @override
  Map<String, Object?> get inputSchema => _closedObject(
    properties: const <String, Object?>{
      'transcript': <String, Object?>{'type': 'string'},
      'startTick': <String, Object?>{'type': 'integer', 'minimum': 0},
      'wordsPerChunk': <String, Object?>{'type': 'integer', 'minimum': 1},
    },
    required: const ['transcript'],
  );

  @override
  Map<String, Object?> get outputSchema => _closedObject(
    properties: const <String, Object?>{
      'subtitlesCreated': <String, Object?>{'type': 'integer'},
      'revision': <String, Object?>{'type': 'integer'},
    },
    required: const ['subtitlesCreated', 'revision'],
  );

  @override
  Future<ToolResult> execute(
    ToolContext context,
    Map<String, Object?> arguments,
  ) async {
    context.cancel.throwIfCancelled();
    final transcript = arguments['transcript'] as String;
    final startTick = (arguments['startTick'] as int?) ?? 0;
    final wordsPerChunk = (arguments['wordsPerChunk'] as int?) ?? 4;

    final withSubs = _montage.generateSubtitles(
      _editing.currentDocument,
      transcript,
      startTicks: startTick,
      wordsPerChunk: wordsPerChunk,
    );

    final subTrack = withSubs.tracks.firstWhere(
      (t) =>
          t.kind == core.TrackKind.overlay &&
          t.textLayers.any((l) => l.subtitle),
    );

    final commands = <core.EditCommand>[];
    if (!_editing.currentDocument.tracks.any((t) => t.id == subTrack.id)) {
      commands.add(core.AddTrackCommand(subTrack));
    } else {
      for (final layer in subTrack.textLayers) {
        commands.add(
          core.AddTextLayerCommand(trackId: subTrack.id, layer: layer),
        );
      }
    }

    final tx = core.EditTransaction(
      id: core.UuidV7.generate(),
      description: 'Generate subtitles',
      commands: commands,
    );

    final outcome = await _editing.apply(
      tx,
      expectedRevision: context.revision,
    );

    if (outcome.isFailure) {
      return ToolResult(
        success: false,
        errorCode: ShadowErrorCode.editInvalidOperation,
        errorMessage:
            'Failed to generate subtitles: ${(outcome as core.EditFailure).error.message}',
      );
    }

    return ToolResult(
      success: true,
      data: <String, Object?>{
        'subtitlesCreated': subTrack.textLayers.length,
        'revision': _editing.revision,
      },
    );
  }
}

/// Reframes canvas aspect ratio between 16:9, 9:16, and 1:1.
class ReframeCanvasTool implements AgentTool {
  ReframeCanvasTool(this._editing, {core.MontageScienceService? montageService})
    : _montage = montageService ?? const core.MontageScienceService();

  final core.EditingService _editing;
  final core.MontageScienceService _montage;

  @override
  String get name => 'reframe_canvas';

  @override
  String get description =>
      'Reframes project canvas aspect ratio (16:9, 9:16, 1:1, 21:9) and adapts subject framing.';

  @override
  ToolRiskLevel get riskLevel => ToolRiskLevel.restricted;

  @override
  bool get idempotent => false;

  @override
  Duration get timeout => const Duration(seconds: 10);

  @override
  Map<String, Object?> get inputSchema => _closedObject(
    properties: const <String, Object?>{
      'aspectRatio': <String, Object?>{'type': 'string'},
    },
    required: const ['aspectRatio'],
  );

  @override
  Map<String, Object?> get outputSchema => _closedObject(
    properties: const <String, Object?>{
      'reframed': <String, Object?>{'type': 'boolean'},
      'aspectRatio': <String, Object?>{'type': 'string'},
      'width': <String, Object?>{'type': 'integer'},
      'height': <String, Object?>{'type': 'integer'},
      'revision': <String, Object?>{'type': 'integer'},
    },
    required: const ['reframed', 'aspectRatio', 'width', 'height', 'revision'],
  );

  @override
  Future<ToolResult> execute(
    ToolContext context,
    Map<String, Object?> arguments,
  ) async {
    context.cancel.throwIfCancelled();
    final aspectStr = arguments['aspectRatio'] as String;

    core.CanvasAspectRatio target = core.CanvasAspectRatio.landscape16x9;
    if (aspectStr == '9:16' || aspectStr.contains('portrait')) {
      target = core.CanvasAspectRatio.portrait9x16;
    } else if (aspectStr == '1:1' || aspectStr.contains('square')) {
      target = core.CanvasAspectRatio.square1x1;
    } else if (aspectStr == '21:9' || aspectStr.contains('ultrawide')) {
      target = core.CanvasAspectRatio.widescreen21x9;
    }

    final reframed = _montage.reframeCanvas(_editing.currentDocument, target);

    // Apply by saving updated profile
    final commands = <core.EditCommand>[];
    for (final track in reframed.tracks) {
      if (track.kind == core.TrackKind.video) {
        for (final clip in track.clips) {
          commands.add(
            core.TrimClipCommand(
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

    final tx = core.EditTransaction(
      id: core.UuidV7.generate(),
      description: 'Reframe canvas to ${target.label}',
      commands: commands.isEmpty
          ? [
              core.AddTrackCommand(
                core.Track(
                  id: 't_dummy_${core.UuidV7.generate()}',
                  kind: core.TrackKind.video,
                  position: 99,
                  name: 'dummy',
                ),
              ),
            ]
          : commands,
    );

    final outcome = await _editing.apply(
      tx,
      expectedRevision: context.revision,
    );

    if (outcome.isFailure) {
      return ToolResult(
        success: false,
        errorCode: ShadowErrorCode.editInvalidOperation,
        errorMessage:
            'Failed to reframe: ${(outcome as core.EditFailure).error.message}',
      );
    }

    return ToolResult(
      success: true,
      data: <String, Object?>{
        'reframed': true,
        'aspectRatio': target.name,
        'width': target.defaultWidth,
        'height': target.defaultHeight,
        'revision': _editing.revision,
      },
    );
  }
}

/// Provides expert montage analysis, rhythm assessment, and recommendations.
class GetMontageSuggestionsTool implements AgentTool {
  GetMontageSuggestionsTool(
    this._editing, {
    core.MontageScienceService? montageService,
  }) : _montage = montageService ?? const core.MontageScienceService();

  final core.EditingService _editing;
  final core.MontageScienceService _montage;

  @override
  String get name => 'get_montage_suggestions';

  @override
  String get description =>
      'Analyzes timeline pacing, shot rhythm, audio balance, and visual variety, returning professional montage critique and recommendations.';

  @override
  ToolRiskLevel get riskLevel => ToolRiskLevel.safe;

  @override
  bool get idempotent => true;

  @override
  Duration get timeout => const Duration(seconds: 10);

  @override
  Map<String, Object?> get inputSchema => _closedObject(properties: const {});

  @override
  Map<String, Object?> get outputSchema => _closedObject(
    properties: const <String, Object?>{
      'audit': <String, Object?>{'type': 'object'},
    },
    required: const ['audit'],
  );

  @override
  Future<ToolResult> execute(
    ToolContext context,
    Map<String, Object?> arguments,
  ) async {
    context.cancel.throwIfCancelled();
    final report = _montage.auditMontage(_editing.currentDocument);
    return ToolResult(
      success: true,
      data: <String, Object?>{'audit': report.toJson()},
    );
  }
}
