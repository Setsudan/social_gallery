import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:social_gallery/app/providers/data_providers.dart';
import 'package:social_gallery/core/analysis/media_analysis_service.dart';
import 'package:social_gallery/core/analysis/scan_progress_state.dart';
import 'package:social_gallery/data/repositories/media_analysis_repository.dart';
import 'package:social_gallery/features/discover/discover_providers.dart';

/// Runs on-device deep organize scan and writes results to [MediaAnalysisRepository].
class MediaAnalysisController extends StateNotifier<ScanProgressState> {
  MediaAnalysisController(this._ref) : super(const ScanProgressState());

  final Ref _ref;

  Future<void> startScan() async {
    if (state.isScanning) return;
    state = const ScanProgressState(isScanning: true);

    try {
      final mediaRepository = _ref.read(mediaRepositoryProvider);
      final analysisRepository = _ref.read(mediaAnalysisRepositoryProvider);
      final analysisService = _ref.read(mediaAnalysisServiceProvider);

      final items = await mediaRepository.getAllHomeFeedMedia();
      final cachedAnalysis = await analysisRepository.getAllCached();

      await for (final progress in analysisService.scanLibrary(
        items: items,
        cachedById: cachedAnalysis,
        needsScan: MediaAnalysisService.needsTaggingScan,
        mode: MediaAnalysisMode.analyzeFull,
        onResult: (result) async {
          await analysisRepository.saveResult(result);
        },
      )) {
        state = ScanProgressState(
          isScanning: true,
          scanned: progress.scanned,
          total: progress.total,
        );
      }

      state = ScanProgressState(
        isScanning: false,
        scanned: items.where((item) => !item.isVideo).length,
        total: items.where((item) => !item.isVideo).length,
      );
      invalidateAnalysisProvidersFromRef(_ref);
    } catch (error) {
      state = ScanProgressState(isScanning: false, error: error.toString());
    }
  }
}

/// Riverpod provider for media analysis controller.
final mediaAnalysisControllerProvider =
    StateNotifierProvider<MediaAnalysisController, ScanProgressState>(
      (ref) => MediaAnalysisController(ref),
    );
