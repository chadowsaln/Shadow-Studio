import 'dart:math' as math;

import 'package:editing_core/editing_core.dart' as core;
import 'package:flutter/material.dart';
import 'package:media_core/media_core.dart';

import '../../controller/editor_controller.dart';
import '../../theme/shadow_colors.dart';
import '../../theme/shadow_typography.dart';
import '../../utils/timecode_formatter.dart';

/// Active pointer gesture on a clip.
enum _ClipGesture { none, move, trimStart, trimEnd }

/// Interactive clip rectangle rendered within a track lane.
///
/// Select mode supports dragging the body to move the clip and dragging either
/// edge to trim it. Edits are previewed locally while the pointer moves and are
/// only committed to the document on release, so failed transactions never
/// leave the timeline in a half-applied state.
class ClipWidget extends StatefulWidget {
  final core.Clip clip;
  final core.Track track;
  final EditorController controller;
  final double height;

  const ClipWidget({
    super.key,
    required this.clip,
    required this.track,
    required this.controller,
    this.height = 40.0,
  });

  @override
  State<ClipWidget> createState() => _ClipWidgetState();
}

class _ClipWidgetState extends State<ClipWidget> {
  static const double _handleWidth = 12;
  static const double _minWidth = 16;
  static const int _snapDistancePixels = 7;

  _ClipGesture _gesture = _ClipGesture.none;
  double _dragDx = 0;
  bool _hovering = false;

  core.Clip get _clip => widget.clip;
  EditorController get _controller => widget.controller;
  double get _pps => _controller.pixelsPerSecond;

  int _ticksFor(double dx) => (dx / _pps * 1000000).round();

  double get _baseLeft => _clip.timelineStartTicks / 1000000.0 * _pps;

  double get _baseWidth => (_clip.durationTicks / 1000000.0 * _pps)
      .clamp(_minWidth, 50000.0)
      .toDouble();

  /// Drag delta for a head trim, clamped so the clip keeps a minimum width.
  double get _trimStartDx {
    final maxDx = _baseWidth - _minWidth;
    final minDx = -_baseLeft;
    return _dragDx.clamp(minDx, maxDx).toDouble();
  }

  double get _previewLeft {
    switch (_gesture) {
      case _ClipGesture.move:
        return math.max(0.0, _baseLeft + _dragDx);
      case _ClipGesture.trimStart:
        return math.max(0.0, _baseLeft + _trimStartDx);
      case _ClipGesture.trimEnd:
      case _ClipGesture.none:
        return _baseLeft;
    }
  }

  double get _previewWidth {
    switch (_gesture) {
      case _ClipGesture.move:
      case _ClipGesture.none:
        return _baseWidth;
      case _ClipGesture.trimStart:
        return _baseWidth - _trimStartDx;
      case _ClipGesture.trimEnd:
        return (_baseWidth + _dragDx).clamp(_minWidth, 50000.0).toDouble();
    }
  }

  /// Snaps [ticks] to the playhead, track bounds, or a neighbouring clip edge
  /// when it is within [_snapDistancePixels] of one of them.
  int _snapTicks(int ticks) {
    final threshold = math.max(1, _ticksFor(_snapDistancePixels.toDouble()));
    int? best;
    var bestDistance = threshold + 1;

    void consider(int candidate) {
      final distance = (candidate - ticks).abs();
      if (distance <= threshold && distance < bestDistance) {
        best = candidate;
        bestDistance = distance;
      }
    }

    consider(0);
    consider(_controller.playheadTicks);
    for (final track in _controller.document.tracks) {
      for (final other in track.clips) {
        if (other.id == _clip.id) continue;
        consider(other.timelineStartTicks);
        consider(other.timelineEndTicks);
      }
    }
    return best ?? ticks;
  }

  void _beginGesture(_ClipGesture gesture) {
    setState(() {
      _gesture = gesture;
      _dragDx = 0;
    });
  }

  void _updateGesture(double dx) {
    if (_gesture == _ClipGesture.none) return;
    setState(() => _dragDx += dx);
  }

