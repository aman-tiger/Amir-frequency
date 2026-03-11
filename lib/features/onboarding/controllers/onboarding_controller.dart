import 'package:flutter/material.dart';
import 'package:get/get.dart';
import 'package:in_app_review/in_app_review.dart';
import 'package:app_tracking_transparency/app_tracking_transparency.dart';
import 'dart:async';
import 'package:appsflyer_sdk/appsflyer_sdk.dart';
import '../../../core/services/storage_service.dart';
import '../../../core/services/firebase_service.dart';
import '../../../core/services/analytics_service.dart';
import '../../../core/services/notification_service.dart';
import '../../../../main.dart'; // to access appsflyerSdk

class OnboardingController extends GetxController {
  final PageController pageController = PageController();
  final RxInt currentPage = 0.obs;
  final InAppReview inAppReview = InAppReview.instance;
  final RxBool userEngaged = false.obs;
  final RxString selectedAge = ''.obs;
  final RxString selectedReason = ''.obs;

  final List<OnboardingData> screens = [
    OnboardingData(
      title: 'Discover Sound Therapy',
      description:
          'Experience the ultimate audio frequency tool for wellness and clarity.',
      illustration: 'assets/illustrations/welcome.svg',
      showSunAnimation: true,
    ),
    OnboardingData(
      title: 'Harness Sonic Energy',
      description:
          'Revitalize your senses, purify audio devices, and discover precise wave patterns.',
      illustration: 'assets/illustrations/power.svg',
      showSunAnimation: true,
    ),
    OnboardingData(
      title: 'Tailored Experience',
      description: 'Choose your age group to customize frequency calibration.',
      isAgeSelection: true,
    ),
    OnboardingData(
      title: 'Your Purpose',
      description: 'Share your goals to enhance your sound journey.',
      isReasonSelection: true,
    ),
  ];

  bool _reviewRequested = false;
  bool _isNavigating = false;
  Timer? _reviewTimer;

  AnalyticsService? get _analytics {
    try {
      return Get.find<AnalyticsService>();
    } catch (_) {
      return null;
    }
  }

  NotificationService? get _notificationService {
    try {
      return Get.find<NotificationService>();
    } catch (_) {
      return null;
    }
  }

  @override
  void onInit() {
    super.onInit();
    _analytics?.logEvent('Onboarding_Start');
  }

  @override
  void onReady() {
    super.onReady();
    _requestATT();
  }

  Future<void> _requestATT() async {
    try {
      await AppTrackingTransparency.requestTrackingAuthorization();
    } catch (e) {
      debugPrint('ATT error: $e');
    }
  }

  void onPageChanged(int index) {
    currentPage.value = index;

    // Track step events (pages are 0-indexed, steps are 1-indexed)
    _analytics?.logEvent(
      'Onboarding_Step_${index + 1}',
      parameters: {'step': index + 1, 'total_steps': screens.length},
    );

    // Track user engagement when they reach selection screens
    if (index == 2 || index == 3) {
      userEngaged.value = true;

      // Safety: Only request review once and with a delay to avoid UI freeze on iOS
      if (!_reviewRequested) {
        _reviewRequested = true;
        _reviewTimer = Timer(const Duration(seconds: 1), _requestReview);
      }
    }
  }

  void _requestReview() async {
    if (_isNavigating || isClosed) return;
    try {
      if (await inAppReview.isAvailable()) {
        if (_isNavigating || isClosed) return;
        await inAppReview.requestReview();
      }
    } catch (e) {
      debugPrint('InAppReview error: $e');
    }
  }

  void next() async {
    if (_isNavigating) return;

    if (currentPage.value < screens.length - 1) {
      pageController.nextPage(
        duration: const Duration(milliseconds: 300),
        curve: Curves.easeInOut,
      );
    } else {
      _isNavigating = true;

      // Track onboarding completion with user selections
      _analytics?.logEvent(
        'Onboarding_Complete',
        parameters: {
          'age_group': selectedAge.value,
          'reason': selectedReason.value,
        },
      );

      try {
        final storage = Get.find<StorageService>();
        await storage.setUserEngaged(userEngaged.value);
        await storage.setOnboardingCompleted(true);

        // Sync to Firestore
        try {
          final firebase = Get.find<FirebaseService>();
          firebase.saveUserOnboarding(selectedAge.value, selectedReason.value);
        } catch (_) {}

        // Request Push notification permission before proceeding
        // if (_notificationService != null) {
        //   await _notificationService!.requestPermission(); // v1.1 only
        // }

        _notificationService?.onOnboardingComplete();
        // Track onboarding completion
        appsflyerSdk.logEvent('af_tutorial_completion', {});
        Get.offAllNamed('/paywall');
      } catch (e) {
        debugPrint('Navigation error: $e');
        _isNavigating = false;
        Get.offAllNamed('/paywall');
      }
    }
  }

  void skip() async {
    if (_isNavigating) return;
    _isNavigating = true;

    _analytics?.logEvent(
      'Onboarding_Skip',
      parameters: {'skipped_at_step': currentPage.value + 1},
    );

    try {
      final storage = Get.find<StorageService>();
      await storage.setUserEngaged(false);
      await storage.setOnboardingCompleted(true);
      _notificationService?.onOnboardingComplete();
      Get.offAllNamed('/paywall');
    } catch (e) {
      debugPrint('Skip error: $e');
      _isNavigating = false;
      Get.offAllNamed('/paywall');
    }
  }

  @override
  void onClose() {
    _reviewTimer?.cancel();
    pageController.dispose();
    super.onClose();
  }
}

class OnboardingData {
  final String title;
  final String description;
  final String? illustration;
  final bool isAgeSelection;
  final bool isReasonSelection;
  final bool showSunAnimation;

  OnboardingData({
    required this.title,
    required this.description,
    this.illustration,
    this.isAgeSelection = false,
    this.isReasonSelection = false,
    this.showSunAnimation = false,
  });
}
