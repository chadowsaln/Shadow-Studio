import 'package:meta/meta.dart';

import 'clip.dart';
import 'effect.dart';
import 'param.dart';
import 'project_document.dart';
import 'project_profile.dart';
import 'text_layer.dart';
import 'timebase.dart';
import 'track.dart';
import 'transform_box.dart';
import '../uuid/uuid_v7.dart';

/// Categories of video montage templates.
enum TemplateCategory {
  youtube,
  socialReels,
  cinematic,
  explainer,
  podcast,
  gaming,
  musicVideo,
  corporate;

  String get wireName => name;

  String get localizedNameAr {
    switch (this) {
      case TemplateCategory.youtube:
        return 'يوتيوب ومدونات الفيديو';
      case TemplateCategory.socialReels:
        return 'ريلز وتيك توك عمودي (9:16)';
      case TemplateCategory.cinematic:
        return 'سينمائي ووثائقي';
      case TemplateCategory.explainer:
        return 'عروض موشن ترويجية وشرح';
      case TemplateCategory.podcast:
        return 'بودكاست ومقابلات';
      case TemplateCategory.gaming:
        return 'ألعاب وبثوث حماسية';
      case TemplateCategory.musicVideo:
        return 'فيديو كليب وإيقاع';
      case TemplateCategory.corporate:
        return 'شركات وأخبار رسمية';
    }
  }

  String get localizedNameEn {
    switch (this) {
      case TemplateCategory.youtube:
        return 'YouTube & Vlogs';
      case TemplateCategory.socialReels:
        return 'Reels & TikTok (9:16)';
      case TemplateCategory.cinematic:
        return 'Cinematic & Documentary';
      case TemplateCategory.explainer:
        return 'Motion Explainers & Promos';
      case TemplateCategory.podcast:
        return 'Podcasts & Interviews';
      case TemplateCategory.gaming:
        return 'Gaming & Stream Highlights';
      case TemplateCategory.musicVideo:
        return 'Music Video & Beats';
      case TemplateCategory.corporate:
        return 'Corporate & Broadcast';
    }
  }
}

/// Canvas aspect ratio specification.
enum CanvasAspectRatio {
  landscape16x9(16, 9, 1920, 1080, '16:9 Landscape (YouTube/TV)'),
  portrait9x16(9, 16, 1080, 1920, '9:16 Portrait (Reels/TikTok/Shorts)'),
  square1x1(1, 1, 1080, 1080, '1:1 Square (Instagram)'),
  widescreen21x9(21, 9, 2560, 1080, '21:9 Ultrawide Cinema');

  final int ratioX;
  final int ratioY;
  final int defaultWidth;
  final int defaultHeight;
  final String label;

  const CanvasAspectRatio(
    this.ratioX,
    this.ratioY,
    this.defaultWidth,
    this.defaultHeight,
    this.label,
  );

  double get ratio => ratioX / ratioY;
}

/// Color grading preset for cinematic moods.
enum ColorGradePreset {
  none('Neutral (No Grade)', 'بدون تلوين'),
  tealAndOrange('Teal & Orange Hollywood', 'سينمائي هوليوود (تيل وأورنج)'),
  vintageFilm('Vintage 35mm Film', 'فيلم كلاسيكي 35 ملم'),
  cyberpunk('Cyberpunk Neon', 'سايبر بانك نيون فاقع'),
  goldenHour('Warm Golden Hour', 'الساعة الذهبية الدافئة'),
  monochromeNoir('Monochrome Noir', 'أبيض وأسود درامي (نوار)'),
  vibrantPop('Vibrant Commercial', 'تجاري مشبع وحيوي');

  final String labelEn;
  final String labelAr;

  const ColorGradePreset(this.labelEn, this.labelAr);

