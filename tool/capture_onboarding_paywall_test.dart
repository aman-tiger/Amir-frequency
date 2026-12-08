// flutter test --no-pub tool/capture_onboarding_paywall_test.dart
// Actual Flutter rendering with mocked store data, NOT device/purchase QA.
import 'dart:io';
import 'dart:ui' as ui;
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:get/get.dart';
import 'package:qonversion_flutter/qonversion_flutter.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:hertz_frequency/core/localization/app_translations.dart';
import 'package:hertz_frequency/core/services/qonversion_service.dart';
import 'package:hertz_frequency/features/onboarding/controllers/onboarding_controller.dart';
import 'package:hertz_frequency/features/onboarding/views/onboarding_screen.dart';
import 'package:hertz_frequency/features/subscription/models/paywall_catalog.dart';
import 'package:hertz_frequency/features/subscription/views/qonversion_paywall_screen.dart';
import '../test/support/paywall_products.dart';
import '../test/support/real_ui_font.dart';

class _PreviewStore extends QonversionService {
  _PreviewStore(this.eligible);
  final bool eligible;
  @override
  Future<void> refreshPresentationPolicy() async {}
  @override
  Future<PaywallCatalog> loadPaywallCatalog() async => PaywallCatalog(
    {
      for (final id in PaywallCatalog.productIds)
        id: QProduct.fromJson(
          paywallProductJson(id, trial: id == 'year_premium')
            ..['prettyPrice'] = id == 'weekly_premium'
                ? '3 490,00 ₸'
                : '22 990,00 ₸',
        ),
    },
    {
      'year_premium': QEligibility(
        eligible ? QEligibilityStatus.eligible : QEligibilityStatus.ineligible,
      ),
    },
  );
}

void main() {
  setUpAll(loadRealUiFont);
  testWidgets('capture 12 locale paywalls and remaining Russian onboarding', (
    tester,
  ) async {
    Get.testMode = true;
    // ignore: invalid_use_of_visible_for_testing_member
    SharedPreferences.setMockInitialValues({});
    await (FontLoader(
      'MaterialIcons',
    )..addFont(rootBundle.load('fonts/MaterialIcons-Regular.otf'))).load();
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(390, 844);
    tester.view.padding = const FakeViewPadding(top: 59, bottom: 34);
    addTearDown(tester.view.resetDevicePixelRatio);
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetPadding);
    addTearDown(Get.reset);
    final output = Directory('design/onboarding-paywall-2026-12-08');
    output.createSync(recursive: true);
    final boundary = GlobalKey();
    Future<void> mount(Locale locale, Widget child) async {
      await tester.pumpWidget(const SizedBox());
      Get.reset();
      Get.testMode = true;
      await tester.pumpWidget(
        GetMaterialApp(
          key: UniqueKey(),
          translations: AppTranslations(),
          locale: locale,
          fallbackLocale: const Locale('en', 'US'),
          builder: (context, child) =>
              RepaintBoundary(key: boundary, child: child!),
          home: child,
        ),
      );
      await tester.pumpAndSettle();
      await tester.runAsync(() async {
        await precacheImage(
          const AssetImage('assets/woman_headphones.png'),
          boundary.currentContext!,
        );
      });
      await tester.pumpAndSettle();
    }

    Future<void> capture(String name) async {
      expect(tester.takeException(), isNull);
      final render =
          boundary.currentContext!.findRenderObject()! as RenderRepaintBoundary;
      await tester.runAsync(() async {
        final image = await render.toImage();
        final bytes = await image.toByteData(format: ui.ImageByteFormat.png);
        await File(
          '${output.path}/$name.png',
        ).writeAsBytes(bytes!.buffer.asUint8List());
        image.dispose();
      });
    }

    for (final language in SupportedLanguages.languages) {
      final locale = Locale(language.code, language.countryCode);
      for (final eligible in [false, true]) {
        await mount(
          locale,
          QonversionPaywallScreen(service: _PreviewStore(eligible)),
        );
        await capture('paywall-${locale.toString()}-trial-$eligible');
      }
    }
    await mount(const Locale('ru', 'RU'), const OnboardingScreen());
    final controller = Get.find<OnboardingController>();
    controller.select('speaker-check');
    do {
      await tester.pumpAndSettle();
      await capture('onboarding-${controller.flow.step}');
      if (!controller.flow.canContinue) {
        controller.select(controller.flow.options.first);
      }
      if (controller.flow.index == controller.flow.steps.length - 1) break;
      await controller.next();
    } while (true);
    await Get.delete<OnboardingController>(force: true);
    await tester.pumpWidget(const SizedBox());
  });
}
