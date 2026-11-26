import 'dart:io';

import 'package:desktop/src/agent/agent_session_controller.dart';
import 'package:desktop/src/agent/agent_settings.dart';
import 'package:desktop/src/agent/desktop_project_lifecycle.dart';
import 'package:desktop/src/controller/editor_controller.dart';
import 'package:editing_core/editing_core.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:media_core/media_core.dart';
import 'package:path/path.dart' as p;

void main() {
  late Directory tempDir;
  late EditorController editor;
  late FakeMediaWorker worker;

  setUp(() {
    // Canonical so assertions compare against the paths the service returns
    // (e.g. a symlinked system temp dir).
    tempDir = Directory(
      Directory.systemTemp
          .createTempSync('lifecycle_test_')
          .resolveSymbolicLinksSync(),
    );
    worker = FakeMediaWorker();
    editor = EditorController(
      editingService: DefaultEditingService(
        initialDocument: ProjectDocument(
          name: 'seed',
          profile: ProjectProfile.hd1080p(),
          timebase: Timebase.fps30(),
          tracks: const [],
          assets: const {},
        ),
      ),
      mediaLibrary: MediaLibraryService(worker: worker, cacheDir: tempDir),
    );
  });

  tearDown(() {
    editor.dispose();
    worker.dispose();
    tempDir.deleteSync(recursive: true);
  });

  group('DesktopProjectLifecycleService', () {
    test('creates a project file inside the workspace', () async {
      final lifecycle = DesktopProjectLifecycleService(editor);
      final created = await lifecycle.createProject(
        workspaceRoot: tempDir.path,
        name: 'My Ad',
      );

      expect(p.isWithin(tempDir.path, created.projectPath), isTrue);
      expect(File(created.projectPath).existsSync(), isTrue);
      expect(created.revision, greaterThanOrEqualTo(0));
      expect(created.projectId, isNotEmpty);
    });

    test('reopens a project that was created', () async {
      final lifecycle = DesktopProjectLifecycleService(editor);
      final created = await lifecycle.createProject(
        workspaceRoot: tempDir.path,
        name: 'Reopen',
      );

      final document = await lifecycle.openProject(
        workspaceRoot: tempDir.path,
        projectPath: created.projectPath,
      );
      expect(document.id, isNotEmpty);
      expect(document.revision, greaterThanOrEqualTo(0));
    });

    test('rejects a project path that escapes the workspace', () async {
      final lifecycle = DesktopProjectLifecycleService(editor);
      expect(
        () => lifecycle.openProject(
          workspaceRoot: tempDir.path,
          projectPath: p.join(tempDir.path, '..', 'outside.ssproj'),
        ),
        throwsA(isA<StateError>()),
      );
    });

    test('sanitizes unsafe project names into safe file names', () async {
      final lifecycle = DesktopProjectLifecycleService(editor);
      final created = await lifecycle.createProject(
        workspaceRoot: tempDir.path,
        name: 'a/b:c',
      );
      expect(p.basename(created.projectPath), 'a_b_c.ssproj');
    });

    test('treats dot-only names as Untitled', () async {
      final lifecycle = DesktopProjectLifecycleService(editor);
      final created = await lifecycle.createProject(
        workspaceRoot: tempDir.path,
        name: '..',
      );
      expect(p.basename(created.projectPath), 'Untitled.ssproj');
      expect(p.isWithin(tempDir.path, created.projectPath), isTrue);
    });

    test('never overwrites an existing project file', () async {
      final existing = File(p.join(tempDir.path, 'Ad.ssproj'))
        ..writeAsStringSync('keep me');
      final lifecycle = DesktopProjectLifecycleService(editor);

      final second = await lifecycle.createProject(
        workspaceRoot: tempDir.path,
        name: 'Ad',
      );
      final third = await lifecycle.createProject(
        workspaceRoot: tempDir.path,
        name: 'Ad',
      );

      expect(existing.readAsStringSync(), 'keep me');
      expect(p.basename(second.projectPath), 'Ad (2).ssproj');
      expect(p.basename(third.projectPath), 'Ad (3).ssproj');
    });

    test('rejects a symlink that points outside the workspace', () async {
      final outside = Directory.systemTemp.createTempSync('lifecycle_out_');
      addTearDown(() => outside.deleteSync(recursive: true));
      final lifecycle = DesktopProjectLifecycleService(editor);
      // A real project outside the workspace, reachable only via a symlink.
      final real = await lifecycle.createProject(
        workspaceRoot: outside.path,
        name: 'secret',
      );
      final link = Link(p.join(tempDir.path, 'linked.ssproj'))
        ..createSync(real.projectPath);

      await expectLater(
        lifecycle.openProject(
          workspaceRoot: tempDir.path,
          projectPath: link.path,
        ),
        throwsA(isA<StateError>()),
      );
    });

    test('rejects a project that does not exist', () async {
      final lifecycle = DesktopProjectLifecycleService(editor);
      await expectLater(
        lifecycle.openProject(
          workspaceRoot: tempDir.path,
          projectPath: 'missing.ssproj',
        ),
        throwsA(isA<StateError>()),
      );
    });
  });

  group('AgentSessionController tool registry', () {
    test('exposes the full desktop tool set', () async {
      final session = AgentSessionController(
        editor: editor,
        settingsStore: AgentSettingsStore(
          configDirectory: p.join(tempDir.path, 'config'),
        ),
      );
      addTearDown(session.dispose);

      final names = session
          .buildToolRegistryForTest()
          .all
          .map((tool) => tool.name)
          .toSet();

      expect(
        names,
        containsAll(<String>[
          'get_system_info',
          'inspect_capabilities',
          'list_files',
          'scan_media',
          'get_metadata',
          'create_project',
          'open_project',
          'save_project',
          'media_probe',
          'media_analysis',
          'timeline_edit',
          'search_templates',
          'apply_template',
          'generate_motion_graphics',
          'apply_color_grade',
          'auto_cut_silence',
          'apply_audio_ducking',
          'generate_subtitles',
          'reframe_canvas',
          'get_montage_suggestions',
        ]),
      );
    });
  });
}
