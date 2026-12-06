import 'package:qonversion_flutter/qonversion_flutter.dart';

/// Fixture shaped like the native SDK response, decoded by the real mapper.
/// A trial must be classified as Trial; manually forcing Subscription hid the
/// catalog bug that shipped in build 208.
QProduct paywallProduct(String id, {bool trial = false}) =>
    QProduct.fromJson(paywallProductJson(id, trial: trial));

Map<String, dynamic> paywallProductJson(String id, {bool trial = false}) {
  final weekly = id == 'weekly_premium';
  return {
    'id': id,
    'storeId': 'test.$id',
    'type': trial ? 'Trial' : 'Subscription',
    'prettyPrice': weekly ? '₸3,490' : '₸22,990',
    'subscriptionPeriod': {
      'unitCount': 1,
      'unit': weekly ? 'Week' : 'Year',
      'iso': weekly ? 'P1W' : 'P1Y',
    },
    if (trial) 'trialPeriod': {'unitCount': 3, 'unit': 'Day', 'iso': 'P3D'},
    'skProduct': {
      'productIdentifier': 'test.$id',
      'localizedTitle': weekly ? 'Weekly' : 'Yearly',
      'price': weekly ? '3490.00' : '22990.00',
      'priceLocale': {'currencyCode': 'KZT', 'currencySymbol': '₸'},
      'subscriptionPeriod': {'numberOfUnits': 1, 'unit': weekly ? 1 : 3},
      if (trial)
        'introductoryPrice': {
          'price': '0',
          'priceLocale': {'currencyCode': 'KZT', 'currencySymbol': '₸'},
          'numberOfPeriods': 1,
          'paymentMode': 2,
          'subscriptionPeriod': {'numberOfUnits': 3, 'unit': 0},
        },
    },
  };
}

/// Google Play response shape, including an actual default/base pricing phase.
Map<String, dynamic> androidPaywallProductJson(String id, String type) {
  final weekly = id == 'weekly_premium';
  final trial = type == 'Trial';
  final intro = type == 'Intro';
  final json = paywallProductJson(id, trial: trial)..remove('skProduct');
  final basePeriod = json['subscriptionPeriod'];
  final basePrice = weekly ? 3490 : 22990;
  Map<String, dynamic> phase({
    required int price,
    required String kind,
    required Object? period,
  }) => {
    'price': {
      'priceAmountMicros': price * 1000000,
      'priceCurrencyCode': 'KZT',
      'formattedPrice': '₸$price',
      'isFree': price == 0,
      'currencySymbol': '₸',
    },
    'billingPeriod': period,
    'billingCycleCount': kind == 'Regular' ? 0 : 1,
    'recurrenceMode': kind == 'Regular'
        ? 'InfiniteRecurring'
        : 'FiniteRecurring',
    'type': kind,
    'isTrial': kind == 'FreeTrial',
    'isIntro': kind == 'DiscountedSinglePayment',
    'isBasePlan': kind == 'Regular',
  };
  final base = phase(price: basePrice, kind: 'Regular', period: basePeriod);
  final trialPhase = trial
      ? phase(price: 0, kind: 'FreeTrial', period: json['trialPeriod'])
      : null;
  final introPhase = intro
      ? phase(
          price: 1000,
          kind: 'DiscountedSinglePayment',
          period: {'unitCount': 1, 'unit': 'Month', 'iso': 'P1M'},
        )
      : null;
  final offer = {
    'basePlanId': weekly ? 'weekly' : 'yearly',
    'offerId': trial || intro ? 'test-offer' : null,
    'offerToken': 'fixture-not-a-real-token',
    'tags': <String>[],
    'pricingPhases': [if (trial) trialPhase, if (intro) introPhase, base],
    'basePlan': base,
    'trialPhase': trialPhase,
    'introPhase': introPhase,
    'hasTrial': trial,
    'hasIntro': intro,
    'hasTrialOrIntro': trial || intro,
  };
  json['type'] = type;
  json['basePlanId'] = weekly ? 'weekly' : 'yearly';
  json['storeDetails'] = {
    'basePlanId': json['basePlanId'],
    'productId': 'test.$id',
    'name': 'Test subscription',
    'title': 'Test subscription',
    'description': 'Fixture only',
    'subscriptionOfferDetails': [offer],
    'defaultSubscriptionOfferDetails': offer,
    'basePlanSubscriptionOfferDetails': offer,
    'hasTrialOffer': trial,
    'hasIntroOffer': intro,
    'hasTrialOrIntroOffer': trial || intro,
    'productType': type,
    'isInApp': false,
    'isSubscription': true,
    'isPrepaid': false,
    'isInstallment': false,
  };
  return json;
}
