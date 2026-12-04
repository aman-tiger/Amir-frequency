import 'package:flutter/material.dart';
import 'package:get/get.dart';
import 'package:qonversion_flutter/qonversion_flutter.dart';

import '../../../core/services/qonversion_service.dart';
import '../../../core/services/analytics_service.dart';
import '../../../core/services/notification_service.dart';
import '../../../main.dart'; // to access appsflyerSdk

/// A plan built entirely from a real [QProduct] returned by Qonversion.
class SubscriptionPlan {
  final QProduct product;

  SubscriptionPlan({required this.product});

  String get id => product.qonversionId;

  String get name {
    final id = product.qonversionId.toLowerCase();
    if (id.contains('weekly')) return 'Weekly';
    if (id.contains('yearly') ||
        id.contains('annual') ||
        id.contains('premium')) {
      return 'Yearly';
    }
    if (id.contains('monthly')) return 'Monthly';
    if (id.contains('lifetime')) return 'Lifetime';
    return product.prettyPrice != null ? product.qonversionId : 'Premium';
  }

  String get displayPrice {
    final basePrice = product.prettyPrice ?? '—';
    final qId = product.qonversionId.toLowerCase();
    final sId = (product.storeId ?? '').toLowerCase();

    if (qId.contains('weekly') || sId.contains('weekly')) {
      return '$basePrice/week';
    }
    if (qId.contains('yearly') ||
        qId.contains('annual') ||
        sId.contains('yearly') ||
        sId.contains('annual')) {
      return '$basePrice/year';
    }
    if (qId.contains('monthly') || sId.contains('monthly')) {
      return '$basePrice/month';
    }

    return basePrice;
  }

  String get subtitle {
    final qId = product.qonversionId.toLowerCase();
    final sId = (product.storeId ?? '').toLowerCase();

    if (qId.contains('trial') || sId.contains('trial')) {
      return '3-day free trial, then billed yearly';
    }
    if (qId.contains('weekly') || sId.contains('weekly')) {
      return 'Billed weekly';
    }
    if (qId.contains('yearly') ||
        qId.contains('annual') ||
        sId.contains('yearly') ||
        sId.contains('annual')) {
      return 'Billed annually';
    }
    if (qId.contains('monthly') || sId.contains('monthly')) {
      return 'Billed monthly';
    }
    if (qId.contains('lifetime') || sId.contains('lifetime')) {
      return 'One-time payment';
    }
    return 'Premium access';
  }

  bool get isPopular {
    final qId = product.qonversionId.toLowerCase();
    final sId = (product.storeId ?? '').toLowerCase();
    return qId.contains('weekly') || sId.contains('weekly');
  }

  bool get hasTrial {
    final qId = product.qonversionId.toLowerCase();
    final sId = (product.storeId ?? '').toLowerCase();

    if (qId.contains('weekly') || sId.contains('weekly')) {
      return false;
    }

    if (qId.contains('yearly') ||
        qId.contains('annual') ||
        qId.contains('premium') ||
        sId.contains('yearly') ||
        sId.contains('annual')) {
      return true;
    }
    return false;
  }

  String get displayPricePerDay {
    final priceStr = product.price;
    if (priceStr == null || priceStr == 0) return '';

    final qId = product.qonversionId.toLowerCase();
    final sId = (product.storeId ?? '').toLowerCase();
    double? perDay;

    if (qId.contains('lifetime') || sId.contains('lifetime')) {
      return 'Best value';
    } else if (qId.contains('yearly') ||
        qId.contains('annual') ||
        sId.contains('yearly') ||
        sId.contains('annual')) {
      perDay = priceStr / 365.0;
    } else if (qId.contains('monthly') || sId.contains('monthly')) {
      perDay = priceStr / 30.0;
    } else if (qId.contains('weekly') || sId.contains('weekly')) {
      perDay = priceStr / 7.0;
    } else {
      return '';
    }

    final symbol = _currencySymbol;
    return '$symbol${perDay.toStringAsFixed(2)}/day';
  }

  String get _currencySymbol {
    final pretty = product.prettyPrice;
    if (pretty != null && pretty.isNotEmpty) {
      final first = pretty[0];
      if (RegExp(r'[^\d\s\.]').hasMatch(first)) return first;
    }
    return '\$';
  }
}

class PaywallController extends GetxController {
  final RxInt selectedPlan = 0.obs;
  final RxBool isProcessing = false.obs;
  final RxList<SubscriptionPlan> uiPlans = <SubscriptionPlan>[].obs;
  final RxBool hasLoadError = false.obs;

  // Paywall 2 specifics
  final RxBool isFreeAccessEnabled = false.obs;

  // Products keyed by qonversionId for paywall 2 toggling
  final _allProducts = <String, QProduct>{};

  /// Paywall 2: product id when free-access toggle is ON (yearly with 3-day trial)
  static const String _p2FreeId = 'yearly-3day-trial';

  /// Paywall 2: product id when free-access toggle is OFF
  static const String _p2PaidId = 'yearly_2999';

  final QonversionService _qonversionService = Get.find<QonversionService>();

