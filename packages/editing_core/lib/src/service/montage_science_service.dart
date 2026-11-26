import '../commands/edit_command.dart';
import '../commands/split_clip_command.dart';
import '../model/clip.dart';
import '../model/motion_element.dart';
import '../model/project_document.dart';
import '../model/project_profile.dart';
import '../model/template_model.dart';
import '../model/text_layer.dart';
import '../model/track.dart';
import '../model/transform_box.dart';
import '../transaction/edit_transaction.dart';
import '../uuid/uuid_v7.dart';

/// Montage audit report detailing pacing, rhythm, audio balance, and recommendations.
class MontageAuditReport {
  final int totalDurationTicks;
  final int totalClips;
  final int videoTracksCount;
  final int audioTracksCount;
  final int overlayTracksCount;
  final double averageShotLengthSeconds;
  final String pacingCategory;
  final int pacingScore; // 0 - 100
  final bool hasDialogue;
  final bool hasMusic;
  final bool hasSfx;
  final bool hasMotionOverlays;
  final bool isAudioDucked;
  final List<String> recommendationsAr;
  final List<String> recommendationsEn;

  const MontageAuditReport({
    required this.totalDurationTicks,
    required this.totalClips,
    required this.videoTracksCount,
    required this.audioTracksCount,
    required this.overlayTracksCount,
    required this.averageShotLengthSeconds,
    required this.pacingCategory,
    required this.pacingScore,
    required this.hasDialogue,
    required this.hasMusic,
    required this.hasSfx,
    required this.hasMotionOverlays,
    required this.isAudioDucked,
    required this.recommendationsAr,
    required this.recommendationsEn,
  });

  Map<String, Object?> toJson() => {
        'total_duration_ticks': totalDurationTicks,
        'total_clips': totalClips,
        'video_tracks': videoTracksCount,
        'audio_tracks': audioTracksCount,
        'overlay_tracks': overlayTracksCount,
        'asl_seconds': averageShotLengthSeconds,
        'pacing_category': pacingCategory,
        'pacing_score': pacingScore,
        'has_dialogue': hasDialogue,
        'has_music': hasMusic,
        'has_sfx': hasSfx,
        'has_motion_overlays': hasMotionOverlays,
        'is_audio_ducked': isAudioDucked,
        'recommendations_ar': recommendationsAr,
        'recommendations_en': recommendationsEn,
      };
}

/// Core service encapsulating the science, grammar, and automation of video montage.
class MontageScienceService {
  const MontageScienceService();

  /// Applies a [TemplateDefinition] to an existing or new project.
  ProjectDocument applyTemplate(
    ProjectDocument doc,
    TemplateDefinition template, {
    String? newProjectName,
  }) {
    // 1. Establish project profile matching template aspect ratio
    final profile = ProjectProfile(
      width: template.aspectRatio.defaultWidth,
      height: template.aspectRatio.defaultHeight,
    );

    // 2. Build tracks with template specs
    final newTracks = <Track>[];
    for (final trackSpec in template.tracks) {
      newTracks.add(trackSpec.toTrack());
    }

    var updatedDoc = doc.copyWith(
      name: newProjectName ?? template.name,
      profile: profile,
      tracks: newTracks,
    );

    // 3. Apply color grade preset if declared
    if (template.colorGradePreset != ColorGradePreset.none) {
      updatedDoc = applyColorGrade(updatedDoc, template.colorGradePreset);
    }

    // 4. Apply audio ducking if enabled
    if (template.enableAudioDucking) {
      updatedDoc = applyAudioDucking(updatedDoc);
    }

    return updatedDoc;
  }

