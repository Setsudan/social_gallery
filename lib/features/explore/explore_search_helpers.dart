import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:social_gallery/app/providers/data_providers.dart';
import 'package:social_gallery/core/analysis/image_metrics.dart';
import 'package:social_gallery/domain/models/explore_search_query.dart';
import 'package:social_gallery/domain/models/folder_info.dart';
import 'package:social_gallery/domain/models/media_content_kind.dart';
import 'package:social_gallery/features/explore/explore_recent_searches_provider.dart';
import 'package:social_gallery/l10n/app_localizations.dart';
import 'package:social_gallery/shared/pagination/media_pagination_providers.dart';

/// Maps a color bucket id (e.g. `red`) to its swatch color.
const kColorBucketColors = <String, Color>{
  'red': Color(0xFFE53935),
  'orange': Color(0xFFFB8C00),
  'yellow': Color(0xFFFDD835),
  'green': Color(0xFF43A047),
  'teal': Color(0xFF00897B),
  'blue': Color(0xFF1E88E5),
  'purple': Color(0xFF8E24AA),
  'pink': Color(0xFFD81B60),
  'brown': Color(0xFF6D4C41),
  'black': Color(0xFF212121),
  'white': Color(0xFFFAFAFA),
  'gray': Color(0xFF9E9E9E),
};

/// Explore Search Label Key.
String exploreSearchLabelKey(String label) {
  return switch (label) {
    'cat' => 'searchChipCat',
    'dog' => 'searchChipDog',
    'person' => 'searchChipPerson',
    'food' => 'searchChipFood',
    'car' => 'searchChipCar',
    'flower' => 'searchChipFlower',
    'bottle' => 'searchChipBottle',
    'bird' => 'searchChipBird',
    'beach' => 'searchChipBeach',
    'mountain' => 'searchChipMountain',
    _ => label,
  };
}

/// Explore Search Color Key.
String exploreSearchColorKey(String color) {
  return switch (color) {
    'red' => 'searchColorRed',
    'orange' => 'searchColorOrange',
    'yellow' => 'searchColorYellow',
    'green' => 'searchColorGreen',
    'teal' => 'searchColorTeal',
    'blue' => 'searchColorBlue',
    'purple' => 'searchColorPurple',
    'pink' => 'searchColorPink',
    'brown' => 'searchColorBrown',
    'black' => 'searchColorBlack',
    'white' => 'searchColorWhite',
    'gray' => 'searchColorGray',
    _ => color,
  };
}

/// Explore Search Summary.
String exploreSearchSummary({
  required ExploreSearchQuery query,
  required String Function(String key) localize,
}) {
  final parts = <String>[];
  if (query.text.trim().isNotEmpty) {
    parts.add(query.text.trim());
  }
  for (final label in query.labels) {
    parts.add(localize(exploreSearchLabelKey(label)));
  }
  if (query.color != null && query.color!.isNotEmpty) {
    parts.add(localize(exploreSearchColorKey(query.color!)));
  }
  if (query.placeQuery != null && query.placeQuery!.isNotEmpty) {
    parts.add(query.placeQuery!);
  }
  if (query.cameraMake != null && query.cameraMake!.isNotEmpty) {
    final cam = [
      query.cameraMake,
      if (query.cameraModel != null && query.cameraModel!.isNotEmpty)
        query.cameraModel,
    ].join(' ');
    parts.add(cam);
  }
  if (query.contentFilter != ExploreContentFilter.all) {
    parts.add(query.contentFilter.name);
  }
  if (query.dateFromMs != null || query.dateToMs != null) {
    parts.add('dated');
  }
  if (query.minFaceCount != null) {
    parts.add('faces');
  }
  return parts.join(' · ');
}

/// Searchable Color Buckets.
List<String> get searchableColorBuckets => kColorBuckets;

/// Localizes an explore search chip key (e.g. `searchChipCat`) via [l10n].
///
/// Falls back to the raw [key] when no localized label exists.
String localizeExploreSearchKey(AppLocalizations l10n, String key) {
  return switch (key) {
    'searchChipCat' => l10n.searchChipCat,
    'searchChipDog' => l10n.searchChipDog,
    'searchChipPerson' => l10n.searchChipPerson,
    'searchChipFood' => l10n.searchChipFood,
    'searchChipCar' => l10n.searchChipCar,
    'searchChipFlower' => l10n.searchChipFlower,
    'searchChipBottle' => l10n.searchChipBottle,
    'searchChipBird' => l10n.searchChipBird,
    'searchChipBeach' => l10n.searchChipBeach,
    'searchChipMountain' => l10n.searchChipMountain,
    'searchColorRed' => l10n.searchColorRed,
    'searchColorOrange' => l10n.searchColorOrange,
    'searchColorYellow' => l10n.searchColorYellow,
    'searchColorGreen' => l10n.searchColorGreen,
    'searchColorTeal' => l10n.searchColorTeal,
    'searchColorBlue' => l10n.searchColorBlue,
    'searchColorPurple' => l10n.searchColorPurple,
    'searchColorPink' => l10n.searchColorPink,
    'searchColorBrown' => l10n.searchColorBrown,
    'searchColorBlack' => l10n.searchColorBlack,
    'searchColorWhite' => l10n.searchColorWhite,
    'searchColorGray' => l10n.searchColorGray,
    _ => key,
  };
}

/// Applies [query] to the explore feed: resolves folder suggestions, refreshes
/// the paginated results, and records the search in recent searches.
///
/// [onFolders] runs as soon as folder suggestions resolve so the caller can
/// update its UI before the (potentially slow) media refresh finishes.
/// [isMounted] guards [ref] access so the search can be abandoned safely when
/// the calling widget is disposed mid-search.
Future<void> runExploreSearch(
  WidgetRef ref,
  ExploreSearchQuery query, {
  required AppLocalizations l10n,
  required bool Function() isMounted,
  required Future<void> Function(List<FolderInfo> folders) onFolders,
}) async {
  final folderQuery = query.text.trim().isNotEmpty
      ? query.text.trim()
      : (query.label ?? '');
  final folders = folderQuery.isEmpty
      ? <FolderInfo>[]
      : await ref.read(folderRepositoryProvider).searchFolders(folderQuery);
  await onFolders(folders);
  if (!isMounted()) return;

  await ref
      .read(explorePaginatedProvider(query).notifier)
      .loadMore(refresh: true);
  if (!isMounted()) return;

  final items = ref.read(explorePaginatedProvider(query)).items;
  final thumbnailUri = items.isNotEmpty ? items.first.uri : null;
  final recentLabel = exploreSearchSummary(
    query: query,
    localize: (key) => localizeExploreSearchKey(l10n, key),
  );
  if (recentLabel.isNotEmpty) {
    await ref
        .read(recentSearchesProvider.notifier)
        .add(recentLabel, thumbnailUri: thumbnailUri);
  }
}
