import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:social_gallery/core/analysis/media_analysis_service.dart';
import 'package:social_gallery/core/auth/biometric_service.dart';
import 'package:social_gallery/core/auth/folder_unlock_store.dart';
import 'package:social_gallery/core/cache/cache_service.dart';
import 'package:social_gallery/core/cache/thumbnail_warmup_service.dart';
import 'package:social_gallery/core/permissions/media_permission_service.dart';
import 'package:social_gallery/core/permissions/storage_access_service.dart';
import 'package:social_gallery/data/datasources/photo_manager_datasource.dart';
import 'package:social_gallery/data/local/app_database.dart';
import 'package:social_gallery/data/repositories/folder_repository.dart';
import 'package:social_gallery/data/repositories/media_analysis_repository.dart';
import 'package:social_gallery/data/repositories/media_repository.dart';
import 'package:social_gallery/data/repositories/media_sync_repository.dart';
import 'package:social_gallery/core/sync/media_sync_service.dart';
import 'package:social_gallery/data/repositories/organize_repository.dart';
import 'package:social_gallery/data/repositories/preferences_repository.dart';
import 'package:social_gallery/data/repositories/travel_mode_repository.dart';
import 'package:social_gallery/domain/models/folder_info.dart';
import 'package:social_gallery/domain/models/media_item.dart';
import 'package:social_gallery/domain/models/travel_mode.dart' as domain;
import 'package:social_gallery/domain/usecases/build_organize_queue.dart';
import 'package:social_gallery/domain/usecases/compute_shooting_stats.dart';
import 'package:social_gallery/domain/usecases/find_duplicate_groups.dart';
import 'package:social_gallery/domain/usecases/find_similar_groups.dart';
import 'package:social_gallery/domain/usecases/score_low_quality.dart';
import 'package:social_gallery/domain/usecases/suggest_keep_best.dart';
import 'package:social_gallery/domain/usecases/travel_mode_use_case.dart';

/// Riverpod provider for shared preferences.
final sharedPreferencesProvider = Provider<SharedPreferences>((ref) {
  throw UnimplementedError('SharedPreferences not initialized');
});

/// Riverpod provider for database.
final databaseProvider = Provider<AppDatabase>((ref) {
  final database = AppDatabase();
  ref.onDispose(database.close);
  Future.microtask(() => database.repairFolderCovers());
  return database;
});

/// Riverpod provider for media permission service.
final mediaPermissionServiceProvider = Provider(
  (ref) => MediaPermissionService(),
);

/// Riverpod provider for storage access service.
final storageAccessServiceProvider = Provider((ref) => StorageAccessService());

/// Riverpod provider for biometric service.
final biometricServiceProvider = Provider((ref) => BiometricService());

/// Riverpod provider for folder unlock store.
final folderUnlockStoreProvider = ChangeNotifierProvider<FolderUnlockStore>((
  ref,
) {
  final store = FolderUnlockStore();
  ref.onDispose(store.dispose);
  return store;
});

/// Riverpod provider for preferences repository.
final preferencesRepositoryProvider = Provider((ref) {
  return PreferencesRepository(ref.watch(sharedPreferencesProvider));
});

/// Riverpod provider for photo manager datasource.
final photoManagerDatasourceProvider = Provider(
  (ref) => PhotoManagerDatasource(ref.watch(preferencesRepositoryProvider)),
);

/// Riverpod provider for media sync repository.
final mediaSyncRepositoryProvider = Provider((ref) {
  return MediaSyncRepository(ref.watch(databaseProvider));
});

/// Riverpod provider for media sync service.
final mediaSyncServiceProvider = Provider((ref) {
  return MediaSyncService(
    ref.watch(mediaSyncRepositoryProvider),
    ref.watch(photoManagerDatasourceProvider),
    ref.watch(preferencesRepositoryProvider),
  );
});

/// Riverpod provider for media repository.
final mediaRepositoryProvider = Provider((ref) {
  return MediaRepository(
    ref.watch(databaseProvider),
    ref.watch(photoManagerDatasourceProvider),
    ref.watch(preferencesRepositoryProvider),
    syncService: ref.watch(mediaSyncServiceProvider),
  );
});

/// Riverpod provider for folder repository.
final folderRepositoryProvider = Provider((ref) {
  return FolderRepository(ref.watch(databaseProvider));
});

/// Riverpod provider for travel mode repository.
final travelModeRepositoryProvider = Provider((ref) {
  return TravelModeRepository(ref.watch(databaseProvider));
});

/// Riverpod provider for travel mode use case.
final travelModeUseCaseProvider = Provider((ref) {
  return TravelModeUseCase(ref.watch(travelModeRepositoryProvider));
});

/// Riverpod provider for cache service.
final cacheServiceProvider = Provider((ref) => CacheService());

/// Riverpod provider for thumbnail warmup service.
final thumbnailWarmupServiceProvider = Provider(
  (ref) => ThumbnailWarmupService(),
);

/// Riverpod provider for find duplicate groups.
final findDuplicateGroupsProvider = Provider((ref) => FindDuplicateGroups());

/// Riverpod provider for suggest keep best.
final suggestKeepBestProvider = Provider((ref) => SuggestKeepBest());

/// Riverpod provider for organize repository.
final organizeRepositoryProvider = Provider((ref) {
  return OrganizeRepository(ref.watch(sharedPreferencesProvider));
});

/// Reactive organize batch size for settings UI (backed by [OrganizeRepository]).
final organizeBatchSizeProvider = StateProvider<int>((ref) {
  return ref.read(organizeRepositoryProvider).batchSize;
});

/// Riverpod provider for media analysis repository.
final mediaAnalysisRepositoryProvider = Provider((ref) {
  return MediaAnalysisRepository(ref.watch(databaseProvider));
});

/// Riverpod provider for media analysis service.
final mediaAnalysisServiceProvider = Provider((ref) => MediaAnalysisService());

/// Riverpod provider for build organize queue.
final buildOrganizeQueueProvider = Provider((ref) => BuildOrganizeQueue());

/// Riverpod provider for find similar groups.
final findSimilarGroupsProvider = Provider((ref) => FindSimilarGroups());

/// Riverpod provider for score low quality.
final scoreLowQualityProvider = Provider((ref) => ScoreLowQuality());

/// Riverpod provider for compute shooting stats.
final computeShootingStatsProvider = Provider((ref) => ComputeShootingStats());

/// Reactive stream of all folders ordered by name.
final allFoldersProvider = StreamProvider<List<FolderInfo>>((ref) {
  return ref.watch(folderRepositoryProvider).watchAll();
});

/// Bounded first page of album media for cover pickers and light previews.
final folderCoverCandidatesProvider =
    FutureProvider.family<List<MediaItem>, String>((ref, path) {
      return ref.watch(mediaRepositoryProvider).getFolderMediaPage(path, 0);
    });

/// All travel modes ordered by start date.
final travelModesProvider = StreamProvider<List<domain.TravelMode>>((ref) {
  return ref.watch(travelModeRepositoryProvider).watchAll();
});

/// Soft-deleted media awaiting restore or permanent deletion.
final trashedMediaProvider = StreamProvider<List<MediaItem>>((ref) {
  return ref.watch(mediaRepositoryProvider).watchTrashedMedia();
});

/// Queued in-app location from a widget / deep link, consumed after startup.
final pendingDeepLinkLocationProvider = StateProvider<String?>((ref) => null);