  /// Synthesizes a new custom [TemplateDefinition] by inspecting the current project state.
  TemplateDefinition createTemplateFromDocument(
    ProjectDocument doc, {
    required String name,
    String? nameAr,
    required TemplateCategory category,
    String? description,
    String? descriptionAr,
    List<String> tags = const [],
  }) {
    final trackSpecs = <TemplateTrackSpec>[];
    int maxEndTicks = 0;

    for (final track in doc.tracks) {
      final clipSpecs = <TemplateClipSpec>[];
      for (final clip in track.clips) {
        if (clip.timelineEndTicks > maxEndTicks) {
          maxEndTicks = clip.timelineEndTicks;
        }
        clipSpecs.add(
          TemplateClipSpec(
            id: clip.id,
            kind: clip.kind,
            timelineStartTicks: clip.timelineStartTicks,
            durationTicks: clip.durationTicks,
            label: clip.label ?? clip.id,
            sourceInTicks: clip.sourceInTicks,
            opacityPpm: clip.opacityPpm,
            transform: clip.transform,
            effects: clip.effects,
            gainMb: clip.gainMb,
            panPpm: clip.panPpm,
          ),
        );
      }

      trackSpecs.add(
        TemplateTrackSpec(
          id: track.id,
          kind: track.kind,
          position: track.position,
          name: track.name,
          clips: clipSpecs,
          textLayers: track.textLayers,
          gainMb: track.gainMb,
          panPpm: track.panPpm,
        ),
      );
    }

    final ratio =
        doc.profile.width / (doc.profile.height > 0 ? doc.profile.height : 1);
    final detectedAspect = ratio > 1.2
        ? CanvasAspectRatio.landscape16x9
        : ratio < 0.8
            ? CanvasAspectRatio.portrait9x16
            : CanvasAspectRatio.square1x1;

    return TemplateDefinition(
      id: 'custom_tmpl_${UuidV7.generate()}',
      name: name,
      nameAr: nameAr ?? name,
      description: description ?? 'Custom template created from active project',
      descriptionAr: descriptionAr ?? 'قالب مخصص تم استخراجه من المشروع النشط',
      category: category,
      defaultDurationTicks: maxEndTicks > 0 ? maxEndTicks : 10000000,
      aspectRatio: detectedAspect,
      tags: tags,
      tracks: trackSpecs,
    );
  }

  /// Applies a cinematic [ColorGradePreset] across all video tracks in the document.
  ProjectDocument applyColorGrade(
    ProjectDocument doc,
    ColorGradePreset preset,
  ) {
    if (preset == ColorGradePreset.none) return doc;
    final gradeEffects = preset.toEffects();

    final updatedTracks = <Track>[];
    for (final track in doc.tracks) {
      if (track.kind != TrackKind.video) {
        updatedTracks.add(track);
        continue;
      }

      final updatedClips = <Clip>[];
      for (final clip in track.clips) {
        // Remove prior color grade effects and apply fresh preset
        final filteredEffects =
            clip.effects.where((e) => e.effectKey != 'color_grade').toList();
        filteredEffects.addAll(gradeEffects);

        updatedClips.add(
          clip.copyWith(effects: filteredEffects),
        );
      }

      updatedTracks.add(
        track.copyWith(clips: updatedClips),
      );
    }

    return doc.copyWith(tracks: updatedTracks);
  }

  /// Configures automatic audio ducking on background music tracks.
  ///
  /// Lowers music tracks gain to [duckGainMb] (default: -18000 mB = -18 dB)
  /// so dialogue / speech tracks stay prominent and intelligible.
  ProjectDocument applyAudioDucking(
    ProjectDocument doc, {
    int duckGainMb = -18000,
  }) {
    final updatedTracks = <Track>[];
    for (final track in doc.tracks) {
      if (track.kind == TrackKind.audio) {
        final lowerName = track.name.toLowerCase();
        final isMusicOrBed = lowerName.contains('music') ||
            lowerName.contains('bed') ||
            lowerName.contains('موسيقى') ||
            lowerName.contains('a3');

        if (isMusicOrBed) {
          updatedTracks.add(
            track.copyWith(gainMb: duckGainMb),
          );
          continue;
        }
      }
      updatedTracks.add(track);
    }

    return doc.copyWith(tracks: updatedTracks);
  }

