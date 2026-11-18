import 'package:flutter/material.dart';

import '../../../theme/shadow_colors.dart';
import '../../../theme/shadow_typography.dart';

/// Model family colour-coding from AI-STUDIO-UI-PLAN §2.3.
///
/// - generative (violet) → [ShadowColors.accent]
/// - timeline / interpolation (cyan) → [ShadowColors.aiTimeline]
/// - audio / mastering (emerald) → [ShadowColors.success]
enum ModelFamily {
  generative,
  timeline,
  audio,
}

/// Compact model-selector pill (AI-STUDIO-UI-PLAN P4.0.2).
///
/// A rounded pill with a 4px circular LED badge colour-coded by
/// [ModelFamily], followed by the model label. Used for model selectors
/// such as "Claude 3.5 Sonnet", "Runway Gen-3", "Whisper v3".
class ModelPill extends StatelessWidget {
  final String label;
  final ModelFamily family;
  final bool selected;
  final VoidCallback? onTap;
  final String? tooltip;

  const ModelPill({
    super.key,
    required this.label,
    required this.family,
    this.selected = false,
    this.onTap,
    this.tooltip,
  });

  static Color _ledColor(ShadowColors colors, ModelFamily family) {
    switch (family) {
      case ModelFamily.generative:
        return colors.accent;
      case ModelFamily.timeline:
        return colors.aiTimeline;
      case ModelFamily.audio:
        return colors.success;
    }
  }

  @override
  Widget build(BuildContext context) {
    final colors = ShadowColors.of(context);
    final led = _ledColor(colors, family);

    final pill = Material(
      color: selected ? colors.accent.withValues(alpha: 0.14) : colors.surface2,
      borderRadius: BorderRadius.circular(999),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(999),
        child: Container(
          // Keep the pill body >= 32px so the tap target satisfies SS-UX-001 §12.
          constraints: const BoxConstraints(minHeight: 32),
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(999),
            border: Border.all(
              color: selected ? colors.accent : colors.border,
            ),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                width: 4,
                height: 4,
                decoration: BoxDecoration(
                  color: led,
                  shape: BoxShape.circle,
                ),
              ),
              const SizedBox(width: 6),
              Text(
                label,
                style: ShadowTypography.caption.copyWith(
                  color: colors.textPrimary,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ],
          ),
        ),
      ),
    );

    if (tooltip == null) return pill;
    return Tooltip(message: tooltip!, child: pill);
  }
}
