import 'package:editing_core/editing_core.dart';
import 'package:flutter/material.dart';

import '../ai/widgets/section_header.dart';
import '../../theme/shadow_colors.dart';
import '../../theme/shadow_typography.dart';
import 'omnicut_style.dart';
import 'studio_data.dart';
import 'studio_screen_scaffold.dart';
import 'provider_hub_screen.dart';
import 'studio_utility_screen.dart';
import 'system_prompt_studio_dialog.dart';
import '../../controller/editor_controller.dart';

/// Project Launcher (Stitch S3 → plan P4.1.2).
///
/// Entry hub rebuilt on the OmniCut visual language: hero welcome panel
/// with the aiTimeline top edge, AI Auto-Project command bar with
/// suggestion chips, four pathway cards, hardware telemetry rail and the
/// recent-projects thumbnail grid. Currently renders [StudioMockData]
/// until the agent-runtime wiring lands (plan §9 F3).
class ProjectLauncherScreen extends StatelessWidget {
  final VoidCallback? onOpenStudio;
  final VoidCallback? onThemeToggle;
  final bool isDarkMode;
  final VoidCallback? onOpenIngest;
  final VoidCallback? onOpenAssets;
  final VoidCallback? onOpenRender;
  final VoidCallback? onOpenProviders;
  final ValueChanged<String>? onOpenProject;
  final EditorController? controller;

  const ProjectLauncherScreen({
    super.key,
    this.onOpenStudio,
    this.onThemeToggle,
    this.isDarkMode = true,
    this.onOpenIngest,
    this.onOpenAssets,
    this.onOpenRender,
    this.onOpenProviders,
    this.onOpenProject,
    this.controller,
  });

