import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:social_gallery/core/animation/app_motion.dart';

export 'package:social_gallery/shared/navigation/shell_nav_config.dart'
    show kShellTabDiscover, kShellTabExplore, kShellTabHome;

/// Incremented when the user re-taps the active bottom nav tab.
final tabScrollToTopProvider = StateProvider.family<int, int>(
  (ref, tabIndex) => 0,
);

/// Notify Tab Scroll To Top.
void notifyTabScrollToTop(WidgetRef ref, int tabIndex) {
  ref.read(tabScrollToTopProvider(tabIndex).notifier).update((n) => n + 1);
}

/// Incremented when the Explore tab is selected (switch or re-tap).
final exploreSearchResetProvider = StateProvider<int>((ref) => 0);

/// Notify Explore Search Reset.
void notifyExploreSearchReset(WidgetRef ref) {
  ref.read(exploreSearchResetProvider.notifier).update((n) => n + 1);
}

/// True while the Explore full-screen search overlay is presented.
final exploreSearchOverlayOpenProvider = StateProvider<bool>((ref) => false);

/// True while Gallery multi-select mode is active (hides shell bottom nav).
final gallerySelectionActiveProvider = StateProvider<bool>((ref) => false);

/// Animate Scroll Controller To Top.
Future<void> animateScrollControllerToTop(
  ScrollController controller,
  AppMotion motion,
) async {
  if (!controller.hasClients) return;
  await controller.animateTo(
    0,
    duration: motion.fade,
    curve: motion.enterCurve,
  );
}

/// Listen For Tab Scroll To Top.
void listenForTabScrollToTop(
  WidgetRef ref,
  int tabIndex,
  ScrollController controller, {
  required AppMotion motion,
}) {
  ref.listen<int>(tabScrollToTopProvider(tabIndex), (previous, next) {
    if (previous != next && next > 0) {
      animateScrollControllerToTop(controller, motion);
    }
  });
}

/// Last reported vertical scroll offset per shell branch (for nav label collapse).
final tabScrollOffsetProvider = StateProvider.family<double, int>(
  (ref, tabIndex) => 0,
);

/// Scroll past this offset to hide nav labels (with hysteresis).
const double kShellNavLabelHideScrollOffset = 72;

/// Scroll below this offset to show nav labels again.
const double kShellNavLabelShowScrollOffset = 8;

/// Shell Nav Labels Expanded For Offset.
bool shellNavLabelsExpandedForOffset(
  double offset, {
  required bool currentlyExpanded,
}) {
  if (offset <= kShellNavLabelShowScrollOffset) return true;
  if (offset >= kShellNavLabelHideScrollOffset) return false;
  return currentlyExpanded;
}

/// Shell Nav Labels Expanded From Stored Offset.
bool shellNavLabelsExpandedFromStoredOffset(double offset) {
  return offset < kShellNavLabelHideScrollOffset;
}

/// Whether shell nav labels are expanded (icons + text). Updated on scroll.
final shellNavLabelsExpandedProvider = StateProvider<bool>((ref) => true);
