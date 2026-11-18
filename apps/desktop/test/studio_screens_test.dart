import 'package:desktop/src/studio_alias.dart';
import 'package:desktop/src/ui/ai/agent_settings_dialog.dart';
import 'package:desktop/src/agent/agent_session_controller.dart';
import 'package:desktop/src/ui/export/export_dialog.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:desktop/src/controller/editor_controller.dart';
import 'package:editing_core/editing_core.dart';
import 'package:media_core/media_core.dart';
import 'dart:io';

void main() {
  Future<void> pumpScreen(WidgetTester tester, Widget child) async {
    await tester.pumpWidget(
      MaterialApp(
        home: Directionality(textDirection: TextDirection.rtl, child: child),
      ),
    );
    await tester.pumpAndSettle();
  }

  group('ProjectLauncherScreen', () {
    testWidgets('renders telemetry, pathways, and recent projects', (
      tester,
    ) async {
      await pumpScreen(tester, const ProjectLauncherScreen());
      expect(find.text('المشاريع'), findsWidgets);
      expect(find.text('حالة النظام'), findsOneWidget);
      expect(find.text('مسارات الإنشاء والاستيراد'), findsOneWidget);
      expect(find.text('كل المشاريع'), findsOneWidget);
      // Recent project names from the mock data.
      expect(find.text('Cyberpunk_NeoTokyo_Teaser_v3'), findsOneWidget);
      expect(find.text('SciFi_Wormhole_VFX_Short'), findsOneWidget);
    });

    testWidgets('pathway tap shows coming-soon feedback', (tester) async {
      await pumpScreen(tester, const ProjectLauncherScreen());
      await tester.tap(find.text('توليد ومونتاج كامل'));
      await tester.pump();
      expect(find.byType(SnackBar), findsOneWidget);
    });

    testWidgets('OpenRouter model id can be entered without a two-item menu',
        (tester) async {
      final tempDir =
          Directory.systemTemp.createTempSync('model_settings_test_');
      final worker = FakeMediaWorker();
      final editor = EditorController(
        editingService: DefaultEditingService(
          initialDocument: ProjectDocument(
            name: 'model-test',
            profile: ProjectProfile.hd1080p(),
            timebase: Timebase.fps30(),
            tracks: const [],
            assets: const {},
          ),
        ),
        mediaLibrary: MediaLibraryService(worker: worker, cacheDir: tempDir),
      );
      final session = AgentSessionController(
        editor: editor,
      );
      await pumpScreen(
          tester,
          Scaffold(
              body: Builder(
                  builder: (context) => TextButton(
                        onPressed: () => showDialog<void>(
                            context: context,
                            builder: (_) =>
                                AgentSettingsDialog(session: session)),
                        child: const Text('Open settings'),
                      ))));
      await tester.tap(find.text('Open settings'));
      await tester.pumpAndSettle();
      await tester.tap(find.byType(DropdownButtonFormField<String>).first);
      await tester.pumpAndSettle();
      await tester.tap(find.text('OpenRouter').last);
      await tester.pumpAndSettle();
      expect(find.byType(DropdownButtonFormField<String>), findsNWidgets(2));
      expect(find.text('Model'), findsOneWidget);
      expect(find.text('Load available models from provider'), findsOneWidget);
      session.dispose();
      editor.dispose();
      worker.dispose();
      tempDir.deleteSync(recursive: true);
    });

    testWidgets('workspace navigation is wired to the active project',
        (tester) async {
      final tempDir = Directory.systemTemp.createTempSync('studio_nav_test_');
      final worker = FakeMediaWorker();
      final controller = EditorController(
        editingService: DefaultEditingService(
          initialDocument: ProjectDocument(
            name: 'nav_test',
            profile: ProjectProfile.hd1080p(),
            timebase: Timebase.fps30(),
            tracks: const [],
            assets: const {},
          ),
        ),
        mediaLibrary: MediaLibraryService(worker: worker, cacheDir: tempDir),
      );
      await pumpScreen(tester, ProjectLauncherScreen(controller: controller));
      await tester.tap(find.text('استيراد الوسائط').last);
      await tester.pumpAndSettle();
      expect(find.text('مصدر الوسائط'), findsOneWidget);
      expect(find.text('معالجة الوسائط'), findsOneWidget);
      controller.dispose();
      worker.dispose();
      tempDir.deleteSync(recursive: true);
    });
  });

  group('OnboardingWizardScreen', () {
    testWidgets('walks all four steps then completes', (tester) async {
      var completed = false;
      await pumpScreen(
        tester,
        OnboardingWizardScreen(onComplete: () => completed = true),
      );

      // Step 1: persona cards.
      expect(find.text('ملف الشخصي للنمط'), findsOneWidget);
      expect(find.text('مخرج سينمائي ومونتير VFX'), findsOneWidget);

      // Step 2.
      await tester.tap(find.text('التالي'));
      await tester.pumpAndSettle();
      expect(find.text('محرّكات التوليد'), findsOneWidget);

      // Step 3.
      await tester.tap(find.text('التالي'));
      await tester.pumpAndSettle();
      expect(find.text('جسر التوليد المحلي'), findsOneWidget);
      expect(find.text('ws://127.0.0.1:8188/omnicut-stream'), findsOneWidget);

      // Step 4 + completion.
      await tester.tap(find.text('التالي'));
      await tester.pumpAndSettle();
      expect(find.text('جاهز للانطلاق'), findsOneWidget);
      await tester.tap(find.text('الدخول إلى الاستوديو'));
      await tester.pump();
      expect(completed, isTrue);
    });

    testWidgets('back button returns to previous step', (tester) async {
      await pumpScreen(tester, const OnboardingWizardScreen());
      await tester.tap(find.text('التالي'));
      await tester.pumpAndSettle();
      expect(find.text('محرّكات التوليد'), findsOneWidget);

      await tester.tap(find.text('السابق'));
      await tester.pumpAndSettle();
      expect(find.text('ملف الشخصي للنمط'), findsOneWidget);
    });
  });

  group('ProviderHubScreen', () {
    testWidgets('renders summary strip, spend, and provider groups', (
      tester,
    ) async {
      await pumpScreen(tester, const ProviderHubScreen());
      expect(find.text('مركز المزودين والمفاتيح'), findsOneWidget);
      expect(find.text('توزيع الإنفاق'), findsOneWidget);
      expect(find.text('محرّكات توليد الفيديو'), findsOneWidget);
      expect(find.text('محرّك القرار والإخراج (LLM)'), findsOneWidget);
      expect(find.text('الصوت والموسيقى'), findsOneWidget);
      expect(find.text('المسار المحلي (بلا سحابة)'), findsOneWidget);
      // Provider entries.
      expect(find.text('Runway Gen-3 Alpha / Turbo'), findsOneWidget);
      expect(find.text('Anthropic Claude 3.5 Sonnet'), findsOneWidget);
      expect(
        find.text('ws://127.0.0.1:8188/ws/omnicut-stream'),
        findsOneWidget,
      );
    });
  });

  group('Stitch utility workspaces', () {
    testWidgets('renders ingestion queue and reports unavailable AI stages',
        (tester) async {
      tester.view.physicalSize = const Size(1600, 1100);
      tester.view.devicePixelRatio = 1;
      final tempDir =
          Directory.systemTemp.createTempSync('studio_workspace_test_');
      final worker = FakeMediaWorker();
      final controller = EditorController(
        editingService: DefaultEditingService(
          initialDocument: ProjectDocument(
            name: 'test',
            profile: ProjectProfile.hd1080p(),
            timebase: Timebase.fps30(),
            tracks: const [],
            assets: const {},
          ),
        ),
        mediaLibrary: MediaLibraryService(worker: worker, cacheDir: tempDir),
      );
      await pumpScreen(
          tester,
          StudioUtilityScreen(
              kind: StudioUtilityKind.ingest, controller: controller));
      expect(find.text('استيراد الوسائط'), findsWidgets);
      expect(find.text('تفريغ Whisper العربي'), findsOneWidget);
      expect(find.text('غير موصول'), findsOneWidget);
      controller.dispose();
      worker.dispose();
      tempDir.deleteSync(recursive: true);
      tester.view.resetPhysicalSize();
      tester.view.resetDevicePixelRatio();
    });
  });

  group('Export presets', () {
    testWidgets('shows all supported video/audio containers and sizes',
        (tester) async {
      final tempDir =
          Directory.systemTemp.createTempSync('export_presets_test_');
      final worker = FakeMediaWorker();
      final editor = EditorController(
        editingService: DefaultEditingService(
          initialDocument: ProjectDocument(
            name: 'export-test',
            profile: ProjectProfile.hd1080p(),
            timebase: Timebase.fps30(),
            tracks: const [],
            assets: const {},
          ),
        ),
        mediaLibrary: MediaLibraryService(worker: worker, cacheDir: tempDir),
      );
      await pumpScreen(
          tester,
          Scaffold(
              body: Builder(
                  builder: (context) => TextButton(
                        onPressed: () => showDialog<void>(
                            context: context,
                            builder: (_) => ExportDialog(controller: editor)),
                        child: const Text('Open export'),
                      ))));
      await tester.tap(find.text('Open export'));
      await tester.pumpAndSettle();
      await tester.tap(find.byType(DropdownButton<String>).first);
      await tester.pumpAndSettle();
      expect(find.textContaining('WebM'), findsOneWidget);
      expect(find.textContaining('WAV'), findsOneWidget);
      expect(find.textContaining('MP3'), findsOneWidget);
      expect(find.textContaining('GIF'), findsOneWidget);
      editor.dispose();
      worker.dispose();
      tempDir.deleteSync(recursive: true);
    });
  });

  group('SystemPromptStudioDialog', () {
    testWidgets('sandbox run produces mocked streaming response', (
      tester,
    ) async {
      var saved = '';
      await pumpScreen(
        tester,
        Scaffold(
          body: Builder(
            builder: (context) => Center(
              child: FilledButton(
                onPressed: () => showDialog<String>(
                  context: context,
                  builder: (_) =>
                      SystemPromptStudioDialog(onSave: (v) => saved = v),
                ),
                child: const Text('فتح'),
              ),
            ),
          ),
        ),
      );

      await tester.tap(find.text('فتح'));
      await tester.pumpAndSettle();
      expect(find.text('استوديو System Prompt'), findsOneWidget);
      expect(find.text('حقل اختبار النموذج'), findsOneWidget);

      // Run the sandbox with a short test input.
      await tester.enterText(
        find.byType(TextField).last,
        'اقطع على النبض الأول',
      );
      await tester.tap(find.text('تشغيل'));
      await tester.pumpAndSettle();
      expect(find.textContaining('Beat Drop'), findsOneWidget);

      // Save.
      await tester.tap(find.text('حفظ وتطبيق'));
      await tester.pumpAndSettle();
      expect(saved, isNotEmpty);
    });

    testWidgets('cancel does not invoke onSave', (tester) async {
      var saved = 0;
      await pumpScreen(
        tester,
        Scaffold(
          body: Builder(
            builder: (context) => Center(
              child: FilledButton(
                onPressed: () => showDialog<String>(
                  context: context,
                  builder: (_) =>
                      SystemPromptStudioDialog(onSave: (_) => saved++),
                ),
                child: const Text('فتح'),
              ),
            ),
          ),
        ),
      );
      await tester.tap(find.text('فتح'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('إلغاء'));
      await tester.pumpAndSettle();
      expect(saved, 0);
    });
  });
}