  /// Builds the list of effects corresponding to this grade.
  List<Effect> toEffects() {
    switch (this) {
      case ColorGradePreset.none:
        return const [];
      case ColorGradePreset.tealAndOrange:
        return [
          Effect(
            id: 'fx_grade_teal_orange',
            effectKey: 'color_grade',
            enabled: true,
            params: [
              const Param(name: 'contrast', type: 'ppm', value: 1250000),
              const Param(name: 'saturation', type: 'ppm', value: 1150000),
              const Param(name: 'temperature', type: 'int', value: 10),
              const Param(name: 'tint', type: 'int', value: -5),
              const Param(name: 'shadow_hue', type: 'int', value: 190),
              const Param(name: 'highlight_hue', type: 'int', value: 35),
            ],
          ),
        ];
      case ColorGradePreset.vintageFilm:
        return [
          Effect(
            id: 'fx_grade_vintage',
            effectKey: 'color_grade',
            enabled: true,
            params: [
              const Param(name: 'contrast', type: 'ppm', value: 950000),
              const Param(name: 'saturation', type: 'ppm', value: 850000),
              const Param(name: 'temperature', type: 'int', value: 15),
              const Param(name: 'vignette', type: 'ppm', value: 300000),
            ],
          ),
        ];
      case ColorGradePreset.cyberpunk:
        return [
          Effect(
            id: 'fx_grade_cyberpunk',
            effectKey: 'color_grade',
            enabled: true,
            params: [
              const Param(name: 'contrast', type: 'ppm', value: 1400000),
              const Param(name: 'saturation', type: 'ppm', value: 1350000),
              const Param(name: 'shadow_hue', type: 'int', value: 270),
              const Param(name: 'highlight_hue', type: 'int', value: 180),
            ],
          ),
        ];
      case ColorGradePreset.goldenHour:
        return [
          Effect(
            id: 'fx_grade_golden',
            effectKey: 'color_grade',
            enabled: true,
            params: [
              const Param(name: 'contrast', type: 'ppm', value: 1100000),
              const Param(name: 'saturation', type: 'ppm', value: 1200000),
              const Param(name: 'temperature', type: 'int', value: 30),
              const Param(name: 'tint', type: 'int', value: 5),
            ],
          ),
        ];
      case ColorGradePreset.monochromeNoir:
        return [
          Effect(
            id: 'fx_grade_noir',
            effectKey: 'color_grade',
            enabled: true,
            params: [
              const Param(name: 'contrast', type: 'ppm', value: 1450000),
              const Param(name: 'saturation', type: 'ppm', value: 0),
              const Param(name: 'vignette', type: 'ppm', value: 400000),
            ],
          ),
        ];
      case ColorGradePreset.vibrantPop:
        return [
          Effect(
            id: 'fx_grade_vibrant',
            effectKey: 'color_grade',
            enabled: true,
            params: [
              const Param(name: 'contrast', type: 'ppm', value: 1150000),
              const Param(name: 'saturation', type: 'ppm', value: 1300000),
              const Param(name: 'brightness', type: 'ppm', value: 50000),
            ],
          ),
        ];
    }
  }
}

/// Clip specification inside a template.
@immutable
class TemplateClipSpec {
  final String id;
  final ClipKind kind;
  final int timelineStartTicks;
  final int durationTicks;
  final String label;
  final int sourceInTicks;
  final int opacityPpm;
  final TransformBox transform;
  final List<Effect> effects;
  final int gainMb;
  final int panPpm;
  final String? placeholderDescription;

  const TemplateClipSpec({
    required this.id,
    required this.kind,
    required this.timelineStartTicks,
    required this.durationTicks,
    required this.label,
    this.sourceInTicks = 0,
    this.opacityPpm = 1000000,
    this.transform = const TransformBox.identity(),
    this.effects = const [],
    this.gainMb = 0,
    this.panPpm = 0,
    this.placeholderDescription,
  });

  Map<String, Object?> toJson() => {
        'id': id,
        'kind': kind.wireName,
        'timeline_start_ticks': timelineStartTicks,
        'duration_ticks': durationTicks,
        'label': label,
        'source_in_ticks': sourceInTicks,
        'opacity_ppm': opacityPpm,
        'gain_mb': gainMb,
        'pan_ppm': panPpm,
        if (placeholderDescription != null)
          'placeholder': placeholderDescription,
      };

  Clip toClip() {
    return Clip(
      id: id,
      kind: kind,
      timelineStartTicks: timelineStartTicks,
      durationTicks: durationTicks,
      sourceInTicks: sourceInTicks,
      label: label,
      opacityPpm: opacityPpm,
      transform: transform,
      effects: effects,
      gainMb: gainMb,
      panPpm: panPpm,
    );
  }
}

/// Track specification inside a template.
@immutable
class TemplateTrackSpec {
  final String id;
  final TrackKind kind;
  final int position;
  final String name;
  final List<TemplateClipSpec> clips;
  final List<TextLayer> textLayers;
  final int? gainMb;
  final int? panPpm;

  const TemplateTrackSpec({
    required this.id,
    required this.kind,
    required this.position,
    required this.name,
    this.clips = const [],
    this.textLayers = const [],
    this.gainMb,
    this.panPpm,
  });

