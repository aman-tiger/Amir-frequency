import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:get/get.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:qonversion_flutter/qonversion_flutter.dart';
import 'package:hertz_frequency/core/localization/app_translations.dart';
import 'package:hertz_frequency/core/services/qonversion_service.dart';
import 'package:hertz_frequency/core/services/analytics_service.dart';
import 'package:hertz_frequency/core/services/storage_service.dart';
import 'package:hertz_frequency/features/subscription/models/paywall_catalog.dart';
import 'package:hertz_frequency/features/subscription/paywall_copy.dart';
import 'package:hertz_frequency/features/subscription/views/paywall_screen.dart';
import 'package:hertz_frequency/features/subscription/views/qonversion_paywall_screen.dart';
import 'support/paywall_products.dart';
import 'support/real_ui_font.dart';

class _BrokenAnalytics extends AnalyticsService {
  @override
  void logEvent(String name, {Map<String, dynamic>? parameters}) {
    throw StateError('analytics unavailable');
  }
}

class _Service extends QonversionService {
  bool closeVisible = true;
  bool active = false;
  bool restoreActive = false;
  bool eligible = false;
  bool fails = false;
  bool devicePrices = false;
  Object? loadError;
  int purchases = 0;
  String? purchasedId;
  Completer<QPurchaseResult?>? transaction;
  QPurchaseResultStatus result = QPurchaseResultStatus.userCanceled;
  @override
  bool get hasAccess => active;
  @override
  bool get customPaywallCloseVisible => closeVisible;
  @override
  Future<void> refreshPresentationPolicy() async {}
  @override
  Future<PaywallCatalog> loadPaywallCatalog() async {
    if (loadError != null) throw loadError!;
    if (fails) throw StateError('offline');
    return PaywallCatalog(
      {
        for (final id in PaywallCatalog.productIds)
          id: devicePrices
              ? QProduct.fromJson(
                  paywallProductJson(id, trial: id == 'year_premium')
                    ..['prettyPrice'] = id == 'weekly_premium'
                        ? '3 490,00 ₸'
                        : '22 990,00 ₸',
                )
              : paywallProduct(id, trial: id == 'year_premium'),
      },
      {
        'year_premium': QEligibility(
          eligible
              ? QEligibilityStatus.eligible
              : QEligibilityStatus.ineligible,
        ),
      },
    );
  }

  @override
  Future<QPurchaseResult?> purchaseForPaywall(QProduct product) async {
    purchases++;
    purchasedId = product.qonversionId;
    if (transaction != null) return transaction!.future;
    return QPurchaseResult(
      status: result,
      isFallbackGenerated: false,
      source: QPurchaseResultSource.api,
    );
  }

  @override
  Future<bool> restorePurchases() async {
    active = restoreActive;
    return active;
  }
}

