import 'package:editing_core/editing_core.dart';
import 'package:test/test.dart';

void main() {
  group('Montage Science & Templates Engine', () {
    const service = MontageScienceService();

    test('Built-in templates catalog has all required professional categories',
        () {
      final templates = BuiltInTemplates.all;
      expect(templates.length, greaterThanOrEqualTo(5));

      final youtube = BuiltInTemplates.find('tmpl_youtube_tech_vlog');
      expect(youtube, isNotNull);
      expect(youtube!.aspectRatio, CanvasAspectRatio.landscape16x9);
      expect(youtube.tracks.length, greaterThanOrEqualTo(4));
      expect(youtube.enableAudioDucking, isTrue);

      final reels = BuiltInTemplates.find('tmpl_reels_fast_paced');
      expect(reels, isNotNull);
      expect(reels!.aspectRatio, CanvasAspectRatio.portrait9x16);
      expect(reels.category, TemplateCategory.socialReels);

      final cinema = BuiltInTemplates.find('tmpl_cinematic_trailer');
      expect(cinema, isNotNull);
      expect(cinema!.colorGradePreset, ColorGradePreset.tealAndOrange);
    });

    test('Template search filters by query, category, and aspect ratio', () {
      final reelsResults = BuiltInTemplates.search(
        'reels',
        category: TemplateCategory.socialReels,
        aspectRatio: CanvasAspectRatio.portrait9x16,
      );
      expect(reelsResults, isNotEmpty);
      expect(reelsResults.first.id, 'tmpl_reels_fast_paced');

      final arabicQueryResults = BuiltInTemplates.search('يوتيوب');
      expect(arabicQueryResults, isNotEmpty);
      expect(arabicQueryResults.first.id, 'tmpl_youtube_tech_vlog');
    });

    test(
        'Applies YouTube template to ProjectDocument with tracks and invariants',
        () {
      final blankDoc = ProjectDocument(
        id: 'doc_blank',
        name: 'Untitled',
        profile: const ProjectProfile(
          width: 1920,
          height: 1080,
        ),
        timebase:
            const Timebase(ticksPerSecond: 1000000, fpsNum: 30, fpsDen: 1),
        tracks: const [],
        assets: const {},
      );

      final youtubeTemplate = BuiltInTemplates.youtubeTechVlog;
      final applied = service.applyTemplate(
        blankDoc,
        youtubeTemplate,
        newProjectName: 'My YouTube Video',
      );

      expect(applied.name, 'My YouTube Video');
      expect(applied.profile.width, 1920);
      expect(applied.profile.height, 1080);
      expect(applied.tracks.length, youtubeTemplate.tracks.length);

      // Verify DocumentInvariants passes on the template document
      expect(() => DocumentInvariants.validate(applied), returnsNormally);

      // Verify ducking was applied to music track
      final musicTrack = applied.tracks.firstWhere(
        (t) => t.name.toLowerCase().contains('music'),
      );
      expect(musicTrack.gainMb, lessThan(0));
    });

    test('Creates custom template from existing project document', () {
      final doc = BuiltInTemplates.youtubeTechVlog.createProjectDocument();
      final custom = service.createTemplateFromDocument(
        doc,
        name: 'My Custom Vlogger Style',
        nameAr: 'ستايل الفلوجر المخصص',
        category: TemplateCategory.youtube,
      );

      expect(custom.name, 'My Custom Vlogger Style');
      expect(custom.nameAr, 'ستايل الفلوجر المخصص');
      expect(custom.tracks.length, doc.tracks.length);
      expect(custom.aspectRatio, CanvasAspectRatio.landscape16x9);
    });

    test('Applies cinematic color grading across all video tracks', () {
      final doc = BuiltInTemplates.cinematicTrailer.createProjectDocument();
      final graded = service.applyColorGrade(
        doc,
        ColorGradePreset.cyberpunk,
      );

      final videoTrack =
          graded.tracks.firstWhere((t) => t.kind == TrackKind.video);
      expect(videoTrack.clips, isNotEmpty);
      for (final clip in videoTrack.clips) {
        expect(clip.effects.any((e) => e.effectKey == 'color_grade'), isTrue);
      }
      expect(() => DocumentInvariants.validate(graded), returnsNormally);
    });

    test('Reframes canvas from 16:9 Landscape to 9:16 Vertical Portrait', () {
      final landscapeDoc =
          BuiltInTemplates.youtubeTechVlog.createProjectDocument();
      final verticalDoc = service.reframeCanvas(
        landscapeDoc,
        CanvasAspectRatio.portrait9x16,
      );

      expect(verticalDoc.profile.width, 1080);
      expect(verticalDoc.profile.height, 1920);
      expect(() => DocumentInvariants.validate(verticalDoc), returnsNormally);
    });

    test('Generates timed subtitle text layers from transcript', () {
      final doc = BuiltInTemplates.youtubeTechVlog.createProjectDocument();
      const transcript =
          'Welcome back to Shadow Studio the ultimate AI video editor';

      final withSubs = service.generateSubtitles(
        doc,
        transcript,
        wordsPerChunk: 3,
      );

      final overlayTrack = withSubs.tracks.firstWhere(
        (t) => t.kind == TrackKind.overlay,
      );
      expect(overlayTrack.textLayers.any((t) => t.subtitle), isTrue);
      expect(() => DocumentInvariants.validate(withSubs), returnsNormally);
    });

    test('Adds motion graphics element to overlay track', () {
      final doc = BuiltInTemplates.reelsFastPaced.createProjectDocument();
      final motion = BuiltInMotionPresets.kineticHeadline(
        title: 'REVOLUTIONARY AI NLE',
        subtitle: 'MONTAGING AT LIGHT SPEED',
        startTicks: 1000000,
        durationTicks: 3000000,
      );

      final withMotion = service.addMotionElement(doc, motion);
      final overlayTrack = withMotion.tracks.firstWhere(
        (t) => t.kind == TrackKind.overlay,
      );
      expect(
        overlayTrack.textLayers.any(
          (l) => l.text?.contains('REVOLUTIONARY AI NLE') ?? false,
        ),
        isTrue,
      );
      expect(() => DocumentInvariants.validate(withMotion), returnsNormally);
    });

    test('Audits montage rhythm and reports actionable recommendations', () {
      final doc = BuiltInTemplates.reelsFastPaced.createProjectDocument();
      final audit = service.auditMontage(doc);

      expect(audit.totalClips, greaterThan(0));
      expect(audit.pacingScore, inInclusiveRange(10, 100));
      expect(audit.pacingCategory, contains('Fast-Paced'));
      expect(audit.hasDialogue, isTrue);
      expect(audit.hasMusic, isTrue);
      expect(audit.isAudioDucked, isTrue);
      expect(audit.hasMotionOverlays, isTrue);
      expect(audit.recommendationsAr, isA<List<String>>());
      expect(audit.recommendationsEn, isA<List<String>>());
    });
  });
}
