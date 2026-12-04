// Local artifact generator: flutter test --no-pub tool/capture_ui_test.dart
import 'dart:io';
import 'dart:ui' as ui;
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:get/get.dart';
import 'package:hertz_frequency/core/localization/app_translations.dart';
import 'package:hertz_frequency/features/onboarding/controllers/onboarding_controller.dart';
import 'package:hertz_frequency/features/onboarding/views/onboarding_screen.dart';
import 'package:hertz_frequency/features/subscription/views/locked_screen.dart';

void main() {
  testWidgets('capture review artifacts', (tester) async {
    Get.testMode = true;
    final fontFile = File('/System/Library/Fonts/Supplemental/Arial.ttf');
    if (fontFile.existsSync()) {
      final loader = FontLoader('ReviewFont')
        ..addFont(
          Future.value(ByteData.sublistView(fontFile.readAsBytesSync())),
        );
      await loader.load();
    }
    final icons = FontLoader('MaterialIcons')
      ..addFont(rootBundle.load('fonts/MaterialIcons-Regular.otf'));
    await icons.load();
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    final captureKey = GlobalKey();
    Future<void> capture(String name) async {
      await tester.pump();
      final boundary =
          captureKey.currentContext!.findRenderObject()
              as RenderRepaintBoundary;
      await tester.runAsync(() async {
        final shot = await boundary.toImage();
        final data = await shot.toByteData(format: ui.ImageByteFormat.png);
        await File(
          'design/flutter/$name.png',
        ).writeAsBytes(data!.buffer.asUint8List());
        shot.dispose();
      });
    }

    await tester.pumpWidget(
      GetMaterialApp(
        translations: AppTranslations(),
        locale: const Locale('en', 'US'),
        theme: ThemeData.dark().copyWith(
          textTheme: ThemeData.dark().textTheme.apply(fontFamily: 'ReviewFont'),
        ),
        home: RepaintBoundary(key: captureKey, child: const OnboardingScreen()),
      ),
    );
    await tester.pump();
    await capture('goals-en');
    final c = Get.find<OnboardingController>();
    c.select('wind-down');
    await c.next();
    c.select('bedtime');
    await c.next();
    c.select('most-days');
    await c.next();
    await capture('reflection-en');
    await c.next();
    c.select('before-bed');
    await c.next();
    await capture('sound-en');
    final localeChange = Get.updateLocale(const Locale('ru', 'RU'));
    await tester.pump();
    await localeChange;
    await capture('sound-ru');
    await Get.delete<OnboardingController>(force: true);
    await tester.pumpWidget(const SizedBox());
    Get.reset();
    await tester.pumpWidget(
      GetMaterialApp(
        locale: const Locale('en', 'US'),
        translations: AppTranslations(),
        theme: ThemeData.dark(),
        home: RepaintBoundary(key: captureKey, child: const LockedScreen()),
      ),
    );
    await tester.pump();
    await capture('locked-en');
    await tester.pumpWidget(const SizedBox());
    Get.reset();
    tester.view.resetPhysicalSize();
    tester.view.resetDevicePixelRatio();
  });
}
