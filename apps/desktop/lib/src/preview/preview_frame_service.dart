import 'dart:async';
import 'dart:collection';
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart';
import 'package:media_core/media_core.dart';

/// Decodes and caches preview frames for the timeline playhead.
///
/// Frames are requested by source path + source tick and decoded off the UI
/// isolate by [MediaWorker.extractFrame]. The cache is a small LRU so scrubbing
/// back and forth stays instant without unbounded memory growth.
class PreviewFrameService {
  final MediaWorker worker;

  /// Requested decode width; height follows the source aspect ratio.
  final int decodeWidth;

  final int cacheCapacity;

  final LinkedHashMap<String, ui.Image> _cache = LinkedHashMap();
  final Map<String, Future<ui.Image?>> _inFlight = {};

  int _hits = 0;
  int _misses = 0;
  int _failures = 0;

  PreviewFrameService({
    required this.worker,
    this.decodeWidth = 1280,
    this.cacheCapacity = 48,
  });

  int get hits => _hits;
  int get misses => _misses;
  int get failures => _failures;
  int get cachedFrames => _cache.length;

  static String keyFor({
    required String sourcePath,
    required int sourceTick,
  }) =>
      '$sourcePath::$sourceTick';

  /// Returns the decoded frame for [sourceTick], or null when the source cannot
  /// be decoded (missing media, corrupt file, worker offline).
  Future<ui.Image?> frameFor({
    required String sourcePath,
    required int sourceTick,
  }) {
    final key = keyFor(sourcePath: sourcePath, sourceTick: sourceTick);
    final cached = _cache.remove(key);
    if (cached != null) {
      _cache[key] = cached; // refresh LRU position
      _hits++;
      return Future.value(cached);
    }

    final pending = _inFlight[key];
    if (pending != null) return pending;

    _misses++;
    final future = _decode(sourcePath, sourceTick).then((image) {
      if (image != null) _store(key, image);
      return image;
    }).whenComplete(() {
      _inFlight.remove(key);
    });
    _inFlight[key] = future;
    return future;
  }

  Future<ui.Image?> _decode(String sourcePath, int sourceTick) async {
    try {
      final bytes = await worker.extractFrame(
        sourcePath,
        atTick: sourceTick,
        width: decodeWidth,
      );
      final codec = await ui.instantiateImageCodec(bytes);
      try {
        final frame = await codec.getNextFrame();
        return frame.image;
      } finally {
        codec.dispose();
      }
    } catch (error) {
      _failures++;
      debugPrint('PreviewFrameService: frame decode failed: $error');
      return null;
    }
  }

  void _store(String key, ui.Image image) {
    final evicted = _cache.remove(key);
    evicted?.dispose();
    _cache[key] = image;
    while (_cache.length > cacheCapacity) {
      final oldestKey = _cache.keys.first;
      _cache.remove(oldestKey)?.dispose();
    }
  }

  void clear() {
    for (final image in _cache.values) {
      image.dispose();
    }
    _cache.clear();
  }

  void dispose() => clear();
}
