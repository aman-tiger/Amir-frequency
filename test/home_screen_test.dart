import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:get/get.dart';
import 'package:hertz_frequency/core/localization/app_translations.dart';
import 'package:hertz_frequency/core/models/track_model.dart';
import 'package:hertz_frequency/core/services/storage_service.dart';
import 'package:hertz_frequency/features/home/controllers/home_controller.dart';
import 'package:hertz_frequency/features/home/views/home_screen.dart';

class _LibraryController extends HomeController {
  Track? tapped;

  @override
  void onTrackTap(Track track) => tapped = track;
}

void main() {
  setUp(() => Get.testMode = true);
  tearDown(() async => Get.reset());

  Future<_LibraryController> showLibrary(
    WidgetTester tester, {
    Locale locale = const Locale('en', 'US'),
    double textScale = 1,
    Size size = const Size(375, 812),
  }) async {
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    // No init(): this in-memory storage never calls SharedPreferences/Firebase.
    Get.put<StorageService>(StorageService()..hasPurchased.value = true);
    final controller = _LibraryController();
    Get.put<HomeController>(controller);
    await tester.pumpWidget(
      GetMaterialApp(
        translations: AppTranslations(),
        locale: locale,
        fallbackLocale: const Locale('en', 'US'),
        theme: ThemeData.dark(),
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(
            context,
          ).copyWith(textScaler: TextScaler.linear(textScale)),
          child: child!,
        ),
        home: const HomeScreen(),
      ),
    );
    await tester.pumpAndSettle();
    return controller;
  }

  testWidgets(
    'library filters categories and delegates the exact selected track',
    (tester) async {
      final controller = await showLibrary(tester);
      await tester.tap(find.widgetWithText(ChoiceChip, 'Deep Rest'));
      await tester.pumpAndSettle();
      expect(controller.displayedTracks, hasLength(7));
      expect(controller.selectedCategory.value?.id, 'deep_rest');
      await tester.tap(
        find.byKey(const ValueKey('library-track-velvet_night')),
      );
      expect(controller.tapped?.id, 'velvet_night');
      await tester.tap(find.widgetWithText(ChoiceChip, 'All'));
      await tester.pumpAndSettle();
      expect(controller.displayedTracks, hasLength(42));
      expect(find.text('Unlock All Sounds'), findsNothing);
    },
  );

  testWidgets('changing locale preserves the selected category and track IDs', (
    tester,
  ) async {
    final controller = await showLibrary(tester);
    await tester.tap(find.widgetWithText(ChoiceChip, 'Deep Rest'));
    await tester.pumpAndSettle();
    final ids = controller.displayedTracks.map((track) => track.id).toList();

    // Reassembly awaits endOfFrame; pump that frame before awaiting its future.
    final localeChange = Get.updateLocale(const Locale('de', 'DE'));
    await tester.pump();
    await tester.pumpAndSettle();
    await localeChange;
    await tester.pumpAndSettle();
    final german = AppTranslations().keys['de_DE']!;
    expect(find.text(german['sounds']!), findsOneWidget);
    expect(controller.selectedCategory.value?.id, 'deep_rest');
    expect(controller.displayedTracks.map((track) => track.id).toList(), ids);
    await tester.tap(find.widgetWithText(ChoiceChip, german['all']!));
    await tester.pumpAndSettle();
    expect(controller.displayedTracks, hasLength(42));
    expect(tester.takeException(), isNull);
  });

  testWidgets('inactive access shows options without promising a free trial', (
    tester,
  ) async {
    await showLibrary(tester);
    Get.find<StorageService>().hasPurchased.value = false;
    await tester.pumpAndSettle();
    expect(find.text('Unlock All Sounds'), findsOneWidget);
    expect(find.text('Try Free'), findsNothing);
  });

  for (final locale in SupportedLanguages.languages) {
    testWidgets(
      'compact large-text library has no layout errors: ${locale.code}_${locale.countryCode}',
      (tester) async {
        await showLibrary(
          tester,
          locale: Locale(locale.code, locale.countryCode),
          textScale: 2,
          size: const Size(320, 640),
        );
        expect(tester.takeException(), isNull);
        await tester.drag(find.byType(CustomScrollView), const Offset(0, -500));
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
      },
    );
  }
}
