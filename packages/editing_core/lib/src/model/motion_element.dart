import 'package:meta/meta.dart';

import 'text_layer.dart';
import 'transform_box.dart';
import '../uuid/uuid_v7.dart';

/// Supported types of motion graphics.
enum MotionType {
  kineticTitle,
  lowerThird,
  calloutBadge,
  progressBar,
  socialOverlay,
  countdownTimer,
  stingerTransition;

  String get localizedNameAr {
    switch (this) {
      case MotionType.kineticTitle:
        return 'عنوان حركي (Kinetic Title)';
      case MotionType.lowerThird:
        return 'شريط تعريفي سفلي (Lower Third)';
      case MotionType.calloutBadge:
        return 'تنبيه وشارة توضيحية (Callout)';
      case MotionType.progressBar:
        return 'شريط تقدم متحرك (Progress Bar)';
      case MotionType.socialOverlay:
        return 'تفاعل سوشيال ميديا (Social Overlay)';
      case MotionType.countdownTimer:
        return 'عد تنازلي حركي (Countdown)';
      case MotionType.stingerTransition:
        return 'انتقال حركي ستينجر (Stinger)';
    }
  }

  String get localizedNameEn {
    switch (this) {
      case MotionType.kineticTitle:
        return 'Kinetic Title';
      case MotionType.lowerThird:
        return 'Lower Third';
      case MotionType.calloutBadge:
        return 'Callout Badge';
      case MotionType.progressBar:
        return 'Progress Bar';
      case MotionType.socialOverlay:
        return 'Social Overlay';
      case MotionType.countdownTimer:
        return 'Countdown Timer';
      case MotionType.stingerTransition:
        return 'Stinger Transition';
    }
  }
}

/// In/Out Animation style for motion elements.
enum MotionAnimation {
  fade,
  slideUp,
  slideRight,
  typewriter,
  popBounce,
  glitchScale,
  blurZoom;

  String get localizedNameAr {
    switch (this) {
      case MotionAnimation.fade:
        return 'تلاشي ناعم (Fade)';
      case MotionAnimation.slideUp:
        return 'انزلاق لأعلى (Slide Up)';
      case MotionAnimation.slideRight:
        return 'انزلاق جانبي (Slide Right)';
      case MotionAnimation.typewriter:
        return 'آلة كاتبة (Typewriter)';
      case MotionAnimation.popBounce:
        return 'ارتداد نطاط (Pop & Bounce)';
      case MotionAnimation.glitchScale:
        return 'تشويش حركي (Glitch Scale)';
      case MotionAnimation.blurZoom:
        return 'تكبير مع ضبابية (Blur Zoom)';
    }
  }
}

/// Fully parameterized Motion Graphic element for video editing.
@immutable
class MotionElement {
  final String id;
  final MotionType type;
  final String title;
  final String? subtitle;
  final String? badgeText;
  final String? channelHandle;
  final String fontKey;
  final int fontSizePx;
  final String primaryColorHex;
  final String secondaryColorHex;
  final MotionAnimation animationIn;
  final MotionAnimation animationOut;
  final int startTicks;
  final int durationTicks;
  final TransformBox transform;

  const MotionElement({
    required this.id,
    required this.type,
    required this.title,
    this.subtitle,
    this.badgeText,
    this.channelHandle,
    this.fontKey = 'Cairo-Bold',
    this.fontSizePx = 48,
    this.primaryColorHex = '#FFFFFF',
    this.secondaryColorHex = '#38BDF8',
    this.animationIn = MotionAnimation.slideUp,
    this.animationOut = MotionAnimation.fade,
    required this.startTicks,
    required this.durationTicks,
    this.transform = const TransformBox.identity(),
  });

  /// Converts this motion element into a standard [TextLayer] for rendering and export.
  TextLayer toTextLayer() {
    final layerText =
        subtitle != null && subtitle!.isNotEmpty ? '$title\n$subtitle' : title;

    final inKind = animationIn == MotionAnimation.slideUp ||
            animationIn == MotionAnimation.slideRight
        ? 'slide'
        : 'fade';
    final outKind = animationOut == MotionAnimation.slideUp ||
            animationOut == MotionAnimation.slideRight
        ? 'slide'
        : 'fade';

    return TextLayer(
      id: id,
      text: layerText,
      subtitle: type == MotionType.lowerThird,
      fontKey: fontKey,
      fontSizePx: fontSizePx,
      colorHex: primaryColorHex,
      startTicks: startTicks,
      durationTicks: durationTicks,
      transform: transform,
      animationIn: TextLayerAnimation(
        kind: inKind,
        durationTicks: 400000, // 0.4s default animation
      ),
      animationOut: TextLayerAnimation(
        kind: outKind,
        durationTicks: 300000, // 0.3s default animation
      ),
    );
  }