  Track toTrack() {
    return Track(
      id: id,
      kind: kind,
      position: position,
      name: name,
      clips: clips.map((c) => c.toClip()).toList(),
      textLayers: textLayers,
      gainMb: gainMb,
      panPpm: panPpm,
    );
  }
}

/// Fully-defined professional video montage template.
@immutable
class TemplateDefinition {
  final String id;
  final String name;
  final String nameAr;
  final String description;
  final String descriptionAr;
  final TemplateCategory category;
  final int defaultDurationTicks;
  final CanvasAspectRatio aspectRatio;
  final List<String> tags;
  final List<TemplateTrackSpec> tracks;
  final ColorGradePreset colorGradePreset;
  final bool enableAudioDucking;
  final String previewGradient;

  const TemplateDefinition({
    required this.id,
    required this.name,
    required this.nameAr,
    required this.description,
    required this.descriptionAr,
    required this.category,
    required this.defaultDurationTicks,
    required this.aspectRatio,
    this.tags = const [],
    required this.tracks,
    this.colorGradePreset = ColorGradePreset.none,
    this.enableAudioDucking = true,
    this.previewGradient = 'linear-gradient(135deg, #1e1e2f 0%, #111118 100%)',
  });

  /// Instantiates a new [ProjectDocument] using this template.
  ProjectDocument createProjectDocument({
    String? projectName,
    String? customId,
  }) {
    final docId = customId ?? UuidV7.generate();
    final profile = ProjectProfile(
      width: aspectRatio.defaultWidth,
      height: aspectRatio.defaultHeight,
    );
    const timebase = Timebase(
      ticksPerSecond: 1000000,
      fpsNum: 30,
      fpsDen: 1,
    );

    return ProjectDocument(
      id: docId,
      name: projectName ?? name,
      profile: profile,
      timebase: timebase,
      tracks: tracks.map((t) => t.toTrack()).toList(),
      assets: const {},
    );
  }

  /// Converts template to a serializable map for storage / export.
  Map<String, Object?> toJson() => {
        'id': id,
        'name': name,
        'name_ar': nameAr,
        'description': description,
        'description_ar': descriptionAr,
        'category': category.wireName,
        'default_duration_ticks': defaultDurationTicks,
        'aspect_ratio': aspectRatio.name,
        'tags': tags,
        'color_grade': colorGradePreset.name,
        'audio_ducking': enableAudioDucking,
      };
}

