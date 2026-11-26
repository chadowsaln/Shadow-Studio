import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../agent/agent_session_controller.dart';
import '../../controller/editor_controller.dart';
import '../../theme/shadow_colors.dart';
import '../export/export_dialog.dart';
import '../media/media_bin_panel.dart';
import '../preview/preview_panel.dart';
import '../../preview/preview_frame_service.dart';
import '../timeline/timeline_panel.dart';
import '../studio/omnicut_style.dart';
import '../studio/project_launcher_screen.dart';
import '../studio/provider_hub_screen.dart';
import '../studio/studio_utility_screen.dart';
import 'right_dock.dart';
import 'status_bar.dart';
import 'top_bar.dart';

/// Root App Shell implementing responsive multi-panel desktop layout and global keyboard shortcuts.
class AppShell extends StatefulWidget {
  final EditorController controller;
  final AgentSessionController agentSession;
  final VoidCallback onThemeToggle;
  final bool isDarkMode;

  const AppShell({
    super.key,
    required this.controller,
    required this.agentSession,
    required this.onThemeToggle,
    required this.isDarkMode,
  });

  @override
  State<AppShell> createState() => _AppShellState();
}

class _AppShellState extends State<AppShell> {
  final FocusNode _keyboardFocusNode = FocusNode();
  int _rightDockIndex = 0;
  bool _showProjects = true;
  late final PreviewFrameService _previewFrames;

  @override
  void initState() {
    super.initState();
    _previewFrames = PreviewFrameService(
      worker: widget.controller.mediaLibrary.worker,
    );
  }

  void _setRightDock(int index) {
    if (_rightDockIndex == index) return;
    setState(() => _rightDockIndex = index);
  }

  @override
  void dispose() {
    _previewFrames.dispose();
    _keyboardFocusNode.dispose();
    super.dispose();
  }

  void _showExportDialog() {
    showDialog(
      context: context,
      builder: (context) => ExportDialog(controller: widget.controller),
    );
  }

  /// True when keyboard focus is currently inside an editable text field.
  ///
  /// Global shortcuts (space, delete/backspace, single-letter keys, …) must
  /// not steal keystrokes from text inputs such as the script/prompt fields,
  /// otherwise users cannot type or delete text in those fields.
  bool _isTextInputFocused() {
    final context = FocusManager.instance.primaryFocus?.context;
    if (context == null) return false;
    return context.findAncestorWidgetOfExactType<EditableText>() != null ||
        context.findAncestorStateOfType<EditableTextState>() != null;
  }