  @override
  Widget build(BuildContext context) {
    final colors = ShadowColors.of(context);
    const data = StudioMockData.recentProjects;

    return StudioScreenScaffold(
      title: 'المشاريع',
      subtitle: 'مشاريعك ومساحات العمل في OmniCut',
      onNavigate: (destination) => _navigate(context, destination),
      actions: [
        IconButton(
          tooltip: isDarkMode ? 'الوضع الفاتح' : 'الوضع الداكن',
          onPressed: onThemeToggle,
          icon: Icon(isDarkMode
              ? Icons.light_mode_outlined
              : Icons.dark_mode_outlined),
        ),
        // API spend pill (green = ready, per reconciliation §2.3).
        Container(
          constraints: const BoxConstraints(minHeight: 30),
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
          decoration: BoxDecoration(
            color: colors.success.withValues(alpha: 0.12),
            borderRadius: BorderRadius.circular(6),
            border: Border.all(color: colors.success.withValues(alpha: 0.5)),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              OmniDot(color: colors.success),
              const SizedBox(width: 6),
              Text(
                'API: نشط',
                style: ShadowTypography.caption.copyWith(
                  color: colors.success,
                  fontWeight: FontWeight.w700,
                ),
              ),
              const SizedBox(width: 4),
              Directionality(
                textDirection: TextDirection.ltr,
                child: Text(
                  '\$${StudioMockData.spentUsd.toStringAsFixed(2)}',
                  style: ShadowTypography.numeric.copyWith(
                    fontSize: 11,
                    color: colors.textPrimary,
                  ),
                ),
              ),
            ],
          ),
        ),
        const SizedBox(width: 8),
        OmniGradientButton(
          label: 'مشروع جديد',
          icon: Icons.add,
          onPressed: () => _createProject(context),
        ),
      ],
      children: [
        _PrimaryWorkspaceNavigation(
          onOpenStudio: onOpenStudio ?? () => _navigate(context, 'editor'),
          onOpenIngest: onOpenIngest ?? () => _navigate(context, 'ingest'),
          onOpenAssets: onOpenAssets ?? () => _navigate(context, 'assets'),
          onOpenRender: onOpenRender ?? () => _navigate(context, 'render'),
          onOpenProviders:
              onOpenProviders ?? () => _navigate(context, 'providers'),
        ),
        const SizedBox(height: 14),
        // ── Hero welcome panel (aiTimeline top edge) ─────────────────────
        StudioPanel(
          topAccent: true,
          child: Padding(
            padding: const EdgeInsets.all(12),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          OmniDot(color: colors.success),
                          const SizedBox(width: 8),
                          Flexible(
                            child: Text(
                              StudioMockData.greeting,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: ShadowTypography.title.copyWith(
                                fontSize: 16,
                                color: colors.textPrimary,
                              ),
                            ),
                          ),
                          const SizedBox(width: 8),
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 8,
                              vertical: 3,
                            ),
                            decoration: BoxDecoration(
                              color: colors.success.withValues(alpha: 0.12),
                              borderRadius: BorderRadius.circular(999),
                              border: Border.all(
                                color: colors.success.withValues(alpha: 0.5),
                              ),
                            ),
                            child: Text(
                              StudioMockData.roleLabel,
                              style: ShadowTypography.caption.copyWith(
                                fontSize: 10,
                                color: colors.success,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 4),
                      Text(
                        StudioMockData.heroDescription,
                        style: ShadowTypography.caption.copyWith(
                          fontSize: 11,
                          color: colors.textSecondary,
                        ),
                      ),
                      const SizedBox(height: 10),
                      Wrap(
                        spacing: 8,
                        runSpacing: 6,
                        children: [
                          for (final status in StudioMockData.heroStatus)
                            _HeroStatusChip(label: status),
                        ],
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 12),
                OmniIconBox(
                  icon: Icons.smart_display,
                  color: omniRed(colors),
                  size: 44,
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 12),

        // ── AI Auto-Project command bar ──────────────────────────────────
        StudioPanel(
          child: Padding(
            padding: const EdgeInsets.all(12),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const AiSectionHeader(
                  title: 'توليد مشروع من وصف نصي',
                  label: 'AI Auto-Project',
                  icon: Icons.auto_awesome,
                ),
                const SizedBox(height: 10),
                _AutoProjectBar(
                  onGenerate: (prompt) => _handleAutoProject(context, prompt),
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 14),

        // ── Pathways ─────────────────────────────────────────────────────
        const Row(
          children: [
            Expanded(
              child: AiSectionHeader(
                title: 'مسارات الإنشاء والاستيراد',
                label: 'Create & Ingest Pathways',
                icon: Icons.call_split,
              ),
            ),
            SizedBox(width: 8),
            OmniMonoChip(text: 'WORKSPACE_PROFILES: 4 ACTIVE'),
          ],
        ),
        const SizedBox(height: 8),
        LayoutBuilder(
          builder: (context, constraints) {
            final columns = constraints.maxWidth > 1000
                ? 4
                : constraints.maxWidth > 700
                    ? 3
                    : 2;
            return GridView.count(
              crossAxisCount: columns,
              shrinkWrap: true,
              physics: const NeverScrollableScrollPhysics(),
              mainAxisSpacing: 8,
              crossAxisSpacing: 8,
              childAspectRatio: 2.05,
              children: [
                for (final p in StudioMockData.pathways)
                  _PathwayCard(
                    pathway: p,
                    onTap: () => _handlePathwayTap(context, p),
                  ),
              ],
            );
          },
        ),
        const SizedBox(height: 14),

        // ── Projects grid + telemetry rail ───────────────────────────────
        LayoutBuilder(
          builder: (context, constraints) {
            final wide = constraints.maxWidth > 980;
            final projects = Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  children: [
                    const Expanded(
                      child: AiSectionHeader(
                        title: 'كل المشاريع',
                        label: 'ALL PROJECTS',
                        icon: Icons.history,
                      ),
                    ),
                    const SizedBox(width: 8),
                    OmniMonoChip(
                      text: '${data.length} PROJECTS • QUEUE 24',
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                GridView.count(
                  crossAxisCount: 2,
                  shrinkWrap: true,
                  physics: const NeverScrollableScrollPhysics(),
                  mainAxisSpacing: 10,
                  crossAxisSpacing: 10,
                  childAspectRatio: 1.35,
                  children: [
                    for (final project in data)
                      _RecentProjectCard(
                        project: project,
                        onOpen: () {
                          if (onOpenProject != null) {
                            onOpenProject!(project.name);
                          } else {
                            controller?.newProject(name: project.name);
                            onOpenStudio?.call();
                          }
                        },
                      ),
                  ],
                ),
              ],
            );
            if (!wide) {
              return Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  projects,
                  const SizedBox(height: 12),
                  _TelemetryRail(
                    onSuggestionTap: (s) => _handleSuggestionTap(context, s),
                  ),
                ],
              );
            }
            return Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(child: projects),
                const SizedBox(width: 12),
                SizedBox(
                  width: 300,
                  child: _TelemetryRail(
                    onSuggestionTap: (s) => _handleSuggestionTap(context, s),
                  ),
                ),
              ],
            );
          },
        ),
      ],
    );
  }

  void _handleAutoProject(BuildContext context, String prompt) {
    final projectName =
        prompt.length > 25 ? '${prompt.substring(0, 25)}...' : prompt;

    TemplateDefinition template;
    final lower = prompt.toLowerCase();
    if (lower.contains('reel') ||
        lower.contains('vertical') ||
        lower.contains('9:16') ||
        lower.contains('beat')) {
      template = BuiltInTemplates.reelsFastPaced;
    } else if (lower.contains('trailer') ||
        lower.contains('cinematic') ||
        lower.contains('feature')) {
      template = BuiltInTemplates.cinematicTrailer;
    } else if (lower.contains('podcast') || lower.contains('interview')) {
      template = BuiltInTemplates.podcastHighlights;
    } else if (lower.contains('product') || lower.contains('explainer')) {
      template = BuiltInTemplates.productExplainer;
    } else {
      template =
          BuiltInTemplates.find(prompt) ?? BuiltInTemplates.youtubeTechVlog;
    }

    controller?.loadTemplateProject(template, projectName: projectName);
    onOpenProject?.call(projectName);
    onOpenStudio?.call();
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
            'تم إنشاء مشروع بالذكاء الاصطناعي وفق قالب: ${template.nameAr}'),
        duration: const Duration(seconds: 2),
      ),
    );
  }

  void _handlePathwayTap(BuildContext context, Pathway p) {
    switch (p.action) {
      case 'Ingest Project':
        if (onOpenIngest != null) {
          onOpenIngest!();
        } else {
          _navigate(context, 'ingest');
        }
        break;
      case 'Full Gen Script':
        _handleAutoProject(context, 'Full Generative Feature Script V3');
        break;
      case 'Auto-Beat Sync':
        _handleAutoProject(context, 'Reels_Vertical_AutoBeat_9:16');
        break;
      case 'Master Timeline':
        _createProject(context);
        break;
      default:
        _showComingSoon(context, p.action);
    }
  }

  void _handleSuggestionTap(BuildContext context, QuickSuggestion s) {
    if (s.title.contains('Prompt')) {
      showDialog<void>(
        context: context,
        builder: (_) => const SystemPromptStudioDialog(),
      );
    } else if (s.title.contains('LUT')) {
      if (onOpenAssets != null) {
        onOpenAssets!();
      } else {
        _navigate(context, 'assets');
      }
    } else {
      if (onOpenIngest != null) {
        onOpenIngest!();
      } else {
        _navigate(context, 'ingest');
      }
    }
  }

  void _showComingSoon(BuildContext context, String action) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          '«$action» قيد الربط مع المحرك — انظر خطة AI-STUDIO-UI §9 الفجوات',
        ),
      ),
    );
  }

  void _createProject(BuildContext context) {
    showDialog<void>(
      context: context,
      builder: (dialogContext) {
        final nameController = TextEditingController(text: 'مشروع جديد');
        return AlertDialog(
          title: const Text('إنشاء مشروع'),
          content: TextField(
            controller: nameController,
            autofocus: true,
            decoration: const InputDecoration(labelText: 'اسم المشروع'),
            onSubmitted: (_) {
              final name = nameController.text.trim().isEmpty
                  ? 'مشروع جديد'
                  : nameController.text.trim();
              Navigator.of(dialogContext).pop();
              controller?.newProject(name: name);
              onOpenProject?.call(name);
              onOpenStudio?.call();
            },
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(dialogContext).pop(),
              child: const Text('إلغاء'),
            ),
            FilledButton.icon(
              onPressed: () {
                final name = nameController.text.trim().isEmpty
                    ? 'مشروع جديد'
                    : nameController.text.trim();
                Navigator.of(dialogContext).pop();
                controller?.newProject(name: name);
                onOpenProject?.call(name);
                onOpenStudio?.call();
              },
              icon: const Icon(Icons.create_new_folder_outlined),
              label: const Text('إنشاء وفتح'),
            ),
          ],
        );
      },
    );
  }

  void _navigate(BuildContext context, String destination) {
    if (destination == 'editor') {
      Navigator.of(context).popUntil((route) => route.isFirst);
      onOpenStudio?.call();
      return;
    }
    if (destination == 'launcher') {
      Navigator.of(context).popUntil((route) => route.isFirst);
      return;
    }
    if (destination == 'providers') {
      if (onOpenProviders != null) {
        onOpenProviders!();
        return;
      }
      Navigator.of(context).push(MaterialPageRoute<void>(
        builder: (_) =>
            ProviderHubScreen(onNavigate: (next) => _navigate(context, next)),
      ));
      return;
    }
    if (destination == 'ingest' && onOpenIngest != null) {
      onOpenIngest!();
      return;
    }
    if (destination == 'assets' && onOpenAssets != null) {
      onOpenAssets!();
      return;
    }
    if (destination == 'render' && onOpenRender != null) {
      onOpenRender!();
      return;
    }
    if ((destination == 'ingest' ||
            destination == 'assets' ||
            destination == 'render') &&
        controller != null) {
      final kind = switch (destination) {
        'assets' => StudioUtilityKind.assets,
        'render' => StudioUtilityKind.render,
        _ => StudioUtilityKind.ingest,
      };
      Navigator.of(context).push(MaterialPageRoute<void>(
        builder: (_) => StudioUtilityScreen(
          kind: kind,
          controller: controller!,
        ),
      ));
    }
  }
}

