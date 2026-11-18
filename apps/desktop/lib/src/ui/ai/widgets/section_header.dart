import 'package:flutter/material.dart';

import '../../../theme/shadow_colors.dart';
import '../../../theme/shadow_typography.dart';

/// Section header for AI Studio screens (AI-STUDIO-UI-PLAN P4.0.2).
///
/// Arabic title on the leading side with an optional Latin label rendered in
/// letter-spaced caps on the opposite side, mirroring the "Label Caps"
/// convention from the Stitch reference while keeping Arabic-first copy.
class AiSectionHeader extends StatelessWidget {
  final String title;
  final String? label;
  final IconData? icon;
  final Widget? trailing;

  const AiSectionHeader({
    super.key,
    required this.title,
    this.label,
    this.icon,
    this.trailing,
  });

  @override
  Widget build(BuildContext context) {
    final colors = ShadowColors.of(context);

    return Row(
      children: [
        if (icon != null) ...[
          Icon(icon, size: 16, color: colors.accent),
          const SizedBox(width: 6),
        ],
        Flexible(
          child: Text(
            title,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: ShadowTypography.title.copyWith(
              color: colors.textPrimary,
              fontSize: 14,
            ),
          ),
        ),
        if (label != null) ...[
          const SizedBox(width: 8),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
            decoration: BoxDecoration(
              color: colors.surface2,
              borderRadius: BorderRadius.circular(4),
            ),
            child: Text(
              label!.toUpperCase(),
              style: ShadowTypography.caption.copyWith(
                color: colors.textSecondary,
                fontWeight: FontWeight.w700,
                letterSpacing: 0.8,
              ),
            ),
          ),
        ],
        const Spacer(),
        if (trailing != null) trailing!,
      ],
    );
  }
}
