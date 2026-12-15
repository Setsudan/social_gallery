import 'dart:async';
import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/widgets.dart';
import 'package:photo_manager/photo_manager.dart';
import 'package:photo_manager_image_provider/photo_manager_image_provider.dart';
import 'package:social_gallery/core/cache/thumbnail_disk_cache.dart';
import 'package:social_gallery/core/media/asset_entity_cache.dart';
import 'package:social_gallery/core/media/asset_media_loader.dart';
import 'package:social_gallery/core/media/jxl_codec.dart';
import 'package:social_gallery/core/platform/desktop_gallery_platform.dart';

/// Prefetches upcoming grid/feed thumbnails without blocking the UI isolate.
///
/// Resolves [AssetEntity]s into [AssetEntityCache] and warms OS / Flutter
/// image caches so tiles that enter the viewport soon can paint immediately.
class ThumbnailPrefetcher {
  ThumbnailPrefetcher._();

  static final ThumbnailPrefetcher instance = ThumbnailPrefetcher._();

  // Keep ahead windows modest: larger values decode far off-screen thumbs on
  // the UI isolate and compete with visible tiles during flings.
  static const int defaultAheadCount = 16;
  static const int defaultBehindCount = 6;
  static const Duration _throttle = Duration(milliseconds: 120);
  static const int _warmedCap = 384;

  bool _running = false;
  Timer? _throttleTimer;
  List<String> _pendingIds = const [];
  int _pendingEdge = 256;
  BuildContext? _pendingContext;
  int _lastFirstVisible = 0;
  final Set<String> _warmed = {};
  final List<String> _warmedOrder = [];

  /// Warm a trailing window of asset ids (e.g. right after pagination).
  void warm(
    Iterable<String> assetIds, {
    int limit = defaultAheadCount,
    int thumbnailEdge = 256,
    BuildContext? context,
  }) {
    final ids = assetIds.take(limit).toList(growable: false);
    if (ids.isEmpty) return;
    _enqueue(ids, thumbnailEdge: thumbnailEdge, context: context);
  }

  /// Throttled scroll-driven prefetch from an estimated first-visible index.
  ///
  /// Prefetches a window ahead of the viewport, plus a smaller behind window
  /// when scrolling upward so reverse flings hit warm cache.
  void scheduleFromScroll({
    required List<String> assetIds,
    required int firstVisibleIndex,
    required int thumbnailEdge,
    BuildContext? context,
    int aheadCount = defaultAheadCount,
    int behindCount = defaultBehindCount,
  }) {
    if (assetIds.isEmpty) return;
    final scrollingUp = firstVisibleIndex < _lastFirstVisible;
    _lastFirstVisible = firstVisibleIndex;

    final effectiveBehind = scrollingUp ? behindCount : behindCount ~/ 2;
    final start = (firstVisibleIndex - effectiveBehind).clamp(
      0,
      assetIds.length,
    );
    final end = (firstVisibleIndex + aheadCount).clamp(0, assetIds.length);
    if (start >= end) return;
    final slice = assetIds.sublist(start, end);
    _throttleTimer?.cancel();
    _throttleTimer = Timer(_throttle, () {
      _enqueue(slice, thumbnailEdge: thumbnailEdge, context: context);
    });
  }

  /// Grid helper: estimate first visible index from scroll pixels.
  void scheduleForGrid({
    required ScrollMetrics metrics,
    required List<String> assetIds,
    required int crossAxisCount,
    required double mainAxisExtent,
    required int thumbnailEdge,
    BuildContext? context,
    int aheadCount = defaultAheadCount,
    int behindCount = defaultBehindCount,
  }) {
    if (mainAxisExtent <= 0 || crossAxisCount <= 0) return;
    final firstRow = (metrics.pixels / mainAxisExtent).floor().clamp(
      0,
      1 << 20,
    );
    final firstIndex = firstRow * crossAxisCount;
    scheduleFromScroll(
      assetIds: assetIds,
      firstVisibleIndex: firstIndex,
      thumbnailEdge: thumbnailEdge,
      context: context,
      aheadCount: aheadCount,
      behindCount: behindCount,
    );
  }

  void _enqueue(
    List<String> ids, {
    required int thumbnailEdge,
    BuildContext? context,
  }) {
    // Skip no-op updates that would only restart the same window.
    if (_sameWindow(ids, thumbnailEdge)) return;

    _pendingIds = ids;
    _pendingEdge = thumbnailEdge;
    _pendingContext = context;
    if (!_running) {
      unawaited(_pump());
    }
  }

  bool _sameWindow(List<String> ids, int edge) {
    if (edge != _pendingEdge) return false;
    if (ids.length != _pendingIds.length) return false;
    if (ids.isEmpty) return true;
    if (ids.first != _pendingIds.first) return false;
    if (ids.last != _pendingIds.last) return false;
    return true;
  }

  /// Number of thumbnails warmed concurrently. Small enough to avoid
  /// saturating the platform channel / codec threads, large enough that a
  /// fast fling does not outrun the prefetcher.
  static const int _concurrency = 4;

