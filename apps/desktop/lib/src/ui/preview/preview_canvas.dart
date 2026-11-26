import 'dart:io';

import 'package:editing_core/editing_core.dart' hide TextAlign;
import 'package:flutter/material.dart';
import 'package:media_core/media_core.dart';

import '../../controller/editor_controller.dart';
import '../../preview/preview_frame_service.dart';
import '../../theme/shadow_colors.dart';
import '../../theme/shadow_typography.dart';
import '../../utils/timecode_formatter.dart';

/// 16:9 Viewport Canvas for video preview and safe area overlays.
///
/// Renders the decoded frame at the playhead when a [PreviewFrameService] is
/// supplied, and falls back to the cached thumbnail (or a clip label) while the
/// frame is decoding or when the media cannot be decoded.
class PreviewCanvas extends StatefulWidget {
  final EditorController controller;
  final PreviewFrameService? frameService;

  const PreviewCanvas({
    super.key,
    required this.controller,
    this.frameService,
  });

  @override
  State<PreviewCanvas> createState() => _PreviewCanvasState();
}

class _PreviewCanvasState extends State<PreviewCanvas> {
  Widget? _frame;
  String? _frameKey;
  String? _pendingKey;
  int _requestSeq = 0;

  @override
  void initState() {
    super.initState();
    widget.controller.addListener(_onControllerChanged);
    _syncFrame();
  }