class _PrimaryWorkspaceNavigation extends StatelessWidget {
  final VoidCallback? onOpenStudio;
  final VoidCallback? onOpenIngest;
  final VoidCallback? onOpenAssets;
  final VoidCallback? onOpenRender;
  final VoidCallback? onOpenProviders;

  const _PrimaryWorkspaceNavigation({
    this.onOpenStudio,
    this.onOpenIngest,
    this.onOpenAssets,
    this.onOpenRender,
    this.onOpenProviders,
  });

  @override
  Widget build(BuildContext context) {
    final colors = ShadowColors.of(context);
    final entries = <(String, IconData, String, VoidCallback?)>[
      (
        'المحرر الرئيسي',
        Icons.movie_creation_outlined,
        'تحرير مشروعك على خط الزمن',
        onOpenStudio
      ),
      (
        'استيراد الوسائط',
        Icons.drive_folder_upload_outlined,
        'أضف فيديو وصوت وصور',
        onOpenIngest
      ),
      (
        'مكتبة الأصول',
        Icons.video_library_outlined,
        'تصفّح وسائط المشروع',
        onOpenAssets
      ),
      (
        'التصدير والتسليم',
        Icons.high_quality_outlined,
        'جهّز نسخة الإخراج',
        onOpenRender
      ),
      (
        'المزوّدون والنماذج',
        Icons.hub_outlined,
        'إعداد خدمات الذكاء الاصطناعي',
        onOpenProviders
      ),
    ];
    return StudioPanel(
      topAccent: true,
      child: Padding(
        padding: const EdgeInsets.all(10),
        child: LayoutBuilder(builder: (context, constraints) {
          final columns = constraints.maxWidth >= 980
              ? 5
              : constraints.maxWidth >= 600
                  ? 5
                  : 1;
          final rows = <Widget>[];
          for (var i = 0; i < entries.length; i += columns) {
            rows.add(SizedBox(
                height: 78,
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    for (var j = i;
                        j < (i + columns).clamp(0, entries.length);
                        j++) ...[
                      if (j > i) const SizedBox(width: 8),
                      Expanded(
                          child: _WorkspaceButton(
                              entry: entries[j], colors: colors)),
                    ],
                  ],
                )));
            if (i + columns < entries.length) {
              rows.add(const SizedBox(height: 8));
            }
          }
          return Column(children: rows);
        }),
      ),
    );
  }
}

