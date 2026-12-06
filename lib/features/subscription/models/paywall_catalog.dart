import 'package:intl/intl.dart';
import 'package:qonversion_flutter/qonversion_flutter.dart';

/// Safe diagnostic codes, never raw StoreKit errors or account identifiers.
class PaywallCatalogError extends StateError {
  PaywallCatalogError(this.code) : super('Paywall catalog: $code');
  final String code;
  String get supportCode => switch (code) {
    'missing_products' => 'P01',
    'unsupported_product_type' => 'P02',
    'invalid_subscription_period' => 'P03',
    'missing_store_price' => 'P04',
    _ => 'P00',
  };
}

/// Presentation of the existing offer, never a second product/price authority.
class PaywallCatalog {
  PaywallCatalog(Map<String, QProduct> products, this.eligibility)
    : products = [
        for (final id in productIds)
          if (products[id] != null) products[id]!,
      ] {
    if (this.products.length != productIds.length) {
      throw PaywallCatalogError('missing_products');
    }
    for (final product in this.products) {
      final expected = product.qonversionId == productIds.first
          ? QSubscriptionPeriodUnit.week
          : QSubscriptionPeriodUnit.year;
      // Qonversion classifies a subscription WITH a free trial as Trial,
      // not Subscription. Intro is the corresponding Android paid-offer type.
      if (!const {
        QProductType.subscription,
        QProductType.trial,
        QProductType.intro,
      }.contains(product.type)) {
        throw PaywallCatalogError('unsupported_product_type');
      }
      final period = product.subscriptionPeriod;
      final expectedPeriod =
          period != null &&
          ((period.unit == expected && period.unitCount == 1) ||
              (expected == QSubscriptionPeriodUnit.week &&
                  period.unit == QSubscriptionPeriodUnit.day &&
                  period.unitCount == 7) ||
              (expected == QSubscriptionPeriodUnit.year &&
                  period.unit == QSubscriptionPeriodUnit.month &&
                  period.unitCount == 12));
      if (!expectedPeriod) {
        throw PaywallCatalogError('invalid_subscription_period');
      }
      if (product.prettyPrice?.trim().isNotEmpty != true ||
          product.price == null ||
          !product.price!.isFinite ||
          product.price! <= 0 ||
          product.currencyCode?.isNotEmpty != true) {
        throw PaywallCatalogError('missing_store_price');
      }
    }
  }

  static const productIds = ['weekly_premium', 'year_premium'];
  static const defaultProductId = 'year_premium';
  final List<QProduct> products;
  final Map<String, QEligibility> eligibility;

  bool hasVerifiedTrial(QProduct product) =>
      eligibility[product.qonversionId]?.status ==
          QEligibilityStatus.eligible &&
      product.trialPeriod != null &&
      product.trialPeriod!.unitCount > 0 &&
      product.trialPeriod!.unit != QSubscriptionPeriodUnit.unknown;

  String? monthlyEquivalent(QProduct product, String locale) {
    if (product.qonversionId != defaultProductId) return null;
    return NumberFormat.simpleCurrency(
      locale: locale,
      name: product.currencyCode,
    ).format(product.price! / 12);
  }
}
