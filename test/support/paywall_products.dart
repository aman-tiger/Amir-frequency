import 'package:qonversion_flutter/qonversion_flutter.dart';

QProduct paywallProduct(String id, {bool trial = false}) =>
    QProduct(
        id,
        'test.$id',
        null,
        null,
        null,
        null,
        null,
        QSubscriptionPeriod(
          1,
          id == 'weekly_premium'
              ? QSubscriptionPeriodUnit.week
              : QSubscriptionPeriodUnit.year,
          id == 'weekly_premium' ? 'P1W' : 'P1Y',
        ),
        trial
            ? const QSubscriptionPeriod(3, QSubscriptionPeriodUnit.day, 'P3D')
            : null,
        QProductType.subscription,
        id == 'weekly_premium' ? '₸3,490' : '₸22,990',
      )
      ..price = id == 'weekly_premium' ? 3490 : 22990
      ..currencyCode = 'KZT';
