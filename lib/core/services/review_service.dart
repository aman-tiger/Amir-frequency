import 'package:flutter/foundation.dart';
import 'package:get/get.dart';
import 'package:in_app_review/in_app_review.dart';

/// Wraps [InAppReview] to trigger SKStoreReviewController on iOS and
/// the Play In-App Review API on Android.
///
/// Usage:
///   `Get.find<ReviewService>().requestReview();`
class ReviewService extends GetxService {
  final InAppReview _inAppReview = InAppReview.instance;

  /// Requests the native review dialog.
  ///
  /// On iOS this calls SKStoreReviewController.requestReview() which shows the
  /// system rating sheet inline — no redirect to the App Store.
  /// On Android this calls the Play In-App Review API.
  ///
  /// The OS ultimately decides whether to show the dialog (e.g. it may be
  /// rate-limited). If the platform is not supported we fall back silently.
  Future<void> requestReview() async {
    try {
      final bool available = await _inAppReview.isAvailable();
      if (available) {
        await _inAppReview.requestReview();
      } else {
        // Fallback: open the App Store / Play Store listing directly.
        debugPrint(
          'ReviewService: in-app review not available, '
          'opening store listing as fallback.',
        );
        await _inAppReview.openStoreListing();
      }
    } catch (e) {
      debugPrint('ReviewService.requestReview error: $e');
    }
  }

  /// Initialises the service (nothing async needed, but keeps the pattern
  /// consistent with other GetxServices in this project).
  Future<ReviewService> init() async {
    return this;
  }
}
