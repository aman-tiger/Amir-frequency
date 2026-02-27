import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/foundation.dart';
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
        String? token = await _fcm.getToken();
        if (token != null) {
          fcmToken.value = token;
          debugPrint('FCM Token: $token');
        }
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
