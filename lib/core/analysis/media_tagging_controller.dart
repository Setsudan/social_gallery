import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:social_gallery/app/providers/data_providers.dart';
import 'package:social_gallery/core/analysis/media_analysis_service.dart';
import 'package:social_gallery/core/analysis/scan_progress_state.dart';

/// Incrementally tags searchable library photos for object and color search.
class MediaTaggingController extends StateNotifier<ScanProgressState> {
  MediaTaggingController(this._ref) : super(const ScanProgressState());

  final Ref _ref;
  bool _runQueued = false;
  bool _paused = false;
  Completer<void>? _resumeGate;

  static const _yieldEvery = 4;
  static const _yieldDelay = Duration(milliseconds: 40);

  /// Pause background tagging when the app is not resumed (saves memory/CPU).
  void setAppResumed(bool resumed) {
    _paused = !resumed;
    if (resumed) {
      _resumeGate?.complete();
      _resumeGate = null;
    } else {
      unawaited(_ref.read(mediaAnalysisServiceProvider).disposeMl());
    }
  }

  Future<void> _waitWhilePaused() async {
    while (_paused) {
      _resumeGate ??= Completer<void>();
      await _resumeGate!.future;
    }
  }

  Future<void> scheduleAfterLibrarySync() async {
    if (state.isScanning) {
      _runQueued = true;
      return;
    }
    unawaited(startScan());
  }

  Future<void> startScan() async {
    if (state.isScanning) return;
    state = const ScanProgressState(isScanning: true);

    try {
      final mediaRepo = _ref.read(mediaRepositoryProvider);
      final analysisRepo = _ref.read(mediaAnalysisRepositoryProvider);
      final service = _ref.read(mediaAnalysisServiceProvider);

      final items = await mediaRepo.getAllSearchableMedia();
      final cached = await analysisRepo.getAllCached();
      final photos = items.where((item) => !item.isVideo).toList();
      final pending = photos
          .where(
            (item) =>
                MediaAnalysisService.needsTaggingScan(item.id, cached[item.id]),
          )
          .toList();

      state = ScanProgressState(isScanning: true, total: pending.length);

      var scanned = 0;
      for (final item in pending) {
        await _waitWhilePaused();
        final result = await service.tagForSearch(item);
        if (result != null) {
          await analysisRepo.saveResult(result);
        }
        scanned++;
        state = ScanProgressState(
          isScanning: true,
          scanned: scanned,
          total: pending.length,
        );
        if (scanned % _yieldEvery == 0) {
          await Future<void>.delayed(_yieldDelay);
        }
      }

      state = ScanProgressState(
        isScanning: false,
        scanned: pending.length,
        total: pending.length,
      );
    } catch (e) {
      state = ScanProgressState(isScanning: false, error: e.toString());
    } finally {
      if (_runQueued) {
        _runQueued = false;
        unawaited(startScan());
      }
    }
  }
}

/// Riverpod provider for media tagging controller.
final mediaTaggingControllerProvider =
    StateNotifierProvider<MediaTaggingController, ScanProgressState>(
      (ref) => MediaTaggingController(ref),
    );
