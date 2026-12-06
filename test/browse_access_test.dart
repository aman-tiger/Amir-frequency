import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:get/get.dart';
import 'package:package_info_plus/package_info_plus.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:hertz_frequency/core/localization/app_translations.dart';
import 'package:hertz_frequency/core/services/audio_service.dart';
import 'package:hertz_frequency/core/services/qonversion_service.dart';
import 'package:hertz_frequency/core/services/storage_service.dart';
import 'package:hertz_frequency/features/home/views/main_shell.dart';
import 'package:hertz_frequency/features/onboarding/onboarding_copy.dart';
import 'package:hertz_frequency/features/subscription/models/paywall_catalog.dart';
import 'package:hertz_frequency/features/subscription/views/paywall_screen.dart';
import 'package:hertz_frequency/features/subscription/views/locked_screen.dart';
import 'support/fake_audio_player.dart';
import 'support/paywall_products.dart';

class _Access extends QonversionService {
  @override
  bool get hasAccess => accessActive.value;
  @override
  Future<void> refreshPresentationPolicy() async {}
  @override
  Future<PaywallCatalog> loadPaywallCatalog() async => PaywallCatalog({
    for (final id in PaywallCatalog.productIds) id: paywallProduct(id),
  }, {});
}

void main() {
  setUp(() {
    Get.testMode = true;
    SharedPreferences.setMockInitialValues({
      'primary_goal': 'wind-down',
      'session_context': 'before-bed',
      'preferred_sound_id': 'velvet_night',
    });
    PackageInfo.setMockInitialValues(
      appName: 'Test',
      packageName: 'test',
      version: '1',
      buildNumber: '1',
      buildSignature: '',
    );
  });
  tearDown(Get.reset);

  Future<FakeAudioPlayer> open(WidgetTester tester) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    Get.put<QonversionService>(_Access());
    final storage = await StorageService(enableCloudSync: false).init();
    Get.put(storage);
    await storage.addFavorite(3.5, 'Velvet Night', trackId: 'velvet_night');
    final player = FakeAudioPlayer();
    Get.put(AudioService(player: player, configureSession: () async {}));
    await tester.pumpWidget(
      GetMaterialApp(
        translations: AppTranslations(),
        locale: const Locale('en', 'US'),
        initialRoute: '/paywall',
        getPages: [
          GetPage(name: '/paywall', page: () => const PaywallScreen()),
          GetPage(name: '/main', page: () => const MainShell()),
        ],
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('paywall-close')));
    await tester.pumpAndSettle();
    return player;
  }

  testWidgets(
    'real paywall close opens real Home and all tabs without entitlement',
    (tester) async {
      final player = await open(tester);
      expect(Get.currentRoute, '/main');
      expect(Get.find<MainShellController>().currentIndex.value, 0);
      expect(find.byType(LockedScreen), findsNothing);
      for (final label in ['Favourites', 'Player', 'Water', 'More', 'Home']) {
        await tester.tap(find.widgetWithText(NavigationDestination, label));
        await tester.pumpAndSettle();
        expect(find.byType(NavigationBar), findsOneWidget);
        expect(find.byType(LockedScreen), findsNothing);
        expect(tester.takeException(), isNull);
      }
      expect(player.plays, 0);
      expect(player.loaded, isEmpty);
      OnboardingCopy.register();
      expect('premium_active'.tr, 'Premium Active');
      expect('restore_purchases'.tr, 'Restore Purchases');
    },
  );

  for (final entry in ['library', 'player', 'favorite', 'water']) {
    testWidgets('browse-only $entry requests purchase and never loads audio', (
      tester,
    ) async {
      final player = await open(tester);
      final shell = Get.find<MainShellController>();
      final key = switch (entry) {
        'library' => 'library-track-velvet_night',
        'player' => 'player-toggle',
        'favorite' => 'favorite-play-velvet_night',
        _ => 'water-15',
      };
      shell.changeTab(switch (entry) {
        'library' => 0,
        'favorite' => 1,
        'player' => 2,
        _ => 3,
      });
      await tester.pumpAndSettle();
      final button = find.byKey(ValueKey(key));
      await tester.ensureVisible(button);
      await tester.tap(button);
      await tester.pumpAndSettle();
      expect(Get.currentRoute, '/paywall');
      expect(player.loaded, isEmpty);
      expect(player.plays, 0);
      await tester.tap(find.byKey(const ValueKey('paywall-close')));
      await tester.pumpAndSettle();
      expect(Get.currentRoute, '/main');
      expect(Get.find<MainShellController>().currentIndex.value, 0);
      expect(player.plays, 0);
    });
  }
}
