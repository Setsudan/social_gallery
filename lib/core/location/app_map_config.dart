import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart';

/// Shared flutter_map tile and interaction settings.
///
/// Basemaps come from the OpenStreetMap standard tile server, run by the
/// OpenStreetMap Foundation under the ODbL. Tiles are served up to zoom 19;
/// zoom 20 is reached by overzooming the native tiles.
abstract final class AppMapConfig {
  static const userAgentPackageName = 'one.launay.social_gallery';

  static const _osmStandardTemplate =
      'https://tile.openstreetmap.org/{z}/{x}/{y}.png';

  static const attributionText = '© OpenStreetMap contributors';

  static final attributionUrl = Uri.parse(
    'https://www.openstreetmap.org/copyright',
  );

  static final interactionOptions = InteractionOptions(
    flags: InteractiveFlag.all & ~InteractiveFlag.rotate,
    cursorKeyboardRotationOptions: CursorKeyboardRotationOptions.disabled(),
  );

  static TileLayer tileLayer(BuildContext context) => TileLayer(
    urlTemplate: _osmStandardTemplate,
    userAgentPackageName: userAgentPackageName,
    maxNativeZoom: 19,
    maxZoom: 20,
  );

  static MapOptions mapOptions({
    required LatLng initialCenter,
    double initialZoom = 4,
  }) => MapOptions(
    initialCenter: initialCenter,
    initialZoom: initialZoom,
    initialRotation: 0,
    minZoom: 2,
    maxZoom: 20,
    interactionOptions: interactionOptions,
  );
}
