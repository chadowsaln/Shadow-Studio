import 'dart:io';

import 'package:desktop/src/app.dart';
import 'package:desktop/src/ui/studio/project_launcher_screen.dart';
import 'package:editing_core/editing_core.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:media_core/media_core.dart';

void main() {
  testWidgets('ShadowStudioApp boots full desktop layout cleanly',
      (WidgetTester tester) async {
    // Set a desktop viewport size (1440x900)
    tester.view.physicalSize = const Size(1440, 900);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(() => tester.view.resetPhysicalSize());

    final tempDir = Directory.systemTemp.createTempSync('ss_widget_test_');
    addTearDown(() => tempDir.deleteSync(recursive: true));

    final fakeWorker = FakeMediaWorker();
    addTearDown(() => fakeWorker.dispose());

    final initialDoc = ProjectDocument(
      name: 'widget_test_proj',
      profile: ProjectProfile.hd1080p(),
      timebase: Timebase.ntsc2997(),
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
        Track(
            id: 'track_t1',
            kind: TrackKind.overlay,
            position: 2,
            name: 'T1 (Titles)'),
      ],
      assets: const {},
    );
    final editingService = DefaultEditingService(initialDocument: initialDoc);

    await tester.pumpWidget(
      ShadowStudioApp(
        customEditingService: editingService,
        customMediaWorker: fakeWorker,
        customCacheDir: tempDir,
      ),
    );
    await tester.pumpAndSettle();

    expect(find.byType(ProjectLauncherScreen), findsOneWidget);
    expect(find.text('المشاريع'), findsWidgets);
    expect(find.text('المحرر الرئيسي'), findsWidgets);
    expect(find.text('استيراد الوسائط'), findsWidgets);
    expect(find.text('مكتبة الأصول'), findsWidgets);
    expect(find.text('التصدير والتسليم'), findsWidgets);

    await tester.tap(find.text('المحرر الرئيسي').last);
    await tester.pumpAndSettle();
    expect(find.byType(ProjectLauncherScreen), findsNothing);
    expect(find.text('Shadow Studio'), findsOneWidget);
    expect(find.text('Media Bin'), findsOneWidget);
    expect(find.text('V1 (Video)'), findsOneWidget);
  });
}