  Future<void> _endGesture() async {
    final gesture = _gesture;
    if (gesture == _ClipGesture.none) return;

    final dx = _dragDx;
    setState(() {
      _gesture = _ClipGesture.none;
      _dragDx = 0;
    });

    final trackId = widget.track.id;
    final clipId = _clip.id;
    switch (gesture) {
      case _ClipGesture.move:
        final target =
            _snapTicks(math.max(0, _clip.timelineStartTicks + _ticksFor(dx)));
        await _controller.moveClip(
          trackId: trackId,
          clipId: clipId,
          newStartTicks: target,
        );
        break;
      case _ClipGesture.trimStart:
        final target = _snapTicks(_clip.timelineStartTicks + _ticksFor(dx));
        await _controller.trimClipStart(
          trackId: trackId,
          clipId: clipId,
          newStartTicks: target,
        );
        break;
      case _ClipGesture.trimEnd:
        final target = _snapTicks(_clip.timelineEndTicks + _ticksFor(dx));
        await _controller.trimClipEnd(
          trackId: trackId,
          clipId: clipId,
          newEndTicks: target,
        );
        break;
      case _ClipGesture.none:
        break;
    }
  }

  void _cancelGesture() {
    if (_gesture == _ClipGesture.none) return;
    setState(() {
      _gesture = _ClipGesture.none;
      _dragDx = 0;
    });
  }

  void _handleTapDown(TapDownDetails details) {
    if (_controller.toolMode == ToolMode.razor) {
      // Razor tool clicked: compute timeline tick from local tap X.
      final localX = details.localPosition.dx;
      final tapTicks = _clip.timelineStartTicks + _ticksFor(localX);
      _controller.seek(tapTicks);
      _controller.splitClipAtPlayhead(widget.track.id, _clip.id);
    } else {
      _controller.selectClip(_clip.id, trackId: widget.track.id);
    }
  }

  IconData get _kindIcon {
    switch (_clip.kind) {
      case core.ClipKind.audio:
        return Icons.graphic_eq;
      case core.ClipKind.image:
        return Icons.image_outlined;
      case core.ClipKind.color:
        return Icons.palette_outlined;
      case core.ClipKind.adjustment:
        return Icons.tune;
      case core.ClipKind.video:
        return Icons.movie_outlined;
    }
  }

  /// Drag readout shown inside the clip while an edit is in flight.
  ({String label, String value})? get _dragReadout {
    if (_gesture == _ClipGesture.none) return null;
    switch (_gesture) {
      case _ClipGesture.move:
        final start =
            math.max(0, _clip.timelineStartTicks + _ticksFor(_dragDx));
        return (label: 'Start', value: TimecodeFormatter.format(start));
      case _ClipGesture.trimStart:
        final start =
            math.max(0, _clip.timelineStartTicks + _ticksFor(_trimStartDx));
        return (label: 'In', value: TimecodeFormatter.format(start));
      case _ClipGesture.trimEnd:
        final end = math.max(
          _clip.timelineStartTicks,
          _clip.timelineEndTicks + _ticksFor(_dragDx),
        );
        return (label: 'Out', value: TimecodeFormatter.format(end));
      case _ClipGesture.none:
        return null;
    }
  }

