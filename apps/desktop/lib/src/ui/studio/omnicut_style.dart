import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../theme/shadow_colors.dart';
import '../../theme/shadow_typography.dart';

/// OmniCut design-language primitives shared by the AI Studio screens.
///
/// Direct translation of the Stitch "Obsidian Kinetic" system onto Shadow
/// tokens (AI-STUDIO-UI-PLAN §2.3): Stitch generative violet →
/// [ShadowColors.accent], ready emerald → success, cyan → aiTimeline.
/// Never use raw Stitch hex values here.
/// Near-black canvas with the signature corner glows (accent top-leading,
/// aiTimeline top-trailing). In light mode the glows are muted.
class OmniCutBackdrop extends StatelessWidget {
  final Widget child;

  const OmniCutBackdrop({super.key, required this.child});

  @override
  Widget build(BuildContext context) {
    final colors = ShadowColors.of(context);
    final bright = Theme.of(context).brightness == Brightness.dark;
    final glowAlpha = bright ? 0.14 : 0.06;

    Widget glow(Color color, Alignment alignment) {
      return Align(
        alignment: alignment,
        child: Container(
          width: 520,
          height: 320,
          decoration: BoxDecoration(
            gradient: RadialGradient(
              colors: [
                color.withValues(alpha: glowAlpha),
                color.withValues(alpha: 0.0),
              ],
            ),
          ),
        ),
      );
    }

    return Container(
      color: colors.surface0,
      child: Stack(
        children: [
          glow(colors.playhead, Alignment.topRight),
          glow(omniEmber(colors), Alignment.topLeft),
          Positioned.fill(child: child),
        ],
      ),
    );
  }
}

/// v1.2.1 — user-directed black-red theme: the brand red resolves to the
/// playhead token (the editor's canonical red) and deep ember derives from
/// it, so no raw hex is introduced here.
Color omniRed(ShadowColors colors) => colors.playhead;

/// Deep ember — brand red pulled toward black (backdrop glows, badge ends).
Color omniEmber(ShadowColors colors) =>
    Color.lerp(colors.playhead, Colors.black, 0.62)!;

/// Signature CTA gradient: black ember rising into brand red
/// (v1.2.1 black-red theme).
LinearGradient omniGradient(ShadowColors colors) {
  return LinearGradient(
    begin: Alignment.topLeft,
    end: Alignment.bottomRight,
    colors: [
      Color.lerp(colors.playhead, Colors.black, 0.78)!,
      colors.playhead,
    ],
  );
}

/// Gradient fill for logo marks / badges (brand red → deep ember).
LinearGradient omniBadgeGradient(ShadowColors colors) {
  return LinearGradient(
    begin: Alignment.topRight,
    end: Alignment.bottomLeft,
    colors: [colors.playhead, omniEmber(colors)],
  );
}

/// Primary gradient action button.
class OmniGradientButton extends StatelessWidget {
  final String label;
  final String? labelEn;
  final IconData? icon;
  final VoidCallback? onPressed;
  final double minHeight;

  /// Solid fill override (e.g. [ShadowColors.aiTimeline] for the teal
  /// "Run Test" action in the Stitch design). When null, the signature
  /// accent gradient is used.
  final Color? color;

  const OmniGradientButton({
    super.key,
    required this.label,
    this.labelEn,
    this.icon,
    this.onPressed,
    this.minHeight = 38,
    this.color,
  });

