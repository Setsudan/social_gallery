import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:crypto/crypto.dart';
import 'package:path_provider/path_provider.dart';

/// Persistent on-disk cache for decoded thumbnail bytes.
///
/// Keyed by `assetId@edge` so different decode sizes do not collide.
/// Lives under the application cache directory and survives app restarts,
/// which means scrolling back through previously-seen media is instant
/// even after the in-memory [ImageCache] has evicted entries.
class ThumbnailDiskCache {
  ThumbnailDiskCache._();

  static const int maxEntries = 2000;
  static const int maxTotalBytes = 120 << 20; // 120 MB

  static Directory? _dir;
  static final Map<String, int> _entrySizes = {};
  static int _totalBytes = 0;
  static bool _initialized = false;

  /// Lazily resolve and create the cache directory.
  static Future<Directory> _ensureDir() async {
    final existing = _dir;
    if (existing != null && await existing.exists()) return existing;
    final cacheRoot = await getApplicationCacheDirectory();
    final dir = Directory('${cacheRoot.path}/thumbs');
    if (!await dir.exists()) {
      await dir.create(recursive: true);
    }
    _dir = dir;
    return dir;
  }

  static String _keyFor(String assetId, int edge) {
    final raw = '$assetId@$edge';
    return md5.convert(utf8.encode(raw)).toString();
  }

  /// Returns cached thumbnail bytes for [assetId] at [edge], or null.
  static Future<Uint8List?> get(String assetId, int edge) async {
    try {
      final dir = await _ensureDir();
      final file = File('${dir.path}/${_keyFor(assetId, edge)}.jpg');
      if (!await file.exists()) return null;
      final bytes = await file.readAsBytes();
      // Refresh LRU ordering.
      _entrySizes.remove(_keyFor(assetId, edge));
      _entrySizes[_keyFor(assetId, edge)] = bytes.length;
      return bytes;
    } catch (_) {
      return null;
    }
  }

  /// Stores decoded thumbnail [bytes] for [assetId] at [edge].
  static Future<void> put(String assetId, int edge, Uint8List bytes) async {
    if (bytes.isEmpty) return;
    try {
      final dir = await _ensureDir();
      final key = _keyFor(assetId, edge);
      final file = File('${dir.path}/$key.jpg');
      await file.writeAsBytes(bytes, flush: false);

      final existing = _entrySizes[key];
      if (existing != null) {
        _totalBytes -= existing;
      }
      _entrySizes[key] = bytes.length;
      _totalBytes += bytes.length;

      if (!_initialized) {
        _initialized = true;
        await _rebuildIndex(dir);
      }

      await _evictIfNeeded(dir);
    } catch (_) {}
  }

  /// Rebuild the in-memory size index by scanning the cache directory once.
  static Future<void> _rebuildIndex(Directory dir) async {
    try {
      _entrySizes.clear();
      _totalBytes = 0;
      await for (final entity in dir.list()) {
        if (entity is! File || !entity.path.endsWith('.jpg')) continue;
        final key = entity.uri.pathSegments.last.replaceAll('.jpg', '');
        final size = await entity.length();
        _entrySizes[key] = size;
        _totalBytes += size;
      }
      await _evictIfNeeded(dir);
    } catch (_) {}
  }

  /// Evict entries until under both the entry-count and byte caps.
  ///
  /// Over the entry cap: evict least-recently-used (front of insertion order).
  /// Over the byte cap only: evict the largest entries first.
  static Future<void> _evictIfNeeded(Directory dir) async {
    if (_entrySizes.length <= maxEntries && _totalBytes <= maxTotalBytes) {
      return;
    }

    final keysToRemove = <String>[];

    // Entry-count overflow — evict oldest (LRU) entries.
    final overCount = _entrySizes.length - maxEntries;
    if (overCount > 0) {
      keysToRemove.addAll(_entrySizes.keys.take(overCount));
    }

    // Byte overflow — evict largest entries until under the byte cap.
    if (_totalBytes > maxTotalBytes) {
      final remaining =
          _entrySizes.entries
              .where((e) => !keysToRemove.contains(e.key))
              .toList()
            ..sort((a, b) => b.value.compareTo(a.value));
      var excess = _totalBytes - maxTotalBytes;
      for (final entry in remaining) {
        if (excess <= 0) break;
        if (!keysToRemove.contains(entry.key)) {
          keysToRemove.add(entry.key);
          excess -= entry.value;
        }
      }
    }

    for (final key in keysToRemove) {
      final size = _entrySizes.remove(key) ?? 0;
      _totalBytes -= size;
      try {
        final file = File('${dir.path}/$key.jpg');
        if (await file.exists()) await file.delete();
      } catch (_) {}
    }
  }

  /// Clear all cached thumbnails.
  static Future<void> clear() async {
    try {
      final dir = _dir;
      if (dir != null && await dir.exists()) {
        await dir.delete(recursive: true);
      }
      _dir = null;
      _entrySizes.clear();
      _totalBytes = 0;
      _initialized = false;
    } catch (_) {}
  }

  /// Approximate total cache size in bytes (for settings UI).
  static Future<int> sizeBytes() async {
    try {
      final dir = await _ensureDir();
      if (!await dir.exists()) return 0;
      var total = 0;
      await for (final entity in dir.list(recursive: true)) {
        if (entity is File) total += await entity.length();
      }
      return total;
    } catch (_) {
      return 0;
    }
  }
}