  MotionElement copyWith({
    String? id,
    MotionType? type,
    String? title,
    String? subtitle,
    String? badgeText,
    String? channelHandle,
    String? fontKey,
    int? fontSizePx,
    String? primaryColorHex,
    String? secondaryColorHex,
    MotionAnimation? animationIn,
    MotionAnimation? animationOut,
    int? startTicks,
    int? durationTicks,
    TransformBox? transform,
  }) {
    return MotionElement(
      id: id ?? this.id,
      type: type ?? this.type,
      title: title ?? this.title,
      subtitle: subtitle ?? this.subtitle,
      badgeText: badgeText ?? this.badgeText,
      channelHandle: channelHandle ?? this.channelHandle,
      fontKey: fontKey ?? this.fontKey,
      fontSizePx: fontSizePx ?? this.fontSizePx,
      primaryColorHex: primaryColorHex ?? this.primaryColorHex,
      secondaryColorHex: secondaryColorHex ?? this.secondaryColorHex,
      animationIn: animationIn ?? this.animationIn,
      animationOut: animationOut ?? this.animationOut,
      startTicks: startTicks ?? this.startTicks,
      durationTicks: durationTicks ?? this.durationTicks,
      transform: transform ?? this.transform,
    );
  }

  Map<String, Object?> toJson() => {
        'id': id,
        'type': type.name,
        'title': title,
        if (subtitle != null) 'subtitle': subtitle,
        if (badgeText != null) 'badge_text': badgeText,
        if (channelHandle != null) 'channel_handle': channelHandle,
        'font_key': fontKey,
        'font_size_px': fontSizePx,
        'primary_color': primaryColorHex,
        'secondary_color': secondaryColorHex,
        'animation_in': animationIn.name,
        'animation_out': animationOut.name,
        'start_ticks': startTicks,
        'duration_ticks': durationTicks,
      };
}

/// Catalog of pre-designed motion graphic presets.
abstract final class BuiltInMotionPresets {
  /// 1. Bold Kinetic Headline Title
  static MotionElement kineticHeadline({
    String? id,
    String title = 'BREAKING REVELATION',
    String? subtitle = 'EVERYTHING YOU NEED TO KNOW',
    int startTicks = 0,
    int durationTicks = 4000000,
  }) {
    return MotionElement(
      id: id ?? 'motion_${UuidV7.generate()}',
      type: MotionType.kineticTitle,
      title: title,
      subtitle: subtitle,
      fontSizePx: 56,
      primaryColorHex: '#FFFFFF',
      secondaryColorHex: '#F59E0B',
      animationIn: MotionAnimation.popBounce,
      animationOut: MotionAnimation.fade,
      startTicks: startTicks,
      durationTicks: durationTicks,
      transform: const TransformBox(
        xPx: 0,
        yPx: -150,
        scaleXPpm: 1000000,
        scaleYPpm: 1000000,
      ),
    );
  }

  /// 2. Clean Modern Lower Third (Presenter Name & Title)
  static MotionElement modernLowerThird({
    String? id,
    String name = 'Ahmed Al-Mansoor',
    String title = 'Lead Film Director & Editor',
    int startTicks = 1000000,
    int durationTicks = 5000000,
  }) {
    return MotionElement(
      id: id ?? 'motion_${UuidV7.generate()}',
      type: MotionType.lowerThird,
      title: name,
      subtitle: title,
      fontSizePx: 32,
      primaryColorHex: '#38BDF8',
      secondaryColorHex: '#E2E8F0',
      animationIn: MotionAnimation.slideRight,
      animationOut: MotionAnimation.fade,
      startTicks: startTicks,
      durationTicks: durationTicks,
      transform: const TransformBox(
        xPx: -220,
        yPx: 340,
        scaleXPpm: 1000000,
        scaleYPpm: 1000000,
      ),
    );
  }

