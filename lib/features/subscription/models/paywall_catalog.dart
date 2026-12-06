import 'package:intl/intl.dart';
import 'package:qonversion_flutter/qonversion_flutter.dart';

/// Presentation of the existing offer, never a second product/price authority.
class PaywallCatalog {
  PaywallCatalog(Map<String, QProduct> products, this.eligibility)
    : products = [
        for (final id in productIds)
          if (products[id] != null) products[id]!,
      ] {
    if (this.products.length != productIds.length) {
      throw StateError('Existing paywall products unavailable');
    }
    for (final product in this.products) {
      final expected = product.qonversionId == productIds.first
          ? QSubscriptionPeriodUnit.week
          : QSubscriptionPeriodUnit.year;
      if (product.type != QProductType.subscription ||
          product.subscriptionPeriod?.unit != expected ||
          product.subscriptionPeriod?.unitCount != 1 ||
          product.prettyPrice?.trim().isNotEmpty != true ||
          product.price == null ||
          !product.price!.isFinite ||
          product.price! <= 0 ||
          product.currencyCode?.isNotEmpty != true) {
        throw StateError('Store subscription metadata unavailable');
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
