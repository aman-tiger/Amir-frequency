import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:cloud_functions/cloud_functions.dart';
import 'package:flutter/material.dart';
import 'package:get/get.dart';
import '../services/analytics_service.dart';

class NotificationService extends GetxService {
  final FirebaseMessaging _fcm = FirebaseMessaging.instance;
  final FirebaseFunctions _functions = FirebaseFunctions.instance;

  final RxString fcmToken = ''.obs;
  final RxBool hasPermission = false.obs;

  Future<NotificationService> init() async {
    await _setupMessaging();
    return this;
  }

  // ---------------------------------------------------------------------------
  // Token registration — called automatically on init
  // ---------------------------------------------------------------------------

  Future<void> _setupMessaging() async {
    try {
      await _fcm.setAutoInitEnabled(true);

      // NOTE: Push permission is intentionally NOT requested in v1.0.
      // It will be requested in Release 2 (v1.1) at an appropriate moment.
      // Check current permission status without prompting.
      final settings = await _fcm.getNotificationSettings();
      hasPermission.value =
          settings.authorizationStatus == AuthorizationStatus.authorized;

      // Even without explicit permission, we can still get a data-only token
      // on Android. On iOS a token is only available after permission grant.
      await _fetchAndRegisterToken();

      // Refresh token when it rotates
      _fcm.onTokenRefresh.listen((newToken) async {
        fcmToken.value = newToken;
        debugPrint('FCM Token Refreshed: $newToken');
        await _registerUserProfile(token: newToken);
      });

      // Handle background/terminated state
      FirebaseMessaging.onBackgroundMessage(
        _firebaseMessagingBackgroundHandler,
      );

      // Foreground messages
      FirebaseMessaging.onMessage.listen((RemoteMessage message) {
        debugPrint('FCM foreground message: ${message.messageId}');
        try {
          Get.find<AnalyticsService>().logEvent(
            'Notification_Received',
            parameters: {
              'message_id': message.messageId ?? '',
              'title': message.notification?.title ?? '',
              'source': 'foreground',
            },
          );
        } catch (_) {}

        if (message.notification != null) {
          Get.snackbar(
            message.notification!.title ?? 'New Notification',
            message.notification!.body ?? '',
            snackPosition: SnackPosition.TOP,
          );
        }
      });

      // Tapped while in background
      FirebaseMessaging.onMessageOpenedApp.listen((RemoteMessage message) {
        debugPrint('Notification tapped: ${message.messageId}');
        try {
          Get.find<AnalyticsService>().logEvent(
            'Notification_Tapped',
            parameters: {
              'message_id': message.messageId ?? '',
              'title': message.notification?.title ?? '',
            },
          );
        } catch (_) {}
      });

      // Ping active so inactivity countdown resets on app open
      await _pingActive();
    } catch (e) {
      debugPrint('NotificationService error: $e');
    }
  }

  // ---------------------------------------------------------------------------
  // Public: request permission (call this in v1.1 only)
  // ---------------------------------------------------------------------------

  /// Call this method in Release 2 (v1.1) at an appropriate moment
  /// (e.g. after first positive interaction, not on cold start).
  Future<void> requestPermission() async {
    final settings = await _fcm.requestPermission(
      alert: true,
      badge: true,
      sound: true,
    );
    hasPermission.value =
        settings.authorizationStatus == AuthorizationStatus.authorized;

    if (hasPermission.value) {
      await _fetchAndRegisterToken();
    }
  }

  // ---------------------------------------------------------------------------
  // Segment update helpers — call from PaywallController / Qonversion
  // ---------------------------------------------------------------------------

  /// Call immediately after onboarding completion
  Future<void> onOnboardingComplete() async {
    await _registerUserProfile(
      event: 'onboarding_complete',
      segment: 'no_subscription',
    );
  }

  /// Call when a purchase succeeds
  Future<void> onPurchaseSuccess() async {
    await _registerUserProfile(segment: 'active_subscription');
  }

  /// Call when subscription is detected as expired / lapsed
  Future<void> onSubscriptionLapsed() async {
    await _registerUserProfile(segment: 'churned');
  }

  // ---------------------------------------------------------------------------
  // Internal helpers
  // ---------------------------------------------------------------------------

  Future<void> _fetchAndRegisterToken() async {
    try {
      if (GetPlatform.isIOS) {
        String? apnsToken = await _fcm.getAPNSToken();
        if (apnsToken == null) {
          await Future.delayed(const Duration(seconds: 2));
          apnsToken = await _fcm.getAPNSToken();
        }
        if (apnsToken == null) {
          debugPrint('APNS token not available — skipping FCM token fetch');
          return;
        }
      }

      final token = await _fcm.getToken();
      if (token != null) {
        fcmToken.value = token;
        debugPrint('FCM Token: $token');
        await _registerUserProfile(token: token);
      }
    } catch (e) {
      debugPrint('_fetchAndRegisterToken error: $e');
    }
  }

  Future<void> _registerUserProfile({
    String? token,
    String? segment,
    String? event,
  }) async {
    try {
      final effectiveToken = token ?? fcmToken.value;
      if (effectiveToken.isEmpty) return;

      await _functions.httpsCallable('updateUserProfile').call({
        'fcmToken': effectiveToken,
        if (segment != null) 'segment': segment,
        if (event != null) 'event': event,
      });
    } catch (e) {
      debugPrint('_registerUserProfile error: $e');
    }
  }

  Future<void> _pingActive() async {
    try {
      if (fcmToken.value.isEmpty) return;
      await _functions.httpsCallable('pingActive').call({
        'fcmToken': fcmToken.value,
      });
    } catch (e) {
      debugPrint('_pingActive error: $e');
    }
  }
}

// ---------------------------------------------------------------------------
// Top-level background handler (must be a top-level function)
// ---------------------------------------------------------------------------
@pragma('vm:entry-point')
Future<void> _firebaseMessagingBackgroundHandler(RemoteMessage message) async {
  debugPrint('Background FCM message: ${message.messageId}');
  // No UI here — just log or store locally if needed
}
