import 'package:flutter/foundation.dart';
import 'package:get/get.dart';
import 'package:qonversion_flutter/qonversion_flutter.dart';
import 'storage_service.dart';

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
      final entitlements = await Qonversion.getSharedInstance().purchase(
        QPurchaseModel(product.qonversionId),
      );
      final isPremium = entitlements['premium']?.isActive ?? false;

      if (isPremium) {
        final storage = Get.find<StorageService>();
        await storage.setSubscriptionStatus(true);
        return true;
      }
      return false;
    } catch (e) {
      debugPrint('Purchase error: $e');
      return false;
    }
  }

  Future<bool> restorePurchases() async {
    try {
      final entitlements = await Qonversion.getSharedInstance().restore();
      final isPremium = entitlements['premium']?.isActive ?? false;

      final storage = Get.find<StorageService>();
      await storage.setSubscriptionStatus(isPremium);

      return isPremium;
    } catch (e) {
      debugPrint('Restore error: $e');
      return false;
    }
  }
}