  @override
  Widget build(BuildContext context) {
    final colors = ShadowColors.of(context);
    final enabled = onPressed != null;

    return Opacity(
      opacity: enabled ? 1 : 0.45,
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          onTap: onPressed,
          borderRadius: BorderRadius.circular(6),
          child: Container(
            constraints: BoxConstraints(minHeight: minHeight),
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
            decoration: BoxDecoration(
              gradient: color == null ? omniGradient(colors) : null,
              color: color,
              borderRadius: BorderRadius.circular(6),
              border: Border.all(
                color: (color ?? colors.playhead).withValues(alpha: 0.65),
              ),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                if (icon != null) ...[
                  Icon(icon, size: 15, color: colors.onAccent),
                  const SizedBox(width: 6),
                ],
                Flexible(
                  child: Text(
                    label,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: ShadowTypography.body.copyWith(
                      color: colors.onAccent,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
                if (labelEn != null) ...[
                  const SizedBox(width: 6),
                  Text(
                    labelEn!,
                    style: ShadowTypography.numeric.copyWith(
                      fontSize: 10,
                      color: colors.onAccent.withValues(alpha: 0.85),
                    ),
                  ),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Outlined neutral action button in the OmniCut chrome style.
class OmniOutlineButton extends StatelessWidget {
  final String label;
  final IconData? icon;
  final VoidCallback? onPressed;

  const OmniOutlineButton({
    super.key,
    required this.label,
    this.icon,
    this.onPressed,
  });

  @override
  Widget build(BuildContext context) {
    final colors = ShadowColors.of(context);
    return Material(
      color: colors.surface2,
      borderRadius: BorderRadius.circular(6),
      child: InkWell(
        onTap: onPressed,
        borderRadius: BorderRadius.circular(6),
        child: Container(
          constraints: const BoxConstraints(minHeight: 36),
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(6),
            border: Border.all(color: colors.border),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (icon != null) ...[
                Icon(icon, size: 14, color: colors.textSecondary),
                const SizedBox(width: 6),
              ],
              Flexible(
                child: Text(
                  label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: ShadowTypography.caption.copyWith(
                    color: colors.textPrimary,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Status dot — never the only signal: pair with text (SS-UX-001 §12).
class OmniDot extends StatelessWidget {
  final Color color;
  final double size;

  const OmniDot({super.key, required this.color, this.size = 7});

  @override
  Widget build(BuildContext context) {
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(color: color, shape: BoxShape.circle),
    );
  }
}

/// Tinted rounded icon box (KPI headers, section icons, suggestion rows).
class OmniIconBox extends StatelessWidget {
  final IconData icon;
  final Color color;
  final double size;

  const OmniIconBox({
    super.key,
    required this.icon,
    required this.color,
    this.size = 34,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.14),
        borderRadius: BorderRadius.circular(6),
        border: Border.all(color: color.withValues(alpha: 0.4)),
      ),
      child: Icon(icon, size: size * 0.5, color: color),
    );
  }
}

/// Uppercase IBM Plex Mono chip for Latin micro-labels
/// ("COMPUTE ENGINE GRID", "Monthly HARD LIMIT", "Cinema Master 16:9").
class OmniMonoChip extends StatelessWidget {
  final String text;
  final Color? color;
  final bool filled;

  const OmniMonoChip({
    super.key,
    required this.text,
    this.color,
    this.filled = false,
  });

  @override
  Widget build(BuildContext context) {
    final colors = ShadowColors.of(context);
    final c = color ?? colors.playhead;
    return Directionality(
      textDirection: TextDirection.ltr,
      child: Container(
        constraints: const BoxConstraints(minHeight: 22),
        padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
        decoration: BoxDecoration(
          color: filled ? c.withValues(alpha: 0.16) : colors.surface2,
          borderRadius: BorderRadius.circular(4),
          border: Border.all(color: c.withValues(alpha: filled ? 0.55 : 0.35)),
        ),
        child: Text(
          text,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: ShadowTypography.numeric.copyWith(
            fontSize: 9.5,
            fontWeight: FontWeight.w600,
            letterSpacing: 0.8,
            color: c,
          ),
        ),
      ),
    );
  }
}

/// Dark inset mono stat box (GPU stats, VRAM/CUDA pairs).
class OmniStatBox extends StatelessWidget {
  final String label;
  final String value;
  final Color? valueColor;

  const OmniStatBox({
    super.key,
    required this.label,
    required this.value,
    this.valueColor,
  });

  @override
  Widget build(BuildContext context) {
    final colors = ShadowColors.of(context);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
      decoration: BoxDecoration(
        color: colors.surface0,
        borderRadius: BorderRadius.circular(6),
        border: Border.all(color: colors.border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            label,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: ShadowTypography.caption.copyWith(
              fontSize: 10,
              color: colors.textMuted,
            ),
          ),
          const SizedBox(height: 2),
          Directionality(
            textDirection: TextDirection.ltr,
            child: Text(
              value,
              style: ShadowTypography.numeric.copyWith(
                fontSize: 12,
                fontWeight: FontWeight.w700,
                color: valueColor ?? colors.textPrimary,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// Masked key row: `KEY: ••••…` with reveal/copy actions.
class OmniKeyField extends StatelessWidget {
  final String prefix;
  final String masked;
  final String? placeholder;
  final VoidCallback? onConnect;

  const OmniKeyField({
    super.key,
    this.prefix = 'KEY:',
    required this.masked,
    this.placeholder,
    this.onConnect,
  });

  @override
  Widget build(BuildContext context) {
    final colors = ShadowColors.of(context);
    return Row(
      children: [
        Expanded(
          child: Container(
            constraints: const BoxConstraints(minHeight: 34),
            padding: const EdgeInsets.symmetric(horizontal: 10),
            decoration: BoxDecoration(
              color: colors.surface0,
              borderRadius: BorderRadius.circular(6),
              border: Border.all(color: colors.border),
            ),
            child: Row(
              children: [
                Text(
                  '$prefix ',
                  style: ShadowTypography.numeric.copyWith(
                    fontSize: 10,
                    color: colors.textMuted,
                  ),
                ),
                Expanded(
                  child: Directionality(
                    textDirection: TextDirection.ltr,
                    child: Text(
                      masked,
                      style: ShadowTypography.numeric.copyWith(
                        fontSize: 11,
                        color: colors.textSecondary,
                      ),
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                ),
                if (placeholder == null) ...[
                  _MiniIconButton(
                    icon: Icons.visibility_outlined,
                    color: colors.textMuted,
                    tooltip: 'إظهار (محاكاة — لا قيمة حقيقية)',
                  ),
                  _MiniIconButton(
                    icon: Icons.copy_outlined,
                    color: colors.textMuted,
                    tooltip: 'نسخ (محاكاة)',
                  ),
                ],
              ],
            ),
          ),
        ),
        if (onConnect != null) ...[
          const SizedBox(width: 8),
          OmniGradientButton(
            label: 'ربط',
            labelEn: '(Connect)',
            icon: Icons.link,
            onPressed: onConnect,
          ),
        ],
      ],
    );
  }
}

class _MiniIconButton extends StatelessWidget {
  final IconData icon;
  final Color color;
  final String tooltip;

  const _MiniIconButton({
    required this.icon,
    required this.color,
    required this.tooltip,
  });

  @override
  Widget build(BuildContext context) {
    return IconButton(
      icon: Icon(icon, size: 14),
      color: color,
      tooltip: tooltip,
      constraints: const BoxConstraints(minWidth: 26, minHeight: 26),
      padding: EdgeInsets.zero,
      onPressed: () {},
    );
  }
}

/// Donut chart for the spend distribution (3 token-coloured segments).
class OmniSpendDonut extends StatelessWidget {
  final List<(Color, double)> segments;
  final String centerValue;
  final String centerLabel;
  final double size;

  const OmniSpendDonut({
    super.key,
    required this.segments,
    required this.centerValue,
    required this.centerLabel,
    this.size = 150,
  });

  @override
  Widget build(BuildContext context) {
    final colors = ShadowColors.of(context);
    return SizedBox(
      width: size,
      height: size,
      child: CustomPaint(
        painter: _DonutPainter(
          segments: segments,
          track: colors.surface2,
          gap: 0.05,
        ),
        child: Center(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Directionality(
                textDirection: TextDirection.ltr,
                child: Text(
                  centerValue,
                  style: ShadowTypography.numeric.copyWith(
                    fontSize: 20,
                    fontWeight: FontWeight.w700,
                    color: colors.textPrimary,
                  ),
                ),
              ),
              Text(
                centerLabel,
                style: ShadowTypography.caption.copyWith(
                  fontSize: 10,
                  color: colors.textSecondary,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _DonutPainter extends CustomPainter {
  final List<(Color, double)> segments;
  final Color track;
  final double gap;

  _DonutPainter({
    required this.segments,
    required this.track,
    required this.gap,
  });

  @override
  void paint(Canvas canvas, Size size) {
    final center = Offset(size.width / 2, size.height / 2);
    final radius = size.width / 2;
    const strokeWidth = 20.0;

    final total = segments.fold<double>(0, (s, e) => s + e.$2);
    if (total <= 0) return;

    final trackPaint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = strokeWidth
      ..color = track;
    canvas.drawCircle(center, radius - strokeWidth / 2, trackPaint);

    final paint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = strokeWidth;
    var start = -math.pi / 2;
    for (final (color, fraction) in segments) {
      final sweep = (fraction / total) * 2 * math.pi - gap;
      paint.color = color;
      canvas.drawArc(
        Rect.fromCircle(center: center, radius: radius - strokeWidth / 2),
        start,
        math.max(sweep, 0.02),
        false,
        paint,
      );
      start += (fraction / total) * 2 * math.pi;
    }
  }

  @override
  bool shouldRepaint(covariant _DonutPainter oldDelegate) =>
      oldDelegate.segments != segments;
}

/// Cinematic preview placeholder: token gradient "still" with REC / LUT /
/// timecode overlay badges (used where Stitch mock stills appear).
class OmniPreviewViewport extends StatelessWidget {
  final List<Color> gradient;
  final String? rec;
  final String? lut;
  final String? timecode;
  final double aspect;
  final BorderRadius? radius;

  const OmniPreviewViewport({
    super.key,
    required this.gradient,
    this.rec,
    this.lut,
    this.timecode,
    this.aspect = 16 / 9,
    this.radius,
  });

  @override
  Widget build(BuildContext context) {
    final colors = ShadowColors.of(context);
    final r = radius ?? BorderRadius.circular(8);

    Widget badge(String text, {Color? bg, Color? fg}) => Directionality(
          textDirection: TextDirection.ltr,
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 3),
            decoration: BoxDecoration(
              color: bg ?? colors.surface0.withValues(alpha: 0.85),
              borderRadius: BorderRadius.circular(4),
              border: Border.all(color: colors.border.withValues(alpha: 0.6)),
            ),
            child: Text(
              text,
              style: ShadowTypography.numeric.copyWith(
                fontSize: 9.5,
                fontWeight: FontWeight.w700,
                color: fg ?? colors.textPrimary,
              ),
            ),
          ),
        );

    return AspectRatio(
      aspectRatio: aspect,
      child: Container(
        decoration: BoxDecoration(
          borderRadius: r,
          gradient: LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: gradient,
          ),
          border: Border.all(color: colors.border),
        ),
        child: ClipRRect(
          borderRadius: r,
          child: Stack(
            children: [
              // Soft inner shading so badges stay legible on the gradient.
              Positioned.fill(
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    gradient: LinearGradient(
                      begin: Alignment.topCenter,
                      end: Alignment.bottomCenter,
                      colors: [
                        Colors.black.withValues(alpha: 0.35),
                        Colors.transparent,
                        Colors.black.withValues(alpha: 0.45),
                      ],
                    ),
                  ),
                ),
              ),
              if (rec != null)
                PositionedDirectional(
                  top: 8,
                  start: 8,
                  child: badge(
                    rec!,
                    bg: Colors.black.withValues(alpha: 0.7),
                    fg: colors.playhead,
                  ),
                ),
              if (lut != null)
                PositionedDirectional(
                  top: 8,
                  end: 8,
                  child: badge(
                    lut!,
                    bg: Colors.black.withValues(alpha: 0.7),
                    fg: colors.textPrimary,
                  ),
                ),
              if (timecode != null)
                PositionedDirectional(
                  bottom: 8,
                  end: 8,
                  child: badge(
                    timecode!,
                    bg: Colors.black.withValues(alpha: 0.8),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}
