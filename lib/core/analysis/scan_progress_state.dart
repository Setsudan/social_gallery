/// Shared progress state for background library scans.
///
/// Used by the on-device analysis, tagging, and OCR controllers, and extended
/// by `DuplicateScanState` in the discover feature.
class ScanProgressState {
  const ScanProgressState({
    this.isScanning = false,
    this.scanned = 0,
    this.total = 0,
    this.error,
  });

  /// Whether a scan is currently running.
  final bool isScanning;

  /// Number of items processed so far.
  final int scanned;

  /// Total number of items expected, or 0 while the total is unknown.
  final int total;

  /// Error message from a failed scan, otherwise null.
  final String? error;

  /// Completion fraction in `0..1`; 0 while [total] is unknown.
  double get progress => total == 0 ? 0 : scanned / total;
}
