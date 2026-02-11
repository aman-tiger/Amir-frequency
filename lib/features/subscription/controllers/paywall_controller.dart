import 'package:flutter/foundation.dart';
import 'package:get/get.dart';
import '../../../core/services/storage_service.dart';

class PaywallController extends GetxController {
  final RxInt selectedPlan = 0.obs;
  final RxBool isProcessing = false.obs;

  @override
  void onInit() {
    super.onInit();
    try {
      _initQonversion();
    } catch (e) {
      debugPrint('PaywallController onInit error: $e');
    }
  }

  void _initQonversion() {
    try {
      // TODO: Initialize Qonversion SDK
      // Qonversion.launch('YOUR_QONVERSION_PROJECT_KEY');
    } catch (e) {
      debugPrint('Qonversion init error: $e');
    }
  }

  void selectPlan(int index) {
    selectedPlan.value = index;
  }

  String _getProductId() {
    switch (selectedPlan.value) {
      case 0:
        return 'weekly_trial'; // 7-day free trial then annual
      case 1:
        return 'monthly_2'; // $2/month
      case 2:
        return 'yearly_39'; // $39.99/year
      default:
        return 'weekly_trial';
    }
  }

  Future<void> purchase(String productId) async {
    isProcessing.value = true;

    try {
      // TODO: Implement Qonversion purchase logic
      // final result = await Qonversion.purchase(productId);
      await Future.delayed(const Duration(seconds: 1));

      final storage = Get.find<StorageService>();
      await storage.setSubscriptionStatus(true);

      Get.offAllNamed('/main');
    } catch (e) {
      Get.snackbar('Error', 'Purchase failed. Please try again.');
    } finally {
      isProcessing.value = false;
    }
  }

  Future<void> restorePurchases() async {
    isProcessing.value = true;

    try {
      // TODO: Implement Qonversion restore logic
      // final result = await Qonversion.restore();
      await Future.delayed(const Duration(seconds: 1));

      Get.snackbar('Success', 'Purchases restored successfully');
    } catch (e) {
      Get.snackbar('Error', 'No purchases to restore');
    } finally {
      isProcessing.value = false;
    }
  }

  void continueTapped() {
    purchase(_getProductId());
  }

  void skipPaywall() {
    Get.offAllNamed('/main');
  }
}
