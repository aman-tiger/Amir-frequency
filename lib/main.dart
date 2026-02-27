import 'package:flutter/material.dart';
import 'package:get/get.dart';
import 'core/theme/app_theme.dart';
import 'core/services/audio_service.dart';
import 'core/services/storage_service.dart';
import 'core/services/qonversion_service.dart';
import 'core/services/review_service.dart';
import 'core/localization/app_translations.dart';
import 'features/onboarding/views/onboarding_screen.dart';
import 'features/subscription/views/paywall_screen.dart';
import 'features/home/views/main_shell.dart';
import 'features/settings/views/support_screen.dart';
import 'core/services/analytics_service.dart';
import 'core/services/notification_service.dart';

import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_analytics/firebase_analytics.dart';
import 'package:firebase_crashlytics/firebase_crashlytics.dart';
import 'package:flutter/foundation.dart';

void main() async {
  WidgetsFlutterBinding.ensureInitialized();

  // Initialize Firebase
  try {
    await Firebase.initializeApp();

    // Pass after initialization to catch errors from the framework itself
    FlutterError.onError = (errorDetails) {
      FirebaseCrashlytics.instance.recordFlutterFatalError(errorDetails);
    };

    // Pass errors from the underlying platform
    PlatformDispatcher.instance.onError = (error, stack) {
      FirebaseCrashlytics.instance.recordError(error, stack, fatal: true);
      return true;
    };
  } catch (e) {
    debugPrint('Firebase initialization error: $e');
  }

  String initialRoute = '/';

  try {
    final storageService = await Get.putAsync(() => StorageService().init())
        .timeout(
          const Duration(seconds: 5),
          onTimeout: () {
            return StorageService();
          },
        );

    Get.put(AudioService());
    await Get.putAsync(() => QonversionService().init());
    await Get.putAsync(() => AnalyticsService().init());
    await Get.putAsync(() => ReviewService().init());
    await Get.putAsync(() => NotificationService().init());

    initialRoute = _determineInitialRoute(storageService);
  } catch (e) {
    debugPrint('Initialization error: $e');
    Get.put(StorageService());
    Get.put(AudioService());
    Get.put(AnalyticsService());
  }

  runApp(MyApp(initialRoute: initialRoute));

  // Test Amplitude & Firebase Analytics connection
  Get.find<AnalyticsService>().logEvent(
    'app_start_test',
    parameters: {
      'platform': GetPlatform.isAndroid ? 'android' : 'ios',
      'time': DateTime.now().toIso8601String(),
    },
  );
}

String _determineInitialRoute(StorageService storage) {
  try {
    if (storage.isPremiumUser) {
      return '/main';
    }
    if (storage.hasCompletedOnboarding.value) {
      return '/paywall';
    }
  } catch (e) {
    debugPrint('Error determining route: $e');
  }
  return '/';
}

class MyApp extends StatelessWidget {
  final String initialRoute;

  const MyApp({super.key, required this.initialRoute});

  Locale _getSavedLocale() {
    try {
      final storage = Get.find<StorageService>();
      return Locale(storage.languageCode.value, storage.countryCode.value);
    } catch (e) {
      return const Locale('en', 'US');
    }
  }

  @override
  Widget build(BuildContext context) {
    return GetMaterialApp(
      title: 'Hertz Frequency Generator',
      debugShowCheckedModeBanner: false,
      theme: AppTheme.darkTheme,
      initialRoute: initialRoute,
      translations: AppTranslations(),
      locale: _getSavedLocale(),
      fallbackLocale: const Locale('en', 'US'),
      getPages: [
        GetPage(name: '/', page: () => const OnboardingScreen()),
        GetPage(name: '/paywall', page: () => const PaywallScreen()),
        GetPage(name: '/main', page: () => const MainShell()),
        GetPage(name: '/support', page: () => const SupportScreen()),
      ],
      navigatorObservers: [
        FirebaseAnalyticsObserver(analytics: FirebaseAnalytics.instance),
      ],
    );
  }
}
//push