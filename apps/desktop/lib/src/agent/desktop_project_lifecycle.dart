import 'dart:io';

import 'package:shadow_contracts/shadow_contracts.dart';
import 'package:shadow_permissions/permissions.dart';
import 'package:shadow_tool_system/tool_system.dart';

import '../controller/editor_controller.dart';

/// Desktop adapter that lets the agent create, open, and save real projects.
///
/// All work is delegated to [EditorController], so the editor's invariants,
/// undo/redo, revision rules, and atomic save path stay authoritative. The
/// adapter never writes project files itself.
class DesktopProjectLifecycleService implements ProjectLifecycleService {
  DesktopProjectLifecycleService(this._editor);

  final EditorController _editor;

  @override
  EditingService get editing =>
      CoreEditingServiceAdapter(_editor.editingService);

  @override
  Future<({String projectPath, String projectId, int revision})> createProject({
    required String workspaceRoot,
    required String name,
  }) async {
    final safeName = _safeFileName(name);
    final root = Directory(workspaceRoot);
    if (!await root.exists()) {
      await root.create(recursive: true);
    }
    final path = await _uniqueProjectPath(workspaceRoot, safeName);
    _editor.newProject(name: safeName);
    final saved = await _editor.saveProject(path: path);
    if (!saved) {
      throw StateError('Could not create project at $path');
    }
    return (
      projectPath: path,
      projectId: _editor.document.id,
      revision: _editor.revision,
    );
  }

  @override
  Future<ProjectDocument> openProject({
    required String workspaceRoot,
    required String projectPath,
  }) async {
    final resolved = await _canonicalize(
      workspaceRoot: workspaceRoot,
      targetPath: projectPath,
      mustExist: true,
    );
    final opened = await _editor.openProject(resolved);
    if (!opened) {
      throw StateError('Could not open project at $resolved');
    }
    return _EditorProjectDocument(_editor.document.id, _editor.revision);
  }

  /// Validates [targetPath] with the same canonical checks the permission
  /// engine uses (lexical `..`, NUL bytes, symlink escapes) and returns the
  /// canonical absolute path, so the path acted on is the path validated.
  static Future<String> _canonicalize({
    required String workspaceRoot,
    required String targetPath,
    required bool mustExist,
  }) async {
    try {
      return await const PathValidator().canonicalizeWithinWorkspace(
        targetPath: targetPath,
        workspaceRoot: workspaceRoot,
        mustExist: mustExist,
      );
    } on PathSecurityException catch (e) {
      throw StateError('Project path rejected: ${e.message}');
    }
  }

  /// Picks `<name>.ssproj`, or `<name> (2).ssproj`, ... so creating a project
  /// never overwrites an existing file in the workspace.
  static Future<String> _uniqueProjectPath(
    String workspaceRoot,
    String safeName,
  ) async {
    for (var i = 1; i <= _maxNameAttempts; i++) {
      final fileName = i == 1 ? '$safeName.ssproj' : '$safeName ($i).ssproj';
      final candidate = await _canonicalize(
        workspaceRoot: workspaceRoot,
        targetPath: fileName,
        mustExist: false,
      );
      final type = await FileSystemEntity.type(candidate, followLinks: false);
      if (type == FileSystemEntityType.notFound) return candidate;
    }
    throw StateError('Too many projects named "$safeName" in the workspace');
  }

  static const int _maxNameAttempts = 1000;

  static String _safeFileName(String name) {
    final trimmed = name.trim();
    final base = trimmed.isEmpty ? 'Untitled' : trimmed;
    final sanitized =
        base.replaceAll(RegExp(r'[\\/:*?"<>|\u0000-\u001f]'), '_').trim();
    // A name made only of dots ("." / "..") is not a usable file stem.
    if (sanitized.isEmpty || RegExp(r'^\.+$').hasMatch(sanitized)) {
      return 'Untitled';
    }
    return sanitized;
  }
}

/// Minimal [ProjectDocument] view over the editor's live document.
class _EditorProjectDocument implements ProjectDocument {
  const _EditorProjectDocument(this.id, this.revision);

  @override
  final String id;

  @override
  final int revision;
}
