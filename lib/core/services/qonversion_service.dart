import 'package:flutter/foundation.dart';
import 'package:get/get.dart';
import 'package:qonversion_flutter/qonversion_flutter.dart';
import 'storage_service.dart';

class QonversionService extends GetxService {
  static const String _projectKey =
      'k-GBNKoiVRKnP6tgTv2TLZPzCov_fVRh'; // Replace with your real key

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

      // Check for active entitlement (adjust name to match your Qonversion dashboard)
      final premium = entitlements.values.any((e) => e.isActive);
      await storage.setSubscriptionStatus(premium);
    } catch (e) {
      debugPrint('Error checking entitlements: $e');
    }
  }

  Future<QOfferings?> getOfferings() async {
    try {
      return await Qonversion.getSharedInstance().offerings();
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
      final isPremium = entitlements.values.any((e) => e.isActive);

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
      final isPremium = entitlements.values.any((e) => e.isActive);

      final storage = Get.find<StorageService>();
      await storage.setSubscriptionStatus(isPremium);

      return isPremium;
    } catch (e) {
      debugPrint('Restore error: $e');
      return false;
    }
  }
}