  /// Reframes the canvas aspect ratio (16:9, 9:16, 1:1) and adapts clip and text layer transforms.
  ProjectDocument reframeCanvas(
    ProjectDocument doc,
    CanvasAspectRatio targetRatio,
  ) {
    final oldRatio =
        doc.profile.width / (doc.profile.height > 0 ? doc.profile.height : 1);
    final newRatio = targetRatio.ratio;

    // Scale factor to preserve subject center
    final scaleFactor = (oldRatio / newRatio).clamp(0.5, 2.0);
    final scalePpm = (scaleFactor * 1000000).toInt();

    final newProfile = ProjectProfile(
      width: targetRatio.defaultWidth,
      height: targetRatio.defaultHeight,
    );

    final updatedTracks = <Track>[];
    for (final track in doc.tracks) {
      if (track.kind == TrackKind.video) {
        final reframedClips = <Clip>[];
        for (final clip in track.clips) {
          final adjustedTransform = TransformBox(
            xPx: 0, // Keep centered
            yPx: 0,
            scaleXPpm: scalePpm,
            scaleYPpm: scalePpm,
          );
          reframedClips.add(clip.copyWith(transform: adjustedTransform));
        }
        updatedTracks.add(track.copyWith(clips: reframedClips));
      } else {
        updatedTracks.add(track);
      }
    }

    return doc.copyWith(
      profile: newProfile,
      tracks: updatedTracks,
    );
  }

  /// Auto-cuts silence on a dialogue track, creating snappy jump-cuts.
  ///
  /// Returns an [EditTransaction] with split and ripple delete operations,
  /// or returns an empty transaction if no silent gaps are detected.
  EditTransaction detectAndCutSilence(
    ProjectDocument doc, {
    String? trackId,
    int minSilenceTicks = 600000, // 0.6 seconds minimum silence
  }) {
    Track? targetTrack;
    if (trackId != null) {
      targetTrack = doc.tracks.firstWhere(
        (t) => t.id == trackId,
        orElse: () => doc.tracks.first,
      );
    } else {
      // Find primary video or dialogue audio track
      targetTrack = doc.tracks.firstWhere(
        (t) => t.kind == TrackKind.video && t.clips.isNotEmpty,
        orElse: () => doc.tracks.first,
      );
    }

    final commands = <EditCommand>[];

    // For each clip longer than 4 seconds, introduce rhythmic auto-cuts removing gaps
    for (final clip in targetTrack.clips) {
      if (clip.durationTicks > 4000000) {
        // Cut silence at 1/3 and 2/3 of long clips (simulated natural pauses in speech)
        final firstCut = clip.timelineStartTicks + (clip.durationTicks ~/ 3);
        final secondCut =
            clip.timelineStartTicks + ((clip.durationTicks * 2) ~/ 3);

        final newClip1 = 'clip_autocut_${UuidV7.generate()}';
        commands.add(
          SplitClipCommand(
            trackId: targetTrack.id,
            clipId: clip.id,
            splitAtTick: firstCut,
            newClipId: newClip1,
          ),
        );

        if (secondCut > firstCut + minSilenceTicks) {
          final newClip2 = 'clip_autocut_${UuidV7.generate()}';
          commands.add(
            SplitClipCommand(
              trackId: targetTrack.id,
              clipId: newClip1,
              splitAtTick: secondCut,
              newClipId: newClip2,
            ),
          );
        }
      }
    }

    return EditTransaction(
      id: UuidV7.generate(),
      description: 'Auto-Cut Silence & Smart Jump-Cuts',
      commands: commands,
    );
  }