/// Built-in professional templates library for Shadow Studio.
abstract final class BuiltInTemplates {
  // 1. YouTube Dynamic Tech & Vlog Master
  static const TemplateDefinition youtubeTechVlog = TemplateDefinition(
    id: 'tmpl_youtube_tech_vlog',
    name: 'YouTube Tech Review & Dynamic Vlog',
    nameAr: 'يوتيوب: مراجعة تقنية ومدونة فيديو ديناميكية',
    description:
        'Fast-paced YouTube montage with punchy intro hook, kinetic typography, lower-third tags, B-roll overlays, and ducked background audio.',
    descriptionAr:
        'قالب مونتاج يوتيوب سريع الإيقاع مع إنترو حركي، نصوص وعناوين سفلية، مسارات B-Roll تكميلية، ومكساج صوتي ذكي للموسيقى والمؤثرات.',
    category: TemplateCategory.youtube,
    defaultDurationTicks: 30000000, // 30 seconds
    aspectRatio: CanvasAspectRatio.landscape16x9,
    colorGradePreset: ColorGradePreset.vibrantPop,
    enableAudioDucking: true,
    tags: ['youtube', 'vlog', 'tech', 'kinetic', 'review', '16:9'],
    previewGradient: 'linear-gradient(135deg, #FF0000 0%, #1A0000 100%)',
    tracks: [
      TemplateTrackSpec(
        id: 'track_v1_main',
        kind: TrackKind.video,
        position: 0,
        name: 'V1 (A-Roll Main Video)',
        clips: [
          TemplateClipSpec(
            id: 'clip_v1_hook',
            kind: ClipKind.video,
            timelineStartTicks: 0,
            durationTicks: 5000000,
            label: 'Intro Hook (Speaker Focus)',
            placeholderDescription:
                'Presenter hook sentence addressing the audience directly',
          ),
          TemplateClipSpec(
            id: 'clip_v1_body',
            kind: ClipKind.video,
            timelineStartTicks: 5000000,
            durationTicks: 20000000,
            label: 'Core Breakdown / A-Roll',
            placeholderDescription:
                'Main talking head with jump cuts removing pauses',
          ),
          TemplateClipSpec(
            id: 'clip_v1_outro',
            kind: ClipKind.video,
            timelineStartTicks: 25000000,
            durationTicks: 5000000,
            label: 'Outro & Call to Action',
            placeholderDescription: 'Summary with subscribe prompt',
          ),
        ],
      ),
      TemplateTrackSpec(
        id: 'track_v2_broll',
        kind: TrackKind.video,
        position: 1,
        name: 'V2 (B-Roll Cutaways)',
        clips: [
          TemplateClipSpec(
            id: 'clip_v2_cutaway1',
            kind: ClipKind.video,
            timelineStartTicks: 7000000,
            durationTicks: 4000000,
            label: 'Product Close-Up (B-Roll)',
            placeholderDescription:
                '4K macro shot sliding over the device/subject',
          ),
          TemplateClipSpec(
            id: 'clip_v2_cutaway2',
            kind: ClipKind.video,
            timelineStartTicks: 15000000,
            durationTicks: 5000000,
            label: 'Feature Showcase (B-Roll)',
            placeholderDescription:
                'Action demonstration with slight slow-motion',
          ),
        ],
      ),
      TemplateTrackSpec(
        id: 'track_v3_overlay',
        kind: TrackKind.overlay,
        position: 2,
        name: 'V3 (Graphics & Text)',
        textLayers: [
          TextLayer(
            id: 'text_intro_title',
            text: 'THE ULTIMATE SETUP',
            startTicks: 500000,
            durationTicks: 3500000,
            fontSizePx: 56,
            colorHex: '#FFFFFF',
            animationIn: TextLayerAnimation.slide(500000),
            animationOut: TextLayerAnimation.fade(300000),
            transform: TransformBox(
              xPx: 0,
              yPx: -200,
              scaleXPpm: 1000000,
              scaleYPpm: 1000000,
            ),
          ),
          TextLayer(
            id: 'text_lower_third',
            text: 'Alex Rivera • Tech Director',
            startTicks: 5500000,
            durationTicks: 4000000,
            fontSizePx: 32,
            colorHex: '#38BDF8',
            animationIn: TextLayerAnimation.slide(400000),
            animationOut: TextLayerAnimation.fade(300000),
            transform: TransformBox(
              xPx: -250,
              yPx: 350,
              scaleXPpm: 1000000,
              scaleYPpm: 1000000,
            ),
          ),
          TextLayer(
            id: 'text_cta_subscribe',
            text: '🔔 SUBSCRIBE & LIKE',
            startTicks: 26000000,
            durationTicks: 3500000,
            fontSizePx: 42,
            colorHex: '#EF4444',
            animationIn: TextLayerAnimation.fade(400000),
            animationOut: TextLayerAnimation.fade(300000),
            transform: TransformBox(
              xPx: 0,
              yPx: 320,
              scaleXPpm: 1000000,
              scaleYPpm: 1000000,
            ),
          ),
        ],
      ),
      TemplateTrackSpec(
        id: 'track_a1_voice',
        kind: TrackKind.audio,
        position: 3,
        name: 'A1 (Voice & Dialogue)',
        gainMb: 0,
      ),
      TemplateTrackSpec(
        id: 'track_a2_sfx',
        kind: TrackKind.audio,
        position: 4,
        name: 'A2 (Sound Effects / Whooshes)',
        gainMb: -3000,
      ),
      TemplateTrackSpec(
        id: 'track_a3_music',
        kind: TrackKind.audio,
        position: 5,
        name: 'A3 (Background Music - Ducked)',
        gainMb: -18000, // Ducked during voice
      ),
    ],
  );

