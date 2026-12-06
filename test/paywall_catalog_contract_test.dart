import 'package:flutter_test/flutter_test.dart';
import 'package:qonversion_flutter/qonversion_flutter.dart';
import 'package:hertz_frequency/features/subscription/models/paywall_catalog.dart';
import 'support/paywall_products.dart';

void main() {
  test(
    'iOS native JSON Trial is a valid subscription, not a store/network failure',
    () {
      final yearly = QProduct.fromJson(
        paywallProductJson('year_premium', trial: true),
      );
      expect(yearly.type, QProductType.trial);
      expect(yearly.skProduct, isNotNull);
      expect(yearly.skProduct!.introductoryPrice, isNotNull);
      expect(yearly.price, 22990);
      expect(yearly.currencyCode, 'KZT');
      final catalog = PaywallCatalog(
        {
          'weekly_premium': paywallProduct('weekly_premium'),
          'year_premium': yearly,
        },
        {'year_premium': const QEligibility(QEligibilityStatus.eligible)},
      );
      expect(
        catalog.products.map((p) => p.qonversionId),
        PaywallCatalog.productIds,
      );
      expect(catalog.hasVerifiedTrial(yearly), isTrue);
    },
  );

  for (final type in ['Subscription', 'Trial', 'Intro']) {
    test(
      'Google Play $type JSON decodes through the real SDK and keeps store price',
      () {
        final yearly = QProduct.fromJson(
          androidPaywallProductJson('year_premium', type),
        );
        final catalog = PaywallCatalog(
          {
            'weekly_premium': QProduct.fromJson(
              androidPaywallProductJson('weekly_premium', 'Subscription'),
            ),
            'year_premium': yearly,
          },
          {'year_premium': const QEligibility(QEligibilityStatus.eligible)},
        );
        expect(yearly.storeDetails, isNotNull);
        expect(yearly.skProduct, isNull);
        expect(yearly.price, 22990);
        expect(yearly.currencyCode, 'KZT');
        expect(catalog.hasVerifiedTrial(yearly), type == 'Trial');
      },
    );
  }

  for (final eligibility in [
    QEligibilityStatus.unknown,
    QEligibilityStatus.ineligible,
    QEligibilityStatus.nonIntroOrTrialProduct,
  ]) {
    test(
      'a Trial product does not imply the user is eligible: $eligibility',
      () {
        final yearly = paywallProduct('year_premium', trial: true);
        final catalog = PaywallCatalog(
          {
            'weekly_premium': paywallProduct('weekly_premium'),
            'year_premium': yearly,
          },
          {'year_premium': QEligibility(eligibility)},
        );
        expect(catalog.products, hasLength(2));
        expect(catalog.hasVerifiedTrial(yearly), isFalse);
      },
    );
  }

  test(
    'missing products, store data, unsupported types and periods stay rejected with safe codes',
    () {
      expect(
        () => PaywallCatalog({}, {}),
        throwsA(
          isA<PaywallCatalogError>().having(
            (e) => e.supportCode,
            'code',
            'P01',
          ),
        ),
      );
      for (final mutation in [
        ('type', 'InApp', 'P02'),
        ('type', 'Unknown', 'P02'),
        (
          'subscriptionPeriod',
          {'unitCount': 1, 'unit': 'Month', 'iso': 'P1M'},
          'P03',
        ),
        ('skProduct', null, 'P04'),
        ('prettyPrice', null, 'P04'),
      ]) {
        final json = paywallProductJson('year_premium', trial: true);
        json[mutation.$1] = mutation.$2;
        expect(
          () => PaywallCatalog({
            'weekly_premium': paywallProduct('weekly_premium'),
            'year_premium': QProduct.fromJson(json),
          }, {}),
          throwsA(
            isA<PaywallCatalogError>().having(
              (e) => e.supportCode,
              'code',
              mutation.$3,
            ),
          ),
        );
      }
    },
  );

  test(
    'equivalent 7-day / 12-month store periods are not confused with a changed plan',
    () {
      final weekly = paywallProductJson('weekly_premium');
      weekly['subscriptionPeriod'] = {
        'unitCount': 7,
        'unit': 'Day',
        'iso': 'P7D',
      };
      final yearly = paywallProductJson('year_premium');
      yearly['subscriptionPeriod'] = {
        'unitCount': 12,
        'unit': 'Month',
        'iso': 'P12M',
      };
      expect(
        PaywallCatalog({
          'weekly_premium': QProduct.fromJson(weekly),
          'year_premium': QProduct.fromJson(yearly),
        }, {}).products,
        hasLength(2),
      );
    },
  );
}
