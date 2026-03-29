// lib/core/services/notification_service.dart

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:get/get.dart';
import 'analytics_service.dart';
import 'firebase_service.dart';
import 'storage_service.dart';

class NotificationService extends GetxService {
  final FirebaseMessaging _fcm = FirebaseMessaging.instance;

  final RxString fcmToken = ''.obs;
  final RxBool hasPermission = false.obs;

  /// Initialize the notification service
  Future<NotificationService> init() async {
    await _setupMessaging();
    await syncCurrentSegment(); // Auto-sync segment for backend triggers
    return this;
  }

  // ---------------------------------------------------------------------------
  // Setup Firebase Messaging
  // ---------------------------------------------------------------------------
  Future<void> _setupMessaging() async {
    try {
      await _fcm.setAutoInitEnabled(true);

      // Request permission for all versions to ensure notifications show up during testing
      await requestPermission();

      // Foreground notification options for iOS
      if (GetPlatform.isIOS) {
        await _fcm.setForegroundNotificationPresentationOptions(
          alert: true,
          badge: true,
          sound: true,
        );
      }

      // Listen for token refresh
      _fcm.onTokenRefresh.listen((newToken) async {
        fcmToken.value = newToken;
        debugPrint('🔄 FCM Token Refreshed: $newToken');
        await _registerUserProfile(token: newToken);
      });

      // Background messages
      FirebaseMessaging.onBackgroundMessage(_firebaseMessagingBackgroundHandler);

      // Foreground messages
      FirebaseMessaging.onMessage.listen((RemoteMessage message) {
        debugPrint('📩 Foreground FCM message: ${message.messageId}');
        if (message.notification != null) {
          Get.snackbar(
            message.notification!.title ?? 'New Notification',
            message.notification!.body ?? '',
            snackPosition: SnackPosition.TOP,
          );
        }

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
      });

      // Notification tapped
      FirebaseMessaging.onMessageOpenedApp.listen((RemoteMessage message) {
        debugPrint('📲 Notification tapped: ${message.messageId}');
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

      await _pingActive();
    } catch (e) {
      debugPrint('❌ NotificationService setup error: $e');
    }
  }

  // ---------------------------------------------------------------------------
  // Request notification permission
  // ---------------------------------------------------------------------------
  Future<void> requestPermission() async {
    try {
      final settings = await _fcm.requestPermission(
        alert: true,
        badge: true,
        sound: true,
        provisional: false,
      );

      hasPermission.value =
          settings.authorizationStatus == AuthorizationStatus.authorized;

      debugPrint('🔐 Permission status: ${settings.authorizationStatus}');

      // Always try to fetch FCM token
      await _fetchAndRegisterToken();

      // Log permission event
      try {
        Get.find<AnalyticsService>().logEvent(
          hasPermission.value
              ? 'Notification_Permission_Granted'
              : 'Notification_Permission_Denied',
        );
      } catch (_) {}
    } catch (e) {
      debugPrint('❌ Permission request error: $e');
    }
  }

  // ---------------------------------------------------------------------------
  // Fetch FCM token with retry
  // ---------------------------------------------------------------------------
  Future<void> _fetchAndRegisterToken() async {
    try {
      String? token;

      // iOS specific: wait for APNS token availability before asking for FCM token
      if (GetPlatform.isIOS) {
        debugPrint('🍎 iOS: Ensuring APNS token is registered...');
        for (int i = 0; i < 10; i++) {
          final apns = await _fcm.getAPNSToken();
          if (apns != null) {
            debugPrint('✅ APNS token available: $apns');
            break;
          }
          debugPrint('⏳ Waiting for APNS token... (Attempt ${i + 1}/10)');
          await Future.delayed(const Duration(seconds: 2));
        }
      }

      // Retry loop for the getToken() call
      for (int i = 0; i < 15; i++) {
        try {
          token = await _fcm.getToken();
          if (token != null) break;
        } catch (e) {
          final errStr = e.toString();
          if (errStr.contains('apns-token-not-set') || errStr.contains('APNS token has not been set yet')) {
            debugPrint('⏳ iOS APNS error, retrying in 2s... (attempt ${i + 1}/15)');
            await Future.delayed(const Duration(seconds: 2));
            continue;
          }
          debugPrint('⚠️ FCM getToken error (attempt ${i + 1}): $e');
        }
        await Future.delayed(const Duration(seconds: 1));
      }

      if (token != null) {
        if (fcmToken.value != token) {
          fcmToken.value = token;
          debugPrint('✅ FCM Token: $token');
          await _registerUserProfile(token: token);
        }
      } else {
        debugPrint('⚠️ FCM token still not available after retries');
      }
    } catch (e) {
      debugPrint('❌ _fetchAndRegisterToken fatal error: $e');
    }
  }

  // ---------------------------------------------------------------------------
  // Sync user segment
  // ---------------------------------------------------------------------------
  Future<void> syncCurrentSegment() async {
    final storage = Get.find<StorageService>();
    String segment = 'no_subscription';

    if (storage.isPremiumUser) {
      segment = 'active_subscription';
    } else if (storage.hasPreviouslyPurchased.value) {
      segment = 'churned';
    }

    await _registerUserProfile(
      segment: segment,
      timezone: DateTime.now().timeZoneOffset.inHours.toString(),
    );
  }

  // ---------------------------------------------------------------------------
  // Clipboard helper
  // ---------------------------------------------------------------------------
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

  // ---------------------------------------------------------------------------
  // Simulate notification
  // ---------------------------------------------------------------------------
  Future<void> simulateAutomation(int seconds, String title, String body) async {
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
  // Onboarding / subscription helpers
  // ---------------------------------------------------------------------------
  Future<void> onOnboardingComplete() async {
    await _registerUserProfile(
      event: 'onboarding_complete',
      segment: 'no_subscription',
      extraData: {'onboarding_completed_at': FieldValue.serverTimestamp()},
    );
  }

  Future<void> onPurchaseSuccess() async {
    await _registerUserProfile(segment: 'active_subscription');
  }

  Future<void> onSubscriptionLapsed() async {
    await _registerUserProfile(segment: 'churned');
  }

  // ---------------------------------------------------------------------------
  // Internal helpers
  // ---------------------------------------------------------------------------
  Future<void> _registerUserProfile({
    String? token,
    String? segment,
    String? event,
    String? timezone,
    Map<String, dynamic>? extraData,
  }) async {
    try {
      final firebaseService = Get.find<FirebaseService>();
      await firebaseService.updateUserProfile(
        fcmToken: token ?? fcmToken.value,
        segment: segment,
        event: event,
        timezone: timezone,
        extraData: extraData,
      );

      if (segment != null) {
        Get.find<AnalyticsService>().setUserProperty('segment', segment);
        Get.find<AnalyticsService>().logEvent(
          'user_segment_updated',
          parameters: {'segment': segment},
        );
      }
    } catch (e) {
      debugPrint('❌ _registerUserProfile error: $e');
    }
  }

  Future<void> _pingActive() async {
    try {
      if (fcmToken.value.isEmpty) return;
      final firebaseService = Get.find<FirebaseService>();
      await firebaseService.updateUserProfile(fcmToken: fcmToken.value);
    } catch (e) {
      debugPrint('❌ _pingActive error: $e');
    }
  }

}

// ---------------------------------------------------------------------------
// Background handler
// ---------------------------------------------------------------------------
@pragma('vm:entry-point')
Future<void> _firebaseMessagingBackgroundHandler(RemoteMessage message) async {
  debugPrint('📩 Background FCM message: ${message.messageId}');
}