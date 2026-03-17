import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:get/get.dart';
import '../services/analytics_service.dart';
import '../services/firebase_service.dart';
import '../services/storage_service.dart';

class NotificationService extends GetxService {
  final FirebaseMessaging _fcm = FirebaseMessaging.instance;

  final RxString fcmToken = ''.obs;
  final RxBool hasPermission = false.obs;

  Future<NotificationService> init() async {
    await _setupMessaging();
    // await requestPermission(); // Push permission requested in Release 2 (v1.1) only
    await syncCurrentSegment(); // Auto-sync segment for backend triggers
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

    // Log the permission event for marketing analytics
    try {
      Get.find<AnalyticsService>().logEvent(
        hasPermission.value
            ? 'Notification_Permission_Granted'
            : 'Notification_Permission_Denied',
      );
    } catch (_) {}

    if (hasPermission.value) {
      await _fetchAndRegisterToken();
    }
  }

  /// Automatically detects and syncs the user segment to Firestore for Cloud Functions
  Future<void> syncCurrentSegment() async {
    final storage = Get.find<StorageService>();
    String segment = 'no_subscription';

    if (storage.isPremiumUser) {
      segment = 'active_subscription';
    } else if (storage.hasPreviouslyPurchased.value) {
      segment = 'churned';
    } else {
      segment = 'no_subscription';
    }

    await _registerUserProfile(
      segment: segment,
      timezone: DateTime.now().timeZoneOffset.inHours.toString(),
    );
  }

  Future<void> copyTokenToClipboard() async {
    if (fcmToken.value.isNotEmpty) {
      await Clipboard.setData(ClipboardData(text: fcmToken.value));
      Get.snackbar(
        'Success',
        'FCM Token copied to clipboard',
        snackPosition: SnackPosition.BOTTOM,
        backgroundColor: Colors.green.withOpacity(0.9),
        colorText: Colors.white,
      );
    } else {
      Get.snackbar(
        'Error',
        'Token not available yet. Please wait a moment.',
        snackPosition: SnackPosition.BOTTOM,
        backgroundColor: Colors.red.withOpacity(0.9),
        colorText: Colors.white,
      );
    }
  }

  /// Mimics a scheduled notification arrival for testing purposes
  Future<void> simulateAutomation(
    int seconds,
    String title,
    String body,
  ) async {
    Get.snackbar(
      'Simulation Started',
      'The "$title" push will arrive in $seconds seconds.',
      snackPosition: SnackPosition.BOTTOM,
      backgroundColor: Colors.blue.withOpacity(0.9),
      colorText: Colors.white,
    );

    await Future.delayed(Duration(seconds: seconds));

    Get.snackbar(
      title,
      body,
      snackPosition: SnackPosition.TOP,
      duration: const Duration(seconds: 5),
      backgroundColor: Colors.white,
      colorText: Colors.black,
      icon: const Icon(Icons.notifications_active, color: Colors.blue),
      boxShadows: [
        const BoxShadow(
          color: Colors.black26,
          blurRadius: 10,
          offset: Offset(0, 4),
        ),
      ],
    );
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
    String? timezone,
  }) async {
    try {
      final firebaseService = Get.find<FirebaseService>();
      await firebaseService.updateUserProfile(
        fcmToken: token ?? fcmToken.value,
        segment: segment,
        event: event,
        timezone: timezone,
      );

      // Log the segment to Firebase Analytics automatically so Audiences can use it
      if (segment != null) {
        Get.find<AnalyticsService>().setUserProperty('segment', segment);
        Get.find<AnalyticsService>().logEvent(
          'user_segment_updated',
          parameters: {'segment': segment},
        );
      }
    } catch (e) {
      debugPrint('_registerUserProfile error: $e');
    }
  }

  Future<void> _pingActive() async {
    try {
      if (fcmToken.value.isEmpty) return;
      final firebaseService = Get.find<FirebaseService>();
      await firebaseService.updateUserProfile(fcmToken: fcmToken.value);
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