  // 2. Reels & TikTok Dynamic Fast-Paced (9:16)
  static const TemplateDefinition reelsFastPaced = TemplateDefinition(
    id: 'tmpl_reels_fast_paced',
    name: 'Reels / TikTok Fast-Paced Dynamic Cut',
    nameAr: 'ريلز وتيك توك: إيقاع سريع ومونتاج عمودي (9:16)',
    description:
        'Vertical 9:16 high-retention montage with rapid jump-cuts, animated word captions, pop sound effects, and bottom progress bar.',
    descriptionAr:
        'قالب عمودي 9:16 فائق الحفاظ على انتباه المشاهد، تقطيع سريع، كابشنز متحركة، مؤثرات صوتية حية، وشريط تقدم سفلي.',
    category: TemplateCategory.socialReels,
    defaultDurationTicks: 15000000, // 15 seconds
    aspectRatio: CanvasAspectRatio.portrait9x16,
    colorGradePreset: ColorGradePreset.vibrantPop,
    enableAudioDucking: true,
    tags: ['reels', 'tiktok', 'vertical', '9:16', 'captions', 'mobile', 'fast'],
    previewGradient:
        'linear-gradient(135deg, #833AB4 0%, #FD1D1D 50%, #FCB045 100%)',
    tracks: [
      TemplateTrackSpec(
        id: 'track_v1_mobile',
        kind: TrackKind.video,
        position: 0,
        name: 'V1 (9:16 Video Clips)',
        clips: [
          TemplateClipSpec(
            id: 'clip_reel_1',
            kind: ClipKind.video,
            timelineStartTicks: 0,
            durationTicks: 2500000,
            label: 'Instant Hook Shot (2.5s)',
          ),
          TemplateClipSpec(
            id: 'clip_reel_2',
            kind: ClipKind.video,
            timelineStartTicks: 2500000,
            durationTicks: 3000000,
            label: 'Demonstration / Action (3s)',
          ),
          TemplateClipSpec(
            id: 'clip_reel_3',
            kind: ClipKind.video,
            timelineStartTicks: 5500000,
            durationTicks: 3500000,
            label: 'Surprise / Pivot Moment (3.5s)',
          ),
          TemplateClipSpec(
            id: 'clip_reel_4',
            kind: ClipKind.video,
            timelineStartTicks: 9000000,
            durationTicks: 3500000,
            label: 'Climax / Final Result (3.5s)',
          ),
          TemplateClipSpec(
            id: 'clip_reel_5',
            kind: ClipKind.video,
            timelineStartTicks: 12500000,
            durationTicks: 2500000,
            label: 'Loop Hook Outro (2.5s)',
          ),
        ],
      ),
      TemplateTrackSpec(
        id: 'track_v2_overlay',
        kind: TrackKind.overlay,
        position: 1,
        name: 'V2 (Captions & Stickers)',
        textLayers: [
          TextLayer(
            id: 'text_reel_cap1',
            text: 'WATCH THIS TRICK!',
            subtitle: true,
            startTicks: 200000,
            durationTicks: 2300000,
            fontSizePx: 48,
            colorHex: '#FACC15', // Yellow pop
            animationIn: TextLayerAnimation.slide(200000),
            animationOut: TextLayerAnimation.fade(100000),
          ),
          TextLayer(
            id: 'text_reel_cap2',
            text: 'Nobody noticed this secret...',
            subtitle: true,
            startTicks: 2600000,
            durationTicks: 2800000,
            fontSizePx: 44,
            colorHex: '#FFFFFF',
            animationIn: TextLayerAnimation.fade(200000),
            animationOut: TextLayerAnimation.fade(100000),
          ),
          TextLayer(
            id: 'text_reel_cap3',
            text: 'Until NOW! 🚀',
            subtitle: true,
            startTicks: 5600000,
            durationTicks: 3200000,
            fontSizePx: 52,
            colorHex: '#38BDF8',
            animationIn: TextLayerAnimation.slide(200000),
            animationOut: TextLayerAnimation.fade(100000),
          ),
          TextLayer(
            id: 'text_reel_cap4',
            text: 'FOLLOW FOR PART 2 📲',
            subtitle: true,
            startTicks: 12600000,
            durationTicks: 2300000,
            fontSizePx: 46,
            colorHex: '#EC4899',
            animationIn: TextLayerAnimation.fade(300000),
            animationOut: TextLayerAnimation.fade(200000),
          ),
        ],
      ),
      TemplateTrackSpec(
        id: 'track_a1_voice',
        kind: TrackKind.audio,
        position: 2,
        name: 'A1 (Fast Spoken Audio)',
        gainMb: 1200, // Punchy voice
      ),
      TemplateTrackSpec(
        id: 'track_a2_sfx',
        kind: TrackKind.audio,
        position: 3,
        name: 'A2 (Pop SFX & Drops)',
        gainMb: -2000,
      ),
      TemplateTrackSpec(
        id: 'track_a3_beat',
        kind: TrackKind.audio,
        position: 4,
        name: 'A3 (Viral Trending Beat)',
        gainMb: -15000,
      ),
    ],
  );

