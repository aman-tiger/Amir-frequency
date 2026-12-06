import 'dart:async';
import 'dart:convert';
import 'package:in_app_review/in_app_review.dart';
import 'package:get/get.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:app_tracking_transparency/app_tracking_transparency.dart';
import '../../../core/services/storage_service.dart';
import '../../../core/services/qonversion_service.dart';
import '../../../core/services/analytics_service.dart';
import '../../../core/services/notification_service.dart';
import '../../../main.dart' show appsflyerSdk;
import '../models/onboarding_flow.dart';

class OnboardingController extends GetxController {
  final flow = OnboardingFlow();
  Timer? _reviewTimer;
  bool _reviewRequested = false;
  final revision = 0.obs;
  final isCompleting = false.obs;
  final hasError = false.obs;
  Future<void> _draftTail = Future<void>.value();
  static const _draftKey = 'onboarding_draft_v2';

  void select(String value) {
    flow.select(value);
    revision.value++;
    _saveDraft();
  }

  void back() {
    if (isCompleting.value) return;
    flow.back();
    revision.value++;
    _saveDraft();
  }

  Future<void> next() async {
    if (isCompleting.value || !flow.canContinue) return;
    if (flow.next()) {
      revision.value++;
      _saveDraft();
      _event('Onboarding_Step');
      if (flow.index == 2 && !_reviewRequested) {
        _reviewRequested = true;
        _reviewTimer = Timer(const Duration(seconds: 1), _requestReview);
      }
      return;
    }
    isCompleting.value = true;
    hasError.value = false;
    try {
      final prefs = await SharedPreferences.getInstance();
      for (final key in [
        'primary_goal',
        'use_context',
        'need_frequency',
        'session_context',
        'preferred_sound_id',
        'utility_intent',
        'sound_experience',
        'preferred_duration',
      ]) {
        if (!flow.attributes.containsKey(key)) await prefs.remove(key);
      }
      for (final entry in flow.attributes.entries) {
        await prefs.setString(entry.key, entry.value);
      }
      final storage = Get.find<StorageService>();
      await storage.setUserEngaged(true);
      await storage.setOnboardingCompleted(true);
      await _draftTail;
      await prefs.remove(_draftKey);
      _event('Onboarding_Complete');
      try {
        if (Get.isRegistered<NotificationService>()) {
          Get.find<NotificationService>().onOnboardingComplete();
        }
      } catch (_) {}
      try {
        appsflyerSdk.logEvent('af_tutorial_completion', {});
      } catch (_) {}
      Get.offAllNamed('/paywall');
    } catch (_) {
      hasError.value = true;
    } finally {
      isCompleting.value = false;
    }
  }

  void _saveDraft() {
    final encoded = jsonEncode(flow.toDraft());
    _draftTail = _draftTail
        .then((_) async {
          final prefs = await SharedPreferences.getInstance();
          await prefs.setString(_draftKey, encoded);
        })
        .catchError((Object _) {
          // Draft persistence is best effort; final completion still reports errors.
        });
  }

  Future<void> _restoreDraft() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final raw = prefs.getString(_draftKey);
      if (isClosed || revision.value != 0 || raw == null) return;
      final decoded = jsonDecode(raw);
      if (decoded is! Map<String, dynamic>) return;
      flow.restoreDraft(decoded);
      revision.value++;
    } catch (_) {
      // An invalid/legacy draft must never prevent a fresh onboarding.
    }
  }

  Future<void> _requestReview() async {
    if (isClosed || isCompleting.value) return;
    try {
      final review = InAppReview.instance;
      if (await review.isAvailable() && !isClosed && !isCompleting.value) {
        await review.requestReview();
      }
    } catch (_) {}
  }

  @override
  void onClose() {
    _reviewTimer?.cancel();
    super.onClose();
  }

  void _event(String name) {
    if (Get.isRegistered<AnalyticsService>()) {
      try {
        Get.find<AnalyticsService>().logEvent(
          name,
          parameters: {
            ...flow.attributes,
            'step': flow.step,
            'platform': GetPlatform.isIOS ? 'ios' : 'android',
          },
        );
      } catch (_) {}
    }
  }

  @override
  void onReady() {
    super.onReady();
    _requestTrackingPermission();
  }

  Future<void> _requestTrackingPermission() async {
    try {
      await AppTrackingTransparency.requestTrackingAuthorization();
    } catch (_) {
      // Tracking consent must never prevent onboarding or grant audio access.
    }
  }

  @override
  void onInit() {
    super.onInit();
    _event('Onboarding_Start');
    unawaited(_restoreDraft());
    if (Get.isRegistered<QonversionService>()) {
      unawaited(Get.find<QonversionService>().warmUpPaywall());
    }
  }
}
