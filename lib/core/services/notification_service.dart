import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/material.dart';
import 'package:get/get.dart';

class NotificationService extends GetxService {
  final FirebaseMessaging _fcm = FirebaseMessaging.instance;

  final RxString fcmToken = ''.obs;
  final RxBool hasPermission = false.obs;

  Future<NotificationService> init() async {
    await _setupMessaging();
    return this;
  }

  Future<void> _setupMessaging() async {
    try {
      // Ensure auto-initialization is enabled to help with APNS registration
      await _fcm.setAutoInitEnabled(true);

      // Request permission
      NotificationSettings settings = await _fcm.requestPermission(
        alert: true,
        badge: true,
        sound: true,
        provisional: false,
      );

      bool accepted =
          settings.authorizationStatus == AuthorizationStatus.authorized;
      hasPermission.value = accepted;

      // Store whether user accepted push notifications (used for Paywall logic)
      if (accepted) {
        // On iOS, we need to wait for the APNS token to be ready
        if (GetPlatform.isIOS) {
          String? apnsToken = await _fcm.getAPNSToken();
          if (apnsToken == null) {
            // A small delay to wait for APNS token to be available if it's not yet.
            // This is a common workaround for this specific error.
            await Future.delayed(const Duration(seconds: 2));
            apnsToken = await _fcm.getAPNSToken();
          }
          if (apnsToken == null) {
            debugPrint('Failed to get APNS token after delay.');
            return;
          }
        }

        String? token = await _fcm.getToken();
        if (token != null) {
          fcmToken.value = token;
          debugPrint('FCM Token: $token');
        }

        // Listen for token refresh
        _fcm.onTokenRefresh.listen((newToken) {
          fcmToken.value = newToken;
          debugPrint('FCM Token Refreshed: $newToken');
        });
      }

      // Handle background/terminated state
      FirebaseMessaging.onBackgroundMessage(
        _firebaseMessagingBackgroundHandler,
      );

      // Handle foreground messages
      FirebaseMessaging.onMessage.listen((RemoteMessage message) {
        debugPrint('Got a message whilst in the foreground!');
        if (message.notification != null) {
          Get.snackbar(
            message.notification!.title ?? 'New Notification',
            message.notification!.body ?? '',
            snackPosition: SnackPosition.TOP,
          );
        }
      });

      // Handle notification clicks when app is in background but not terminated
      FirebaseMessaging.onMessageOpenedApp.listen((RemoteMessage message) {
        debugPrint('Notification clicked!');
        // Navigate based on message data if needed
      });
    } catch (e) {
      debugPrint('NotificationService error: $e');
    }
  }

  Future<void> requestPermission() async {
    NotificationSettings settings = await _fcm.requestPermission(
      alert: true,
      badge: true,
      sound: true,
    );
    hasPermission.value =
        settings.authorizationStatus == AuthorizationStatus.authorized;
  }
}

// Top-level function for background messages
@pragma('vm:entry-point')
Future<void> _firebaseMessagingBackgroundHandler(RemoteMessage message) async {
  // Initialization for background if needed
  debugPrint("Handling a background message: ${message.messageId}");
}
