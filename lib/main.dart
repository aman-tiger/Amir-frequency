import 'package:flutter/material.dart';
import 'package:get/get.dart';
import 'core/theme/app_theme.dart';
import 'core/services/audio_service.dart';
import 'core/services/storage_service.dart';
import 'core/services/qonversion_service.dart';
import 'core/localization/app_translations.dart';
import 'features/onboarding/views/onboarding_screen.dart';
import 'features/subscription/views/paywall_screen.dart';
import 'features/home/views/main_shell.dart';
import 'features/settings/views/support_screen.dart';

import 'package:firebase_core/firebase_core.dart';

void main() async {
  WidgetsFlutterBinding.ensureInitialized();

  // Initialize Firebase
  try {
    await Firebase.initializeApp();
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

    initialRoute = _determineInitialRoute(storageService);
  } catch (e) {
    debugPrint('Initialization error: $e');
    Get.put(StorageService());
    Get.put(AudioService());
  }

  runApp(MyApp(initialRoute: initialRoute));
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
    );
  }
}
