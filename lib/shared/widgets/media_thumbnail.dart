import 'dart:io';
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:photo_manager/photo_manager.dart';
import 'package:social_gallery/core/cache/thumbnail_disk_cache.dart';
import 'package:social_gallery/core/media/asset_entity_cache.dart';
import 'package:social_gallery/core/media/asset_media_loader.dart';
import 'package:social_gallery/core/media/jxl_codec.dart';
import 'package:social_gallery/core/media/thumbnail_decode.dart';
import 'package:social_gallery/core/platform/desktop_gallery_platform.dart';
import 'package:social_gallery/domain/models/backup_state.dart';
import 'package:social_gallery/shared/widgets/media_backup_badge.dart';

/// Media Thumbnail.
class MediaThumbnail extends StatefulWidget {
  const MediaThumbnail({
    super.key,
    required this.assetId,
    this.fit = BoxFit.cover,
    this.showVideoBadge = false,
    this.locked = false,
    this.heroTag,
    this.maxThumbnailEdge,
    this.backupState,
    this.cloudBackedUp = false,
  });

  final String assetId;
  final BoxFit fit;
  final bool showVideoBadge;
  final bool locked;
  final String? heroTag;

  /// Optional ceiling for decode size. When set, still respects layout width
  /// so small cells do not decode oversized bitmaps.
  final int? maxThumbnailEdge;
  final MediaBackupState? backupState;
  final bool cloudBackedUp;

  @override
  State<MediaThumbnail> createState() => _MediaThumbnailState();
}

class _MediaThumbnailState extends State<MediaThumbnail> {
  Future<AssetEntity?>? _entityFuture;
  AssetEntity? _resolvedEntity;

  @override
  void initState() {
    super.initState();
    _bindAsset(widget.assetId);
  }