class _WorkspaceButton extends StatelessWidget {
  final (String, IconData, String, VoidCallback?) entry;
  final ShadowColors colors;
  const _WorkspaceButton({required this.entry, required this.colors});

  @override
  Widget build(BuildContext context) => Material(
        color: colors.surface0.withValues(alpha: 0.7),
        borderRadius: BorderRadius.circular(8),
        child: InkWell(
          onTap: entry.$4,
          borderRadius: BorderRadius.circular(8),
          child: Container(
            constraints: const BoxConstraints(minHeight: 78),
            padding: const EdgeInsets.all(10),
            decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(8),
                border: Border.all(color: colors.border)),
            child: Row(children: [
              OmniIconBox(icon: entry.$2, color: colors.playhead, size: 36),
              const SizedBox(width: 8),
              Expanded(
                  child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                    Text(entry.$1,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: ShadowTypography.body.copyWith(
                            color: colors.textPrimary,
                            fontWeight: FontWeight.w700,
                            fontSize: 11)),
                    const SizedBox(height: 3),
                    Text(entry.$3,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: ShadowTypography.caption
                            .copyWith(color: colors.textMuted, fontSize: 9)),
                  ])),
            ]),
          ),
        ),
      );
}

// ── Hero status chip ─────────────────────────────────────────────────────