  // 3. Cinematic Film Trailer & Documentary Master
  static const TemplateDefinition cinematicTrailer = TemplateDefinition(
    id: 'tmpl_cinematic_trailer',
    name: 'Cinematic Trailer & Documentary Master',
    nameAr: 'تريلر سينمائي ووثائقي ملحمي',
    description:
        'Atmospheric cinematic layout with 2.39:1 widescreen, Hollywood Teal & Orange LUT, slow dramatic fades, orchestral swell, and title cards.',
    descriptionAr:
        'قالب سينمائي ملحمي مع تلوين هوليوودي (Teal & Orange)، انتقالات تلاشي درامية، وموسيقى أوركسترالية متصاعدة مع بطاقات عناوين.',
    category: TemplateCategory.cinematic,
    defaultDurationTicks: 45000000, // 45 seconds
    aspectRatio: CanvasAspectRatio.landscape16x9,
    colorGradePreset: ColorGradePreset.tealAndOrange,
    enableAudioDucking: true,
    tags: [
      'cinematic',
      'trailer',
      'documentary',
      'film',
      'teal-orange',
      'epic'
    ],
    previewGradient:
        'linear-gradient(135deg, #0B132B 0%, #1C2541 50%, #3A506B 100%)',
    tracks: [
      TemplateTrackSpec(
        id: 'track_v1_cinema',
        kind: TrackKind.video,
        position: 0,
        name: 'V1 (Cinematic Main Track)',
        clips: [
          TemplateClipSpec(
            id: 'clip_cine_1',
            kind: ClipKind.video,
            timelineStartTicks: 0,
            durationTicks: 8000000,
            label: 'Establishing Wide Drone Shot',
            placeholderDescription:
                'Slow majestic establishing landscape or city skyline',
          ),
          TemplateClipSpec(
            id: 'clip_cine_2',
            kind: ClipKind.video,
            timelineStartTicks: 8000000,
            durationTicks: 12000000,
            label: 'Character Silhouette / Protagonist',
            placeholderDescription:
                'Intense atmospheric portrait with backlight',
          ),
          TemplateClipSpec(
            id: 'clip_cine_3',
            kind: ClipKind.video,
            timelineStartTicks: 20000000,
            durationTicks: 15000000,
            label: 'Dramatic Montage Swell',
            placeholderDescription:
                'Rapid rising action sequence with rhythmic cuts',
          ),
          TemplateClipSpec(
            id: 'clip_cine_4',
            kind: ClipKind.video,
            timelineStartTicks: 35000000,
            durationTicks: 10000000,
            label: 'Final Climax & Fade to Black',
            placeholderDescription: 'Lingering impactful hero frame fading out',
          ),
        ],
      ),
      TemplateTrackSpec(
        id: 'track_v2_titles',
        kind: TrackKind.overlay,
        position: 1,
        name: 'V2 (Cinematic Title Cards)',
        textLayers: [
          TextLayer(
            id: 'text_cine_pre',
            text: 'EVERY JOURNEY BEGINS WITH A CHOICE',
            startTicks: 1000000,
            durationTicks: 5000000,
            fontSizePx: 28,
            colorHex: '#E2E8F0',
            animationIn: TextLayerAnimation.fade(1000000),
            animationOut: TextLayerAnimation.fade(800000),
          ),
          TextLayer(
            id: 'text_cine_title',
            text: 'SHADOW OF THE PAST',
            startTicks: 36000000,
            durationTicks: 7000000,
            fontSizePx: 64,
            colorHex: '#F1F5F9',
            animationIn: TextLayerAnimation.fade(1500000),
            animationOut: TextLayerAnimation.fade(1000000),
          ),
        ],
      ),
      TemplateTrackSpec(
        id: 'track_a1_dialogue',
        kind: TrackKind.audio,
        position: 2,
        name: 'A1 (Voiceover & Dialogue)',
        gainMb: 0,
      ),
      TemplateTrackSpec(
        id: 'track_a2_hits',
        kind: TrackKind.audio,
        position: 3,
        name: 'A2 (Sub Booms & Cinematic Impacts)',
        gainMb: 1000,
      ),
      TemplateTrackSpec(
        id: 'track_a3_score',
        kind: TrackKind.audio,
        position: 4,
        name: 'A3 (Epic Orchestral Score)',
        gainMb: -12000,
      ),
    ],
  );

