// Artifact generator, not native playback QA:
// flutter test --no-pub tool/capture_studio_test.dart
import 'dart:io';
import 'dart:ui' as ui;
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:get/get.dart';
import 'package:package_info_plus/package_info_plus.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:hertz_frequency/core/localization/app_translations.dart';
import 'package:hertz_frequency/core/services/audio_service.dart';
import 'package:hertz_frequency/core/services/qonversion_service.dart';
import 'package:hertz_frequency/core/services/storage_service.dart';
import 'package:hertz_frequency/features/home/views/main_shell.dart';
import 'package:hertz_frequency/features/home/widgets/studio.dart';
import '../test/support/fake_audio_player.dart';

class _PreviewAccess extends QonversionService {
  _PreviewAccess() {
    accessActive.value = true;
  }
  @override
  bool get hasAccess => accessActive.value;
}

void main() {
  testWidgets('capture actual post-paywall Flutter screens', (tester) async {
    Get.testMode = true;
    // Executed exclusively by flutter test; analyzer doesn't classify tool/ as tests.
    // ignore: invalid_use_of_visible_for_testing_member
    SharedPreferences.setMockInitialValues({});
    // ignore: invalid_use_of_visible_for_testing_member
    PackageInfo.setMockInitialValues(
      appName: 'Hertz',
      packageName: 'preview',
      version: '1.0.0',
      buildNumber: '107',
      buildSignature: '',
    );
    final font = File('/System/Library/Fonts/Supplemental/Arial.ttf');
    if (font.existsSync()) {
      await (FontLoader('Roboto')..addFont(
            Future.value(ByteData.sublistView(font.readAsBytesSync())),
          ))
          .load();
    }
    await (FontLoader(
      'MaterialIcons',
    )..addFont(rootBundle.load('fonts/MaterialIcons-Regular.otf'))).load();
    Get.put<QonversionService>(_PreviewAccess());
    final storage = await StorageService(enableCloudSync: false).init();
    storage.hasPurchased.value = true;
    await storage.addFavorite(3.5, 'Velvet Night', trackId: 'velvet_night');
    await storage.addFavorite(18, 'Laser Focus', trackId: 'laser_focus');
    Get.put<StorageService>(storage);
    Get.put<AudioService>(
      AudioService(
        player: FakeAudioPlayer(),
        accessCheck: () => true,
        configureSession: () async {},
      ),
    );
    final boundary = GlobalKey();
    final scale = ValueNotifier<double>(1);
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    addTearDown(scale.dispose);
    addTearDown(Get.reset);
    await tester.pumpWidget(
      GetMaterialApp(
        theme: Studio.theme,
        translations: AppTranslations(),
        locale: const Locale('en', 'US'),
        supportedLocales: SupportedLanguages.languages
            .map((l) => Locale(l.code, l.countryCode))
            .toList(),
        localizationsDelegates: GlobalMaterialLocalizations.delegates,
        builder: (context, child) => ValueListenableBuilder<double>(
          valueListenable: scale,
          builder: (context, value, _) => MediaQuery(
            data: MediaQuery.of(
              context,
            ).copyWith(textScaler: TextScaler.linear(value)),
            child: RepaintBoundary(key: boundary, child: child!),
          ),
        ),
        home: const MainShell(),
      ),
    );
    await tester.pumpAndSettle();
    Directory('design/post-paywall').createSync(recursive: true);
    final shell = Get.find<MainShellController>();
    for (final size in [1, 2]) {
      if (size == 2) {
        tester.view.physicalSize = const Size(320, 568);
        scale.value = 2;
      }
      for (var index = 0; index < 5; index++) {
        shell.changeTab(index);
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
        final render =
            boundary.currentContext!.findRenderObject()!
                as RenderRepaintBoundary;
        await tester.runAsync(() async {
          final image = await render.toImage();
          final bytes = await image.toByteData(format: ui.ImageByteFormat.png);
          await File(
            'design/post-paywall/tab-$index-scale-$size.png',
          ).writeAsBytes(bytes!.buffer.asUint8List());
          image.dispose();
        });
      }
    }
    await tester.pumpWidget(const SizedBox.shrink());
  });
}
