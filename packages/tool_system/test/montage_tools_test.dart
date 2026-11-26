import 'dart:io';

import 'package:editing_core/editing_core.dart' as core;
import 'package:shadow_contracts/shadow_contracts.dart';
import 'package:shadow_tool_system/tool_system.dart';
import 'package:test/test.dart';

class _Audit implements AuditSink {
  @override
  Future<void> record(Map<String, Object?> event) async {}
}

ToolContext _ctx({
  String workspaceRoot = '/tmp/ws',
  int revision = 0,
  CancellationToken? cancel,
}) {
  return ToolContext(
    taskId: 'task_montage_test',
    correlationId: 'corr_montage_test',
    revision: revision,
    workspaceRoot: workspaceRoot,
    cancel: cancel ?? CancellationToken(),
    audit: _Audit(),
  );
}

void main() {
  late Directory tempDir;
  late core.EditingService editingCore;

  setUp(() async {
    tempDir = await Directory.systemTemp.createTemp('montage_tools_test_');
    final doc = core.ProjectDocument.createBlank(name: 'Test Project').copyWith(
      assets: {
        'asset_1': core.Asset(
          id: 'asset_1',
          kind: core.AssetKind.video,
          uri: 'file:///media/video1.mp4',
          durationTicks: 10000000,
        ),
        'asset_2': core.Asset(
          id: 'asset_2',
          kind: core.AssetKind.video,
          uri: 'file:///media/video2.mp4',
          durationTicks: 10000000,
        ),
        'asset_voice_1': core.Asset(
          id: 'asset_voice_1',
          kind: core.AssetKind.audio,
          uri: 'file:///media/voice1.wav',
          durationTicks: 10000000,
        ),
        'asset_music_1': core.Asset(
          id: 'asset_music_1',
          kind: core.AssetKind.audio,
          uri: 'file:///media/music1.mp3',
          durationTicks: 20000000,
        ),
      },
      tracks: [
        core.Track(
          id: 'v1',
          name: 'V1 (Video)',
          kind: core.TrackKind.video,
          position: 0,
          clips: [
            core.Clip(
              id: 'c1',
              assetId: 'asset_1',
              kind: core.ClipKind.video,
              timelineStartTicks: 0,
              durationTicks: 5000000, // 5s
              sourceInTicks: 0,
            ),
            core.Clip(
              id: 'c2',
              assetId: 'asset_2',
              kind: core.ClipKind.video,
              timelineStartTicks: 6000000, // 1s silence gap
              durationTicks: 4000000, // 4s
              sourceInTicks: 0,
            ),
          ],
        ),
        core.Track(
          id: 'a1',
          name: 'A1 (Speech Dialogue)',
          kind: core.TrackKind.audio,
          position: 1,
          clips: [
            core.Clip(
              id: 'a_c1',
              assetId: 'asset_voice_1',
              kind: core.ClipKind.audio,
              timelineStartTicks: 0,
              durationTicks: 5000000,
              sourceInTicks: 0,
            ),
          ],
        ),
        core.Track(
          id: 'a2',
          name: 'A2 (Background Music BGM)',
          kind: core.TrackKind.audio,
          position: 2,
          clips: [
            core.Clip(
              id: 'a_bgm',
              assetId: 'asset_music_1',
              kind: core.ClipKind.audio,
              timelineStartTicks: 0,
              durationTicks: 10000000,
              sourceInTicks: 0,
            ),
          ],
        ),
      ],
    );
    editingCore = core.DefaultEditingService(initialDocument: doc);
  });

  tearDown(() async {
    if (await tempDir.exists()) {
      await tempDir.delete(recursive: true);
    }
  });

  group('Montage Tools Suite', () {
    test(
      'SearchTemplatesTool returns built-in templates and filters',
      () async {
        const tool = SearchTemplatesTool();
        final resAll = await tool.execute(_ctx(), const {});
        expect(resAll.success, isTrue);
        expect(resAll.data['count'], greaterThanOrEqualTo(5));

        final resReels = await tool.execute(_ctx(), const {
          'category': 'socialReels',
          'aspectRatio': '9:16',
        });
        expect(resReels.success, isTrue);
        final templates = resReels.data['templates'] as List<Object?>;
        expect(templates.isNotEmpty, isTrue);
        expect((templates.first as Map<String, Object?>)['aspect_ratio'], contains('9:16'));
      },
    );

    test(
      'ApplyTemplateTool applies template tracks and clips to timeline',
      () async {
        final tool = ApplyTemplateTool(editingCore);
        final res = await tool.execute(
          _ctx(revision: editingCore.revision),
          const {
            'templateId': 'youtube_tech_vlog',
            'projectName': 'Tech Review 2026',
          },
        );
        if (!res.success) {
          // ignore: avoid_print
          print('ApplyTemplate error: ${res.errorCode} - ${res.errorMessage}');
        }
        expect(res.success, isTrue);
        expect(res.data['applied'], isTrue);
        expect(res.data['name'], contains('YouTube'));
        expect(
          editingCore.currentDocument.tracks.length,
          greaterThanOrEqualTo(4),
        );
      },
    );

    test('GenerateMotionGraphicsTool inserts animated title overlay', () async {
      final tool = GenerateMotionGraphicsTool(editingCore);
      final res = await tool
          .execute(_ctx(revision: editingCore.revision), const {
            'type': 'kineticTitle',
            'title': 'AI Video Editing Revolution',
            'subtitle': 'Next-Gen Autonomous Montage',
            'fontSizePx': 48,
            'primaryColorHex': '#00E5FF',
            'startTick': 1000000,
            'durationTicks': 3000000,
          });
      expect(res.success, isTrue);
      expect(res.data['inserted'], isTrue);
      expect(res.data['type'], 'kineticTitle');

      final overlayTrack = editingCore.currentDocument.tracks.firstWhere(
        (t) => t.kind == core.TrackKind.overlay,
      );
      expect(
        overlayTrack.textLayers.any(
          (l) => l.text?.contains('AI Video Editing') == true,
        ),
        isTrue,
      );
    });

    test(
      'ApplyColorGradeTool applies LUT effects across video clips',
      () async {
        final tool = ApplyColorGradeTool(editingCore);
        final res = await tool.execute(
          _ctx(revision: editingCore.revision),
          const {'preset': 'tealAndOrange'},
        );
        expect(res.success, isTrue);
        expect(res.data['applied'], isTrue);
        expect(res.data['clipsGraded'], greaterThanOrEqualTo(2));

        final vTrack = editingCore.currentDocument.tracks.firstWhere(
          (t) => t.kind == core.TrackKind.video,
        );
        expect(
          vTrack.clips.first.effects.any((e) => e.effectKey == 'color_grade'),
          isTrue,
        );
      },
    );

    test('AutoCutSilenceTool detects and ripples silence gaps', () async {
      final tool = AutoCutSilenceTool(editingCore);
      final res = await tool.execute(
        _ctx(revision: editingCore.revision),
        const {
          'trackId': 'v1',
          'minSilenceTicks': 500000, // 0.5s
        },
      );
      expect(res.success, isTrue);
      expect(res.data['cutsApplied'], greaterThanOrEqualTo(1));
      expect(const ToolContractValidator().validateResult(tool, res), isEmpty);
    });

    test('AutoCutSilenceTool output conforms to schema when no silence detected', () async {
      final docShortClips = core.ProjectDocument.createBlank(name: 'Short Clips').copyWith(
        assets: {
          'asset_1': core.Asset(
            id: 'asset_1',
            kind: core.AssetKind.video,
            uri: 'file:///media/video1.mp4',
            durationTicks: 10000000,
          ),
        },
        tracks: [
          core.Track(
            id: 'v_short',
            name: 'V Short',
            kind: core.TrackKind.video,
            position: 0,
            clips: [
              core.Clip(
                id: 'c_short',
                assetId: 'asset_1',
                kind: core.ClipKind.video,
                timelineStartTicks: 0,
                durationTicks: 1000000,
                sourceInTicks: 0,
              ),
            ],
          ),
        ],
      );
      final serviceShortClips = core.DefaultEditingService(initialDocument: docShortClips);
      final tool = AutoCutSilenceTool(serviceShortClips);
      final res = await tool.execute(
        _ctx(revision: serviceShortClips.revision),
        const {'trackId': 'v_short'},
      );
      expect(res.success, isTrue);
      expect(res.data['cutsApplied'], 0);
      expect(res.data['message'], isNotNull);
      expect(const ToolContractValidator().validateResult(tool, res), isEmpty);
    });

    test('ApplyAudioDuckingTool attenuates BGM music track', () async {
      final tool = ApplyAudioDuckingTool(editingCore);
      final res = await tool.execute(
        _ctx(revision: editingCore.revision),
        const {'duckGainMb': -18000},
      );
      expect(res.success, isTrue);
      expect(res.data['applied'], isTrue);
      expect(const ToolContractValidator().validateResult(tool, res), isEmpty);

      final bgmTrack = editingCore.currentDocument.tracks.firstWhere(
        (t) => t.id == 'a2',
      );
      expect(bgmTrack.gainMb, -18000);
    });

    test('ApplyAudioDuckingTool output conforms to schema when no BGM track exists', () async {
      final docWithoutBgm = core.ProjectDocument.createBlank(name: 'No BGM');
      final serviceWithoutBgm = core.DefaultEditingService(initialDocument: docWithoutBgm);
      final tool = ApplyAudioDuckingTool(serviceWithoutBgm);
      final res = await tool.execute(
        _ctx(revision: serviceWithoutBgm.revision),
        const {'duckGainMb': -18000},
      );
      expect(res.success, isTrue);
      expect(res.data['applied'], isFalse);
      expect(res.data['message'], isNotNull);
      expect(const ToolContractValidator().validateResult(tool, res), isEmpty);
    });

    test(
      'GenerateSubtitlesTool splits transcript into timed overlay chunks',
      () async {
        final tool = GenerateSubtitlesTool(editingCore);
        final res = await tool.execute(
          _ctx(revision: editingCore.revision),
          const {
            'transcript':
                'Welcome back to the channel today we explore autonomous AI video montage.',
            'startTick': 0,
            'wordsPerChunk': 4,
          },
        );
        expect(res.success, isTrue);
        expect(res.data['subtitlesCreated'], greaterThanOrEqualTo(2));
      },
    );

    test('ReframeCanvasTool reframes canvas to portrait 9:16', () async {
      final tool = ReframeCanvasTool(editingCore);
      final res = await tool.execute(
        _ctx(revision: editingCore.revision),
        const {'aspectRatio': '9:16'},
      );
      expect(res.success, isTrue);
      expect(res.data['aspectRatio'], 'portrait9x16');
      expect(res.data['width'], 1080);
      expect(res.data['height'], 1920);
    });

    test(
      'GetMontageSuggestionsTool audits timeline and returns rhythm recommendations',
      () async {
        final tool = GetMontageSuggestionsTool(editingCore);
        final res = await tool.execute(
          _ctx(revision: editingCore.revision),
          const {},
        );
        expect(res.success, isTrue);
        final audit = res.data['audit'] as Map<String, Object?>;
        expect(audit['pacing_category'], isNotNull);
        expect(audit['total_clips'], 4);
        expect(audit['recommendations_en'], isA<List<Object?>>());
      },
    );

    test(
      'buildMontageTools exposes complete suite with conforming schemas',
      () {
        final tools = buildMontageTools(editingCore);
        expect(tools.length, 9);
        for (final t in tools) {
          expect(t.name, isNotEmpty);
          expect(t.description, isNotEmpty);
          expect(t.inputSchema['type'], 'object');
          expect(t.inputSchema['additionalProperties'], isFalse);
          expect(t.outputSchema['type'], 'object');
        }
      },
    );
  });
}
