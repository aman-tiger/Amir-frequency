import 'dart:io';
import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:get/get.dart';
import 'package:package_info_plus/package_info_plus.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:hertz_frequency/core/data/tracks_data.dart';
import 'package:hertz_frequency/core/localization/app_translations.dart';
import 'package:hertz_frequency/core/services/audio_service.dart';
import 'package:hertz_frequency/core/services/qonversion_service.dart';
import 'package:hertz_frequency/core/services/storage_service.dart';
import 'package:hertz_frequency/features/home/views/main_shell.dart';
import 'package:hertz_frequency/features/home/widgets/studio.dart';
import 'package:hertz_frequency/features/player/views/player_screen.dart';
import 'package:hertz_frequency/features/favourites/views/favourites_screen.dart';
import 'package:hertz_frequency/features/settings/views/settings_screen.dart';
import 'package:hertz_frequency/features/settings/views/support_screen.dart';
import 'package:hertz_frequency/features/onboarding/onboarding_copy.dart';
import 'package:hertz_frequency/features/water_eject/views/water_eject_screen.dart';
import 'support/fake_audio_player.dart';

class _Access extends QonversionService {
  final _active = true.obs;
  Completer<bool>? restoreGate;
  int restoreCalls = 0;
  @override
  bool get hasAccess => _active.value;
  @override
  Future<bool> restorePurchases() async {
    restoreCalls++;
    return restoreGate?.future ?? Future.value(false);
  }
}