  bool get showPaywall2 => false; // Forced to false to show the 2-tile layout

  @override
  void onInit() {
    super.onInit();
    loadOfferings();
    // The active NoCodes screen owns paywall view events.
  }

  // -------------------------------------------------------------------------
  // Loading
  // -------------------------------------------------------------------------

  Future<void> loadOfferings() async {
    isProcessing.value = true;
    hasLoadError.value = false;
    try {
      final offering = await _qonversionService.getOfferings();
      if (offering == null || offering.products.isEmpty) {
        debugPrint('PaywallController: no offering returned from Qonversion');
        hasLoadError.value = true;
        return;
      }

      _allProducts.clear();
      for (final p in offering.products) {
        debugPrint(
          'Qonversion Product found: qonversionId=${p.qonversionId}, storeId=${p.storeId}',
        );
        _allProducts[p.qonversionId] = p;
      }

      _buildUiPlans();
    } catch (e) {
      debugPrint('PaywallController loadOfferings error: $e');
      hasLoadError.value = true;
    } finally {
      isProcessing.value = false;
    }
  }

  // -------------------------------------------------------------------------
  // Plan building — all driven by real Qonversion products
  // -------------------------------------------------------------------------

  void _buildUiPlans() {
    if (showPaywall2) {
      _buildPaywall2Plans();
    } else {
      _buildPaywall1Plans();
    }
  }

  /// Paywall 1: show every product from the offering in a sensible order.
  void _buildPaywall1Plans() {
    final products = _allProducts.values.where((p) {
      final qId = p.qonversionId.toLowerCase();
      final sId = (p.storeId ?? '').toLowerCase();
      return !qId.contains('monthly') && !sId.contains('monthly');
    }).toList();

    // Map all products returned by Qonversion exactly as they are configured in the offering
    uiPlans.value = products.map((p) => SubscriptionPlan(product: p)).toList();

    if (uiPlans.isNotEmpty) {
      selectedPlan.value = 0;
    } else {
      debugPrint(
        'WARNING: No products found in the offering. Found: ${_allProducts.keys.join(", ")}',
      );
    }
  }

  /// Paywall 2: single-product view that swaps based on the toggle.
  void _buildPaywall2Plans() {
    final targetId = isFreeAccessEnabled.value ? _p2FreeId : _p2PaidId;
    final product = _allProducts[targetId];

    if (product != null) {
      uiPlans.value = [SubscriptionPlan(product: product)];
    } else if (_allProducts.isNotEmpty) {
      // Fallback: use the first available product
      uiPlans.value = [SubscriptionPlan(product: _allProducts.values.first)];
    } else {
      uiPlans.value = [];
    }
    selectedPlan.value = 0;
  }

  void toggleFreeAccess(bool value) {
    isFreeAccessEnabled.value = value;
    if (_allProducts.isNotEmpty) {
      _buildPaywall2Plans();
    }
  }

  void selectPlan(int index) {
    selectedPlan.value = index;
  }

  // -------------------------------------------------------------------------
  // Purchase / Restore
  // -------------------------------------------------------------------------

  Future<void> purchase() async {
    if (uiPlans.isEmpty || selectedPlan.value >= uiPlans.length) return;

    final plan = uiPlans[selectedPlan.value];

    _analytics?.logEvent(
      'Paywall_Tap_Subscribe',
      parameters: {
        'plan_id': plan.id,
        'plan_name': plan.name,
        'price': plan.displayPrice,
      },
    );

    isProcessing.value = true;
    try {
      final success = await _qonversionService.purchase(plan.product);

      if (success) {
        _analytics?.logEvent(
          'Purchase_Success',
          parameters: {
            'plan_id': plan.id,
            'plan_name': plan.name,
            'price': plan.displayPrice,
          },
        );
        _notificationService?.onPurchaseSuccess();
        Get.offAllNamed('/main');
        Get.snackbar('Success', 'Welcome to Premium!');
      } else {
        _analytics?.logEvent(
          'Purchase_Failed',
          parameters: {'plan_id': plan.id, 'reason': 'not_completed'},
        );
        Get.snackbar('Error', 'Purchase was not completed. Please try again.');
      }
    } catch (e) {
      debugPrint('PaywallController purchase error: $e');
      _analytics?.logEvent(
        'Purchase_Failed',
        parameters: {'plan_id': plan.id, 'reason': e.toString()},
      );
      Get.snackbar('Error', 'Purchase failed. Please try again.');
    } finally {
      isProcessing.value = false;
    }
  }

  Future<void> restorePurchases() async {
    appsflyerSdk.logEvent('Paywall_Restore_Tapped', {});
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

  void continueTapped() => purchase();

  AnalyticsService? get _analytics {
    try {
      return Get.find<AnalyticsService>();
    } catch (_) {
      return null;
    }
  }

  NotificationService? get _notificationService {
    try {
      return Get.find<NotificationService>();
    } catch (_) {
      return null;
    }
  }

  void skipPaywall() {
    appsflyerSdk.logEvent('Paywall_Close', {});
    Get.offAllNamed('/locked');
  }
}
