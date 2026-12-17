import 'dart:io';

import 'package:permission_handler/permission_handler.dart';
import 'package:photo_manager/photo_manager.dart';
import 'package:social_gallery/core/platform/desktop_gallery_platform.dart';

/// Media Permission State values.
enum MediaPermissionState { checking, granted, denied, limited }

/// Handles runtime media and storage permission requests.
class MediaPermissionService {
  Future<MediaPermissionState> check() async {
    if (usesFilesystemGallery) {
      return MediaPermissionState.granted;
    }
    if (!Platform.isAndroid && !Platform.isIOS) {
      return MediaPermissionState.denied;
    }
    final state = await PhotoManager.requestPermissionExtend();
    return _mapState(state);
  }

  Future<MediaPermissionState> request() async {
    if (usesFilesystemGallery) {
      return MediaPermissionState.granted;
    }
    if (Platform.isAndroid) {
      await [
        Permission.photos,
        Permission.videos,
        Permission.accessMediaLocation,
      ].request();
    }
    final state = await PhotoManager.requestPermissionExtend();
    return _mapState(state);
  }

  MediaPermissionState _mapState(PermissionState state) {
    if (state.isAuth) {
      return state == PermissionState.limited
          ? MediaPermissionState.limited
          : MediaPermissionState.granted;
    }
    return MediaPermissionState.denied;
  }
}
