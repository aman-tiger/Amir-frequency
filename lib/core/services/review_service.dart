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
  /// rate-limited). Following the requirement, we do not redirect to the
  /// external store listing if the native prompt is unavailable or already
  /// shown recently.
  Future<void> requestReview() async {
    try {
      final bool available = await _inAppReview.isAvailable();
      if (available) {
        debugPrint('ReviewService: Requesting native in-app review prompt.');
        await _inAppReview.requestReview();
      } else {
        // We do NOT redirect to the store listing here to ensure the user
        // stays within the app, as requested.
        debugPrint(
          'ReviewService: native in-app review not available or '
          'quota reached. Skipping to avoid store redirection.',
        );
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
