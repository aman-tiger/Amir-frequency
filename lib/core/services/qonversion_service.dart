import 'package:flutter/foundation.dart';
import 'package:get/get.dart';
import 'package:qonversion_flutter/qonversion_flutter.dart';
import 'storage_service.dart';
import '../../main.dart'; // to access appsflyerSdk global

class QonversionService extends GetxService {
  static const String _projectKey =
      'R1ffTLoQqb-f0LKsbzipYtvql31Is0uh'; // Replace with your real key

  Future<QonversionService> init() async {
    try {
      final config = QonversionConfigBuilder(
        _projectKey,
        QLaunchMode.subscriptionManagement,
      ).build();
      Qonversion.initialize(config);

      await updatePurchaseStatus();
    } catch (e) {
      debugPrint('Qonversion initialization error: $e');
    }
    return this;
  }

  Future<void> updatePurchaseStatus() async {
    try {
      final entitlements = await Qonversion.getSharedInstance()
          .checkEntitlements();
      final storage = Get.find<StorageService>();

      // Check for the 'premium' entitlement specifically
      final premiumEntitlement = entitlements['premium'];
      final isPremium = premiumEntitlement?.isActive ?? false;
      await storage.setSubscriptionStatus(isPremium);
    } catch (e) {
      debugPrint('Error checking entitlements: $e');
    }
  }

  static const String _offeringId = 'premium_offering';

  Future<QOffering?> getOfferings() async {
    try {
      final offerings = await Qonversion.getSharedInstance().offerings();
      // Look up by our offering ID, fall back to the 'main' tagged offering
      return offerings.offeringForIdentifier(_offeringId) ?? offerings.main;
    } catch (e) {
      debugPrint('Error fetching offerings: $e');
      return null;
    }
  }

  Future<bool> purchase(QProduct product) async {
    try {
      final result = await Qonversion.getSharedInstance().purchaseWithResult(
        product,
      );
      final isPremium = result.entitlements?['premium']?.isActive ?? false;

      if (isPremium) {
        // Fire AppsFlyer event ONLY after Apple confirmed payment
        // Check trial status based on ID matching, as used in PaywallController
        final id = product.qonversionId.toLowerCase();
        final hasTrial =
            id.contains('trial') ||
            id.contains('yearly') ||
            id.contains('annual') ||
            id.contains('premium');
        final currency = product.currencyCode ?? 'USD';
        final productId = product.qonversionId;

        if (hasTrial) {
          appsflyerSdk.logEvent('af_start_trial', {
            'af_currency': currency,
            'af_revenue': 0,
            'af_order_id': productId,
          });
        } else {
          final price = product.price ?? 0;
          appsflyerSdk.logEvent('af_subscribe', {
            'af_currency': currency,
            'af_revenue': price,
            'af_quantity': 1,
            'af_order_id': productId,
          });
        }

        final storage = Get.find<StorageService>();
        await storage.setSubscriptionStatus(true);
        return true;
      }
      return false;
    } catch (e) {
      appsflyerSdk.logEvent('Purchase_Failed', {'af_error': e.toString()});
      debugPrint('Purchase error: $e');
      return false;
    }
  }

  Future<bool> restorePurchases() async {
    try {
      final entitlements = await Qonversion.getSharedInstance().restore();
      final isPremium = entitlements['premium']?.isActive ?? false;

      if (isPremium) {
        // Fire restore event only when subscription is actually active
        appsflyerSdk.logEvent('af_restore', {'af_success': true});
      }

      final storage = Get.find<StorageService>();
      await storage.setSubscriptionStatus(isPremium);

      return isPremium;
    } catch (e) {
      debugPrint('Restore error: $e');
      return false;
    }
  }
}
