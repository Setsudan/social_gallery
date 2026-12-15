import 'dart:async';
import 'dart:io';
import 'dart:ui' as ui;

import 'package:social_gallery/core/cache/thumbnail_disk_cache.dart';
import 'package:social_gallery/core/media/asset_entity_cache.dart';
import 'package:social_gallery/core/media/asset_media_loader.dart';
import 'package:social_gallery/core/media/jxl_codec.dart';
import 'package:social_gallery/core/platform/desktop_gallery_platform.dart';

/// Pre-decodes recent thumbnails so the gallery feels instant on reopen.
class ThumbnailWarmupService {
  static const defaultWarmCount = 24;
  static const _thumbnailEdge = 256;

  Future<void> warmAssetIds(
    Iterable<String> assetIds, {
    int limit = defaultWarmCount,
  }) async {
    final ids = assetIds.take(limit).toList(growable: false);
    if (ids.isEmpty) return;

    if (usesFilesystemGallery) {
      await _warmWindowsFiles(ids);
      return;
    }

    for (final id in ids) {
      try {
        final entity = await AssetEntityCache.resolve(id);
        if (entity == null ||
            !AssetMediaLoader.canUseAssetImageProvider(entity)) {
          continue;
        }
        final size = AssetMediaLoader.thumbnailSizeForEntity(
          entity,
          maxEdge: _thumbnailEdge,
        );
        final data = await entity.thumbnailDataWithSize(size);
        if (data != null) {
          unawaited(ThumbnailDiskCache.put(id, _thumbnailEdge, data));
        }
      } catch (_) {}
      await Future<void>.delayed(Duration.zero);
    }
  }

  Future<void> _warmWindowsFiles(List<String> paths) async {
    for (final path in paths) {
      try {
        final bytes = await File(path).readAsBytes();
        final codec = await instantiateRasterCodec(
          bytes,
          targetWidth: _thumbnailEdge,
          targetHeight: _thumbnailEdge,
        );
        final frame = await codec.getNextFrame();
        try {
          final data = await frame.image.toByteData(
            format: ui.ImageByteFormat.png,
          );
          if (data != null) {
            unawaited(
              ThumbnailDiskCache.put(
                path,
                _thumbnailEdge,
                data.buffer.asUint8List(),
              ),
            );
          }
        } finally {
          frame.image.dispose();
        }
        codec.dispose();
      } catch (_) {}
      await Future<void>.delayed(Duration.zero);
    }
  }
}
