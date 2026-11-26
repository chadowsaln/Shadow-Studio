import 'package:editing_core/editing_core.dart';
import 'package:test/test.dart';

void main() {
  group('RippleDeleteClipCommand', () {
    late ProjectDocument doc;

    setUp(() {
      doc = ProjectDocument(
        name: 'test_project',
        profile: ProjectProfile.hd1080p(),
        timebase: Timebase.fps30(),
        tracks: [
          Track(
            id: 'v1',
            name: 'Video 1',
            kind: TrackKind.video,
            position: 0,
            clips: [
              Clip(
                id: 'clip1',
                kind: ClipKind.video,
                timelineStartTicks: 0,
                durationTicks: 1000000, // 1s
                sourceInTicks: 0,
              ),
              Clip(
                id: 'clip2',
                kind: ClipKind.video,
                timelineStartTicks: 1000000,
                durationTicks: 2000000, // 2s
                sourceInTicks: 0,
              ),
              Clip(
                id: 'clip3',
                kind: ClipKind.video,
                timelineStartTicks:
                    4000000, // starts at 4s (has 1s gap after clip2)
                durationTicks: 1000000, // 1s
                sourceInTicks: 0,
              ),
            ],
          ),
          Track(
            id: 'a1',
            name: 'Audio 1',
            kind: TrackKind.audio,
            position: 1,
            clips: [
              Clip(
                id: 'audio1',
                kind: ClipKind.audio,
                timelineStartTicks: 0,
                durationTicks: 1000000,
                sourceInTicks: 0,
              ),
              Clip(
                id: 'audio2',
                kind: ClipKind.audio,
                timelineStartTicks: 3000000,
                durationTicks: 2000000,
                sourceInTicks: 0,
              ),
            ],
          ),
        ],
      );
    });

    test(
        'removes middle clip and ripples subsequent clips left by its duration',
        () {
      final cmd = RippleDeleteClipCommand(trackId: 'v1', clipId: 'clip2');
      final result = cmd.execute(doc);
      final newDoc = result.document;

      // Invariants must pass
      DocumentInvariants.validate(newDoc);

      final track = newDoc.tracks.firstWhere((t) => t.id == 'v1');
      expect(track.clips.length, equals(2));
      expect(track.clips[0].id, equals('clip1'));
      expect(track.clips[0].timelineStartTicks, equals(0));
      expect(track.clips[0].durationTicks, equals(1000000));

      // clip3 was at 4,000,000. clip2 had duration 2,000,000.
      // clip3 should now be at 4,000,000 - 2,000,000 = 2,000,000
      expect(track.clips[1].id, equals('clip3'));
      expect(track.clips[1].timelineStartTicks, equals(2000000));
      expect(track.clips[1].durationTicks, equals(1000000));

      // Audio track was not rippled
      final audioTrack = newDoc.tracks.firstWhere((t) => t.id == 'a1');
      expect(audioTrack.clips[1].timelineStartTicks, equals(3000000));

      // Inverse (Undo) restores original state exactly
      final undoResult = result.inverse.execute(newDoc);
      final restoredDoc = undoResult.document;
      DocumentInvariants.validate(restoredDoc);

      final restoredV1 = restoredDoc.tracks.firstWhere((t) => t.id == 'v1');
      expect(restoredV1.clips.length, equals(3));
      expect(restoredV1.clips.map((c) => c.id).toList(),
          equals(['clip1', 'clip2', 'clip3']));
      expect(restoredV1.clips[1].timelineStartTicks, equals(1000000));
      expect(restoredV1.clips[2].timelineStartTicks, equals(4000000));
    });

    test('rippleAllTracks shifts subsequent clips across all tracks', () {
      final cmd = RippleDeleteClipCommand(
        trackId: 'v1',
        clipId: 'clip2',
        rippleAllTracks: true,
      );
      final result = cmd.execute(doc);
      final newDoc = result.document;
      DocumentInvariants.validate(newDoc);

      final v1 = newDoc.tracks.firstWhere((t) => t.id == 'v1');
      expect(v1.clips.length, equals(2));
      expect(v1.clips[1].timelineStartTicks, equals(2000000));

      final a1 = newDoc.tracks.firstWhere((t) => t.id == 'a1');
      // audio2 was at 3,000,000 (>= splitPoint 3,000,000). Shifted left by 2,000,000 -> 1,000,000
      expect(a1.clips[1].timelineStartTicks, equals(1000000));

      // Undo restores all tracks
      final undoResult = result.inverse.execute(newDoc);
      final restoredDoc = undoResult.document;
      DocumentInvariants.validate(restoredDoc);

      final restoredA1 = restoredDoc.tracks.firstWhere((t) => t.id == 'a1');
      expect(restoredA1.clips[1].timelineStartTicks, equals(3000000));
    });
  });
}
