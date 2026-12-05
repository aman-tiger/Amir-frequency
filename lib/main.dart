import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:get/get.dart';
import 'core/theme/app_theme.dart';
import 'core/services/audio_service.dart';
import 'core/services/storage_service.dart';
import 'core/services/qonversion_service.dart';

import 'core/localization/app_translations.dart';
import 'features/onboarding/views/onboarding_screen.dart';
import 'features/subscription/views/paywall_screen.dart';
import 'features/home/views/main_shell.dart';
import 'features/subscription/views/locked_screen.dart';
import 'features/settings/views/support_screen.dart';
import 'core/services/analytics_service.dart';
import 'core/services/firebase_service.dart';
import 'core/services/notification_service.dart';
import 'package:appsflyer_sdk/appsflyer_sdk.dart';

import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_analytics/firebase_analytics.dart';
import 'package:firebase_crashlytics/firebase_crashlytics.dart';
import 'package:flutter/foundation.dart';
import 'package:sentry_flutter/sentry_flutter.dart';
import 'package:just_audio_background/just_audio_background.dart';
import 'package:firebase_messaging/firebase_messaging.dart';

late AppsflyerSdk appsflyerSdk;

Future<void> main() async {
  await SentryFlutter.init(
    (options) {
      options.dsn = const String.fromEnvironment('SENTRY_DSN');
      options.environment = kReleaseMode ? 'production' : 'development';
      options.tracesSampleRate = 1.0;
    },
    appRunner: () async {
      WidgetsFlutterBinding.ensureInitialized();

      // Initialize Lock Screen Controls
      await JustAudioBackground.init(
        androidNotificationChannelId:
            'com.ryanheise.audioservice.notifications',
        androidNotificationChannelName: 'Audio playback',
        androidNotificationOngoing: true,
      );

      // Initialize AppsFlyer
      const afDevKey = String.fromEnvironment('APPSFLYER_DEV_KEY');
      const afAppId = String.fromEnvironment('APPSFLYER_APP_ID');
      final AppsFlyerOptions afOptions = AppsFlyerOptions(
        afDevKey: afDevKey,
        appId: afAppId,
        showDebug: kDebugMode,
        timeToWaitForATTUserAuthorization: 60,
      );
      appsflyerSdk = AppsflyerSdk(afOptions);
      if (afDevKey.isNotEmpty) {
        try {
          await appsflyerSdk.initSdk(
            registerConversionDataCallback: true,
            registerOnAppOpenAttributionCallback: true,
            registerOnDeepLinkingCallback: true,
          );
        } catch (e) {
          debugPrint('AppsFlyer init error: $e');
        }
      }

      // Initialize Firebase
      try {
        await Firebase.initializeApp();

        // Crashlytics handlers
        FlutterError.onError = (errorDetails) {
          FirebaseCrashlytics.instance.recordFlutterFatalError(errorDetails);
        };
        PlatformDispatcher.instance.onError = (error, stack) {
          FirebaseCrashlytics.instance.recordError(error, stack, fatal: true);
          return true;
        };
      } catch (e) {
        debugPrint('Firebase initialization error: $e');
      }

      String initialRoute = '/';

      try {
        final storageService =
            await Get.putAsync(
              () => StorageService().init(),
              permanent: true,
            ).timeout(
              const Duration(seconds: 5),
              onTimeout: () => StorageService(),
            );

        await Get.putAsync(() => QonversionService().init(), permanent: true);
        Get.put(AudioService(), permanent: true);
        await Get.putAsync(() => AnalyticsService().init(), permanent: true);
        await Get.putAsync(() => FirebaseService().init(), permanent: true);

        initialRoute = _determineInitialRoute(storageService);
      } catch (e) {
        debugPrint('Initialization error: $e');
        if (!Get.isRegistered<StorageService>()) {
          Get.put(StorageService(), permanent: true);
        }
        if (!Get.isRegistered<AudioService>()) {
          Get.put(AudioService(), permanent: true);
        }
        if (!Get.isRegistered<AnalyticsService>()) {
          Get.put(AnalyticsService(), permanent: true);
        }
      }

      runApp(MyApp(initialRoute: initialRoute));

      // Push token/profile registration can wait indefinitely for the network.
      // It must never hold the native splash or gate the first Flutter screen.
      WidgetsBinding.instance.addPostFrameCallback((_) {
        unawaited(_initializeNotifications());
      });

      // Track App_Open
      Get.find<AnalyticsService>().logEvent(
        'App_Open',
        parameters: {
          'platform': GetPlatform.isAndroid ? 'android' : 'ios',
          'timestamp': DateTime.now().toIso8601String(),
        },
      );
    },
  );
}

Future<void> _initializeNotifications() async {
  try {
    await Get.putAsync(() => NotificationService().init(), permanent: true);
    final RemoteMessage? initialMessage =
        await FirebaseMessaging.instance.getInitialMessage();
    if (initialMessage != null) {
      // No message IDs, tokens or payloads in startup logs.
      debugPrint('App opened from terminated state via notification');
    }
  } catch (_) {
    debugPrint('Optional notification initialization failed');
  }
}

String _determineInitialRoute(StorageService storage) {
  try {
    if (Get.isRegistered<QonversionService>() &&
        Get.find<QonversionService>().hasAccess) {
      return '/main';
    }
    if (storage.hasCompletedOnboarding.value) return '/paywall';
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
      supportedLocales: SupportedLanguages.languages
          .map((language) => Locale(language.code, language.countryCode))
          .toList(),
      localizationsDelegates: GlobalMaterialLocalizations.delegates,
      getPages: [
        GetPage(name: '/', page: () => const OnboardingScreen()),
        GetPage(name: '/paywall', page: () => const PaywallScreen()),
        GetPage(name: '/locked', page: () => const LockedScreen()),
        GetPage(
          name: '/main',
          page: () => const MainShell(),
          middlewares: [AudioAccessMiddleware()],
        ),
        GetPage(name: '/support', page: () => const SupportScreen()),
      ],
      navigatorObservers: [
        FirebaseAnalyticsObserver(analytics: FirebaseAnalytics.instance),
      ],
    );
  }
}

//.
class AudioAccessMiddleware extends GetMiddleware {
  @override
  RouteSettings? redirect(String? route) {
    final active =
        Get.isRegistered<QonversionService>() &&
        Get.find<QonversionService>().hasAccess;
    return active ? null : const RouteSettings(name: '/locked');
  }
}
