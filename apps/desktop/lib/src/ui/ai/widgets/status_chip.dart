import 'package:flutter/material.dart';

import '../../../theme/shadow_colors.dart';
import '../../../theme/shadow_typography.dart';

/// Connection / task state shown by [AiStatusChip].
enum AiStatus {
  connected,
  active,
  queued,
  standby,
  error,
  offline,
}

/// Coloured status chip with icon + label (AI-STUDIO-UI-PLAN P4.0.2).
///
/// Colour is never the only signal (SS-UX-001 §12): each state pairs a
/// colour with a distinct icon and a text label.
class AiStatusChip extends StatelessWidget {
  final AiStatus status;
  final String? labelOverride;

  const AiStatusChip({
    super.key,
    required this.status,
    this.labelOverride,
  });

  /// Resolves [status] to (colour, icon, Arabic label).
  ///
  /// Public so tests can assert every state resolves to a complete triple
  /// (colour alone is never the signal — SS-UX-001 §12).
  static (Color, IconData, String) resolve(
    ShadowColors colors,
    AiStatus status,
  ) {
    switch (status) {
      case AiStatus.connected:
        return (colors.success, Icons.check_circle, 'متصل');
      case AiStatus.active:
        return (colors.accent, Icons.bolt, 'نشط');
      case AiStatus.queued:
        return (colors.warning, Icons.schedule, 'في الطابور');
      case AiStatus.standby:
        return (colors.textMuted, Icons.pause_circle, 'استعداد');
      case AiStatus.error:
        return (colors.danger, Icons.error, 'خطأ');
      case AiStatus.offline:
        return (colors.textMuted, Icons.circle_outlined, 'غير متصل');
    }
  }

  @override
  Widget build(BuildContext context) {
    final colors = ShadowColors.of(context);
    final (color, icon, label) = resolve(colors, status);
    final text = labelOverride ?? label;

    return Container(
      constraints: const BoxConstraints(minHeight: 32),
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(4),
        border: Border.all(color: color.withValues(alpha: 0.5)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 12, color: color),
          const SizedBox(width: 4),
          Text(
            text,
            style: ShadowTypography.caption.copyWith(
              color: colors.textPrimary,
              fontWeight: FontWeight.w600,
            ),
          ),
        ],
      ),
    );
  }
}
