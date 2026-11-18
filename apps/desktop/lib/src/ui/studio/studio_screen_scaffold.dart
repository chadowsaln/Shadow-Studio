import 'package:flutter/material.dart';

import '../../theme/shadow_colors.dart';
import '../../theme/shadow_typography.dart';
import 'omnicut_style.dart';

/// Shared full-screen scaffold for the AI Studio surfaces
/// (AI-STUDIO-UI-PLAN P4.1/P4.3).
///
/// Wraps content in an explicit RTL direction (SS-UX-001 §2.4) and paints
/// the OmniCut chrome: glow backdrop, gradient logo mark, dark app bar with
/// status actions, and a width-constrained scrollable body.
class StudioScreenScaffold extends StatelessWidget {
  final String title;
  final String subtitle;
  final List<Widget> children;

  /// Trailing app-bar actions (status pills, CTA buttons…).
  final List<Widget> actions;

  /// Optional action bar pinned below the scrollable body (wizard nav,
  /// footer CTAs) so it stays tappable regardless of scroll depth.
  final Widget? footer;

  /// Optional navigation rail shared by the complete Studio workspace.
  final ValueChanged<String>? onNavigate;

  const StudioScreenScaffold({
    super.key,
    required this.title,
    required this.subtitle,
    required this.children,
    this.actions = const [],
    this.footer,
    this.onNavigate,
  });

  @override
  Widget build(BuildContext context) {
    final colors = ShadowColors.of(context);

    final compact = MediaQuery.sizeOf(context).width < 880;
    return Directionality(
      textDirection: TextDirection.rtl,
      child: Scaffold(
        backgroundColor: colors.surface0,
        body: OmniCutBackdrop(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              // ── OmniCut app bar ────────────────────────────────────────
              Container(
                decoration: BoxDecoration(
                  color: colors.surface1.withValues(alpha: 0.85),
                  border: Border(bottom: BorderSide(color: colors.border)),
                ),
                padding: const EdgeInsets.symmetric(horizontal: 12),
                child: SafeArea(
                  bottom: false,
                  child: SizedBox(
                    height: 56,
                    child: Row(
                      children: [
                        IconButton(
                          icon: const Icon(Icons.arrow_forward, size: 20),
                          tooltip: 'رجوع إلى المحرر',
                          onPressed: () => Navigator.of(context).maybePop(),
                        ),
                        const SizedBox(width: 4),
                        if (onNavigate != null && !compact) ...[
                          _StudioNavigation(onSelect: onNavigate!),
                          const SizedBox(width: 8),
                          Container(width: 1, height: 24, color: colors.border),
                          const SizedBox(width: 8),
                        ],
                        Container(
                          width: 34,
                          height: 34,
                          decoration: BoxDecoration(
                            gradient: omniBadgeGradient(colors),
                            borderRadius: BorderRadius.circular(8),
                            border: Border.all(
                              color: colors.border,
                            ),
                          ),
                          child: Icon(
                            Icons.auto_awesome,
                            size: 18,
                            color: colors.onAccent,
                          ),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Column(
                            mainAxisAlignment: MainAxisAlignment.center,
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                title,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: ShadowTypography.title.copyWith(
                                  color: colors.textPrimary,
                                  fontSize: 15,
                                ),
                              ),
                              Text(
                                subtitle,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: ShadowTypography.caption.copyWith(
                                  fontSize: 11,
                                  color: colors.textSecondary,
                                ),
                              ),
                            ],
                          ),
                        ),
                        ...actions,
                      ],
                    ),
                  ),
                ),
              ),
              // ── Body ────────────────────────────────────────────────────
              Expanded(
                child: SingleChildScrollView(
                  padding: const EdgeInsets.all(16),
                  child: Center(
                    child: ConstrainedBox(
                      constraints: const BoxConstraints(maxWidth: 1440),
                      child: compact
                          ? Column(
                              crossAxisAlignment: CrossAxisAlignment.stretch,
                              children: children)
                          : Row(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                if (onNavigate != null) ...[
                                  SizedBox(
                                    width: 190,
                                    child: _StudioNavigationRail(
                                        onSelect: onNavigate!),
                                  ),
                                  const SizedBox(width: 16),
                                ],
                                Expanded(
                                    child: Column(
                                        crossAxisAlignment:
                                            CrossAxisAlignment.stretch,
                                        children: children)),
                              ],
                            ),
                    ),
                  ),
                ),
              ),
              // ── Pinned footer (wizard nav) ──────────────────────────────
              if (footer != null)
                Container(
                  width: double.infinity,
                  decoration: BoxDecoration(
                    color: colors.surface1.withValues(alpha: 0.9),
                    border: Border(top: BorderSide(color: colors.border)),
                  ),
                  padding: const EdgeInsets.all(12),
                  child: footer!,
                ),
            ],
          ),
        ),
      ),
    );
  }
}

