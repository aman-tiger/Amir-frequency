import 'package:flutter/foundation.dart';
import 'package:get/get.dart';
import 'package:qonversion_flutter/qonversion_flutter.dart';
import '../../../core/services/qonversion_service.dart';

class SubscriptionPlan {
  final String id;
  final String storeId;
  final String name;
  final String price;
  final String subtitle;
  final bool isPopular;
  final String? discount;
  QProduct? product;

  SubscriptionPlan({
    required this.id,
    required this.storeId,
    required this.name,
    required this.price,
    required this.subtitle,
    this.isPopular = false,
    this.discount,
    this.product,
  });
}

class PaywallController extends GetxController {
  final RxInt selectedPlan = 2.obs; // Default to Yearly
  final RxBool isProcessing = false.obs;
  final RxList<SubscriptionPlan> uiPlans = <SubscriptionPlan>[].obs;
  final RxList<QProduct> products = <QProduct>[].obs;

  final QonversionService _qonversionService = Get.find<QonversionService>();

  @override
  void onInit() {
    super.onInit();
    _initUiPlans();
    loadOfferings();
  }

  void _initUiPlans() {
    uiPlans.value = [
      SubscriptionPlan(
        id: 'weekly_premium',
        storeId: '3847587345',
        name: 'Weekly Premium',
        price: '\$5.99',
        subtitle: 'Billed weekly',
      ),
      SubscriptionPlan(
        id: 'monthly_premium',
        storeId: '7634587638',
        name: 'Monthly Premium',
        price: '\$9.99',
        subtitle: 'Billed monthly',
      ),
      SubscriptionPlan(
        id: 'year_premium',
        storeId: '7634587657',
        name: 'Yearly Premium',
        price: '\$39.99',
        subtitle: 'Best value',
        isPopular: true,
        discount: 'Save 65%',
      ),
      SubscriptionPlan(
        id: 'lifetime_premium',
        storeId: '7634587098',
        name: 'Lifetime Premium',
        price: '\$159.99',
        subtitle: 'One-time payment',
      ),
    ];
  }

  Future<void> loadOfferings() async {
    isProcessing.value = true;
    try {
      final offerings = await _qonversionService.getOfferings();
      if (offerings != null && offerings.main != null) {
        products.value = offerings.main!.products;

        // Link real products to UI plans
        for (var plan in uiPlans) {
          try {
            plan.product = products.firstWhere(
              (p) => p.qonversionId == plan.id || p.storeId == plan.storeId,
            );
          } catch (_) {
            // Product not found in dashboard yet
          }
        }
        uiPlans.refresh();
      }
    } catch (e) {
      debugPrint('Error loading offerings: $e');
    } finally {
      isProcessing.value = false;
    }
  }

  void selectPlan(int index) {
    selectedPlan.value = index;
  }

  Future<void> purchase() async {
    if (uiPlans.isEmpty || selectedPlan.value >= uiPlans.length) return;

    final plan = uiPlans[selectedPlan.value];
    if (plan.product == null) {
      Get.snackbar(
        'Error',
        'Product not available for purchase yet. Please check dashboard configuration.',
      );
      return;
    }

    isProcessing.value = true;
    try {
      final success = await _qonversionService.purchase(plan.product!);

      if (success) {
        Get.offAllNamed('/main');
        Get.snackbar('Success', 'Welcome to Premium!');
      } else {
        Get.snackbar('Cancelled', 'Purchase was not completed.');
      }
    } catch (e) {
      Get.snackbar('Error', 'Purchase failed. Please try again.');
    } finally {
      isProcessing.value = false;
    }
  }

  Future<void> restorePurchases() async {
    isProcessing.value = true;
    try {
      final isPremium = await _qonversionService.restorePurchases();
      if (isPremium) {
        Get.snackbar('Success', 'Purchases restored successfully');
        Get.offAllNamed('/main');
      } else {
        Get.snackbar('Info', 'No active subscriptions found.');
      }
    } catch (e) {
      Get.snackbar('Error', 'Failed to restore purchases.');
    } finally {
      isProcessing.value = false;
    }
  }

  void continueTapped() {
    purchase();
  }

  void skipPaywall() {
    Get.offAllNamed('/main');
  }
}
