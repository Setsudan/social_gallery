import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:social_gallery/app/providers/data_providers.dart';
import 'package:social_gallery/core/location/location_clustering.dart';
import 'package:social_gallery/core/location/reverse_geocoding_service.dart';
import 'package:social_gallery/data/repositories/location_repository.dart';
import 'package:social_gallery/domain/models/map_location_cluster.dart';
import 'package:social_gallery/domain/models/media_item.dart';
import 'package:social_gallery/domain/models/place_group.dart';
import 'package:social_gallery/domain/models/resolved_place.dart';

void _invalidateLocationTargets(
  void Function(ProviderOrFamily provider) invalidate,
) {
  invalidate(locationLibrarySnapshotProvider);
  invalidate(countryPlaceGroupsProvider);
  invalidate(mapClustersProvider);
  invalidate(geotaggedCountProvider);
}

/// Invalidate Location Providers.
void invalidateLocationProviders(WidgetRef ref) {
  _invalidateLocationTargets(ref.invalidate);
}

/// Invalidate Location Providers From Ref.
void invalidateLocationProvidersFromRef(Ref ref) {
  _invalidateLocationTargets(ref.invalidate);
}

/// Riverpod provider for reverse geocoding service.
final reverseGeocodingServiceProvider = Provider(
  (ref) => ReverseGeocodingService(),
);

/// Riverpod provider for location repository.
final locationRepositoryProvider = Provider(
  (ref) => LocationRepository(ref.watch(databaseProvider)),
);

/// Riverpod provider for location library snapshot.
final locationLibrarySnapshotProvider =
    FutureProvider<
      ({List<MediaItem> items, Map<String, ResolvedPlace> placesByKey})
    >((ref) async {
      final mediaRepo = ref.watch(mediaRepositoryProvider);
      final locationRepo = ref.watch(locationRepositoryProvider);
      final items = await mediaRepo.getMediaWithLocation();
      final placesByKey = await locationRepo.getAllCachedPlaces();
      return (items: items, placesByKey: placesByKey);
    });

/// Riverpod provider for country place groups.
final countryPlaceGroupsProvider = FutureProvider<List<CountryPlaceGroup>>((
  ref,
) async {
  final snapshot = await ref.watch(locationLibrarySnapshotProvider.future);
  return groupMediaByCountry(
    items: snapshot.items,
    placesByKey: snapshot.placesByKey,
  );
});

/// Riverpod provider for map clusters.
final mapClustersProvider = FutureProvider<List<MapLocationCluster>>((
  ref,
) async {
  final snapshot = await ref.watch(locationLibrarySnapshotProvider.future);
  return buildMapClusters(items: snapshot.items);
});

/// Riverpod provider for geotagged count.
final geotaggedCountProvider = FutureProvider<int>((ref) async {
  final snapshot = await ref.watch(locationLibrarySnapshotProvider.future);
  return snapshot.items.length;
});