class _StudioNavigation extends StatelessWidget {
  final ValueChanged<String> onSelect;

  const _StudioNavigation({required this.onSelect});

  @override
  Widget build(BuildContext context) {
    final colors = ShadowColors.of(context);
    return PopupMenuButton<String>(
      tooltip: 'مساحات الاستوديو',
      onSelected: onSelect,
      color: colors.surface1,
      icon: Icon(Icons.grid_view_rounded, color: colors.playhead),
      itemBuilder: (context) => const [
        PopupMenuItem(value: 'editor', child: Text('المحرر الرئيسي')),
        PopupMenuItem(value: 'ingest', child: Text('استيراد الوسائط')),
        PopupMenuItem(value: 'assets', child: Text('مكتبة الأصول')),
        PopupMenuItem(value: 'render', child: Text('التصدير والتسليم')),
        PopupMenuItem(value: 'launcher', child: Text('المشاريع')),
        PopupMenuItem(value: 'providers', child: Text('المزوّدون والنماذج')),
      ],
    );
  }
}

class _StudioNavigationRail extends StatelessWidget {
  final ValueChanged<String> onSelect;
  const _StudioNavigationRail({required this.onSelect});

  static const items = <(String, String, IconData)>[
    ('editor', 'المحرر الرئيسي', Icons.movie_creation_outlined),
    ('launcher', 'المشاريع', Icons.dashboard_outlined),
    ('ingest', 'استيراد الوسائط', Icons.drive_folder_upload_outlined),
    ('assets', 'مكتبة الأصول', Icons.video_library_outlined),
    ('render', 'التصدير والتسليم', Icons.high_quality_outlined),
    ('providers', 'المزوّدون والنماذج', Icons.hub_outlined),
  ];

  @override
  Widget build(BuildContext context) {
    final colors = ShadowColors.of(context);
    return StudioPanel(
        child: Padding(
      padding: const EdgeInsets.all(8),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 12),
          child: Text('مساحات العمل',
              style: ShadowTypography.caption.copyWith(
                  color: colors.textMuted, fontWeight: FontWeight.w700)),
        ),
        for (final item in items)
          Padding(
            padding: const EdgeInsets.only(bottom: 4),
            child: TextButton.icon(
              onPressed: () => onSelect(item.$1),
              icon: Icon(item.$3, size: 16),
              label: Align(
                  alignment: Alignment.centerRight,
                  child: Text(item.$2,
                      maxLines: 1, overflow: TextOverflow.ellipsis)),
              style: TextButton.styleFrom(
                  foregroundColor: colors.textSecondary,
                  alignment: Alignment.centerRight,
                  padding:
                      const EdgeInsets.symmetric(horizontal: 10, vertical: 10)),
            ),
          ),
      ]),
    ));
  }
}

/// Bordered panel used by AI Studio screens (surface-1 level card).
///
/// [topAccent] paints the signature 2px gradient top edge (hero panels).
class StudioPanel extends StatelessWidget {
  /// Panel children — provide either [children] or [child].
  final List<Widget>? children;

  /// Single panel child — alternative to [children].
  final Widget? child;

  final bool topAccent;

  const StudioPanel({
    super.key,
    this.children,
    this.child,
    this.topAccent = false,
  }) : assert(
          (children == null) != (child == null),
          'Provide exactly one of children or child',
        );

  @override
  Widget build(BuildContext context) {
    final colors = ShadowColors.of(context);
    return Container(
      decoration: BoxDecoration(
        color: colors.surface1.withValues(alpha: 0.88),
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: colors.border),
      ),
      foregroundDecoration: topAccent
          ? BoxDecoration(
              borderRadius: BorderRadius.circular(10),
              border: Border(
                top: BorderSide(width: 2, color: colors.playhead),
              ),
            )
          : null,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (child != null) child!,
          if (children != null) ...children!,
        ],
      ),
    );
  }
}
