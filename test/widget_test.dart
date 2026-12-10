import 'package:flutter/material.dart';
import 'dart:convert';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:get/get.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:hertz_frequency/features/onboarding/controllers/onboarding_controller.dart';
import 'package:hertz_frequency/features/onboarding/views/onboarding_screen.dart';
import 'package:hertz_frequency/features/onboarding/onboarding_copy.dart';
import 'package:hertz_frequency/features/subscription/views/locked_screen.dart';
import 'package:hertz_frequency/core/localization/app_translations.dart';
import 'package:hertz_frequency/core/services/storage_service.dart';
import 'support/real_ui_font.dart';

void main() {
  setUpAll(loadRealUiFont);
  setUp(() {
    Get.testMode = true;
    SharedPreferences.setMockInitialValues({});
  });
  tearDown(Get.reset);
  Future<void> open(
    WidgetTester tester, {
    String locale = 'en_US',
    double scale = 1,
    Widget child = const OnboardingScreen(),
  }) async {
    tester.view.physicalSize = const Size(320, 568);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final parts = locale.split('_');
    await tester.pumpWidget(
      GetMaterialApp(
        locale: Locale(parts[0], parts[1]),
        fallbackLocale: const Locale('en', 'US'),
        translations: AppTranslations(),
        home: child,
        getPages: [
          GetPage(
            name: '/paywall',
            page: () => const Scaffold(body: Text('PAYWALL DESTINATION')),
          ),
        ],
        builder: (context, widget) => MediaQuery(
          data: MediaQuery.of(
            context,
          ).copyWith(textScaler: TextScaler.linear(scale)),
          child: widget!,
        ),
      ),
    );
    await tester.pump();
  }

  testWidgets('goal required; Continue branches and Back keeps the selection', (
    tester,
  ) async {
    await open(tester);
    expect(
      tester.widget<ElevatedButton>(find.byType(ElevatedButton)).onPressed,
      isNull,
    );
    await tester.ensureVisible(find.text('Focus on a task'));
    await tester.tap(find.text('Focus on a task'));
    await tester.pump();
    await tester.tap(find.text('Continue'));
    await tester.pump();
    expect(find.text('What tends to interrupt your focus?'), findsOneWidget);
    await tester.tap(find.text('Background noise'));
    await tester.pump();
    await tester.tap(find.byTooltip('Back'));
    await tester.pump();
    expect(Get.find<OnboardingController>().flow.primaryGoal, 'focus');
    expect(tester.takeException(), isNull);
    await Get.delete<OnboardingController>(force: true);
    await tester.pumpWidget(const SizedBox());
  });
  testWidgets(
    'last remaining question saves answers and opens paywall directly',
    (tester) async {
      final storage = await StorageService(enableCloudSync: false).init();
      Get.put(storage);
      await open(tester);
      final c = Get.find<OnboardingController>();
      c.select('speaker-check');
      while (c.flow.index < c.flow.steps.length - 1) {
        if (!c.flow.canContinue) c.select(c.flow.options.first);
        await c.next();
      }
      await tester.pump();
      expect(c.flow.step, 'duration');
      expect(
        tester.widget<ElevatedButton>(find.byType(ElevatedButton)).onPressed,
        isNull,
      );
      c.select('water-30');
      await tester.pump();
      await tester.tap(find.text('ob_access'.tr));
      await tester.pumpAndSettle();
      expect(find.text('PAYWALL DESTINATION'), findsOneWidget);
      final prefs = await SharedPreferences.getInstance();
      expect(prefs.getString('preferred_duration'), 'water-30');
      expect(prefs.getString('primary_goal'), 'speaker-check');
      expect(prefs.getString('onboarding_draft_v2'), isNull);
      expect(tester.takeException(), isNull);
      await Get.delete<OnboardingController>(force: true);
      await tester.pumpWidget(const SizedBox());
    },
  );
  testWidgets(
    'saved validated onboarding draft resumes without replaying questions',
    (tester) async {
      SharedPreferences.setMockInitialValues({
        'onboarding_draft_v2': jsonEncode({
          'version': 2,
          'goal': 'focus',
          'answers': {
            'context': 'background-noise',
            'experience': 'new-to-sound',
          },
          'step': 'explanation',
        }),
      });
      await open(tester);
      await tester.pumpAndSettle();
      final controller = Get.find<OnboardingController>();
      expect(controller.flow.step, 'frequency');
      expect(controller.flow.answers['experience'], 'new-to-sound');
      expect(find.byType(SoundIllustration), findsNothing);
      expect(find.text('Your sound. Your controls.'), findsNothing);
      expect(find.text('ob_frequency'.tr), findsOneWidget);
      await Get.delete<OnboardingController>(force: true);
      await tester.pumpWidget(const SizedBox());
    },
  );
  testWidgets('iOS first launch and onboarding never request a rating', (
    tester,
  ) async {
    debugDefaultTargetPlatformOverride = TargetPlatform.iOS;
    addTearDown(() => debugDefaultTargetPlatformOverride = null);
    final calls = <String>[];
    final messenger =
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
    messenger.setMockMethodCallHandler(
      const MethodChannel('app_tracking_transparency'),
      (call) async {
        calls.add('ATT');
        return 2;
      },
    );
    messenger.setMockMethodCallHandler(
      const MethodChannel('dev.britannio.in_app_review'),
      (call) async {
        calls.add(call.method);
        return call.method == 'isAvailable' ? true : null;
      },
    );
    addTearDown(() {
      messenger.setMockMethodCallHandler(
        const MethodChannel('app_tracking_transparency'),
        null,
      );
      messenger.setMockMethodCallHandler(
        const MethodChannel('dev.britannio.in_app_review'),
        null,
      );
    });
    Get.put(await StorageService(enableCloudSync: false).init());
    await open(tester);
    final c = Get.find<OnboardingController>();
    await tester.pump(const Duration(seconds: 2));
    expect(calls, ['ATT'], reason: 'No rating on first launch');
    c.select('focus');
    await c.next();
    c.select('background-noise');
    await c.next();
    while (c.flow.index < c.flow.steps.length - 1) {
      await tester.pump(const Duration(seconds: 2));
      expect(calls, ['ATT'], reason: 'No rating on ${c.flow.step}');
      if (!c.flow.canContinue) c.select(c.flow.options.first);
      await c.next();
    }
    await tester.pump(const Duration(seconds: 2));
    expect(calls, ['ATT'], reason: 'No rating on the last step');
    if (!c.flow.canContinue) c.select(c.flow.options.first);
    await c.next();
    await tester.pumpAndSettle();
    expect(find.text('PAYWALL DESTINATION'), findsOneWidget);
    expect(calls, ['ATT'], reason: 'No rating when onboarding ends');
    debugDefaultTargetPlatformOverride = null;
    await Get.delete<OnboardingController>(force: true);
    await tester.pumpWidget(const SizedBox());
  });
  for (final locale in OnboardingCopy.locales.keys) {
    testWidgets(
      '$locale: every onboarding step fits small phone at 200% text',
      (tester) async {
        await open(tester, locale: locale, scale: 2);
        final c = Get.find<OnboardingController>();
        for (final goal in [
          'wind-down',
          'focus',
          'frequencies',
          'speaker-check',
        ]) {
          while (c.flow.index > 0) {
            c.back();
          }
          for (final old in c.flow.selectedGoals.toList()) {
            c.select(old);
          }
          c.select(goal);
          while (true) {
            await tester.pump();
            expect(
              tester.takeException(),
              isNull,
              reason: '$locale $goal ${c.flow.step}',
            );
            // CTA remains in the safe area; content itself can scroll.
            final rect = tester.getRect(find.byType(ElevatedButton));
            expect(rect.bottom, lessThanOrEqualTo(568));
            if (c.flow.index == c.flow.steps.length - 1) {
              expect(find.text('ob_access'.tr), findsOneWidget);
              break;
            }
            if (!c.flow.canContinue) c.select(c.flow.options.first);
            await c.next();
          }
        }
        await Get.delete<OnboardingController>(force: true);
        await tester.pumpWidget(const SizedBox());
      },
    );
    testWidgets('$locale: locked screen fits and has no playback control', (
      tester,
    ) async {
      await open(tester, locale: locale, scale: 2, child: const LockedScreen());
      expect(find.byIcon(Icons.play_arrow), findsNothing);
      expect(
        find.text(OnboardingCopy.locales[locale]!['access_restore']!),
        findsOneWidget,
      );
      expect(tester.takeException(), isNull);
      await Get.delete<OnboardingController>(force: true);
      await tester.pumpWidget(const SizedBox());
    });
  }
  test('all supported locales have every new string and placeholders', () {
    for (final language in SupportedLanguages.languages) {
      final locale = '${language.code}_${language.countryCode}';
      final copy = OnboardingCopy.locales[locale]!;
      expect(
        copy.keys.toSet(),
        OnboardingCopy.locales['en_US']!.keys.toSet(),
        reason: locale,
      );
      expect(copy.values.every((s) => s.trim().isNotEmpty), isTrue);
      expect(copy['ob_progress'], contains('@current'));
      expect(copy['ob_progress'], contains('@total'));
    }
  });
}