  KeyEventResult _handleKeyEvent(FocusNode node, KeyEvent event) {
    if (event is! KeyDownEvent) return KeyEventResult.ignored;

    final isCtrl = HardwareKeyboard.instance.isControlPressed;
    final isShift = HardwareKeyboard.instance.isShiftPressed;

    // Never hijack keystrokes while the user is editing text (script,
    // prompt, inspector, search, …). Let the field handle them itself.
    if (_isTextInputFocused() &&
        !(isCtrl &&
            (event.logicalKey == LogicalKeyboardKey.keyZ ||
                event.logicalKey == LogicalKeyboardKey.keyS ||
                event.logicalKey == LogicalKeyboardKey.keyE))) {
      return KeyEventResult.ignored;
    }

    if (event.logicalKey == LogicalKeyboardKey.space) {
      widget.controller.togglePlayPause();
      return KeyEventResult.handled;
    }
    if (!isCtrl && event.logicalKey == LogicalKeyboardKey.keyV) {
      widget.controller.setToolMode(ToolMode.select);
      return KeyEventResult.handled;
    }
    if (!isCtrl && event.logicalKey == LogicalKeyboardKey.keyC) {
      widget.controller.setToolMode(ToolMode.razor);
      return KeyEventResult.handled;
    }
    if (event.logicalKey == LogicalKeyboardKey.delete ||
        event.logicalKey == LogicalKeyboardKey.backspace) {
      if (isShift) {
        widget.controller.rippleDeleteSelectedClip();
      } else {
        widget.controller.deleteSelectedClip();
      }
      return KeyEventResult.handled;
    }
    if (isCtrl && event.logicalKey == LogicalKeyboardKey.keyZ) {
      if (isShift) {
        widget.controller.redo();
      } else {
        widget.controller.undo();
      }
      return KeyEventResult.handled;
    }
    if (isCtrl && event.logicalKey == LogicalKeyboardKey.keyY) {
      widget.controller.redo();
      return KeyEventResult.handled;
    }
    if (isCtrl && event.logicalKey == LogicalKeyboardKey.keyS) {
      widget.controller.saveProject();
      return KeyEventResult.handled;
    }
    if (isCtrl && event.logicalKey == LogicalKeyboardKey.keyE) {
      _showExportDialog();
      return KeyEventResult.handled;
    }
    if (isCtrl && isShift && event.logicalKey == LogicalKeyboardKey.keyA) {
      _setRightDock(1);
      return KeyEventResult.handled;
    }
    if (isCtrl && isShift && event.logicalKey == LogicalKeyboardKey.keyL) {
      _setRightDock(2);
      return KeyEventResult.handled;
    }
    if (isCtrl &&
        (event.logicalKey == LogicalKeyboardKey.equal ||
            event.logicalKey == LogicalKeyboardKey.numpadAdd)) {
      widget.controller.zoomIn();
      return KeyEventResult.handled;
    }
    if (isCtrl &&
        (event.logicalKey == LogicalKeyboardKey.minus ||
            event.logicalKey == LogicalKeyboardKey.numpadSubtract)) {
      widget.controller.zoomOut();
      return KeyEventResult.handled;
    }
    if (event.logicalKey == LogicalKeyboardKey.home) {
      widget.controller.seek(0);
      return KeyEventResult.handled;
    }
    if (event.logicalKey == LogicalKeyboardKey.end) {
      widget.controller.seek(widget.controller.totalDurationTicks);
      return KeyEventResult.handled;
    }
    if (event.logicalKey == LogicalKeyboardKey.arrowLeft) {
      widget.controller.stepFrame(-1);
      return KeyEventResult.handled;
    }
    if (event.logicalKey == LogicalKeyboardKey.arrowRight) {
      widget.controller.stepFrame(1);
      return KeyEventResult.handled;
    }

    return KeyEventResult.ignored;
  }

