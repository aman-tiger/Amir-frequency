// Local Flutter rendering only, using explicit fixture prices and fake access.
// flutter test --no-pub tool/capture_funnel_revision_test.dart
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

class _Preview extends QonversionService {
  @override
  Future<void> refreshPresentationPolicy() async {}
  @override
  Future<PaywallCatalog> loadPaywallCatalog() async => PaywallCatalog(
    {
      for (final id in PaywallCatalog.productIds)
        id: paywallProduct(id, trial: id == 'year_premium'),
    },
    {'year_premium': const QEligibility(QEligibilityStatus.eligible)},
  );
}

void main() {
  testWidgets('capture revised Flutter onboarding and Qonversion paywall', (
    tester,
  ) async {
    Get.testMode = true;
    addTearDown(Get.reset);
    // ignore: invalid_use_of_visible_for_testing_member
    SharedPreferences.setMockInitialValues({
      'primary_goal': 'wind-down',
      'preferred_sound_id': 'velvet_night',
    });
    final font = File('/System/Library/Fonts/SFNS.ttf');
    if (font.existsSync()) {
      await (FontLoader('Roboto')..addFont(
            Future.value(ByteData.sublistView(font.readAsBytesSync())),
          ))
          .load();
    }
    await (FontLoader(
      'MaterialIcons',
    )..addFont(rootBundle.load('fonts/MaterialIcons-Regular.otf'))).load();
    Get.put<QonversionService>(_Preview());
    final key = GlobalKey();
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final directory = Directory('design/qa-revision-2026-12-06');
    directory.createSync(recursive: true);
    Future<void> capture(String name) async {
      expect(tester.takeException(), isNull);
      final render =
          key.currentContext!.findRenderObject()! as RenderRepaintBoundary;
      await tester.runAsync(() async {
        final image = await render.toImage();
        final bytes = await image.toByteData(format: ui.ImageByteFormat.png);
        await File(
          '${directory.path}/$name.png',
        ).writeAsBytes(bytes!.buffer.asUint8List());
        image.dispose();
      });
    }

    for (final locale in [const Locale('en', 'US'), const Locale('ru', 'RU')]) {
      await tester.pumpWidget(
        GetMaterialApp(
          translations: AppTranslations(),
          locale: locale,
          fallbackLocale: const Locale('en', 'US'),
          builder: (context, child) => RepaintBoundary(key: key, child: child!),
          home: const QonversionPaywallScreen(),
        ),
      );
      final change = Get.updateLocale(locale);
      await tester.pumpAndSettle();
      await change;
      await capture('paywall-${locale.languageCode}-top');
      await tester.ensureVisible(find.byKey(const ValueKey('paywall-restore')));
      await tester.pumpAndSettle();
      await capture('paywall-${locale.languageCode}-terms');
      await tester.pumpWidget(const SizedBox());
    }
    await tester.pumpWidget(
      GetMaterialApp(
        translations: AppTranslations(),
        locale: const Locale('en', 'US'),
        builder: (context, child) => RepaintBoundary(key: key, child: child!),
        home: const OnboardingScreen(),
      ),
    );
    await tester.pumpAndSettle();
    await capture('onboarding-goal');
    final controller = Get.find<OnboardingController>();
    controller.select('wind-down');
    while (controller.flow.step != 'summary') {
      if (!controller.flow.canContinue) {
        controller.select(controller.flow.options.first);
      }
      await controller.next();
      await tester.pump();
      if (controller.flow.step == 'explanation') {
        await capture('onboarding-controls');
      }
    }
    await tester.pumpAndSettle();
    await capture('onboarding-summary');
    await Get.delete<OnboardingController>(force: true);
    await tester.pumpWidget(const SizedBox());
  });
}
