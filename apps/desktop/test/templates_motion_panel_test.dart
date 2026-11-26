import 'dart:io';

import 'package:desktop/src/controller/editor_controller.dart';
import 'package:desktop/src/theme/shadow_theme.dart';
import 'package:desktop/src/ui/studio/templates_motion_panel.dart';
import 'package:editing_core/editing_core.dart' as core;
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:media_core/media_core.dart';

void main() {
  late Directory tempDir;
  late FakeMediaWorker worker;
  late EditorController editor;

  setUp(() async {
    tempDir = Directory.systemTemp.createTempSync('ss_templates_test_');
    worker = FakeMediaWorker();
    final editing = core.DefaultEditingService(
      initialDocument: core.ProjectDocument(
        id: 'project_tmpl_ui',
        name: 'test_montage_ui',
        sequenceId: 'seq_montage',
        profile: core.ProjectProfile.hd1080p(),
        timebase: core.Timebase.ntsc2997(),
        tracks: <core.Track>[
          core.Track(
            id: 'track_v1',
            kind: core.TrackKind.video,
            position: 0,
            name: 'V1',
          ),
          core.Track(
            id: 'track_a1',
            kind: core.TrackKind.audio,
            position: 1,
            name: 'A1',
          ),
        ],
      ),
    );
    editor = EditorController(
      editingService: editing,
      mediaLibrary: MediaLibraryService(worker: worker, cacheDir: tempDir),
      initialProjectPath: '${tempDir.path}/project.ssproj',
    );
  });

  tearDown(() {
    editor.dispose();
    worker.dispose();
    if (tempDir.existsSync()) tempDir.deleteSync(recursive: true);
  });

  Widget createSubject({double height = 900}) {
    return MaterialApp(
      theme: ShadowTheme.dark(),
      home: Scaffold(
        body: SizedBox(
          width: 450,
          height: height,
          child: TemplatesMotionPanel(controller: editor),
        ),
      ),
    );
  }

  void setDesktopViewport(WidgetTester tester) {
    tester.view.physicalSize = const Size(1280, 1024);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
  }

  group('TemplatesMotionPanel Widget Tests', () {
    testWidgets('renders all 4 tabs correctly', (tester) async {
      setDesktopViewport(tester);
      await tester.pumpWidget(createSubject());
      await tester.pumpAndSettle();

      expect(find.text('Templates'), findsOneWidget);
      expect(find.text('Motion'), findsOneWidget);
      expect(find.text('Montage'), findsOneWidget);
      expect(find.text('Audit & AI'), findsOneWidget);
    });

    testWidgets('renders built-in templates and search field in Templates tab',
        (tester) async {
      setDesktopViewport(tester);
      await tester.pumpWidget(createSubject());
      await tester.pumpAndSettle();

      expect(find.byType(TextField), findsOneWidget);
      expect(find.text('YouTube Tech Review & Dynamic Vlog'), findsOneWidget);
      expect(
          find.text('Reels / TikTok Fast-Paced Dynamic Cut'), findsOneWidget);
      expect(
          find.text('Cinematic Trailer & Documentary Master'), findsOneWidget);
    });

    testWidgets('switches to Motion tab and displays presets and live preview',
        (tester) async {
      setDesktopViewport(tester);
      await tester.pumpWidget(createSubject());
      await tester.pumpAndSettle();

      // Tap Motion Tab
      await tester.tap(find.text('Motion'));
      await tester.pumpAndSettle();

      expect(find.text('Presets / قوالب الموشن'), findsOneWidget);
      expect(find.text('Insert on Timeline (V2) / إدراج على التايملاين'),
          findsOneWidget);
      expect(find.text('Title / النص الرئيسي'), findsOneWidget);
    });

    testWidgets('switches to Montage tab and shows science suite tools',
        (tester) async {
      setDesktopViewport(tester);
      await tester.pumpWidget(createSubject());
      await tester.pumpAndSettle();

      // Tap Montage Tab
      await tester.tap(find.text('Montage'));
      await tester.pumpAndSettle();

      expect(find.text('1. Auto-Cut Silence / تفريغ الصمت التلقائي'),
          findsOneWidget);
      expect(find.text('2. Cinematic Color Grade (LUTs) / تصحيح وتلوين'),
          findsOneWidget);
      expect(find.text('3. Smart Audio Ducking / خفض الموسيقى الذكي'),
          findsOneWidget);
      expect(find.text('4. Synced Subtitles / كابشن وترجمة متزامنة'),
          findsOneWidget);
      expect(find.text('5. Reframe Aspect Ratio / إعادة تأطير الشاشة'),
          findsOneWidget);
    });

    testWidgets('switches to Audit & AI tab and renders pacing analysis',
        (tester) async {
      setDesktopViewport(tester);
      await tester.pumpWidget(createSubject());
      await tester.pumpAndSettle();

      // Tap Audit & AI Tab
      await tester.tap(find.text('Audit & AI'));
      await tester.pumpAndSettle();

      expect(
          find.text('Timeline Composition / تشريح المسارات'), findsOneWidget);
      expect(find.text('AI Recommendations / توصيات الذكاء الاصطناعي'),
          findsOneWidget);
    });

    testWidgets('loads template project via Open button', (tester) async {
      setDesktopViewport(tester);
      await tester.pumpWidget(createSubject());
      await tester.pumpAndSettle();

      final openButtons = find.text('Open / فتح');
      expect(openButtons, findsWidgets);

      await tester.tap(openButtons.first);
      await tester.pumpAndSettle();

      expect(editor.document.tracks.length, greaterThanOrEqualTo(4));
    });

    testWidgets('inserts motion element into overlay track', (tester) async {
      setDesktopViewport(tester);

      await tester.pumpWidget(createSubject());
      await tester.pumpAndSettle();

      await tester.tap(find.text('Motion'));
      await tester.pumpAndSettle();

      final insertBtn =
          find.text('Insert on Timeline (V2) / إدراج على التايملاين');
      await tester.drag(
          find.byType(SingleChildScrollView).last, const Offset(0, -300));
      await tester.pumpAndSettle();
      await tester.tap(insertBtn);
      await tester.pumpAndSettle();

      expect(
          editor.document.tracks.any((t) => t.kind == core.TrackKind.overlay),
          isTrue);
    });

    testWidgets('reframes canvas to 9:16 portrait in Montage tab',
        (tester) async {
      setDesktopViewport(tester);

      await tester.pumpWidget(createSubject(height: 1000));
      await tester.pumpAndSettle();

      await tester.tap(find.text('Montage'));
      await tester.pumpAndSettle();

      final reelsBtn = find.widgetWithText(OutlinedButton, '9:16 Reels');
      expect(reelsBtn, findsOneWidget);

      await tester.drag(
          find.byType(SingleChildScrollView).last, const Offset(0, -300));
      await tester.pumpAndSettle();
      await tester.tap(reelsBtn);
      await tester.pumpAndSettle();

      expect(editor.document.profile.width, 1080);
      expect(editor.document.profile.height, 1920);
    });
  });
}