void main() {
  setUpAll(loadRealUiFont);
  test('English benefits match the owner screenshot verbatim', () {
    expect(
      [for (var i = 0; i < 5; i++) PaywallCopy.keys['en_US']!['pw_benefit_$i']],
      [
        "What's included",
        'Access all premium frequencies',
        'Enhanced mental wellness waves',
        'Better sleep and focus',
        'Ad-free experience',
      ],
    );
  });
  setUp(() {
    Get.testMode = true;
    SharedPreferences.setMockInitialValues({});
  });
  tearDown(Get.reset);

  Future<void> open(
    WidgetTester tester,
    _Service service, {
    Locale locale = const Locale('en', 'US'),
    double scale = 1,
  }) async {
    Get.put<QonversionService>(service);
    await tester.pumpWidget(
      GetMaterialApp(
        translations: AppTranslations(),
        locale: locale,
        fallbackLocale: const Locale('en', 'US'),
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(
            context,
          ).copyWith(textScaler: TextScaler.linear(scale)),
          child: child!,
        ),
        initialRoute: '/paywall',
        getPages: [
          GetPage(name: '/paywall', page: () => const PaywallScreen()),
          GetPage(
            name: '/main',
            page: () => const Scaffold(body: Text('HOME')),
          ),
        ],
      ),
    );
    await tester.pumpAndSettle();
  }

  Future<void> purchase(WidgetTester tester) async {
    final button = find.byKey(const ValueKey('paywall-purchase'));
    await tester.ensureVisible(button);
    await tester.tap(button);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
  }

  test(
    'catalog fixes product order/default and computes yearly equivalent',
    () {
      final catalog = PaywallCatalog({
        'year_premium': paywallProduct('year_premium', trial: true),
        'monthly_premium': paywallProduct('monthly_premium'),
        'weekly_premium': paywallProduct('weekly_premium'),
      }, {});
      expect(
        catalog.products.map((p) => p.qonversionId),
        PaywallCatalog.productIds,
      );
      expect(catalog.hasVerifiedTrial(catalog.products.last), isFalse);
      expect(
        catalog.monthlyEquivalent(catalog.products.last, 'en_US'),
        contains('1,915.83'),
      );
      expect(
        catalog.monthlyEquivalent(catalog.products.first, 'en_US'),
        isNull,
      );
      expect(() => PaywallCatalog({}, {}), throwsStateError);
      final invalid = paywallProduct('year_premium')..price = double.nan;
      expect(
        () => PaywallCatalog({
          'weekly_premium': paywallProduct('weekly_premium'),
          'year_premium': invalid,
        }, {}),
        throwsStateError,
      );
    },
  );

  testWidgets(
    'default uses custom Qonversion UI with no unconditional free-payment claim',
    (tester) async {
      final service = _Service();
      await open(tester, service);
      expect(find.byType(QonversionPaywallScreen), findsOneWidget);
      expect(find.textContaining('No Payment Now'), findsNothing);
      expect(find.textContaining('free trial'), findsNothing);
      expect(find.text('₸22,990/year'), findsOneWidget);
      expect(find.textContaining('Billed yearly'), findsOneWidget);
      await purchase(tester);
      expect(service.purchasedId, 'year_premium');
      expect(Get.currentRoute, '/paywall');
      expect(service.hasAccess, isFalse);
    },
  );

  testWidgets(
    'eligible trial uses actual period; switching weekly removes trial CTA',
    (tester) async {
      await open(tester, _Service()..eligible = true);
      expect(find.text('Start Free Trial'), findsOneWidget);
      expect(find.text('3 days free'), findsOneWidget);
      expect(
        find.byKey(const ValueKey('paywall-no-payment-now')),
        findsOneWidget,
      );
      expect(
        find.byKey(const ValueKey('trial-badge-year_premium')),
        findsOneWidget,
      );
      await tester.ensureVisible(
        find.byKey(const ValueKey('plan-weekly_premium')),
      );
      await tester.tap(find.byKey(const ValueKey('plan-weekly_premium')));
      await tester.pump();
      expect(find.text('Start Free Trial'), findsNothing);
      expect(find.text('Upgrade Now'), findsOneWidget);
      expect(
        find.byKey(const ValueKey('paywall-no-payment-now')),
        findsNothing,
      );
    },
  );

  for (final visible in [true, false]) {
    testWidgets('remote Close=$visible controls X and system Back together', (
      tester,
    ) async {
      final service = _Service()..closeVisible = visible;
      await open(tester, service);
      expect(
        find.byKey(const ValueKey('paywall-close')),
        visible ? findsOneWidget : findsNothing,
      );
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      expect(Get.currentRoute, visible ? '/main' : '/paywall');
      expect(service.hasAccess, isFalse);
    });
  }

  testWidgets(
    'analytics failure cannot break paywall rendering or Close to Home',
    (tester) async {
      Get.put<AnalyticsService>(_BrokenAnalytics());
      await open(tester, _Service());
      expect(find.byKey(const ValueKey('paywall-purchase')), findsOneWidget);
      await tester.tap(find.byKey(const ValueKey('paywall-close')));
      await tester.pumpAndSettle();
      expect(Get.currentRoute, '/main');
      expect(tester.takeException(), isNull);
    },
  );
  testWidgets('X opens Home without refreshing or unlocking access', (
    tester,
  ) async {
    final service = _Service();
    await open(tester, service);
    await tester.tap(find.byKey(const ValueKey('paywall-close')));
    await tester.pumpAndSettle();
    expect(find.text('HOME'), findsOneWidget);
    expect(Get.arguments, {'browseOnly': true});
    expect(service.hasAccess, isFalse);
  });

  for (final status in QPurchaseResultStatus.values) {
    testWidgets('$status alone cannot authorize audio or navigate to Home', (
      tester,
    ) async {
      final service = _Service()..result = status;
      await open(tester, service);
      await purchase(tester);
      expect(Get.currentRoute, '/paywall');
      expect(service.hasAccess, isFalse);
      if (status == QPurchaseResultStatus.pending) {
        expect(find.text('pw_pending'.tr), findsOneWidget);
      }
    });
  }

  testWidgets('confirmed purchase routes once; double tap cannot buy twice', (
    tester,
  ) async {
    final service = _Service()..transaction = Completer<QPurchaseResult?>();
    await open(tester, service);
    await purchase(tester);
    await purchase(tester);
    expect(service.purchases, 1);
    service.active = true;
    service.transaction!.complete(
      const QPurchaseResult(
        status: QPurchaseResultStatus.success,
        isFallbackGenerated: false,
        source: QPurchaseResultSource.api,
      ),
    );
    await tester.pumpAndSettle();
    expect(Get.currentRoute, '/main');
  });

  testWidgets(
    'load failure restores a usable Close even for hard paywall config',
    (tester) async {
      await open(
        tester,
        _Service()
          ..closeVisible = false
          ..fails = true,
      );
      expect(find.text('Retry'), findsOneWidget);
      expect(find.byKey(const ValueKey('paywall-close')), findsOneWidget);
      expect(find.byKey(const ValueKey('paywall-purchase')), findsNothing);
    },
  );

  testWidgets(
    'restore without active access stays; verified restore opens Home',
    (tester) async {
      final service = _Service();
      await open(tester, service);
      final restore = find.byKey(const ValueKey('paywall-restore'));
      await tester.ensureVisible(restore);
      await tester.tap(restore);
      await tester.pumpAndSettle();
      expect(Get.currentRoute, '/paywall');
      service.restoreActive = true;
      await tester.ensureVisible(restore);
      await tester.tap(restore);
      await tester.pumpAndSettle();
      expect(Get.currentRoute, '/main');
    },
  );

  for (final language in SupportedLanguages.languages) {
    for (final eligible in [true, false]) {
      testWidgets(
        'checkout fully visible without scrolling ${language.code}_${language.countryCode}, trial=$eligible',
        (tester) async {
          tester.view.devicePixelRatio = 1;
          tester.view.physicalSize = const Size(390, 844);
          addTearDown(tester.view.resetPhysicalSize);
          addTearDown(tester.view.resetDevicePixelRatio);
          SharedPreferences.setMockInitialValues({
            'preferred_sound_id': 'gentle_meadow',
          });
          await open(
            tester,
            _Service()
              ..eligible = eligible
              ..devicePrices = true,
            locale: Locale(language.code, language.countryCode),
          );
          for (final size in [
            const Size(320, 568),
            const Size(375, 667),
            const Size(390, 844),
            const Size(430, 932),
          ]) {
            tester.view.physicalSize = size;
            tester.view.padding = FakeViewPadding(
              top: size.height >= 800 ? 59 : 20,
              bottom: size.height >= 800 ? 34 : 0,
            );
            addTearDown(tester.view.resetPadding);
            await tester.pumpAndSettle();
            for (final id in [
              'plan-weekly_premium',
              'plan-year_premium',
              'paywall-purchase',
              'paywall-renewal',
              'paywall-restore',
              'paywall-terms',
              'paywall-privacy',
            ]) {
              final finder = find.byKey(ValueKey(id));
              expect(finder, findsOneWidget);
              final rect = tester.getRect(finder);
              expect(
                rect.top,
                greaterThanOrEqualTo(20),
                reason: '$id at $size ${Get.locale}',
              );
              expect(
                rect.bottom,
                lessThanOrEqualTo(size.height - (size.height >= 800 ? 34 : 0)),
                reason: '$id at $size ${Get.locale}',
              );
              expect(rect.left, greaterThanOrEqualTo(0));
              expect(rect.right, lessThanOrEqualTo(size.width));
            }
            expect(find.text('track_gentle_meadow'.tr), findsNothing);
            for (final id in ['weekly_premium', 'year_premium']) {
              final price = find.byKey(ValueKey('plan-price-$id'));
              final paragraph = tester.renderObject<RenderParagraph>(price);
              final painter = TextPainter(
                text: paragraph.text,
                textDirection: paragraph.textDirection,
                textScaler: paragraph.textScaler,
              )..layout(maxWidth: paragraph.size.width);
              expect(
                painter.computeLineMetrics(),
                hasLength(1),
                reason: 'Store price must not split at $size ${Get.locale}',
              );
              painter.dispose();
              expect(paragraph.didExceedMaxLines, isFalse);
            }
            expect(
              find.byKey(const ValueKey('paywall-accessible-scroll')),
              findsNothing,
            );
            final intro = tester.state<ScrollableState>(
              find.descendant(
                of: find.byKey(const ValueKey('paywall-intro-scroll')),
                matching: find.byType(Scrollable),
              ),
            );
            if (size.height >= 800) {
              expect(
                intro.position.maxScrollExtent,
                lessThanOrEqualTo(1),
                reason:
                    'All copy should fit a full-size phone without scrolling',
              );
              final gap =
                  tester
                      .getRect(
                        find.byKey(const ValueKey('plan-weekly_premium')),
                      )
                      .top -
                  tester
                      .getRect(find.byKey(const ValueKey('paywall-benefit-4')))
                      .bottom;
              expect(gap, inInclusiveRange(8, 20));
            }
            expect(tester.takeException(), isNull);
          }
        },
      );
    }
    for (final eligible in [true, false]) {
      testWidgets(
        'benefits and honest trial badge ${language.code}_${language.countryCode}, eligible=$eligible',
        (tester) async {
          tester.view.physicalSize = const Size(320, 568);
          tester.view.devicePixelRatio = 1;
          addTearDown(tester.view.resetPhysicalSize);
          addTearDown(tester.view.resetDevicePixelRatio);
          await open(
            tester,
            _Service()..eligible = eligible,
            locale: Locale(language.code, language.countryCode),
            scale: 2,
          );
          expect(find.byKey(const ValueKey('paywall-hero')), findsOneWidget);
          final hero = tester.widget<Image>(
            find.descendant(
              of: find.byKey(const ValueKey('paywall-hero')),
              matching: find.byType(Image),
            ),
          );
          expect(
            (hero.image as AssetImage).assetName,
            'assets/woman_headphones.png',
          );
          for (var i = 0; i < 5; i++) {
            expect('pw_benefit_$i'.tr, isNot(startsWith('pw_')));
            expect(find.text('pw_benefit_$i'.tr), findsOneWidget);
          }
          final badge = find.byKey(const ValueKey('trial-badge-year_premium'));
          expect(badge, eligible ? findsOneWidget : findsNothing);
          expect(
            find.text('pw_three_days_free'.tr),
            eligible ? findsOneWidget : findsNothing,
          );
          expect(
            find.byKey(const ValueKey('paywall-no-payment-now')),
            eligible ? findsOneWidget : findsNothing,
          );
          await tester.ensureVisible(
            find.byKey(const ValueKey('paywall-purchase')),
          );
          await tester.pumpAndSettle();
          // Selection stays operable at large text sizes in every locale.
          final weekly = find.byKey(const ValueKey('plan-weekly_premium'));
          await tester.ensureVisible(weekly);
          await tester.tap(weekly);
          await tester.pumpAndSettle();
          expect(
            find.byKey(const ValueKey('paywall-no-payment-now')),
            findsNothing,
          );
          final yearly = find.byKey(const ValueKey('plan-year_premium'));
          await tester.ensureVisible(yearly);
          await tester.tap(yearly);
          await tester.pumpAndSettle();
          expect(
            find.byKey(const ValueKey('paywall-no-payment-now')),
            eligible ? findsOneWidget : findsNothing,
          );
          expect(tester.takeException(), isNull);
          for (final size in [const Size(844, 390), const Size(768, 1024)]) {
            tester.view.physicalSize = size;
            await tester.pumpAndSettle();
            for (final id in [
              'paywall-benefit-4',
              'plan-weekly_premium',
              'plan-year_premium',
              'paywall-purchase',
              'paywall-privacy',
            ]) {
              final target = find.byKey(ValueKey(id));
              await tester.ensureVisible(target);
              await tester.pumpAndSettle();
              final rect = tester.getRect(target);
              expect(rect.left, greaterThanOrEqualTo(0));
              expect(rect.right, lessThanOrEqualTo(size.width));
            }
            expect(tester.takeException(), isNull);
          }
        },
      );
    }
    testWidgets(
      'catalog failure ${language.code}_${language.countryCode} is localized, not blamed on connectivity',
      (tester) async {
        tester.view.physicalSize = const Size(320, 568);
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);
        final service = _Service()
          ..loadError = PaywallCatalogError('missing_store_price');
        final locale = Locale(language.code, language.countryCode);
        await open(tester, service, locale: locale, scale: 2);
        expect(find.text('pw_unavailable'.tr), findsOneWidget);
        expect(
          find.text('pw_support_code'.trParams({'code': 'P04'})),
          findsOneWidget,
        );
        expect(find.text('access_error'.tr), findsNothing);
        expect(find.byKey(const ValueKey('paywall-close')), findsOneWidget);
        expect(find.byKey(const ValueKey('paywall-restore')), findsOneWidget);
        expect(Get.locale, locale);
        service.loadError = null;
        final retry = find.text('access_retry'.tr);
        await tester.ensureVisible(retry);
        await tester.tap(retry);
        await tester.pumpAndSettle();
        expect(
          find.byKey(const ValueKey('plan-weekly_premium')),
          findsOneWidget,
        );
        expect(find.byKey(const ValueKey('plan-year_premium')), findsOneWidget);
        expect(find.text('pw_unavailable'.tr), findsNothing);
        expect(service.hasAccess, isFalse);
        expect(Get.locale, locale);
        expect(tester.takeException(), isNull);
      },
    );
    testWidgets(
      'custom paywall ${language.code}_${language.countryCode} at 200% contains no raw keys',
      (tester) async {
        tester.view.physicalSize = const Size(320, 568);
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);
        await open(
          tester,
          _Service()..eligible = true,
          locale: Locale(language.code, language.countryCode),
          scale: 2,
        );
        expect(tester.takeException(), isNull);
        final rawKey = RegExp(r'^(?:pw_|ob_|access_|premium_)[a-z_-]+$');
        for (final text in tester.widgetList<Text>(find.byType(Text))) {
          expect(rawKey.hasMatch(text.data ?? ''), isFalse, reason: text.data);
        }
        await tester.ensureVisible(
          find.byKey(const ValueKey('paywall-restore')),
        );
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
      },
    );
  }
  testWidgets(
    'fresh Spanish device uses Spanish paywall copy without changing store currency',
    (tester) async {
      tester.binding.platformDispatcher.localesTestValue = [
        const Locale('es', 'ES'),
      ];
      addTearDown(tester.binding.platformDispatcher.clearLocalesTestValue);
      final storage = await StorageService(enableCloudSync: false).init();
      Get.put(storage);
      await open(
        tester,
        _Service()..eligible = true,
        locale: Locale(storage.languageCode.value, storage.countryCode.value),
      );
      expect(Get.locale, const Locale('es', 'ES'));
      expect(find.text('start_free_trial'.tr), findsOneWidget);
      expect(find.text('₸22,990/año'), findsOneWidget);
      expect(find.text('Retry'), findsNothing);
      expect(find.text('Unlock All Sounds'), findsNothing);
    },
  );
}