void main() {
  setUp(() {
    Get.testMode = true;
    SharedPreferences.setMockInitialValues({});
    PackageInfo.setMockInitialValues(
      appName: 'Hertz',
      packageName: 'test.hertz',
      version: '1.0.0',
      buildNumber: '107',
      buildSignature: '',
    );
  });
  tearDown(Get.reset);

  Future<void> host(
    WidgetTester tester,
    Widget page, {
    Locale locale = const Locale('en', 'US'),
    double scale = 1,
    bool favorites = false,
  }) async {
    tester.view.physicalSize = const Size(320, 568);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    Get.put<QonversionService>(_Access());
    final storage = await StorageService(enableCloudSync: false).init();
    Get.put<StorageService>(storage);
    if (favorites) {
      await storage.addFavorite(3.5, 'Velvet Night', trackId: 'velvet_night');
    }
    Get.put<AudioService>(
      AudioService(
        player: FakeAudioPlayer(),
        accessCheck: () => true,
        configureSession: () async {},
      ),
    );
    Get.put(MainShellController());
    await tester.pumpWidget(
      GetMaterialApp(
        translations: AppTranslations(),
        locale: locale,
        fallbackLocale: const Locale('en', 'US'),
        supportedLocales: SupportedLanguages.languages
            .map((l) => Locale(l.code, l.countryCode))
            .toList(),
        localizationsDelegates: GlobalMaterialLocalizations.delegates,
        theme: Studio.theme,
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(
            context,
          ).copyWith(textScaler: TextScaler.linear(scale)),
          child: child!,
        ),
        home: page,
      ),
    );
    await tester.pumpAndSettle();
  }

  final pages = <String, Widget>{
    'player': const PlayerScreen(),
    'favourites': const FavouritesScreen(),
    'water': const WaterEjectScreen(),
    'settings': const SettingsScreen(),
    'support': const SupportScreen(),
  };
  testWidgets(
    'onboarding and paywall registration never erase Settings or tab labels',
    (tester) async {
      await host(tester, const SettingsScreen());
      for (var i = 0; i < 3; i++) {
        OnboardingCopy.register();
      }
      await tester.pump();
      expect('home'.tr, 'Home');
      expect('more'.tr, 'More');
      expect('premium_active'.tr, 'Premium Active');
      expect('restore_purchases'.tr, 'Restore Purchases');
      expect('contact_support'.tr, 'Contact Support');
      expect(find.text('restore_purchases'), findsNothing);
      expect(find.text('premium_active'), findsNothing);
    },
  );
  for (final language in SupportedLanguages.languages) {
    for (final entry in pages.entries) {
      testWidgets(
        'MEDIUM ${entry.key} fits 320x568 at 200%: ${language.code}_${language.countryCode}',
        (tester) async {
          await host(
            tester,
            entry.value,
            locale: Locale(language.code, language.countryCode),
            scale: 2,
            favorites: true,
          );
          expect(tester.takeException(), isNull);
          final scroll = find.byType(Scrollable).first;
          await tester.drag(scroll, const Offset(0, -600));
          await tester.pumpAndSettle();
          expect(tester.takeException(), isNull);
        },
      );
    }
  }

  test(
    'MEDIUM all post-paywall literals and catalog names have translations in 12 locales',
    () {
      final keys = <String>{};
      for (final folder in [
        'home',
        'player',
        'favourites',
        'settings',
        'water_eject',
      ]) {
        for (final file in Directory(
          'lib/features/$folder',
        ).listSync(recursive: true).whereType<File>()) {
          if (!file.path.endsWith('.dart')) continue;
          keys.addAll(
            RegExp(
              r"'([a-z_]+)'\.tr",
            ).allMatches(file.readAsStringSync()).map((m) => m.group(1)!),
          );
        }
      }
      keys.addAll(
        TracksData.getAllTracks().map((track) => 'track_${track.id}'),
      );
      final maps = AppTranslations().keys;
      for (final language in SupportedLanguages.languages) {
        final locale = '${language.code}_${language.countryCode}';
        for (final key in keys) {
          expect(maps[locale]?[key], isNotNull, reason: '$locale: $key');
          expect(
            maps[locale]![key]!.trim(),
            isNotEmpty,
            reason: '$locale: $key',
          );
        }
      }
    },
  );

  testWidgets(
    'MEDIUM player controls, exact favorite ID and timer sheet work',
    (tester) async {
      await host(tester, const PlayerScreen());
      final audio = Get.find<AudioService>();
      await tester.ensureVisible(find.byKey(const ValueKey('player-toggle')));
      await tester.tap(find.byKey(const ValueKey('player-toggle')));
      await tester.pumpAndSettle();
      expect(audio.isPlaying.value, isTrue);
      await tester.tap(find.byKey(const ValueKey('player-toggle')));
      await tester.pumpAndSettle();
      expect(audio.isPlaying.value, isFalse);
      await tester.ensureVisible(find.byKey(const ValueKey('player-favorite')));
      await tester.tap(find.byKey(const ValueKey('player-favorite')));
      await tester.pumpAndSettle();
      expect(Get.find<StorageService>().favorites.single['id'], 'velvet_night');
      // OutlinedButton.icon's concrete runtime type varies across Flutter SDKs.
      // Target the actual control, not an exact framework implementation class.
      final timerButton = find.byKey(const ValueKey('player-timer'));
      expect(timerButton, findsOneWidget);
      expect(
        find.descendant(of: timerButton, matching: find.text('Timer')),
        findsOneWidget,
      );
      await tester.ensureVisible(timerButton);
      await tester.tap(timerButton);
      await tester.pumpAndSettle();
      await tester.tap(find.text('15 mins'));
      await tester.pumpAndSettle();
      expect(audio.remainingSeconds.value, 900);
    },
  );

  testWidgets('MEDIUM favorites delete and Undo restore exact identity', (
    tester,
  ) async {
    await host(tester, const FavouritesScreen(), favorites: true);
    await tester.tap(
      find.byKey(const ValueKey('favorite-delete-velvet_night')),
    );
    await tester.pumpAndSettle();
    expect(Get.find<StorageService>().favorites, isEmpty);
    await tester.tap(find.text('Undo'));
    await tester.pumpAndSettle();
    expect(Get.find<StorageService>().favorites.single['id'], 'velvet_night');
  });

  testWidgets('MEDIUM water duration starts; Stop does not autoplay music', (
    tester,
  ) async {
    await host(tester, const WaterEjectScreen());
    await tester.ensureVisible(find.byKey(const ValueKey('water-15')));
    await tester.tap(find.byKey(const ValueKey('water-15')));
    await tester.pumpAndSettle();
    final audio = Get.find<AudioService>();
    expect(audio.isWaterEjecting.value, isTrue);
    await tester.ensureVisible(find.byKey(const ValueKey('stop-water')));
    await tester.tap(find.byKey(const ValueKey('stop-water')));
    await tester.pumpAndSettle();
    expect(audio.isPlaying.value, isFalse);
    expect(audio.isWaterEjecting.value, isFalse);
  });

  testWidgets(
    'MEDIUM support validates whitespace and includes reply address without claiming sent',
    (tester) async {
      Uri? request;
      await host(
        tester,
        SupportScreen(
          openMail: (uri) async {
            request = uri;
            return true;
          },
        ),
      );
      await tester.enterText(
        find.byKey(const ValueKey('support-email')),
        '  hello@example.com ',
      );
      await tester.enterText(
        find.byKey(const ValueKey('support-subject')),
        ' Help & sound ',
      );
      await tester.enterText(
        find.byKey(const ValueKey('support-message')),
        '          ',
      );
      await tester.ensureVisible(find.byKey(const ValueKey('support-send')));
      await tester.tap(find.byKey(const ValueKey('support-send')));
      await tester.pumpAndSettle();
      expect(request, isNull);
      await tester.enterText(
        find.byKey(const ValueKey('support-message')),
        'My sound does not play.',
      );
      await tester.ensureVisible(find.byKey(const ValueKey('support-send')));
      await tester.tap(find.byKey(const ValueKey('support-send')));
      await tester.pumpAndSettle();
      expect(request?.scheme, 'mailto');
      expect(request?.path, 'support@flyprox.com');
      expect(request?.queryParameters['subject'], 'Help & sound');
      expect(request?.queryParameters['body'], contains('hello@example.com'));
      expect(find.text('Support request sent successfully!'), findsNothing);
    },
  );

  testWidgets('MEDIUM all five tabs work and reject invalid tab indexes', (
    tester,
  ) async {
    await host(tester, const MainShell());
    final shell = Get.find<MainShellController>();
    for (var index = 0; index < 5; index++) {
      final nav = tester.widget<NavigationBar>(find.byType(NavigationBar));
      nav.onDestinationSelected!(index);
      await tester.pumpAndSettle();
      expect(shell.currentIndex.value, index);
      expect(tester.takeException(), isNull);
    }
    shell.changeTab(-1);
    shell.changeTab(99);
    expect(shell.currentIndex.value, 4);
  });

  testWidgets(
    'MEDIUM language selector persists locale without resetting playback identity',
    (tester) async {
      await host(tester, const SettingsScreen());
      final audio = Get.find<AudioService>();
      final originalId = audio.currentTrackId.value;
      await tester.ensureVisible(find.text('Language'));
      await tester.tap(find.text('Language'));
      await tester.pumpAndSettle();
      await tester.drag(
        find.byType(DraggableScrollableSheet),
        const Offset(0, -300),
      );
      await tester.pumpAndSettle();
      final german = find.byKey(const ValueKey('language-de_DE'));
      await tester.ensureVisible(german);
      await tester.pumpAndSettle();
      await tester.tap(german);
      await tester.pumpAndSettle();
      expect(Get.locale, const Locale('de', 'DE'));
      expect(audio.currentTrackId.value, originalId);
      final prefs = await SharedPreferences.getInstance();
      expect(prefs.getString('app_locale'), 'de_DE');
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('MEDIUM restore taps are deduplicated until completion', (
    tester,
  ) async {
    await host(tester, const SettingsScreen());
    final access = Get.find<QonversionService>() as _Access;
    access.restoreGate = Completer<bool>();
    final restore = find.text('Restore Purchases');
    await tester.ensureVisible(restore);
    await tester.tap(restore);
    await tester.pump();
    await tester.tap(restore);
    await tester.pump();
    expect(access.restoreCalls, 1);
    access.restoreGate!.complete(true);
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
  });

  testWidgets(
    'MEDIUM failed legal link shows an error rather than silently succeeding',
    (tester) async {
      Uri? opened;
      await host(
        tester,
        SettingsScreen(
          openLink: (uri) async {
            opened = uri;
            return false;
          },
        ),
      );
      final privacy = find.text('Privacy Policy');
      await tester.scrollUntilVisible(
        privacy,
        200,
        scrollable: find.byType(Scrollable).first,
      );
      await tester.pumpAndSettle();
      await tester.tap(privacy);
      await tester.pumpAndSettle();
      expect(opened?.scheme, 'https');
      expect(find.text('Couldn’t open this link.'), findsOneWidget);
    },
  );

  testWidgets(
    'MEDIUM absent mail app offers fallback, never a sent confirmation',
    (tester) async {
      await host(tester, SupportScreen(openMail: (_) async => false));
      await tester.enterText(
        find.byKey(const ValueKey('support-email')),
        'hello@example.com',
      );
      await tester.enterText(
        find.byKey(const ValueKey('support-subject')),
        'Help',
      );
      await tester.enterText(
        find.byKey(const ValueKey('support-message')),
        'The audio did not start.',
      );
      await tester.ensureVisible(find.byKey(const ValueKey('support-send')));
      await tester.tap(find.byKey(const ValueKey('support-send')));
      await tester.pumpAndSettle();
      expect(find.text('No Mail App Found'), findsOneWidget);
      expect(find.text('Support request sent successfully!'), findsNothing);
    },
  );
}