  @override
  Widget build(BuildContext context) {
    final colors = ShadowColors.of(context);

    if (_showProjects) {
      return ProjectLauncherScreen(
        onOpenStudio: () => setState(() => _showProjects = false),
        onThemeToggle: widget.onThemeToggle,
        isDarkMode: widget.isDarkMode,
        onOpenIngest: () => _openWorkspace(0),
        onOpenAssets: () => _openWorkspace(1),
        onOpenRender: () => _openWorkspace(2),
        onOpenProviders: () => _openWorkspace(3),
        onOpenProject: _openProject,
        controller: widget.controller,
      );
    }

    return Focus(
      focusNode: _keyboardFocusNode,
      autofocus: true,
      onKeyEvent: _handleKeyEvent,
      child: ListenableBuilder(
        listenable: Listenable.merge([widget.controller, widget.agentSession]),
        builder: (context, _) {
          return Scaffold(
            backgroundColor: colors.surface0,
            body: OmniCutBackdrop(
              child: Column(
                children: [
                  // 1. Top Bar (48px)
                  TopBar(
                    controller: widget.controller,
                    onExportPressed: _showExportDialog,
                    onThemeToggle: widget.onThemeToggle,
                    isDarkMode: widget.isDarkMode,
                    onAiPressed: () => _setRightDock(1),
                    isAiActive: _rightDockIndex == 1,
                  ),

                  // Workspace context strip from the Stitch editor surface.
                  Container(
                    height: 32,
                    padding: const EdgeInsets.symmetric(horizontal: 12),
                    decoration: BoxDecoration(
                      color: colors.surface1.withValues(alpha: 0.72),
                      border: Border(bottom: BorderSide(color: colors.border)),
                    ),
                    child: Row(
                      children: [
                        Icon(Icons.movie_outlined,
                            size: 14, color: colors.playhead),
                        const SizedBox(width: 7),
                        Expanded(
                          child: Text(
                            widget.controller.currentProjectPath
                                    ?.split('/')
                                    .last ??
                                'Untitled.ssproj',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                                color: colors.textSecondary, fontSize: 11),
                          ),
                        ),
                        Text('STUDIO EDITOR',
                            style: TextStyle(
                                color: colors.textMuted,
                                fontSize: 9,
                                letterSpacing: 1.1)),
                      ],
                    ),
                  ),

                  // 2. Middle Workspace Layout
                  Expanded(
                    child: Row(
                      children: [
                        // Left: Media Bin (260px)
                        SizedBox(
                          width: 280,
                          child: MediaBinPanel(controller: widget.controller),
                        ),
                        Container(width: 1, color: colors.border),

                        // Center: Preview (Top) + Timeline (Bottom)
                        Expanded(
                          child: Column(
                            children: [
                              // Preview Panel (55% height)
                              Expanded(
                                flex: 55,
                                child: PreviewPanel(
                                  controller: widget.controller,
                                  frameService: _previewFrames,
                                ),
                              ),
                              Container(height: 1, color: colors.border),

                              // Timeline Panel (45% height)
                              Expanded(
                                flex: 45,
                                child: TimelinePanel(
                                    controller: widget.controller),
                              ),
                            ],
                          ),
                        ),
                        Container(width: 1, color: colors.border),

                        // Right: Inspector / AI dock (300px)
                        SizedBox(
                          width: 320,
                          child: RightDock(
                            controller: widget.controller,
                            session: widget.agentSession,
                            index: _rightDockIndex,
                            onTabChanged: _setRightDock,
                          ),
                        ),
                      ],
                    ),
                  ),

                  // 3. Status Bar (28px)
                  StatusBar(
                    controller: widget.controller,
                    agentSession: widget.agentSession,
                    onOpenLogs: () => _setRightDock(2),
                  ),
                ],
              ),
            ),
          );
        },
      ),
    );
  }

  void _openWorkspace(int index) {
    switch (index) {
      case 0:
        Navigator.of(context).push(MaterialPageRoute<void>(
            builder: (_) => StudioUtilityScreen(
                kind: StudioUtilityKind.ingest,
                controller: widget.controller)));
        break;
      case 1:
        Navigator.of(context).push(MaterialPageRoute<void>(
            builder: (_) => StudioUtilityScreen(
                kind: StudioUtilityKind.assets,
                controller: widget.controller)));
        break;
      case 2:
        Navigator.of(context).push(MaterialPageRoute<void>(
            builder: (_) => StudioUtilityScreen(
                kind: StudioUtilityKind.render,
                controller: widget.controller)));
        break;
      case 3:
        Navigator.of(context).push(MaterialPageRoute<void>(
            builder: (_) => ProviderHubScreen(
                  onNavigate: _handleStudioNavigation,
                )));
        break;
    }
  }

  void _handleStudioNavigation(String destination) {
    switch (destination) {
      case 'editor':
        Navigator.of(context).popUntil((route) => route.isFirst);
        if (_showProjects) {
          setState(() => _showProjects = false);
        }
        break;
      case 'launcher':
        Navigator.of(context).popUntil((route) => route.isFirst);
        if (!_showProjects) {
          setState(() => _showProjects = true);
        }
        break;
      case 'ingest':
        _openWorkspace(0);
        break;
      case 'assets':
        _openWorkspace(1);
        break;
      case 'render':
        _openWorkspace(2);
        break;
      case 'providers':
        _openWorkspace(3);
        break;
    }
  }

  void _openProject(String projectName) {
    widget.controller.newProject(name: projectName);
    setState(() => _showProjects = false);
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text('تم فتح المشروع "$projectName" بنجاح'),
        duration: const Duration(seconds: 2),
      ),
    );
  }
}