class _HeroStatusChip extends StatelessWidget {
  final String label;

  const _HeroStatusChip({required this.label});

  @override
  Widget build(BuildContext context) {
    final colors = ShadowColors.of(context);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      decoration: BoxDecoration(
        color: colors.surface2,
        borderRadius: BorderRadius.circular(5),
        border: Border.all(color: colors.border),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          OmniDot(color: omniRed(colors), size: 6),
          const SizedBox(width: 6),
          Flexible(
            child: Text(
              label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: ShadowTypography.numeric.copyWith(
                fontSize: 10.5,
                color: colors.textSecondary,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

// ── AI Auto-Project command bar ──────────────────────────────────────────

class _AutoProjectBar extends StatefulWidget {
  final ValueChanged<String>? onGenerate;
  const _AutoProjectBar({this.onGenerate});

  @override
  State<_AutoProjectBar> createState() => _AutoProjectBarState();
}

class _AutoProjectBarState extends State<_AutoProjectBar> {
  final TextEditingController _controller = TextEditingController();
  int _suggestionIndex = -1;

  void _submit() {
    final text = _controller.text.trim();
    if (text.isNotEmpty) {
      widget.onGenerate?.call(text);
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final colors = ShadowColors.of(context);
    final filled = _controller.text.trim().isNotEmpty;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            OmniGradientButton(
              label: '(AI Auto-Project) توليد مشروع ذكي',
              icon: Icons.bolt,
              onPressed: filled ? _submit : null,
            ),
            const SizedBox(width: 8),
            const OmniMonoChip(text: 'Cinema Master 16:9'),
            const SizedBox(width: 8),
            Expanded(
              child: TextField(
                controller: _controller,
                minLines: 1,
                maxLines: 3,
                onSubmitted: (_) => _submit(),
                onChanged: (_) => setState(() {}),
                style: ShadowTypography.body.copyWith(
                  fontSize: 12,
                  color: colors.textPrimary,
                ),
                decoration: InputDecoration(
                  isDense: true,
                  hintText:
                      'مثال: إعلان 45 ثانية لسماعة قطبية على وتر 4K مع إيقاع سينمائي…',
                  hintStyle: ShadowTypography.caption.copyWith(
                    color: colors.textMuted,
                  ),
                  prefixIcon: Icon(
                    Icons.psychology_alt,
                    size: 16,
                    color: colors.textMuted,
                  ),
                  suffixIcon: filled
                      ? IconButton(
                          icon: const Icon(Icons.close, size: 14),
                          color: colors.textMuted,
                          tooltip: 'تفريغ',
                          onPressed: () {
                            _controller.clear();
                            setState(() {
                              _suggestionIndex = -1;
                            });
                          },
                        )
                      : null,
                  filled: true,
                  fillColor: colors.surface0,
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(6),
                    borderSide: BorderSide(color: colors.border),
                  ),
                  enabledBorder: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(6),
                    borderSide: BorderSide(color: colors.border),
                  ),
                  focusedBorder: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(6),
                    borderSide: BorderSide(color: omniRed(colors)),
                  ),
                  contentPadding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 10,
                  ),
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: 8),
        Wrap(
          spacing: 6,
          runSpacing: 6,
          alignment: WrapAlignment.start,
          children: [
            for (var i = 0;
                i < StudioMockData.autoProjectSuggestions.length;
                i++)
              _SuggestionChip(
                label: StudioMockData.autoProjectSuggestions[i],
                selected: _suggestionIndex == i,
                onTap: () {
                  setState(() {
                    if (_suggestionIndex == i) {
                      _suggestionIndex = -1;
                      _controller.clear();
                    } else {
                      _suggestionIndex = i;
                      _controller.text =
                          'مثال جاهز: ${StudioMockData.autoProjectSuggestions[i]}';
                    }
                  });
                },
              ),
          ],
        ),
      ],
    );
  }
}

class _SuggestionChip extends StatelessWidget {
  final String label;
  final bool selected;
  final VoidCallback onTap;

  const _SuggestionChip({
    required this.label,
    required this.selected,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final colors = ShadowColors.of(context);
    return Material(
      color:
          selected ? omniRed(colors).withValues(alpha: 0.14) : colors.surface2,
      borderRadius: BorderRadius.circular(999),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(999),
        child: Container(
          constraints: const BoxConstraints(minHeight: 26),
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(999),
            border: Border.all(
              color: selected ? omniRed(colors) : colors.border,
            ),
          ),
          child: Text(
            label,
            style: ShadowTypography.caption.copyWith(
              fontSize: 10.5,
              color: selected ? colors.textPrimary : colors.textSecondary,
              fontWeight: selected ? FontWeight.w700 : FontWeight.w400,
            ),
          ),
        ),
      ),
    );
  }
}

// ── Pathway card ─────────────────────────────────────────────────────────

class _PathwayCard extends StatelessWidget {
  final Pathway pathway;
  final VoidCallback onTap;

  const _PathwayCard({required this.pathway, required this.onTap});

  @override
  Widget build(BuildContext context) {
    final colors = ShadowColors.of(context);

    return Material(
      color: colors.surface1,
      borderRadius: BorderRadius.circular(8),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(8),
        child: Container(
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(8),
            border: Border.all(color: colors.border),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  OmniMonoChip(
                    text: pathway.tag,
                    color: pathway.action == 'Full Gen Script'
                        ? colors.success
                        : colors.textSecondary,
                  ),
                  const Spacer(),
                  Icon(pathway.icon, size: 20, color: omniRed(colors)),
                ],
              ),
              const SizedBox(height: 8),
              Text(
                pathway.title,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: ShadowTypography.title.copyWith(
                  fontSize: 13.5,
                  color: colors.textPrimary,
                ),
              ),
              const SizedBox(height: 4),
              Expanded(
                child: Text(
                  pathway.subtitle,
                  style: ShadowTypography.caption.copyWith(
                    fontSize: 10.5,
                    color: colors.textSecondary,
                  ),
                  overflow: TextOverflow.ellipsis,
                  maxLines: 3,
                ),
              ),
              const SizedBox(height: 6),
              Row(
                children: [
                  Flexible(
                    child: Text(
                      pathway.action,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: ShadowTypography.caption.copyWith(
                        fontSize: 10.5,
                        color: omniRed(colors),
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                  const SizedBox(width: 6),
                  Icon(Icons.arrow_back, size: 13, color: omniRed(colors)),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

// ── Recent project card ──────────────────────────────────────────────────

class _RecentProjectCard extends StatelessWidget {
  final RecentProject project;
  final VoidCallback? onOpen;

  const _RecentProjectCard({required this.project, this.onOpen});

  @override
  Widget build(BuildContext context) {
    final colors = ShadowColors.of(context);

    return Material(
      color: colors.surface1,
      borderRadius: BorderRadius.circular(10),
      child: InkWell(
        onTap: onOpen ?? () {},
        borderRadius: BorderRadius.circular(10),
        child: Container(
          padding: const EdgeInsets.all(10),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(10),
            border: Border.all(color: colors.border),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              OmniPreviewViewport(
                gradient: project.gradient,
                timecode: project.timecode,
                lut: project.badge,
                rec: 'OMNICUT',
                aspect: 16 / 7.2,
              ),
              const SizedBox(height: 8),
              Row(
                children: [
                  Expanded(
                    child: Text(
                      project.name,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: ShadowTypography.body.copyWith(
                        fontSize: 12.5,
                        fontWeight: FontWeight.w700,
                        color: colors.textPrimary,
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 2),
              Text(
                project.meta,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: ShadowTypography.caption.copyWith(
                  fontSize: 10,
                  color: colors.textSecondary,
                ),
              ),
              const SizedBox(height: 3),
              Text(
                'معاينة تجريبية — الملف غير موجود محليًا',
                style: ShadowTypography.caption.copyWith(
                  color: colors.warning,
                  fontSize: 9,
                ),
              ),
              const SizedBox(height: 6),
              Row(
                children: [
                  Directionality(
                    textDirection: TextDirection.ltr,
                    child: Text(
                      project.sizeGb,
                      style: ShadowTypography.numeric.copyWith(
                        fontSize: 10,
                        color: colors.textMuted,
                      ),
                    ),
                  ),
                  const Spacer(),
                  _MiniAction(
                    label: project.actionLabel,
                    icon: Icons.open_in_new,
                    onTap: onOpen,
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _MiniAction extends StatelessWidget {
  final String label;
  final IconData icon;
  final VoidCallback? onTap;

  const _MiniAction({
    required this.label,
    required this.icon,
    this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final colors = ShadowColors.of(context);
    return Material(
      color: omniRed(colors).withValues(alpha: 0.12),
      borderRadius: BorderRadius.circular(6),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(6),
        child: Container(
          constraints: const BoxConstraints(minHeight: 26),
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(6),
            border: Border.all(color: omniRed(colors).withValues(alpha: 0.5)),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Flexible(
                child: Text(
                  label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: ShadowTypography.caption.copyWith(
                    fontSize: 10,
                    color: colors.textPrimary,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
              const SizedBox(width: 4),
              Icon(icon, size: 11, color: colors.textPrimary),
            ],
          ),
        ),
      ),
    );
  }
}

// ── Telemetry rail (auxiliary column) ────────────────────────────────────

class _TelemetryRail extends StatelessWidget {
  final ValueChanged<QuickSuggestion>? onSuggestionTap;
  const _TelemetryRail({this.onSuggestionTap});

  @override
  Widget build(BuildContext context) {
    final colors = ShadowColors.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        // Hardware & storage
        StudioPanel(
          child: Padding(
            padding: const EdgeInsets.all(12),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    OmniDot(color: colors.success),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        'حالة النظام',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: ShadowTypography.body.copyWith(
                          fontSize: 12.5,
                          fontWeight: FontWeight.w700,
                          color: colors.textPrimary,
                        ),
                      ),
                    ),
                    Icon(Icons.developer_board,
                        size: 15, color: colors.textMuted),
                  ],
                ),
                const SizedBox(height: 10),
                Row(
                  children: [
                    Text(
                      'مساحة العمل',
                      style: ShadowTypography.caption.copyWith(
                        fontSize: 10.5,
                        color: colors.textSecondary,
                      ),
                    ),
                    const Spacer(),
                    Directionality(
                      textDirection: TextDirection.ltr,
                      child: Text(
                        'GB ${StudioMockData.workspaceUsedGb} / ${StudioMockData.workspaceTotalGb.toStringAsFixed(0)}',
                        style: ShadowTypography.numeric.copyWith(
                          fontSize: 10.5,
                          color: colors.textPrimary,
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 4),
                ClipRRect(
                  borderRadius: BorderRadius.circular(4),
                  child: LinearProgressIndicator(
                    value: StudioMockData.workspaceUsedGb /
                        StudioMockData.workspaceTotalGb,
                    minHeight: 5,
                    backgroundColor: colors.surface2,
                    valueColor: AlwaysStoppedAnimation(omniRed(colors)),
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  StudioMockData.workspaceDrive,
                  style: ShadowTypography.caption.copyWith(
                    fontSize: 9.5,
                    color: colors.textMuted,
                  ),
                ),
                const SizedBox(height: 10),
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        StudioMockData.gpuName,
                        style: ShadowTypography.numeric.copyWith(
                          fontSize: 10,
                          color: colors.textSecondary,
                        ),
                      ),
                    ),
                    Directionality(
                      textDirection: TextDirection.ltr,
                      child: Text(
                        StudioMockData.gpuTemp,
                        style: ShadowTypography.numeric.copyWith(
                          fontSize: 10.5,
                          fontWeight: FontWeight.w700,
                          color: colors.success,
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                Row(
                  children: [
                    Expanded(
                      child: OmniStatBox(
                        label: 'VRAM Usage',
                        value: StudioMockData.vramUsage,
                        valueColor: omniRed(colors),
                      ),
                    ),
                    const SizedBox(width: 6),
                    const Expanded(
                      child: OmniStatBox(
                        label: 'CUDA Cores Load',
                        value: StudioMockData.cudaLoad,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        'الفاتورة الشهرية',
                        style: ShadowTypography.caption.copyWith(
                          fontSize: 10.5,
                          color: colors.textSecondary,
                        ),
                      ),
                    ),
                    Directionality(
                      textDirection: TextDirection.ltr,
                      child: Text(
                        '\$${StudioMockData.spentUsd.toStringAsFixed(2)}',
                        style: ShadowTypography.numeric.copyWith(
                          fontSize: 13,
                          fontWeight: FontWeight.w700,
                          color: colors.success,
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 2),
                Row(
                  children: [
                    Text(
                      'Safe-Shield مُفعّل',
                      style: ShadowTypography.caption.copyWith(
                        fontSize: 9.5,
                        color: colors.textMuted,
                      ),
                    ),
                    const Spacer(),
                    Flexible(
                      child: Text(
                        StudioMockData.planLabel,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: ShadowTypography.caption.copyWith(
                          fontSize: 9.5,
                          color: colors.textMuted,
                        ),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 12),

        // Quick suggestions
        StudioPanel(
          child: Padding(
            padding: const EdgeInsets.all(12),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    OmniIconBox(
                        icon: Icons.bolt, color: omniRed(colors), size: 28),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        'مقترحات سريعة',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: ShadowTypography.body.copyWith(
                          fontSize: 12.5,
                          fontWeight: FontWeight.w700,
                          color: colors.textPrimary,
                        ),
                      ),
                    ),
                    OmniMonoChip(text: 'QUICK LAB', color: omniRed(colors)),
                  ],
                ),
                const SizedBox(height: 6),
                for (final s in StudioMockData.quickSuggestions)
                  _SuggestionRow(
                    suggestion: s,
                    onTap: onSuggestionTap != null
                        ? () => onSuggestionTap!(s)
                        : null,
                  ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 12),

        // Engine version footer
        StudioPanel(
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
            child: Row(
              children: [
                OmniDot(color: colors.success),
                const SizedBox(width: 8),
                Expanded(
                  child: Directionality(
                    textDirection: TextDirection.ltr,
                    child: Text(
                      StudioMockData.engineVersion,
                      style: ShadowTypography.numeric.copyWith(
                        fontSize: 9.5,
                        color: colors.textSecondary,
                      ),
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                ),
                const SizedBox(width: 6),
                OmniMonoChip(
                  text: StudioMockData.engineStatus,
                  color: colors.success,
                  filled: true,
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }
}

class _SuggestionRow extends StatelessWidget {
  final QuickSuggestion suggestion;
  final VoidCallback? onTap;

  const _SuggestionRow({required this.suggestion, this.onTap});

  @override
  Widget build(BuildContext context) {
    final colors = ShadowColors.of(context);
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(6),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 6),
        child: Row(
          children: [
            OmniIconBox(
              icon: suggestion.icon,
              color: omniRed(colors),
              size: 28,
            ),
            const SizedBox(width: 8),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    suggestion.title,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: ShadowTypography.caption.copyWith(
                      fontSize: 11,
                      fontWeight: FontWeight.w700,
                      color: colors.textPrimary,
                    ),
                  ),
                  Text(
                    suggestion.subtitle,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: ShadowTypography.caption.copyWith(
                      fontSize: 9.5,
                      color: colors.textMuted,
                    ),
                  ),
                ],
              ),
            ),
            Icon(Icons.arrow_back, size: 12, color: colors.textMuted),
          ],
        ),
      ),
    );
  }
}
