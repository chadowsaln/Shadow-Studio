import 'package:flutter/material.dart';

import '../../controller/editor_controller.dart';
import '../../l10n/app_localizations.dart';
import '../../theme/shadow_colors.dart';
import '../../theme/shadow_typography.dart';
import '../studio/onboarding_wizard_screen.dart';
import '../studio/project_launcher_screen.dart';
import '../studio/provider_hub_screen.dart';
import '../studio/system_prompt_studio_dialog.dart';
import '../studio/studio_utility_screen.dart';

/// Top Bar conforming to MVP UI/UX Design Spec §3.1 (Height 48px).
///
/// Features project title, atomic save indicator, undo/redo, export trigger,
/// settings trigger, and dark/light theme switch.
class TopBar extends StatelessWidget {
  final EditorController controller;
  final VoidCallback onExportPressed;
  final VoidCallback onThemeToggle;
  final VoidCallback onAiPressed;
  final bool isDarkMode;
  final bool isAiActive;

  const TopBar({
    super.key,
    required this.controller,
    required this.onExportPressed,
    required this.onThemeToggle,
    required this.onAiPressed,
    required this.isDarkMode,
    required this.isAiActive,
  });

  @override
  Widget build(BuildContext context) {
    final colors = ShadowColors.of(context);
    final l10n = AppLocalizations.of(context);
    final projectName =
        controller.currentProjectPath?.split('/').last ?? 'Untitled.ssproj';
    return Container(
      height: 48,
      decoration: BoxDecoration(
        color: colors.surface1,
        border: Border(bottom: BorderSide(color: colors.border)),
      ),
      padding: const EdgeInsets.symmetric(horizontal: 16),
      child: Row(
        children: [
          // Logo & Name
          Icon(Icons.movie_filter, color: colors.accent, size: 20),
          const SizedBox(width: 8),
          Text(
            l10n?.appTitle ?? 'Shadow Studio',
            style: ShadowTypography.title
                .copyWith(color: colors.textPrimary, fontSize: 14),
          ),
          const SizedBox(width: 16),
          Container(width: 1, height: 18, color: colors.border),
          const SizedBox(width: 16),

          // Project Name Badge
          Icon(Icons.folder_open, size: 16, color: colors.textSecondary),
          const SizedBox(width: 6),
          Text(
            projectName,
            style: ShadowTypography.body.copyWith(
                color: colors.textSecondary, fontWeight: FontWeight.w500),
          ),
          const SizedBox(width: 16),

          // Save Indicator
          InkWell(
            onTap: controller.isSaving ? null : () => controller.saveProject(),
            borderRadius: BorderRadius.circular(4),
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
              decoration: BoxDecoration(
                color: colors.surface2,
                borderRadius: BorderRadius.circular(4),
              ),
              child: Row(
                children: [
                  Icon(
                    controller.isSaving
                        ? Icons.sync
                        : Icons.check_circle_outline,
                    size: 14,
                    color:
                        controller.isSaving ? colors.warning : colors.success,
                  ),
                  const SizedBox(width: 6),
                  Text(
                    controller.isSaving ? 'Saving...' : 'Saved ✓',
                    style: ShadowTypography.caption
                        .copyWith(color: colors.textPrimary),
                  ),
                ],
              ),
            ),
          ),

          const Spacer(),

          // Undo / Redo
          IconButton(
            icon: const Icon(Icons.undo, size: 18),
            color: controller.canUndo ? colors.textPrimary : colors.textMuted,
            tooltip: l10n?.undo ?? 'Undo (Ctrl+Z)',
            onPressed: controller.canUndo ? controller.undo : null,
          ),
          IconButton(
            icon: const Icon(Icons.redo, size: 18),
            color: controller.canRedo ? colors.textPrimary : colors.textMuted,
            tooltip: l10n?.redo ?? 'Redo (Ctrl+Y)',
            onPressed: controller.canRedo ? controller.redo : null,
          ),

          const SizedBox(width: 12),
          Container(width: 1, height: 18, color: colors.border),
          const SizedBox(width: 8),

          // AI Studio menu (project launcher / provider hub / prompt studio)
          _AiStudioMenu(controller: controller),

          const SizedBox(width: 8),

          // AI Agent dock toggle
          TextButton.icon(
            onPressed: onAiPressed,
            icon: Icon(Icons.auto_awesome,
                size: 16,
                color: isAiActive ? colors.accent : colors.textSecondary),
            label: Text(
              'AI',
              style: ShadowTypography.caption.copyWith(
                color: isAiActive ? colors.accent : colors.textSecondary,
                fontWeight: FontWeight.w600,
              ),
            ),
            style: TextButton.styleFrom(
              backgroundColor:
                  isAiActive ? colors.accent.withValues(alpha: 0.12) : null,
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
              minimumSize: Size.zero,
              tapTargetSize: MaterialTapTargetSize.shrinkWrap,
            ),
          ),

          const SizedBox(width: 8),

          // Theme Switch
          IconButton(
            icon:
                Icon(isDarkMode ? Icons.light_mode : Icons.dark_mode, size: 18),
            color: colors.textSecondary,
            tooltip:
                isDarkMode ? 'Switch to Light Mode' : 'Switch to Dark Mode',
            onPressed: onThemeToggle,
          ),

          const SizedBox(width: 8),

          // Export Button
          FilledButton.icon(
            onPressed: onExportPressed,
            icon: const Icon(Icons.file_upload, size: 16),
            label: Text(l10n?.export ?? 'Export'),
            style: FilledButton.styleFrom(
              backgroundColor: colors.accent,
              foregroundColor: colors.onAccent,
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
              textStyle:
                  ShadowTypography.body.copyWith(fontWeight: FontWeight.w600),
            ),
          ),
        ],
      ),
    );
  }
}