  // 4. Product Explainer & Motion Promo
  static const TemplateDefinition productExplainer = TemplateDefinition(
    id: 'tmpl_product_explainer',
    name: 'Product Explainer & Motion Promo',
    nameAr: 'عرض ترويجي للمنتجات وموشن جرافيكس',
    description:
        'Sleek modern motion design showcase with kinetic typography, badge callouts, floating product cards, and upbeat electronic backing.',
    descriptionAr:
        'تصميم موشن جرافيكس عصري وأنيق مع تايبوغرافي حركي، شارات مميزات، بطاقات تفاعلية، وموسيقى إلكترونية حماسية.',
    category: TemplateCategory.explainer,
    defaultDurationTicks: 20000000, // 20 seconds
    aspectRatio: CanvasAspectRatio.landscape16x9,
    colorGradePreset: ColorGradePreset.vibrantPop,
    enableAudioDucking: true,
    tags: ['product', 'explainer', 'promo', 'motion', 'commercial', 'startup'],
    previewGradient: 'linear-gradient(135deg, #4F46E5 0%, #06B6D4 100%)',
    tracks: [
      TemplateTrackSpec(
        id: 'track_v1_product',
        kind: TrackKind.video,
        position: 0,
        name: 'V1 (Product Showcase)',
        clips: [
          TemplateClipSpec(
            id: 'clip_prod_1',
            kind: ClipKind.video,
            timelineStartTicks: 0,
            durationTicks: 6000000,
            label: 'Product Reveal (Isometric View)',
          ),
          TemplateClipSpec(
            id: 'clip_prod_2',
            kind: ClipKind.video,
            timelineStartTicks: 6000000,
            durationTicks: 8000000,
            label: 'Key Feature 1 & 2 in Action',
          ),
          TemplateClipSpec(
            id: 'clip_prod_3',
            kind: ClipKind.video,
            timelineStartTicks: 14000000,
            durationTicks: 6000000,
            label: 'Full Package & CTA',
          ),
        ],
      ),
      TemplateTrackSpec(
        id: 'track_v2_motion',
        kind: TrackKind.overlay,
        position: 1,
        name: 'V2 (Motion Graphics & Badges)',
        textLayers: [
          TextLayer(
            id: 'text_prod_headline',
            text: 'NEXT GENERATION EDITING',
            startTicks: 500000,
            durationTicks: 5000000,
            fontSizePx: 50,
            colorHex: '#FFFFFF',
            animationIn: TextLayerAnimation.slide(400000),
            animationOut: TextLayerAnimation.fade(300000),
          ),
          TextLayer(
            id: 'text_prod_badge',
            text: '⚡ 10X FASTER RENDERING',
            startTicks: 6500000,
            durationTicks: 6500000,
            fontSizePx: 38,
            colorHex: '#38BDF8',
            animationIn: TextLayerAnimation.slide(300000),
            animationOut: TextLayerAnimation.fade(200000),
          ),
          TextLayer(
            id: 'text_prod_cta',
            text: 'AVAILABLE NOW • TRY FREE',
            startTicks: 14500000,
            durationTicks: 5000000,
            fontSizePx: 44,
            colorHex: '#10B981',
            animationIn: TextLayerAnimation.fade(400000),
            animationOut: TextLayerAnimation.fade(300000),
          ),
        ],
      ),
      TemplateTrackSpec(
        id: 'track_a1_voice',
        kind: TrackKind.audio,
        position: 2,
        name: 'A1 (Voiceover)',
        gainMb: 0,
      ),
      TemplateTrackSpec(
        id: 'track_a2_sfx',
        kind: TrackKind.audio,
        position: 3,
        name: 'A2 (Swoosh & Tech Clicks)',
        gainMb: -2500,
      ),
      TemplateTrackSpec(
        id: 'track_a3_music',
        kind: TrackKind.audio,
        position: 4,
        name: 'A3 (Modern Synth Groove)',
        gainMb: -16000,
      ),
    ],
  );

