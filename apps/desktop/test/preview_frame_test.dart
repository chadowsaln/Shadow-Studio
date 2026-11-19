import 'dart:io';

import 'package:desktop/src/controller/editor_controller.dart';
import 'package:desktop/src/preview/preview_frame_service.dart';
import 'package:desktop/src/ui/preview/preview_canvas.dart';
import 'package:editing_core/editing_core.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:media_core/media_core.dart';

void main() {
  late Directory tempDir;
  late FakeMediaWorker worker;
  late MediaLibraryService mediaLibrary;
  late EditorController controller;

  const assetPath = '/media/preview_clip.mp4';

  const probe = MediaProbeResult(
    filePath: assetPath,
    container: 'mp4',
    durationTicks: 3000000,
    fileSizeBytes: 1048576,
  );

  ImportedMediaAsset buildAsset() => const ImportedMediaAsset(
        id: 'asset_preview_1',
        kind: MediaKind.video,
        sourceUri: 'file:///media/preview_clip.mp4',
        sourcePath: assetPath,
        durationTicks: 3000000,
        blake3Hash: 'previewhash',
        probe: probe,
      );

  setUp(() {
    tempDir = Directory.systemTemp.createTempSync('ss_preview_test_');
    worker = FakeMediaWorker();
    worker.mockProbes[assetPath] = probe;
    mediaLibrary = MediaLibraryService(worker: worker, cacheDir: tempDir);

    final document = ProjectDocument(
      name: 'preview_test',
      profile: ProjectProfile.hd1080p(),
      timebase: Timebase.fps30(),
      tracks: [
        Track(id: 'track_v1', kind: TrackKind.video, position: 0, name: 'V1'),
      ],
      assets: const {},
    );

    controller = EditorController(
      editingService: DefaultEditingService(initialDocument: document),
      mediaLibrary: mediaLibrary,
    );
  });

  tearDown(() {
    controller.dispose();
    tempDir.deleteSync(recursive: true);
  });

  group('PreviewFrameService', () {
    testWidgets('decodes a frame and serves repeat requests from the cache',
        (tester) async {
      final service = PreviewFrameService(worker: worker);

      late bool first;
      late bool second;
      await tester.runAsync(() async {
        first =
            await service.frameFor(sourcePath: assetPath, sourceTick: 33333) !=
                null;
        second =
            await service.frameFor(sourcePath: assetPath, sourceTick: 33333) !=
                null;
      });

      expect(first, isTrue);
      expect(second, isTrue);
      expect(worker.frameCalls, equals(1));
      expect(service.hits, equals(1));
      expect(service.cachedFrames, equals(1));

      service.dispose();
    });

    testWidgets('caches distinct ticks separately', (tester) async {
      final service = PreviewFrameService(worker: worker);

      await tester.runAsync(() async {
        await service.frameFor(sourcePath: assetPath, sourceTick: 0);
        await service.frameFor(sourcePath: assetPath, sourceTick: 66667);
      });

      expect(worker.frameCalls, equals(2));
      expect(service.cachedFrames, equals(2));

      service.dispose();
    });

    testWidgets('coalesces concurrent requests for the same frame',
        (tester) async {
      final service = PreviewFrameService(worker: worker);

      await tester.runAsync(() async {
        final results = await Future.wait([
          service.frameFor(sourcePath: assetPath, sourceTick: 0),
          service.frameFor(sourcePath: assetPath, sourceTick: 0),
        ]);
        expect(results.whereType<Object>(), hasLength(2));
      });

      expect(worker.frameCalls, equals(1));

      service.dispose();
    });

    testWidgets(
        'returns null and caches nothing when the source is undecodable',
        (tester) async {
      worker.shouldReportCorrupt = true;
      final service = PreviewFrameService(worker: worker);

      late Object? result;
      await tester.runAsync(() async {
        result = await service.frameFor(sourcePath: assetPath, sourceTick: 0);
      });

      expect(result, isNull);
      expect(service.failures, equals(1));
      expect(service.cachedFrames, equals(0));

      service.dispose();
    });

    testWidgets('evicts the least recently used frame past capacity',
        (tester) async {
      final service = PreviewFrameService(worker: worker, cacheCapacity: 2);

      await tester.runAsync(() async {
        await service.frameFor(sourcePath: assetPath, sourceTick: 0);
        await service.frameFor(sourcePath: assetPath, sourceTick: 33333);
        // Touch the first frame so the second becomes the LRU entry.
        await service.frameFor(sourcePath: assetPath, sourceTick: 0);
        await service.frameFor(sourcePath: assetPath, sourceTick: 66667);
      });

      expect(service.cachedFrames, equals(2));
      expect(worker.frameCalls, equals(3));

      service.dispose();
    });
  });

  group('PreviewCanvas', () {
    testWidgets('renders the decoded frame for the active clip',
        (tester) async {
      mediaLibrary.registry.register(buildAsset());
      await controller.addAssetToTimeline(buildAsset());
      controller.seek(0);

      final service = PreviewFrameService(worker: worker);
      await tester.runAsync(() async {
        await service.frameFor(sourcePath: assetPath, sourceTick: 0);
      });

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: PreviewCanvas(controller: controller, frameService: service),
          ),
        ),
      );
      await tester.pump();

      expect(find.byType(RawImage), findsOneWidget);
      expect(find.text('No Media at Current Time'), findsNothing);

      service.dispose();
    });

    testWidgets('shows the empty state when the playhead has no clip',
        (tester) async {
      final service = PreviewFrameService(worker: worker);

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: PreviewCanvas(controller: controller, frameService: service),
          ),
        ),
      );
      await tester.pump();

      expect(find.text('No Media at Current Time'), findsOneWidget);
      expect(find.byType(RawImage), findsNothing);

      service.dispose();
    });
  });
}