/// Popup menu exposing the AI Studio surfaces (AI-STUDIO-UI-PLAN P4.1/P4.3):
/// Project Launcher, Provider Hub, System Prompt Studio, and the first-run
/// Onboarding Wizard. All screens open as full routes; the prompt studio
/// opens as a modal dialog.
class _AiStudioMenu extends StatelessWidget {
  final EditorController controller;

  const _AiStudioMenu({required this.controller});

  @override
  Widget build(BuildContext context) {
    final colors = ShadowColors.of(context);

    return PopupMenuButton<String>(
      tooltip: 'استوديو الذكاء الاصطناعي',
      icon: Icon(Icons.auto_awesome, size: 18, color: colors.accent),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(8),
        side: BorderSide(color: colors.border),
      ),
      color: colors.surface1,
      onSelected: (value) => _open(context, value),
      itemBuilder: (context) => [
        _item(
          'launcher',
          Icons.dashboard_customize,
          'صفحة المشاريع',
          'Project Launcher',
          colors.textSecondary,
        ),
        _item(
          'launcher',
          Icons.dashboard_customize,
          'مشغّل المشاريع',
          'OmniCut Workspace',
          colors.textSecondary,
        ),
        _item(
          'ingest',
          Icons.drive_folder_upload_outlined,
          'استيراد الوسائط',
          'Smart Ingestion',
          colors.textSecondary,
        ),
        _item(
          'assets',
          Icons.video_library_outlined,
          'مكتبة الأصول',
          'Asset Library',
          colors.textSecondary,
        ),
        _item(
          'render',
          Icons.high_quality_outlined,
          'التصدير والتسليم',
          'Render & Deliver',
          colors.textSecondary,
        ),
        _item(
          'providers',
          Icons.settings_input_component,
          'مركز المزودين والمفاتيح',
          'Provider & Model Hub',
          colors.textSecondary,
        ),
        _item(
          'prompt',
          Icons.psychology,
          'استوديو System Prompt',
          'Prompt Studio',
          colors.textSecondary,
        ),
        const PopupMenuDivider(),
        _item(
          'onboarding',
          Icons.rocket_launch,
          'معالج الإعداد الأول',
          'Onboarding Wizard',
          colors.textSecondary,
        ),
      ],
    );
  }

  static PopupMenuItem<String> _item(
    String value,
    IconData icon,
    String title,
    String label,
    Color subColor,
  ) {
    return PopupMenuItem<String>(
      value: value,
      child: Directionality(
        textDirection: TextDirection.rtl,
        child: Row(
          children: [
            Icon(icon, size: 18),
            const SizedBox(width: 10),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(title),
                  Text(
                    label,
                    style: ShadowTypography.caption.copyWith(
                      color: subColor,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  void _open(BuildContext context, String value) {
    switch (value) {
      case 'launcher':
        Navigator.of(context).push(
          MaterialPageRoute<void>(
            builder: (_) => ProjectLauncherScreen(
              onOpenStudio: () => Navigator.of(context).pop(),
              onOpenIngest: () => _open(context, 'ingest'),
              onOpenAssets: () => _open(context, 'assets'),
              onOpenRender: () => _open(context, 'render'),
              onOpenProviders: () => _open(context, 'providers'),
              controller: controller,
            ),
          ),
        );
        break;
      case 'ingest':
        Navigator.of(context).push(MaterialPageRoute<void>(
          builder: (_) => StudioUtilityScreen(
            kind: StudioUtilityKind.ingest,
            controller: controller,
          ),
        ));
        break;
      case 'assets':
        Navigator.of(context).push(MaterialPageRoute<void>(
          builder: (_) => StudioUtilityScreen(
            kind: StudioUtilityKind.assets,
            controller: controller,
          ),
        ));
        break;
      case 'render':
        Navigator.of(context).push(MaterialPageRoute<void>(
          builder: (_) => StudioUtilityScreen(
            kind: StudioUtilityKind.render,
            controller: controller,
          ),
        ));
        break;
      case 'providers':
        Navigator.of(context).push(
          MaterialPageRoute<void>(
            builder: (_) => ProviderHubScreen(
              onNavigate: (destination) => _navigate(context, destination),
            ),
          ),
        );
        break;
      case 'prompt':
        showDialog<void>(
          context: context,
          builder: (_) => const SystemPromptStudioDialog(),
        );
        break;
      case 'onboarding':
        Navigator.of(context).push(
          MaterialPageRoute<void>(
            builder: (_) => OnboardingWizardScreen(
              onNavigate: (destination) => _navigate(context, destination),
            ),
          ),
        );
        break;
    }
  }

  void _navigate(BuildContext context, String destination) {
    if (destination == 'editor') {
      Navigator.of(context).popUntil((route) => route.isFirst);
      return;
    }
    if (destination == 'launcher') {
      Navigator.of(context).push(MaterialPageRoute<void>(
          builder: (_) => const ProjectLauncherScreen()));
      return;
    }
    if (destination == 'providers') {
      Navigator.of(context).push(MaterialPageRoute<void>(
          builder: (_) =>
              ProviderHubScreen(onNavigate: (d) => _navigate(context, d))));
      return;
    }
    if (destination == 'ingest' ||
        destination == 'assets' ||
        destination == 'render') {
      final kind = switch (destination) {
        'assets' => StudioUtilityKind.assets,
        'render' => StudioUtilityKind.render,
        _ => StudioUtilityKind.ingest,
      };
      Navigator.of(context).push(MaterialPageRoute<void>(
          builder: (_) =>
              StudioUtilityScreen(kind: kind, controller: controller)));
    }
  }
}