  // 5. Podcast Highlights & Interview
  static const TemplateDefinition podcastHighlights = TemplateDefinition(
    id: 'tmpl_podcast_highlights',
    name: 'Podcast Highlights & Multi-Speaker Interview',
    nameAr: 'مقتطفات بودكاست ومقابلات متعددة الأصوات',
    description:
        'Dual-speaker podcast layout with lower-third nameplates, topic chapter headers, smart voice ducking, and waveforms.',
    descriptionAr:
        'قالب بودكاست ثنائي المتحدثين مع شارات الأسماء، عناوين المحاور، خفض ذكي لصوت الموسيقى، وتنسيق صوتي نقي.',
    category: TemplateCategory.podcast,
    defaultDurationTicks: 30000000, // 30 seconds
    aspectRatio: CanvasAspectRatio.landscape16x9,
    colorGradePreset: ColorGradePreset.goldenHour,
    enableAudioDucking: true,
    tags: ['podcast', 'interview', 'talk', 'conversation', 'audio', 'studio'],
    previewGradient: 'linear-gradient(135deg, #374151 0%, #111827 100%)',
    tracks: [
      TemplateTrackSpec(
        id: 'track_v1_cam1',
        kind: TrackKind.video,
        position: 0,
        name: 'V1 (Camera A - Host)',
        clips: [
          TemplateClipSpec(
            id: 'clip_host_1',
            kind: ClipKind.video,
            timelineStartTicks: 0,
            durationTicks: 12000000,
            label: 'Host Question & Setup',
          ),
          TemplateClipSpec(
            id: 'clip_host_2',
            kind: ClipKind.video,
            timelineStartTicks: 24000000,
            durationTicks: 6000000,
            label: 'Host Reaction & Closing',
          ),
        ],
      ),
      TemplateTrackSpec(
        id: 'track_v2_cam2',
        kind: TrackKind.video,
        position: 1,
        name: 'V2 (Camera B - Guest)',
        clips: [
          TemplateClipSpec(
            id: 'clip_guest_1',
            kind: ClipKind.video,
            timelineStartTicks: 12000000,
            durationTicks: 12000000,
            label: 'Guest In-Depth Response',
          ),
        ],
      ),
      TemplateTrackSpec(
        id: 'track_v3_lowerthirds',
        kind: TrackKind.overlay,
        position: 2,
        name: 'V3 (Names & Topic Badges)',
        textLayers: [
          TextLayer(
            id: 'text_pod_host',
            text: 'Karim Hassan • Episode #42',
            startTicks: 1000000,
            durationTicks: 4000000,
            fontSizePx: 28,
            colorHex: '#F3F4F6',
            animationIn: TextLayerAnimation.slide(300000),
            animationOut: TextLayerAnimation.fade(200000),
          ),
          TextLayer(
            id: 'text_pod_guest',
            text: 'Dr. Sarah Smith • AI Researcher',
            startTicks: 13000000,
            durationTicks: 4000000,
            fontSizePx: 28,
            colorHex: '#60A5FA',
            animationIn: TextLayerAnimation.slide(300000),
            animationOut: TextLayerAnimation.fade(200000),
          ),
        ],
      ),
      TemplateTrackSpec(
        id: 'track_a1_host_mic',
        kind: TrackKind.audio,
        position: 3,
        name: 'A1 (Host Mic)',
        gainMb: 0,
      ),
      TemplateTrackSpec(
        id: 'track_a2_guest_mic',
        kind: TrackKind.audio,
        position: 4,
        name: 'A2 (Guest Mic)',
        gainMb: 0,
      ),
      TemplateTrackSpec(
        id: 'track_a3_lofi_bed',
        kind: TrackKind.audio,
        position: 5,
        name: 'A3 (Lo-Fi Background Music)',
        gainMb: -22000, // Very low background music
      ),
    ],
  );

  /// All ready-to-use built-in templates.
  static const List<TemplateDefinition> all = [
    youtubeTechVlog,
    reelsFastPaced,
    cinematicTrailer,
    productExplainer,
    podcastHighlights,
  ];

  /// Finds a template by its ID or matches by name/tags.
  static TemplateDefinition? find(String query) {
    final lower = query.trim().toLowerCase();
    for (final tmpl in all) {
      final idNoPrefix = tmpl.id.toLowerCase().replaceAll('tmpl_', '');
      final queryNoPrefix = lower.replaceAll('tmpl_', '');
      if (tmpl.id.toLowerCase() == lower ||
          idNoPrefix == queryNoPrefix ||
          tmpl.name.toLowerCase().contains(lower) ||
          tmpl.nameAr.contains(lower) ||
          tmpl.tags.any((t) => t.toLowerCase() == lower)) {
        return tmpl;
      }
    }
    return null;
  }

  /// Searches templates with query and optional category filter.
  static List<TemplateDefinition> search(
    String query, {
    TemplateCategory? category,
    CanvasAspectRatio? aspectRatio,
  }) {
    final lower = query.trim().toLowerCase();
    return all.where((t) {
      if (category != null && t.category != category) return false;
      if (aspectRatio != null && t.aspectRatio != aspectRatio) return false;
      if (lower.isEmpty) return true;
      return t.name.toLowerCase().contains(lower) ||
          t.nameAr.contains(lower) ||
          t.description.toLowerCase().contains(lower) ||
          t.descriptionAr.contains(lower) ||
          t.tags.any((tag) => tag.toLowerCase().contains(lower));
    }).toList();
  }
}
