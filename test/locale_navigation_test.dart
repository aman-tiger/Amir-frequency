import 'dart:convert';
import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:get/get.dart';
import 'package:package_info_plus/package_info_plus.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:hertz_frequency/core/localization/app_translations.dart';
import 'package:hertz_frequency/core/localization/locale_policy.dart';
import 'package:hertz_frequency/core/services/audio_service.dart';
import 'package:hertz_frequency/core/services/qonversion_service.dart';
import 'package:hertz_frequency/core/services/storage_service.dart';
import 'package:hertz_frequency/features/home/views/main_shell.dart';
import 'support/fake_audio_player.dart';

class _BrowseAccess extends QonversionService {
  @override
  bool get hasAccess => false;
}

void main() {
  final binding = TestWidgetsFlutterBinding.ensureInitialized();
  setUp(() {
    Get.testMode = true;
    SharedPreferences.setMockInitialValues({});
    PackageInfo.setMockInitialValues(
      appName: 'Test',
      packageName: 'test',
      version: '1',
      buildNumber: '1',
      buildSignature: '',
    );
  });
  tearDown(Get.reset);

  setUpAll(() async {
    // Measure with real glyph widths, not Flutter test's square Ahem font.
    var font = File('/System/Library/Fonts/SFNS.ttf');
    if (!font.existsSync()) {
      final config =
          jsonDecode(File('.dart_tool/package_config.json').readAsStringSync())
              as Map;
      final package = (config['packages'] as List).cast<Map>().firstWhere(
        (p) => p['name'] == 'flutter',
      );
      final root = Uri.parse(package['rootUri'] as String);
      font = File.fromUri(
        Directory.fromUri(root).uri.resolve(
          '../../bin/cache/artifacts/material_fonts/Roboto-Regular.ttf',
        ),
      );
    }
    expect(
      font.existsSync(),
      isTrue,
      reason: 'Real navigation font is required',
    );
    await (FontLoader('Roboto')
          ..addFont(Future.value(ByteData.sublistView(font.readAsBytesSync()))))
        .load();
  });

  test(
    'supported set is 12 locales / 11 languages, identical to locale policy',
    () {
      final options = SupportedLanguages.languages;
      expect(options, hasLength(12));
      expect(options.map((l) => l.code).toSet(), hasLength(11));
      expect(
        options.map((l) => '${l.code}_${l.countryCode}').toSet(),
        LocalePolicy.supported,
      );
    },
  );

  for (final language in SupportedLanguages.languages) {
    test(
      'first launch uses device ${language.code}_${language.countryCode}',
      () async {
        final locale = Locale(language.code, language.countryCode);
        binding.platformDispatcher.localesTestValue = [locale];
        addTearDown(binding.platformDispatcher.clearLocalesTestValue);
        final storage = await StorageService(enableCloudSync: false).init();
        expect(storage.languageCode.value, locale.languageCode);
        expect(storage.countryCode.value, locale.countryCode);
        final prefs = await SharedPreferences.getInstance();
        expect(
          prefs.getString('app_locale'),
          isNull,
        ); // Auto choice is not a manual override.
        storage.onClose();
      },
    );
  }

  test(
    'language matching handles regions, scripts and ordered unsupported preferences',
    () {
      final cases = <List<Locale>, Locale>{
        [const Locale('es', 'MX')]: const Locale('es', 'MX'),
        [const Locale('es', 'AR')]: const Locale('es', 'ES'),
        [const Locale('pt', 'PT')]: const Locale('pt', 'BR'),
        [const Locale('en', 'GB')]: const Locale('en', 'US'),
        [
          const Locale.fromSubtags(
            languageCode: 'zh',
            scriptCode: 'Hans',
            countryCode: 'SG',
          ),
        ]: const Locale(
          'zh',
          'CN',
        ),
        [const Locale('zz', 'ZZ'), const Locale('es', 'ES')]: const Locale(
          'es',
          'ES',
        ),
        [
          const Locale.fromSubtags(languageCode: 'zh', scriptCode: 'Hant'),
          const Locale('fr', 'CA'),
        ]: const Locale(
          'fr',
          'FR',
        ),
        [const Locale('zh', 'TW')]: const Locale('en', 'US'),
        [const Locale('zz', 'ZZ')]: const Locale('en', 'US'),
        []: const Locale('en', 'US'),
      };
      for (final entry in cases.entries) {
        expect(LocalePolicy.resolve(entry.key), entry.value);
      }
    },
  );

  test(
    'manual selection survives restart and wins over the device language',
    () async {
      binding.platformDispatcher.localesTestValue = [const Locale('es', 'ES')];
      addTearDown(binding.platformDispatcher.clearLocalesTestValue);
      final first = await StorageService(enableCloudSync: false).init();
      await first.setLanguage('ru', 'RU');
      first.onClose();
      binding.platformDispatcher.localesTestValue = [const Locale('de', 'DE')];
      final restored = await StorageService(enableCloudSync: false).init();
      expect(
        '${restored.languageCode.value}_${restored.countryCode.value}',
        'ru_RU',
      );
      restored.onClose();
    },
  );

  test(
    'invalid saved locale falls back to the device; valid legacy choice survives',
    () async {
      binding.platformDispatcher.localesTestValue = [const Locale('es', 'ES')];
      addTearDown(binding.platformDispatcher.clearLocalesTestValue);
      SharedPreferences.setMockInitialValues({'app_locale': 'zz_ZZ'});
      final automatic = await StorageService(enableCloudSync: false).init();
      expect(automatic.languageCode.value, 'es');
      automatic.onClose();
      SharedPreferences.setMockInitialValues({
        'language_code': 'ru',
        'country_code': 'RU',
      });
      final legacy = await StorageService(enableCloudSync: false).init();
      expect(legacy.languageCode.value, 'ru');
      legacy.onClose();
    },
  );

  for (final language in SupportedLanguages.languages) {
    testWidgets(
      'single-line actual tab bar ${language.code}_${language.countryCode} at 320–430px, text 100–200%',
      (tester) async {
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);
        final scale = ValueNotifier<double>(1);
        addTearDown(scale.dispose);
        final locale = Locale(language.code, language.countryCode);
        final access = Get.put<QonversionService>(_BrowseAccess());
        final storage = await StorageService(enableCloudSync: false).init();
        Get.put(storage);
        Get.put(
          AudioService(
            player: FakeAudioPlayer(),
            configureSession: () async {},
          ),
        );
        tester.view.physicalSize = const Size(320, 844);
        await tester.pumpWidget(
          GetMaterialApp(
            translations: AppTranslations(),
            locale: locale,
            fallbackLocale: LocalePolicy.fallback,
            builder: (context, child) => ValueListenableBuilder<double>(
              valueListenable: scale,
              builder: (context, value, _) => MediaQuery(
                data: MediaQuery.of(
                  context,
                ).copyWith(textScaler: TextScaler.linear(value)),
                child: child!,
              ),
            ),
            home: const MainShell(),
          ),
        );
        await tester.pumpAndSettle();
        Get.find<MainShellController>().changeTab(3);
        for (final width in [320.0, 375.0, 390.0, 430.0]) {
          tester.view.physicalSize = Size(width, 844);
          for (final textScale in [1.0, 2.0]) {
            scale.value = textScale;
            await tester.pumpAndSettle();
            for (final destination in tester.widgetList<NavigationDestination>(
              find.byType(NavigationDestination),
            )) {
              expect(destination.label, isNot(startsWith('tab_')));
              final label = find.descendant(
                of: find.byType(NavigationBar),
                matching: find.text(destination.label),
              );
              expect(label, findsOneWidget);
              final paragraph = tester.renderObject<RenderParagraph>(
                find.descendant(of: label, matching: find.byType(RichText)),
              );
              final boxes = paragraph.getBoxesForSelection(
                TextSelection(
                  baseOffset: 0,
                  extentOffset: destination.label.length,
                ),
              );
              expect(
                boxes.map((box) => box.top).toSet(),
                hasLength(1),
                reason: '$locale $width $textScale ${destination.label}',
              );
            }
            expect(tester.takeException(), isNull);
          }
        }
        expect(access.hasAccess, isFalse);
        await tester.pumpWidget(const SizedBox());
      },
    );
  }
}
