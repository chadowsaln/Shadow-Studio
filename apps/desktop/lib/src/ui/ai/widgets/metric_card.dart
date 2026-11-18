import 'package:flutter/material.dart';

import '../../../theme/shadow_colors.dart';
import '../../../theme/shadow_typography.dart';
import '../../studio/omnicut_style.dart';

/// KPI card in the OmniCut design language (AI-STUDIO-UI-PLAN P4.0.2).
///
/// Caps mono headline, large tabular value with a forced LTR direction so
/// digits never mirror inside RTL text (SS-UX-001 §2.2 / §11), optional
/// hint line and a tinted icon box.
///
/// Height-adaptive: when the available height is too small for the hint
/// line (short grid cells) the hint collapses into a tooltip instead of
/// overflowing the box.
class MetricCard extends StatelessWidget {
  final String title;
  final String value;
  final String? hint;
  final IconData? icon;
  final Color? valueColor;

  /// Minimum card height (in logical px) required to render [hint] inline.
  static const double hintHeightThreshold = 72;

  const MetricCard({
    super.key,
    required this.title,
    required this.value,
    this.hint,
    this.icon,
    this.valueColor,
  });

  @override
  Widget build(BuildContext context) {
    final colors = ShadowColors.of(context);

    return LayoutBuilder(
      builder: (context, constraints) {
        final inlineHint =
            hint != null && constraints.maxHeight >= hintHeightThreshold;
        final card = _card(context, colors, inlineHint);
        if (hint == null || inlineHint) return card;
        return Tooltip(message: hint!, child: card);
      },
    );
  }

  Widget _card(BuildContext context, ShadowColors colors, bool inlineHint) {
    final tint = valueColor ?? omniRed(colors);
    return Container(
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(
        color: colors.surface1,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: colors.border),
      ),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Directionality(
                  textDirection: TextDirection.ltr,
                  child: Text(
                    title.toUpperCase(),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: ShadowTypography.numeric.copyWith(
                      fontSize: 9,
                      fontWeight: FontWeight.w700,
                      letterSpacing: 1.1,
                      color: colors.textMuted,
                    ),
                  ),
                ),
                const SizedBox(height: 4),
                Directionality(
                  textDirection: TextDirection.ltr,
                  child: Text(
                    value,
                    style: ShadowTypography.numeric.copyWith(
                      fontSize: 17,
                      fontWeight: FontWeight.w700,
                      color: valueColor ?? colors.textPrimary,
                    ),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
                if (inlineHint) ...[
                  const SizedBox(height: 3),
                  Text(
                    hint!,
                    style: ShadowTypography.caption.copyWith(
                      fontSize: 10,
                      color: colors.textSecondary,
                    ),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                ],
              ],
            ),
          ),
          const SizedBox(width: 8),
          if (icon != null) OmniIconBox(icon: icon!, color: tint, size: 38),
        ],
      ),
    );
  }
}