  @override
  Widget build(BuildContext context) {
    final colors = ShadowColors.of(context);
    final isSelected = _controller.selectedClipId == _clip.id;
    final isRazor = _controller.toolMode == ToolMode.razor;
    final canDrag = !isRazor;

    final isVideo = widget.track.kind == core.TrackKind.video;
    final isAudio = widget.track.kind == core.TrackKind.audio;
    final baseColor = isVideo
        ? colors.trackVideo
        : isAudio
            ? colors.trackAudio
            : colors.trackOverlay;
    final stripeColor = isVideo
        ? colors.selection
        : isAudio
            ? colors.success
            : colors.accent;

    final showHandles = canDrag && (_hovering || isSelected);
    final readout = _dragReadout;
    final isDragging = _gesture != _ClipGesture.none;

    final asset = _clip.assetId != null
        ? _controller.mediaLibrary.registry.getById(_clip.assetId!)
        : null;
    final waveform = asset?.waveformData;

    return Positioned(
      left: _previewLeft,
      top: 4,
      width: _previewWidth,
      height: widget.height,
      child: MouseRegion(
        cursor: isRazor ? SystemMouseCursors.precise : SystemMouseCursors.move,
        onEnter: (_) => setState(() => _hovering = true),
        onExit: (_) => setState(() => _hovering = false),
        child: Stack(
          clipBehavior: Clip.none,
          children: [
            Positioned.fill(
              child: GestureDetector(
                key: ValueKey('clip-body-${_clip.id}'),
                behavior: HitTestBehavior.opaque,
                onTapDown: _handleTapDown,
                onHorizontalDragStart: canDrag
                    ? (_) {
                        _controller.selectClip(_clip.id,
                            trackId: widget.track.id);
                        _beginGesture(_ClipGesture.move);
                      }
                    : null,
                onHorizontalDragUpdate: canDrag
                    ? (details) => _updateGesture(details.delta.dx)
                    : null,
                onHorizontalDragEnd: canDrag ? (_) => _endGesture() : null,
                onHorizontalDragCancel: canDrag ? _cancelGesture : null,
                child: AnimatedContainer(
                  duration: const Duration(milliseconds: 120),
                  curve: Curves.easeOut,
                  decoration: BoxDecoration(
                    gradient: LinearGradient(
                      begin: Alignment.topLeft,
                      end: Alignment.bottomRight,
                      colors: [
                        Color.lerp(baseColor, Colors.white, 0.06)!,
                        baseColor.withValues(alpha: 0.82),
                      ],
                    ),
                    borderRadius: BorderRadius.circular(6),
                    border: Border.all(
                      color: isSelected
                          ? colors.selection
                          : _hovering
                              ? stripeColor.withValues(alpha: 0.75)
                              : colors.border.withValues(alpha: 0.9),
                      width: isSelected ? 2 : 1,
                    ),
                    boxShadow: isSelected
                        ? [
                            BoxShadow(
                              color: colors.selection.withValues(alpha: 0.25),
                              blurRadius: 10,
                              spreadRadius: 1,
                            ),
                          ]
                        : null,
                  ),
                  child: ClipRRect(
                    borderRadius: BorderRadius.circular(5),
                    child: Stack(
                      children: [
                        // Accent stripe identifying the track kind.
                        Positioned(
                          left: 0,
                          right: 0,
                          top: 0,
                          child: Container(
                            height: 2,
                            color: stripeColor.withValues(alpha: 0.85),
                          ),
                        ),
                        // Background audio waveform display if asset has waveform data
                        if (waveform != null && waveform.peaks.isNotEmpty)
                          Positioned.fill(
                            child: CustomPaint(
                              painter: _WaveformPainter(
                                waveform: waveform,
                                sourceInTicks: _clip.sourceInTicks,
                                durationTicks: _clip.durationTicks,
                                color: stripeColor.withValues(alpha: 0.35),
                              ),
                            ),
                          ),
                        Padding(
                          padding: const EdgeInsets.fromLTRB(14, 6, 10, 4),
                          child: Row(
                            children: [
                              Icon(_kindIcon, size: 12, color: stripeColor),
                              const SizedBox(width: 6),
                              Expanded(
                                child: Column(
                                  mainAxisSize: MainAxisSize.min,
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  mainAxisAlignment: MainAxisAlignment.center,
                                  children: [
                                    Text(
                                      _clip.label ?? _clip.id,
                                      style: ShadowTypography.body.copyWith(
                                        color: colors.textPrimary,
                                        fontSize: 11,
                                        height: 1.05,
                                        fontWeight: FontWeight.w600,
                                      ),
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                    ),
                                    Text(
                                      TimecodeFormatter.format(
                                          _clip.durationTicks),
                                      style: ShadowTypography.numeric.copyWith(
                                        color: colors.textSecondary,
                                        fontSize: 9,
                                        height: 1.05,
                                      ),
                                      maxLines: 1,
                                    ),
                                  ],
                                ),
                              ),
                              if (readout != null) ...[
                                const SizedBox(width: 6),
                                _DragReadout(
                                  label: readout.label,
                                  value: readout.value,
                                  colors: colors,
                                ),
                              ],
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),

            // Trim handles sit above the body so they win the gesture arena.
            if (showHandles) ...[
              _buildTrimHandle(
                isStart: true,
                colors: colors,
                stripeColor: stripeColor,
              ),
              _buildTrimHandle(
                isStart: false,
                colors: colors,
                stripeColor: stripeColor,
              ),
            ],

            // Subtle lift while dragging so the clip reads as "in the hand".
            if (isDragging)
              Positioned.fill(
                child: IgnorePointer(
                  child: DecoratedBox(
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(6),
                      border: Border.all(
                        color: stripeColor.withValues(alpha: 0.55),
                      ),
                    ),
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }

  Widget _buildTrimHandle({
    required bool isStart,
    required ShadowColors colors,
    required Color stripeColor,
  }) {
    final gesture = isStart ? _ClipGesture.trimStart : _ClipGesture.trimEnd;
    final isActive = _gesture == gesture;

    return Positioned(
      left: isStart ? 0 : null,
      right: isStart ? null : 0,
      top: 0,
      bottom: 0,
      width: _handleWidth,
      child: MouseRegion(
        cursor: SystemMouseCursors.resizeLeftRight,
        child: GestureDetector(
          key: ValueKey(
            'clip-trim-${isStart ? 'start' : 'end'}-${_clip.id}',
          ),
          behavior: HitTestBehavior.opaque,
          onTapDown: _handleTapDown,
          onHorizontalDragStart: (_) {
            _controller.selectClip(_clip.id, trackId: widget.track.id);
            _beginGesture(gesture);
          },
          onHorizontalDragUpdate: (details) => _updateGesture(details.delta.dx),
          onHorizontalDragEnd: (_) => _endGesture(),
          onHorizontalDragCancel: _cancelGesture,
          child: Center(
            child: AnimatedContainer(
              duration: const Duration(milliseconds: 120),
              width: isActive ? 6 : 4,
              height: isActive ? 24 : 18,
              decoration: BoxDecoration(
                color: isActive
                    ? stripeColor
                    : colors.textSecondary.withValues(alpha: 0.55),
                borderRadius: BorderRadius.circular(3),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Live numeric readout shown while a clip is being moved or trimmed.
class _DragReadout extends StatelessWidget {
  const _DragReadout({
    required this.label,
    required this.value,
    required this.colors,
  });

  final String label;
  final String value;
  final ShadowColors colors;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 2),
      decoration: BoxDecoration(
        color: colors.surface0.withValues(alpha: 0.92),
        borderRadius: BorderRadius.circular(3),
        border: Border.all(color: colors.border),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            '$label ',
            style: ShadowTypography.caption.copyWith(
              color: colors.textMuted,
              fontSize: 9,
            ),
          ),
          Text(
            value,
            style: ShadowTypography.numeric.copyWith(
              color: colors.textPrimary,
              fontSize: 9,
              fontWeight: FontWeight.w600,
            ),
          ),
        ],
      ),
    );
  }
}

class _WaveformPainter extends CustomPainter {
  final WaveformData waveform;
  final int sourceInTicks;
  final int durationTicks;
  final Color color;

  const _WaveformPainter({
    required this.waveform,
    required this.sourceInTicks,
    required this.durationTicks,
    required this.color,
  });

  @override
  void paint(Canvas canvas, Size size) {
    if (waveform.peaks.isEmpty || size.width <= 0 || size.height <= 0) return;
    final paint = Paint()
      ..color = color
      ..strokeWidth = 1.5
      ..strokeCap = StrokeCap.round;

    final startSec = sourceInTicks / 1000000.0;
    final durSec = durationTicks / 1000000.0;
    final startIdx = (startSec * waveform.samplesPerSecond).round();
    final count = (durSec * waveform.samplesPerSecond).round();
    if (count <= 0) return;

    final midY = size.height / 2;
    final maxAmp = size.height * 0.42;
    final stepX = size.width / count;

    for (int i = 0; i < count; i++) {
      final sampleIdx = startIdx + i;
      if (sampleIdx < 0 || sampleIdx >= waveform.peaks.length) continue;
      final peak = waveform.peaks[sampleIdx].clamp(0.0, 1.0);
      if (peak < 0.02) continue;
      final x = i * stepX;
      final amp = peak * maxAmp;
      canvas.drawLine(
        Offset(x, midY - amp),
        Offset(x, midY + amp),
        paint,
      );
    }
  }

  @override
  bool shouldRepaint(covariant _WaveformPainter oldDelegate) =>
      oldDelegate.sourceInTicks != sourceInTicks ||
      oldDelegate.durationTicks != durationTicks ||
      oldDelegate.color != color ||
      oldDelegate.waveform != waveform;
}