  /// 3. Broadcast Lower Third Bar
  static MotionElement broadcastLowerThird({
    String? id,
    String headline = 'LIVE SPECIAL REPORT',
    String subline = 'GLOBAL CINEMA & AI INNOVATION SUMMIT',
    int startTicks = 0,
    int durationTicks = 6000000,
  }) {
    return MotionElement(
      id: id ?? 'motion_${UuidV7.generate()}',
      type: MotionType.lowerThird,
      title: headline,
      subtitle: subline,
      fontSizePx: 30,
      primaryColorHex: '#EF4444',
      secondaryColorHex: '#FFFFFF',
      animationIn: MotionAnimation.slideUp,
      animationOut: MotionAnimation.slideUp,
      startTicks: startTicks,
      durationTicks: durationTicks,
      transform: const TransformBox(
        xPx: 0,
        yPx: 380,
        scaleXPpm: 1000000,
        scaleYPpm: 1000000,
      ),
    );
  }

  /// 4. Animated Feature Callout Badge
  static MotionElement calloutBadge({
    String? id,
    String badge = '⚡ NEW FEATURE',
    String detail = 'Real-time 4K Neural Ingestion',
    int startTicks = 2000000,
    int durationTicks = 4000000,
  }) {
    return MotionElement(
      id: id ?? 'motion_${UuidV7.generate()}',
      type: MotionType.calloutBadge,
      title: badge,
      subtitle: detail,
      fontSizePx: 28,
      primaryColorHex: '#10B981',
      secondaryColorHex: '#D1FAE5',
      animationIn: MotionAnimation.popBounce,
      animationOut: MotionAnimation.fade,
      startTicks: startTicks,
      durationTicks: durationTicks,
      transform: const TransformBox(
        xPx: 250,
        yPx: -200,
        scaleXPpm: 1000000,
        scaleYPpm: 1000000,
      ),
    );
  }

  /// 5. YouTube Subscribe & Notification Bell Overlay
  static MotionElement youtubeSubscribe({
    String? id,
    String channelName = 'Shadow Studio Tech',
    int startTicks = 10000000,
    int durationTicks = 4500000,
  }) {
    return MotionElement(
      id: id ?? 'motion_${UuidV7.generate()}',
      type: MotionType.socialOverlay,
      title: '🔴 SUBSCRIBE • $channelName',
      subtitle: '🔔 Turn on All Notifications',
      channelHandle: '@ShadowStudio',
      fontSizePx: 34,
      primaryColorHex: '#EF4444',
      secondaryColorHex: '#FFFFFF',
      animationIn: MotionAnimation.slideUp,
      animationOut: MotionAnimation.fade,
      startTicks: startTicks,
      durationTicks: durationTicks,
      transform: const TransformBox(
        xPx: 0,
        yPx: 320,
        scaleXPpm: 1000000,
        scaleYPpm: 1000000,
      ),
    );
  }

  /// 6. Instagram / TikTok Follow Badge
  static MotionElement socialFollow({
    String? id,
    String handle = '@shadow_studio_ai',
    int startTicks = 5000000,
    int durationTicks = 4000000,
  }) {
    return MotionElement(
      id: id ?? 'motion_${UuidV7.generate()}',
      type: MotionType.socialOverlay,
      title: 'FOLLOW FOR DAILY EDITS',
      subtitle: handle,
      fontSizePx: 32,
      primaryColorHex: '#EC4899',
      secondaryColorHex: '#FDF2F8',
      animationIn: MotionAnimation.popBounce,
      animationOut: MotionAnimation.fade,
      startTicks: startTicks,
      durationTicks: durationTicks,
      transform: const TransformBox(
        xPx: 0,
        yPx: 300,
        scaleXPpm: 1000000,
        scaleYPpm: 1000000,
      ),
    );
  }

  /// 7. 3-2-1 Countdown Timer
  static MotionElement countdownTimer({
    String? id,
    int startTicks = 0,
    int durationTicks = 3000000,
  }) {
    return MotionElement(
      id: id ?? 'motion_${UuidV7.generate()}',
      type: MotionType.countdownTimer,
      title: '3 • 2 • 1',
      subtitle: 'ACTION',
      fontSizePx: 72,
      primaryColorHex: '#FACC15',
      secondaryColorHex: '#FFFFFF',
      animationIn: MotionAnimation.glitchScale,
      animationOut: MotionAnimation.fade,
      startTicks: startTicks,
      durationTicks: durationTicks,
      transform: const TransformBox(
        xPx: 0,
        yPx: 0,
        scaleXPpm: 1000000,
        scaleYPpm: 1000000,
      ),
    );
  }

  /// All motion preset factory functions.
  static List<MotionElement> get allPresets => [
        kineticHeadline(),
        modernLowerThird(),
        broadcastLowerThird(),
        calloutBadge(),
        youtubeSubscribe(),
        socialFollow(),
        countdownTimer(),
      ];
}