  @override
  void didUpdateWidget(MediaThumbnail oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.assetId != widget.assetId) {
      _bindAsset(widget.assetId);
    }
  }

  void _bindAsset(String assetId) {
    final peeked = AssetEntityCache.peek(assetId);
    if (peeked != null) {
      _resolvedEntity = peeked;
      _entityFuture = null;
      return;
    }
    _resolvedEntity = null;
    _entityFuture = AssetEntityCache.resolve(assetId);
  }

  List<Widget> _overlayBadges({required bool isVideo}) {
    final showBackup =
        !usesFilesystemGallery &&
        (widget.backupState != null || widget.cloudBackedUp);
    return [
      if (showBackup)
        MediaBackupBadge(
          state: widget.backupState,
          cloudBackedUp: widget.cloudBackedUp,
        ),
      if (isVideo)
        const Positioned(
          right: 4,
          bottom: 4,
          child: Icon(Icons.videocam, color: Colors.white, size: 18),
        ),
    ];
  }

  int _resolveMaxEdge(BoxConstraints constraints) {
    final width = constraints.maxWidth;
    final dpr = MediaQuery.devicePixelRatioOf(context);
    final fromLayout = (!width.isFinite || width <= 0)
        ? 256
        : (width * dpr).ceil();
    final capped = widget.maxThumbnailEdge == null
        ? fromLayout.clamp(96, 512)
        : math.min(fromLayout, widget.maxThumbnailEdge!).clamp(96, 1080);
    return snapThumbnailEdge(capped);
  }

  Widget _buildEntityThumb(AssetEntity entity) {
    final isVideo = widget.showVideoBadge || AssetMediaLoader.isVideo(entity);
    final placeholder = Theme.of(context).colorScheme.surfaceContainerHigh;

    return LayoutBuilder(
      builder: (context, constraints) {
        final maxEdge = _resolveMaxEdge(constraints);
        final thumbnail = AssetMediaLoader.buildThumbnail(
          entity: entity,
          fit: widget.fit,
          thumbnailSize: AssetMediaLoader.thumbnailSizeForEntity(
            entity,
            maxEdge: maxEdge,
          ),
        );

        return Stack(
          fit: StackFit.expand,
          children: [
            // Stable underlay so decode completion paints over instead of popping.
            ColoredBox(color: placeholder),
            widget.heroTag != null
                ? Hero(tag: widget.heroTag!, child: thumbnail)
                : thumbnail,
            ..._overlayBadges(isVideo: isVideo),
          ],
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    if (widget.locked) {
      return ColoredBox(
        color: Theme.of(context).colorScheme.surfaceContainerHighest,
        child: const Center(child: Icon(Icons.lock)),
      );
    }

    if (usesFilesystemGallery) {
      return _buildWindowsThumbnail(context);
    }

    final syncEntity = _resolvedEntity ?? AssetEntityCache.peek(widget.assetId);
    if (syncEntity != null) {
      return _buildEntityThumb(syncEntity);
    }

    return FutureBuilder<AssetEntity?>(
      future: _entityFuture,
      builder: (context, snapshot) {
        final entity = snapshot.data;
        if (entity == null) {
          return ColoredBox(
            color: Theme.of(context).colorScheme.surfaceContainerHigh,
            child: snapshot.connectionState == ConnectionState.done
                ? const Center(child: Icon(Icons.broken_image_outlined))
                : null,
          );
        }

        return _buildEntityThumb(entity);
      },
    );
  }

  Widget _buildWindowsThumbnail(BuildContext context) {
    final isWinVideo =
        widget.assetId.toLowerCase().endsWith('.mp4') ||
        widget.assetId.toLowerCase().endsWith('.mov') ||
        widget.assetId.toLowerCase().endsWith('.mkv') ||
        widget.assetId.toLowerCase().endsWith('.webm') ||
        widget.assetId.toLowerCase().endsWith('.avi');
    final isVideo = widget.showVideoBadge || isWinVideo;

    return LayoutBuilder(
      builder: (context, constraints) {
        final maxEdge = _resolveMaxEdge(constraints);
        final Widget thumbnail;
        if (isWinVideo) {
          thumbnail = ColoredBox(
            color: Theme.of(context).colorScheme.surfaceContainerHigh,
            child: const Center(child: Icon(Icons.videocam_outlined, size: 36)),
          );
        } else {
          thumbnail = SizedBox.expand(
            child: _DiskCachedFilesystemImage(
              path: widget.assetId,
              edge: maxEdge,
              fit: widget.fit,
              placeholderColor: Theme.of(
                context,
              ).colorScheme.surfaceContainerHigh,
            ),
          );
        }

        return Stack(
          fit: StackFit.expand,
          children: [
            widget.heroTag != null
                ? Hero(tag: widget.heroTag!, child: thumbnail)
                : thumbnail,
            ..._overlayBadges(isVideo: isVideo),
          ],
        );
      },
    );
  }
}

/// Filesystem thumbnail that checks [ThumbnailDiskCache] before falling back
/// to a full [FileImage] decode. Disk hits paint instantly on cold start and
/// after in-memory cache eviction.
class _DiskCachedFilesystemImage extends StatefulWidget {
  const _DiskCachedFilesystemImage({
    required this.path,
    required this.edge,
    required this.fit,
    required this.placeholderColor,
  });

  final String path;
  final int edge;
  final BoxFit fit;
  final Color placeholderColor;

  @override
  State<_DiskCachedFilesystemImage> createState() =>
      _DiskCachedFilesystemImageState();
}

class _DiskCachedFilesystemImageState
    extends State<_DiskCachedFilesystemImage> {
  Future<Uint8List?>? _diskFuture;

  @override
  void initState() {
    super.initState();
    _diskFuture = ThumbnailDiskCache.get(widget.path, widget.edge);
  }

  @override
  void didUpdateWidget(covariant _DiskCachedFilesystemImage oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.path != widget.path || oldWidget.edge != widget.edge) {
      _diskFuture = ThumbnailDiskCache.get(widget.path, widget.edge);
    }
  }

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<Uint8List?>(
      future: _diskFuture,
      builder: (context, snapshot) {
        if (snapshot.connectionState == ConnectionState.done &&
            snapshot.data != null) {
          return Image(
            image: MemoryImage(snapshot.data!),
            fit: widget.fit,
            filterQuality: FilterQuality.low,
            gaplessPlayback: true,
            errorBuilder: (context, error, stackTrace) => _fallback(),
          );
        }
        if (snapshot.connectionState == ConnectionState.done) {
          // Disk miss — use the standard filesystem image path.
          return _fallback();
        }
        // Disk lookup in flight — show placeholder, then swap.
        return ColoredBox(color: widget.placeholderColor);
      },
    );
  }

  Widget _fallback() {
    return buildFilesystemImage(
      file: File(widget.path),
      fit: widget.fit,
      cacheWidth: widget.edge,
      filterQuality: FilterQuality.low,
      gaplessPlayback: true,
      errorBuilder: (context, error, stackTrace) => ColoredBox(
        color: widget.placeholderColor,
        child: const Center(child: Icon(Icons.broken_image_outlined)),
      ),
    );
  }
}