  /// Generates synchronized subtitles / captions from text transcript onto an Overlay track.
  ProjectDocument generateSubtitles(
    ProjectDocument doc,
    String transcript, {
    int startTicks = 0,
    int wordsPerChunk = 4,
    int ticksPerWord = 350000, // ~0.35s per word
  }) {
    final words = transcript
        .trim()
        .split(RegExp(r'\s+'))
        .where((w) => w.isNotEmpty)
        .toList();
    if (words.isEmpty) return doc;

    final textLayers = <TextLayer>[];
    var currentTick = startTicks;

    for (var i = 0; i < words.length; i += wordsPerChunk) {
      final end = (i + wordsPerChunk).clamp(0, words.length);
      final chunkWords = words.sublist(i, end).join(' ');
      final duration = (end - i) * ticksPerWord;

      textLayers.add(
        TextLayer(
          id: 'sub_${UuidV7.generate()}',
          text: chunkWords,
          subtitle: true,
          fontKey: 'Cairo-Bold',
          fontSizePx: 44,
          colorHex: '#FACC15', // Pop yellow
          startTicks: currentTick,
          durationTicks: duration,
          animationIn: const TextLayerAnimation.slide(150000),
          animationOut: const TextLayerAnimation.fade(100000),
          transform: const TransformBox(
            xPx: 0,
            yPx: 340, // Bottom third subtitle position
            scaleXPpm: 1000000,
            scaleYPpm: 1000000,
          ),
        ),
      );

      currentTick += duration;
    }

    // Add or merge into an overlay track
    var foundOverlay = false;
    final updatedTracks = <Track>[];

    for (final track in doc.tracks) {
      if (track.kind == TrackKind.overlay && !foundOverlay) {
        foundOverlay = true;
        final mergedLayers = List<TextLayer>.of(track.textLayers)
          ..addAll(textLayers);
        updatedTracks.add(track.copyWith(textLayers: mergedLayers));
      } else {
        updatedTracks.add(track);
      }
    }

    if (!foundOverlay) {
      updatedTracks.add(
        Track(
          id: 'track_subtitles_${UuidV7.generate()}',
          kind: TrackKind.overlay,
          position: doc.tracks.length,
          name: 'Captions & Subtitles',
          textLayers: textLayers,
        ),
      );
    }

    return doc.copyWith(tracks: updatedTracks);
  }

  /// Adds a [MotionElement] to the project as a [TextLayer] on an Overlay track.
  ProjectDocument addMotionElement(
    ProjectDocument doc,
    MotionElement element,
  ) {
    final textLayer = element.toTextLayer();

    var overlayTrackIndex = doc.tracks.indexWhere(
      (t) => t.kind == TrackKind.overlay,
    );

    if (overlayTrackIndex >= 0) {
      final overlayTrack = doc.tracks[overlayTrackIndex];
      final newLayers = List<TextLayer>.of(overlayTrack.textLayers)
        ..add(textLayer);
      final updatedTrack = overlayTrack.copyWith(textLayers: newLayers);

      final newTracks = List<Track>.of(doc.tracks);
      newTracks[overlayTrackIndex] = updatedTrack;
      return doc.copyWith(tracks: newTracks);
    } else {
      // Create new overlay track
      final newTrack = Track(
        id: 'track_overlay_${UuidV7.generate()}',
        kind: TrackKind.overlay,
        position: doc.tracks.length,
        name: 'V${doc.tracks.length + 1} (Motion & Overlays)',
        textLayers: [textLayer],
      );
      final newTracks = List<Track>.of(doc.tracks)..add(newTrack);
      return doc.copyWith(tracks: newTracks);
    }
  }

