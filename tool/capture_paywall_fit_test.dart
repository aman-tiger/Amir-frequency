import 'dart:io';
import 'dart:ui' as ui;
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:get/get.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:qonversion_flutter/qonversion_flutter.dart';
import 'package:hertz_frequency/core/localization/app_translations.dart';
import 'package:hertz_frequency/core/services/qonversion_service.dart';
import 'package:hertz_frequency/features/subscription/models/paywall_catalog.dart';
import 'package:hertz_frequency/features/subscription/views/qonversion_paywall_screen.dart';
import '../test/support/paywall_products.dart';

class _Preview extends QonversionService {
  _Preview(this.trial);
  final bool trial;
  @override
  Future<void> refreshPresentationPolicy() async {}
  @override
  Future<PaywallCatalog> loadPaywallCatalog() async => PaywallCatalog(
    {
      'weekly_premium': paywallProduct('weekly_premium'),
      'year_premium': paywallProduct('year_premium', trial: true),
    },
    {
      'year_premium': QEligibility(
        trial ? QEligibilityStatus.eligible : QEligibilityStatus.ineligible,
      ),
    },
  );
}

void main() {
  for (final trial in [true, false]) {
    testWidgets('capture compact Russian paywall, fixture trial=$trial', (
      tester,
    ) async {
      Get.testMode = true;
      // Test-only capture harness; tool/ is outside analyzer's test/ exemption.
      // ignore: invalid_use_of_visible_for_testing_member
      SharedPreferences.setMockInitialValues({
        'preferred_sound_id': 'gentle_meadow',
      });
      addTearDown(Get.reset);
      final font = File('/System/Library/Fonts/SFNS.ttf');
      await (FontLoader('Roboto')..addFont(
            Future.value(ByteData.sublistView(font.readAsBytesSync())),
          ))
          .load();
      await (FontLoader(
        'MaterialIcons',
      )..addFont(rootBundle.load('fonts/MaterialIcons-Regular.otf'))).load();
      final key = GlobalKey();
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = const Size(390, 844);
      tester.view.padding = const FakeViewPadding(top: 59, bottom: 34);
      addTearDown(tester.view.resetDevicePixelRatio);
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetPadding);
      Get.put<QonversionService>(_Preview(trial));
      await tester.pumpWidget(
        GetMaterialApp(
          translations: AppTranslations(),
          locale: const Locale('ru', 'RU'),
          builder: (context, child) => RepaintBoundary(key: key, child: child),
          home: const QonversionPaywallScreen(),
        ),
      );
      await tester.pumpAndSettle();
      await tester.runAsync(
        () => precacheImage(
          const AssetImage('assets/woman_headphones.png'),
          tester.element(find.byType(QonversionPaywallScreen)),
        ),
      );
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      final render =
          key.currentContext!.findRenderObject()! as RenderRepaintBoundary;
      await tester.runAsync(() async {
        final image = await render.toImage();
        final bytes = await image.toByteData(format: ui.ImageByteFormat.png);
        final path =
            'design/paywall-fit-2026-12-07/ru-${trial ? "trial" : "standard"}.png';
        await File(path).parent.create(recursive: true);
        await File(path).writeAsBytes(bytes!.buffer.asUint8List());
        image.dispose();
      });
      await tester.pumpWidget(const SizedBox());
    });
  }
}
