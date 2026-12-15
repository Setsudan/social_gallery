import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:path_provider_platform_interface/path_provider_platform_interface.dart';
import 'package:plugin_platform_interface/plugin_platform_interface.dart';
import 'package:social_gallery/core/cache/thumbnail_disk_cache.dart';

class _FakePathProvider extends Fake
    with MockPlatformInterfaceMixin
    implements PathProviderPlatform {
  Directory? _tempDir;

  @override
  Future<String?> getTemporaryPath() async => _ensureDir().path;

  @override
  Future<String?> getApplicationCachePath() async => _ensureDir().path;

  @override
  Future<String?> getApplicationSupportPath() async => _ensureDir().path;

  @override
  Future<String?> getApplicationDocumentsPath() async => _ensureDir().path;

  @override
  Future<String?> getDownloadsPath() async => _ensureDir().path;

  @override
  Future<List<String>?> getExternalStoragePaths({
    StorageDirectory? type,
  }) async => null;

  @override
  Future<String?> getExternalStoragePath() async => null;

  Directory _ensureDir() {
    final existing = _tempDir;
    if (existing != null) return existing;
    final dir = Directory.systemTemp.createTempSync('thumb_cache_test');
    _tempDir = dir;
    return dir;
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  final fake = _FakePathProvider();
  PathProviderPlatform.instance = fake;

  tearDown(() async {
    await ThumbnailDiskCache.clear();
  });

  group('ThumbnailDiskCache', () {
    test('put then get returns the same bytes', () async {
      const assetId = 'asset-1';
      const edge = 256;
      final bytes = Uint8List.fromList([1, 2, 3, 4, 5]);

      await ThumbnailDiskCache.put(assetId, edge, bytes);
      final result = await ThumbnailDiskCache.get(assetId, edge);

      expect(result, isNotNull);
      expect(result, equals(bytes));
    });

    test('get returns null for missing key', () async {
      final result = await ThumbnailDiskCache.get('nonexistent', 128);
      expect(result, isNull);
    });

    test('different edges are stored separately', () async {
      const assetId = 'asset-2';
      final bytesSmall = Uint8List.fromList([10]);
      final bytesLarge = Uint8List.fromList([20, 21]);

      await ThumbnailDiskCache.put(assetId, 128, bytesSmall);
      await ThumbnailDiskCache.put(assetId, 256, bytesLarge);

      expect(await ThumbnailDiskCache.get(assetId, 128), equals(bytesSmall));
      expect(await ThumbnailDiskCache.get(assetId, 256), equals(bytesLarge));
    });

    test('clear removes all entries', () async {
      const assetId = 'asset-3';
      await ThumbnailDiskCache.put(assetId, 256, Uint8List.fromList([1]));
      expect(await ThumbnailDiskCache.get(assetId, 256), isNotNull);

      await ThumbnailDiskCache.clear();
      expect(await ThumbnailDiskCache.get(assetId, 256), isNull);
    });

    test('sizeBytes is non-negative', () async {
      await ThumbnailDiskCache.put(
        'asset-4',
        256,
        Uint8List.fromList([1, 2, 3]),
      );
      final size = await ThumbnailDiskCache.sizeBytes();
      expect(size, greaterThanOrEqualTo(0));
    });

    test('overwriting same key does not double-count size', () async {
      const assetId = 'asset-overwrite';
      const edge = 256;
      final bytes1 = Uint8List.fromList(List.filled(100, 1));
      final bytes2 = Uint8List.fromList(List.filled(50, 2));

      await ThumbnailDiskCache.put(assetId, edge, bytes1);
      final sizeAfterFirst = await ThumbnailDiskCache.sizeBytes();
      await ThumbnailDiskCache.put(assetId, edge, bytes2);
      final sizeAfterSecond = await ThumbnailDiskCache.sizeBytes();

      // Second put replaces the first; total should shrink, not grow.
      expect(sizeAfterSecond, lessThan(sizeAfterFirst));
      final result = await ThumbnailDiskCache.get(assetId, edge);
      expect(result, equals(bytes2));
    });
  });
}