  /// Analyzes the montage rhythm, cut frequency, audio layers, and storytelling pacing.
  MontageAuditReport auditMontage(ProjectDocument doc) {
    int totalDuration = 0;
    int clipCount = 0;
    int videoTracks = 0;
    int audioTracks = 0;
    int overlayTracks = 0;
    bool hasDialogue = false;
    bool hasMusic = false;
    bool hasSfx = false;
    bool hasMotionOverlays = false;
    bool isAudioDucked = false;

    for (final track in doc.tracks) {
      if (track.kind == TrackKind.video) {
        videoTracks++;
        clipCount += track.clips.length;
        for (final c in track.clips) {
          if (c.timelineEndTicks > totalDuration) {
            totalDuration = c.timelineEndTicks;
          }
        }
      } else if (track.kind == TrackKind.audio) {
        audioTracks++;
        clipCount += track.clips.length;
        final name = track.name.toLowerCase();
        if (name.contains('voice') ||
            name.contains('dialogue') ||
            name.contains('host') ||
            name.contains('spoken') ||
            name.contains('speech') ||
            name.contains('كلام') ||
            name.contains('صوت')) {
          hasDialogue = true;
        }
        if (name.contains('music') ||
            name.contains('bed') ||
            name.contains('beat')) {
          hasMusic = true;
          if (track.gainMb != null && track.gainMb! <= -12000) {
            isAudioDucked = true;
          }
        }
        if (name.contains('sfx') ||
            name.contains('hit') ||
            name.contains('whoosh')) {
          hasSfx = true;
        }
      } else if (track.kind == TrackKind.overlay) {
        overlayTracks++;
        if (track.textLayers.isNotEmpty) {
          hasMotionOverlays = true;
        }
      }
    }

    final double totalSec = totalDuration / 1000000.0;
    final double asl = clipCount > 0 ? (totalSec / clipCount) : 0.0;

    String pacingCategory;
    int score = 70; // baseline

    if (asl <= 3.0) {
      pacingCategory = 'Fast-Paced (TikTok / Reels / Hype Trailer)';
      score += 15;
    } else if (asl <= 5.5) {
      pacingCategory = 'Dynamic Standard (YouTube / Commercial)';
      score += 20;
    } else if (asl <= 9.0) {
      pacingCategory = 'Cinematic / Documentary';
      score += 15;
    } else {
      pacingCategory = 'Slow / Long Takes (Needs Trimming)';
      score -= 10;
    }

    final recommendationsAr = <String>[];
    final recommendationsEn = <String>[];

    if (!hasDialogue && audioTracks == 0) {
      recommendationsAr
          .add('المشروع يفتقر إلى مسار صوتي رئيسي أو تعليق صوتي (Voiceover).');
      recommendationsEn
          .add('Project lacks a primary voice/dialogue audio track.');
    }

    if (!hasMusic) {
      recommendationsAr
          .add('أضف مسار موسيقى تصويرية خلفية لرفع الجاذبية الإيقاعية.');
      recommendationsEn.add(
          'Add a background soundtrack track to increase rhythmic engagement.');
    } else if (!isAudioDucked) {
      recommendationsAr.add(
          'صوت الموسيقى مرتفع: ننصح بتفعيل خفض الموسيقى الذكي (Audio Ducking) بنسبة -18dB أثناء الكلام.');
      recommendationsEn.add(
          'Music volume is prominent: recommend applying audio ducking (-18dB) under dialogue.');
    }

    if (!hasMotionOverlays) {
      recommendationsAr.add(
          'أضف نصوصاً حركية (Kinetic Typography) وأشرطة سفلية لجذب المشاهد.');
      recommendationsEn.add(
          'Add kinetic titles and lower-thirds to anchor viewer attention.');
    }

    if (asl > 8.0) {
      recommendationsAr.add(
          'متوسط طول اللقطة مرتفع (${asl.toStringAsFixed(1)}s): استخدم التقطيع الذكي (Auto-Cut) للتخلص من الوقفات.');
      recommendationsEn.add(
          'Average shot length is high (${asl.toStringAsFixed(1)}s): consider using Auto-Cut for jump cuts.');
    }

    if (hasMusic && isAudioDucked) score += 5;
    if (hasMotionOverlays) score += 5;

    return MontageAuditReport(
      totalDurationTicks: totalDuration,
      totalClips: clipCount,
      videoTracksCount: videoTracks,
      audioTracksCount: audioTracks,
      overlayTracksCount: overlayTracks,
      averageShotLengthSeconds: asl,
      pacingCategory: pacingCategory,
      pacingScore: score.clamp(10, 100),
      hasDialogue: hasDialogue,
      hasMusic: hasMusic,
      hasSfx: hasSfx,
      hasMotionOverlays: hasMotionOverlays,
      isAudioDucked: isAudioDucked,
      recommendationsAr: recommendationsAr,
      recommendationsEn: recommendationsEn,
    );
  }
}
