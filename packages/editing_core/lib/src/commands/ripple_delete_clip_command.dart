import '../error/shadow_error.dart';
import '../model/clip.dart';
import '../model/project_document.dart';
import '../model/track.dart';
import 'edit_command.dart';

/// Pure command to remove a clip and ripple-shift subsequent clips left to close the gap.
class RippleDeleteClipCommand implements EditCommand {
  final String trackId;
  final String clipId;
  final bool rippleAllTracks;

  const RippleDeleteClipCommand({
    required this.trackId,
    required this.clipId,
    this.rippleAllTracks = false,
  });

  @override
  String get name => 'clip.ripple_delete';

  @override
  CommandResult execute(ProjectDocument document) {
    final trackIndex = document.tracks.indexWhere((t) => t.id == trackId);
    if (trackIndex == -1) {
      throw ShadowError.invalidOperation('Track with ID "$trackId" not found');
    }

    final track = document.tracks[trackIndex];
    final clipIndex = track.clips.indexWhere((c) => c.id == clipId);
    if (clipIndex == -1) {
      throw ShadowError.invalidOperation(
        'Clip with ID "$clipId" not found on track "$trackId"',
      );
    }

    final targetClip = track.clips[clipIndex];
    final shiftTicks = targetClip.durationTicks;
    final splitPoint = targetClip.timelineEndTicks;

    final updatedTracks = <Track>[];
    for (int i = 0; i < document.tracks.length; i++) {
      final currentTrack = document.tracks[i];
      final isTargetTrack = i == trackIndex;

      if (!isTargetTrack && !rippleAllTracks) {
        updatedTracks.add(currentTrack);
        continue;
      }

      final newClips = <Clip>[];
      for (final clip in currentTrack.clips) {
        if (isTargetTrack && clip.id == clipId) {
          continue; // Remove the target clip
        }

        if (clip.timelineStartTicks >= splitPoint) {
          // Shift left by target clip duration
          final newStart = clip.timelineStartTicks - shiftTicks;
          newClips.add(clip.copyWith(timelineStartTicks: newStart));
        } else {
          newClips.add(clip);
        }
      }

      // Check for overlapping clips if rippleAllTracks shifted clips
      if (rippleAllTracks && !isTargetTrack) {
        for (int c = 0; c < newClips.length - 1; c++) {
          if (newClips[c].timelineEndTicks >
              newClips[c + 1].timelineStartTicks) {
            throw ShadowError.invalidOperation(
              'Ripple delete causes clip overlap on track "${currentTrack.id}"',
            );
          }
        }
      }

      updatedTracks.add(currentTrack.copyWith(clips: newClips));
    }

    final newDoc = document.copyWith(tracks: updatedTracks);
    final inverse = RestoreRippleDeleteCommand(
      trackId: trackId,
      removedClip: targetClip,
      shiftTicks: shiftTicks,
      splitPoint: splitPoint,
      rippleAllTracks: rippleAllTracks,
    );

    return CommandResult(document: newDoc, inverse: inverse);
  }

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is RippleDeleteClipCommand &&
          runtimeType == other.runtimeType &&
          trackId == other.trackId &&
          clipId == other.clipId &&
          rippleAllTracks == other.rippleAllTracks;

  @override
  int get hashCode => Object.hash(trackId, clipId, rippleAllTracks);

  @override
  String toString() =>
      'RippleDeleteClipCommand(trackId: $trackId, clipId: $clipId, rippleAllTracks: $rippleAllTracks)';
}

/// Exact inverse command to restore a ripple-deleted clip and slide subsequent clips right.
class RestoreRippleDeleteCommand implements EditCommand {
  final String trackId;
  final Clip removedClip;
  final int shiftTicks;
  final int splitPoint;
  final bool rippleAllTracks;

  const RestoreRippleDeleteCommand({
    required this.trackId,
    required this.removedClip,
    required this.shiftTicks,
    required this.splitPoint,
    required this.rippleAllTracks,
  });

  @override
  String get name => 'clip.restore_ripple_delete';

  @override
  CommandResult execute(ProjectDocument document) {
    final trackIndex = document.tracks.indexWhere((t) => t.id == trackId);
    if (trackIndex == -1) {
      throw ShadowError.invalidOperation('Track with ID "$trackId" not found');
    }

    final cutoff = splitPoint - shiftTicks;
    final updatedTracks = <Track>[];

    for (int i = 0; i < document.tracks.length; i++) {
      final currentTrack = document.tracks[i];
      final isTargetTrack = i == trackIndex;

      if (!isTargetTrack && !rippleAllTracks) {
        updatedTracks.add(currentTrack);
        continue;
      }

      final newClips = <Clip>[];
      for (final clip in currentTrack.clips) {
        if (clip.timelineStartTicks >= cutoff) {
          final newStart = clip.timelineStartTicks + shiftTicks;
          newClips.add(clip.copyWith(timelineStartTicks: newStart));
        } else {
          newClips.add(clip);
        }
      }

      if (isTargetTrack) {
        newClips.add(removedClip);
        newClips.sort(
            (a, b) => a.timelineStartTicks.compareTo(b.timelineStartTicks));
      }

      updatedTracks.add(currentTrack.copyWith(clips: newClips));
    }

    final newDoc = document.copyWith(tracks: updatedTracks);
    final inverse = RippleDeleteClipCommand(
      trackId: trackId,
      clipId: removedClip.id,
      rippleAllTracks: rippleAllTracks,
    );

    return CommandResult(document: newDoc, inverse: inverse);
  }

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is RestoreRippleDeleteCommand &&
          runtimeType == other.runtimeType &&
          trackId == other.trackId &&
          removedClip == other.removedClip &&
          shiftTicks == other.shiftTicks &&
          splitPoint == other.splitPoint &&
          rippleAllTracks == other.rippleAllTracks;

  @override
  int get hashCode => Object.hash(
      trackId, removedClip, shiftTicks, splitPoint, rippleAllTracks);

  @override
  String toString() =>
      'RestoreRippleDeleteCommand(trackId: $trackId, clipId: ${removedClip.id})';
}