  @override
  void didUpdateWidget(covariant PreviewCanvas oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.controller != widget.controller) {
      oldWidget.controller.removeListener(_onControllerChanged);
      widget.controller.addListener(_onControllerChanged);
    }
    if (oldWidget.frameService != widget.frameService) {
      _frame = null;
      _frameKey = null;
    }
    _syncFrame();
  }

  @override
  void dispose() {
    widget.controller.removeListener(_onControllerChanged);
    super.dispose();
  }

  void _onControllerChanged() {
    _syncFrame();
    if (mounted) setState(() {});
  }

  /// Resolves the active clip/asset and asks the frame service for its frame.
  void _syncFrame() {
    final service = widget.frameService;
    if (service == null) return;

    final target = _resolveActiveTarget();
    if (target == null || target.sourcePath == null) return;

    final key = PreviewFrameService.keyFor(
      sourcePath: target.sourcePath!,
      sourceTick: target.sourceTick,
    );
    if (key == _frameKey || key == _pendingKey) return;

    _pendingKey = key;
    final seq = ++_requestSeq;
    service
        .frameFor(sourcePath: target.sourcePath!, sourceTick: target.sourceTick)
        .then((image) {
      if (!mounted || seq != _requestSeq) return;
      _pendingKey = null;
      if (image == null) return;
      setState(() {
        _frame = RawImage(
          image: image,
          fit: BoxFit.contain,
          filterQuality: FilterQuality.medium,
        );
        _frameKey = key;
      });
    });
  }

  _ActiveTarget? _resolveActiveTarget() {
    final document = widget.controller.document;
    final playhead = widget.controller.playheadTicks;
    final timebase = document.timebase;
    final frameTicks = (1000000 * timebase.fpsDen) ~/ timebase.fpsNum;

    for (final track in document.tracks) {
      if (track.kind != TrackKind.video) continue;
      for (final clip in track.clips) {
        if (playhead < clip.timelineStartTicks ||
            playhead >= clip.timelineEndTicks) {
          continue;
        }
        final assetId = clip.assetId;
        final asset = assetId == null
            ? null
            : widget.controller.mediaLibrary.registry.getById(assetId);
        if (asset == null) continue;
        if (asset.kind != MediaKind.video && asset.kind != MediaKind.image) {
          continue;
        }
        final offset = playhead - clip.timelineStartTicks;
        var sourceTick =
            clip.sourceInTicks + (offset * clip.speedNum) ~/ clip.speedDen;
        if (frameTicks > 0) {
          sourceTick -= sourceTick % frameTicks;
        }
        return _ActiveTarget(
          label: clip.label ?? clip.id,
          trackKind: track.kind.name,
          asset: asset,
          sourcePath: asset.proxyPath ?? asset.sourcePath,
          sourceTick: sourceTick,
        );
      }
    }
    return null;
  }

  Widget _clipLabel(String label, String trackKind, ShadowColors colors) =>
      Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(
            trackKind == 'video'
                ? Icons.movie_outlined
                : trackKind == 'audio'
                    ? Icons.graphic_eq
                    : Icons.title,
            size: 48,
            color: colors.accent,
          ),
          const SizedBox(height: 12),
          Text(
            label,
            style: ShadowTypography.title
                .copyWith(color: Colors.white, fontSize: 16),
          ),
          const SizedBox(height: 4),
          Text(
            'Track: $trackKind',
            style:
                ShadowTypography.caption.copyWith(color: colors.textSecondary),
          ),
        ],
      );

  @override
  Widget build(BuildContext context) {
    final colors = ShadowColors.of(context);
    final target = _resolveActiveTarget();
    final activeLabel = target?.label;
    final activeTrackKind = target?.trackKind ?? 'video';
    final activeAsset = target?.asset;

    final docProfile = widget.controller.document.profile;
    final canvasAspectRatio = (docProfile.width > 0 && docProfile.height > 0)
        ? (docProfile.width / docProfile.height)
        : (16.0 / 9.0);

    return Container(
      color: colors.surface0,
      child: Center(
        child: AspectRatio(
          aspectRatio: canvasAspectRatio,
          child: Container(
            decoration: BoxDecoration(
              color: Colors.black,
              border: Border.all(color: colors.border),
            ),
            child: Stack(
              children: [
                // Decoded frame, then thumbnail, then a label.
                Center(
                  child: activeLabel != null
                      ? _buildActivePreview(
                          activeLabel, activeTrackKind, activeAsset, colors)
                      : Text(
                          'No Media at Current Time',
                          style: ShadowTypography.body
                              .copyWith(color: colors.textMuted),
                        ),
                ),

                // Safe Areas Overlay (Spec S2)
                if (widget.controller.showSafeArea)
                  CustomPaint(
                    size: Size.infinite,
                    painter: _SafeAreaPainter(
                        borderColor: colors.border.withValues(alpha: 0.4)),
                  ),

                // Active Text & Motion Graphic Overlays at current playhead
                ..._buildActiveTextLayers(colors),

                // Timecode Overlay in Bottom Right
                Positioned(
                  bottom: 12,
                  right: 12,
                  child: Container(
                    padding:
                        const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                    decoration: BoxDecoration(
                      color: Colors.black.withValues(alpha: 0.7),
                      borderRadius: BorderRadius.circular(4),
                      // Keep the overlay readable over bright frames.
                      border: Border.all(
                        color: Colors.white.withValues(alpha: 0.12),
                      ),
                    ),
                    child: Text(
                      TimecodeFormatter.format(widget.controller.playheadTicks),
                      style: ShadowTypography.numeric
                          .copyWith(color: Colors.white, fontSize: 13),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  List<Widget> _buildActiveTextLayers(ShadowColors colors) {
    final playhead = widget.controller.playheadTicks;
    final widgets = <Widget>[];

    for (final track in widget.controller.document.tracks) {
      if (track.kind != TrackKind.overlay) continue;
      for (final layer in track.textLayers) {
        if (playhead >= layer.startTicks && playhead <= layer.endTicks) {
          final isSubtitle = layer.subtitle;
          final isLowerThird = layer.transform.yPx > 200;

          widgets.add(
            Positioned(
              left: 20,
              right: 20,
              bottom: isSubtitle ? 28 : (isLowerThird ? 48 : null),
              child: Center(
                child: Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
                  decoration: BoxDecoration(
                    color: Colors.black
                        .withValues(alpha: isSubtitle ? 0.75 : 0.85),
                    borderRadius: BorderRadius.circular(6),
                    border: isSubtitle
                        ? null
                        : Border.all(
                            color: colors.accent.withValues(alpha: 0.8),
                            width: 1.5,
                          ),
                  ),
                  child: Text(
                    layer.text ?? '',
                    textAlign: TextAlign.center,
                    style: ShadowTypography.title.copyWith(
                      color: isSubtitle ? Colors.white : colors.accent,
                      fontSize: isSubtitle
                          ? 14
                          : ((layer.fontSizePx ?? 44) / 2.5).clamp(14, 28),
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                ),
              ),
            ),
          );
        }
      }
    }
    return widgets;
  }

  Widget _buildActivePreview(
    String label,
    String trackKind,
    ImportedMediaAsset? asset,
    ShadowColors colors,
  ) {
    final frame = _frame;
    if (frame != null) return frame;

    final thumbnailPath = asset?.thumbnailPath;
    if (trackKind == 'video' &&
        thumbnailPath != null &&
        File(thumbnailPath).existsSync()) {
      return Image.file(
        File(thumbnailPath),
        fit: BoxFit.contain,
        errorBuilder: (_, __, ___) => _clipLabel(label, trackKind, colors),
      );
    }
    return _clipLabel(label, trackKind, colors);
  }
}

class _ActiveTarget {
  final String label;
  final String trackKind;
  final ImportedMediaAsset asset;
  final String? sourcePath;
  final int sourceTick;

  const _ActiveTarget({
    required this.label,
    required this.trackKind,
    required this.asset,
    required this.sourcePath,
    required this.sourceTick,
  });
}

class _SafeAreaPainter extends CustomPainter {
  final Color borderColor;

  _SafeAreaPainter({required this.borderColor});

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = borderColor
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.0;

    // Action Safe: 90% (5% margin)
    final actionSafe = Rect.fromLTWH(
      size.width * 0.05,
      size.height * 0.05,
      size.width * 0.90,
      size.height * 0.90,
    );
    canvas.drawRect(actionSafe, paint);

    // Title Safe: 80% (10% margin)
    final titleSafe = Rect.fromLTWH(
      size.width * 0.10,
      size.height * 0.10,
      size.width * 0.80,
      size.height * 0.80,
    );
    canvas.drawRect(titleSafe, paint);
  }

  @override
  bool shouldRepaint(covariant _SafeAreaPainter oldDelegate) =>
      oldDelegate.borderColor != borderColor;
}