  Future<void> _pump() async {
    if (_running) return;
    _running = true;
    try {
      while (_pendingIds.isNotEmpty) {
        final ids = _pendingIds;
        final edge = _pendingEdge;
        final context = _pendingContext;
        // Claim this batch so newer scroll windows can queue without canceling
        // the items currently being warmed.
        _pendingIds = const [];

        // Filter out already-warmed ids up front so we don't spawn no-op futures.
        final todo = <String>[];
        for (final id in ids) {
          final key = '$id@$edge';
          if (!_warmed.contains(key)) todo.add(id);
        }

        // Process in small concurrent batches. Each batch yields to the event
        // loop so scroll input stays responsive between batches.
        for (
          var batchStart = 0;
          batchStart < todo.length;
          batchStart += _concurrency
        ) {
          // Newer window arrived — finish current batch, then switch.
          if (_pendingIds.isNotEmpty && batchStart > 0) break;

          final batchEnd = (batchStart + _concurrency).clamp(0, todo.length);
          final batch = todo.sublist(batchStart, batchEnd);
          await Future.wait(
            batch.map((id) async {
              final key = '$id@$edge';
              try {
                await _warmOne(
                  id,
                  edge: edge,
                  context: _pendingContext ?? context,
                );
                _markWarmed(key);
              } catch (_) {}
            }),
          );

          // Yield after every batch so scroll input stays responsive.
          await Future<void>.delayed(Duration.zero);
        }
      }
    } finally {
      _running = false;
      if (_pendingIds.isNotEmpty) {
        unawaited(_pump());
      }
    }
  }

  void _markWarmed(String key) {
    if (_warmed.add(key)) {
      _warmedOrder.add(key);
      while (_warmedOrder.length > _warmedCap) {
        final oldest = _warmedOrder.removeAt(0);
        _warmed.remove(oldest);
      }
    }
  }

  Future<void> _warmOne(
    String assetId, {
    required int edge,
    BuildContext? context,
  }) async {
    if (usesFilesystemGallery) {
      final lower = assetId.toLowerCase();
      if (lower.endsWith('.mp4') ||
          lower.endsWith('.mov') ||
          lower.endsWith('.mkv') ||
          lower.endsWith('.webm') ||
          lower.endsWith('.avi')) {
        return;
      }
      // Avoid existsSync on the UI isolate during scroll-driven warm.
      final provider = ResizeImage.resizeIfNeeded(
        edge,
        null,
        FileImage(File(assetId)),
      );
      if (context != null && context.mounted) {
        await precacheImage(provider, context);
      } else {
        final stream = provider.resolve(ImageConfiguration.empty);
        final completer = Completer<void>();
        late ImageStreamListener listener;
        listener = ImageStreamListener(
          (image, synchronousCall) {
            stream.removeListener(listener);
            completer.complete();
          },
          onError: (exception, stackTrace) {
            stream.removeListener(listener);
            completer.complete();
          },
        );
        stream.addListener(listener);
        await completer.future;
      }
      // Also persist the decoded thumbnail to disk cache so cold starts
      // and in-memory cache evictions still hit fast storage.
      await _persistFilesystemThumb(assetId, edge);
      return;
    }

    final entity = await AssetEntityCache.resolve(assetId);
    if (entity == null) return;
    if (!AssetMediaLoader.canUseAssetImageProvider(entity)) {
      return;
    }

    final size = AssetMediaLoader.thumbnailSizeForEntity(entity, maxEdge: edge);
    final provider = AssetEntityImageProvider(
      entity,
      isOriginal: false,
      thumbnailSize: size,
    );
    if (context != null && context.mounted) {
      await precacheImage(provider, context);
    } else {
      // Touch OS thumbnail cache even without a BuildContext.
      final data = await entity.thumbnailDataWithSize(size);
      // Persist raw thumbnail bytes to disk cache.
      if (data != null) {
        unawaited(ThumbnailDiskCache.put(assetId, edge, data));
      }
    }
  }

  /// Decode a filesystem image to thumbnail bytes and write to disk cache.
  Future<void> _persistFilesystemThumb(String path, int edge) async {
    try {
      final file = File(path);
      if (!await file.exists()) return;
      final bytes = await file.readAsBytes();
      if (bytes.isEmpty) return;
      final codec = await instantiateRasterCodec(
        bytes,
        targetWidth: edge,
        targetHeight: edge,
      );
      final frame = await codec.getNextFrame();
      try {
        final data = await frame.image.toByteData(
          format: ui.ImageByteFormat.png,
        );
        if (data != null) {
          await ThumbnailDiskCache.put(path, edge, data.buffer.asUint8List());
        }
      } finally {
        frame.image.dispose();
        codec.dispose();
      }
    } catch (_) {}
  }

  void dispose() {
    _throttleTimer?.cancel();
    _pendingIds = const [];
    _warmed.clear();
    _warmedOrder.clear();
  }
}
