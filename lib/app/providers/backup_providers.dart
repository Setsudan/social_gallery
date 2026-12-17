import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:social_gallery/app/providers/data_providers.dart';
import 'package:social_gallery/app/providers/feed_refresh_providers.dart';
import 'package:social_gallery/core/backup/backup_deep_link.dart';
import 'package:social_gallery/core/backup/desktop_availability_service.dart';
import 'package:social_gallery/core/backup/desktop_backup_controller.dart';
import 'package:social_gallery/core/backup/desktop_discovery_service.dart';
import 'package:social_gallery/core/backup/desktop_library_controller.dart';
import 'package:social_gallery/core/backup/pairing_service.dart';
import 'package:social_gallery/core/backup/vault_password_store.dart';
import 'package:social_gallery/core/cloud_backup/cloud_backup_controller.dart';
import 'package:social_gallery/core/cloud_backup/cloud_credential_store.dart';
import 'package:social_gallery/core/cloud_backup/cloud_vault_key_store.dart';
import 'package:social_gallery/core/notifications/cloud_backup_notification_service.dart';
import 'package:social_gallery/core/notifications/desktop_backup_notification_service.dart';
import 'package:social_gallery/core/platform/desktop_gallery_platform.dart';
import 'package:social_gallery/core/sync/gallery_sync_controller.dart';

/// Riverpod provider for pairing service.
final pairingServiceProvider = Provider((ref) {
  return PairingService(ref.watch(preferencesRepositoryProvider));
});

/// Riverpod provider for pending backup pair.
final pendingBackupPairProvider = StateProvider<BackupPairingParams?>(
  (ref) => null,
);

/// Riverpod provider for desktop discovery service.
final desktopDiscoveryServiceProvider = Provider(
  (ref) => DesktopDiscoveryService(),
);

/// Riverpod provider for vault password store.
final vaultPasswordStoreProvider = Provider((ref) => VaultPasswordStore());

/// Riverpod provider for desktop availability service.
final desktopAvailabilityServiceProvider = Provider((ref) {
  return DesktopAvailabilityService(
    ref.watch(preferencesRepositoryProvider),
    ref.watch(desktopDiscoveryServiceProvider),
  );
});

/// Riverpod provider for desktop backup.
final desktopBackupProvider =
    StateNotifierProvider<DesktopBackupController, DesktopBackupState>((ref) {
      final controller = DesktopBackupController(
        ref.watch(preferencesRepositoryProvider),
        ref.watch(mediaRepositoryProvider),
        ref.watch(desktopAvailabilityServiceProvider),
        ref.watch(pairingServiceProvider),
        ref.watch(desktopDiscoveryServiceProvider),
        ref.watch(vaultPasswordStoreProvider),
        notifications: usesFilesystemGallery
            ? null
            : ref.watch(desktopBackupNotificationServiceProvider),
        onLibraryRefresh: () async {
          if (usesFilesystemGallery) {
            await ref.read(gallerySyncProvider.notifier).run(force: true);
          }
        },
        onBackupFinished: () {
          if (!usesFilesystemGallery) {
            refreshFeedProvidersFromRef(ref);
          }
        },
        isGallerySyncRunning: () => ref.read(gallerySyncProvider).isRunning,
        waitForGallerySync: () async {
          while (ref.read(gallerySyncProvider).isRunning) {
            await Future<void>.delayed(const Duration(milliseconds: 500));
          }
        },
      );
      controller.startHeartbeat();
      ref.onDispose(controller.dispose);
      return controller;
    });

/// Riverpod provider for desktop library.
final desktopLibraryProvider =
    StateNotifierProvider<DesktopLibraryController, DesktopLibraryState>((ref) {
      final controller = DesktopLibraryController(
        ref.watch(preferencesRepositoryProvider),
        ref.watch(desktopAvailabilityServiceProvider),
        ref.watch(vaultPasswordStoreProvider),
      );
      ref.onDispose(controller.dispose);
      return controller;
    });

/// Riverpod provider for cloud credential store.
final cloudCredentialStoreProvider = Provider((ref) => CloudCredentialStore());

/// Riverpod provider for cloud vault key store.
final cloudVaultKeyStoreProvider = Provider((ref) => CloudVaultKeyStore());

/// Riverpod provider for cloud backup notification service.
final cloudBackupNotificationServiceProvider = Provider(
  (ref) => CloudBackupNotificationService(),
);

/// Riverpod provider for cloud backup.
final cloudBackupProvider =
    StateNotifierProvider<CloudBackupController, CloudBackupState>((ref) {
      final controller = CloudBackupController(
        ref.watch(preferencesRepositoryProvider),
        ref.watch(mediaRepositoryProvider),
        ref.watch(cloudCredentialStoreProvider),
        ref.watch(cloudVaultKeyStoreProvider),
        notifications: usesFilesystemGallery
            ? null
            : ref.watch(cloudBackupNotificationServiceProvider),
        onBackupFinished: () {
          if (!usesFilesystemGallery) {
            refreshFeedProvidersFromRef(ref);
          }
        },
        isGallerySyncRunning: () => ref.read(gallerySyncProvider).isRunning,
        waitForGallerySync: () async {
          while (ref.read(gallerySyncProvider).isRunning) {
            await Future<void>.delayed(const Duration(milliseconds: 500));
          }
        },
      );
      if (ref.watch(preferencesRepositoryProvider).cloudBackupEnabled) {
        controller.startHeartbeat();
      }
      ref.onDispose(controller.dispose);
      return controller;
    });
