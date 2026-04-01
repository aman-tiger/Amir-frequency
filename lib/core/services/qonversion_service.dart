import 'package:flutter/foundation.dart';
import 'package:get/get.dart';
import 'package:qonversion_flutter/qonversion_flutter.dart';
import 'storage_service.dart';
import '../../main.dart'; // to access appsflyerSdk global

class QonversionService extends GetxService {
  // IMPORTANT: Ensure this key belongs to the project where 'Q9SgP3MO' was created.
  static const String _projectKey = 'R1ffTLoQqb-f0LKsbzipYtvql31Is0uh';
  static const String noCodesPaywallKey = 'final_screen';

  static bool _isInitialized = false;

  Future<QonversionService> init() async {
    if (_isInitialized) {
      debugPrint('QonversionService: Already initialized, skipping.');
      return this;
    }
    
    try {
      // Set environment based on build mode
      final environment = kDebugMode ? QEnvironment.sandbox : QEnvironment.production;
      
      // Initialize main Qonversion SDK
      final config = QonversionConfigBuilder(
        _projectKey,
        QLaunchMode.subscriptionManagement,
      ).setEnvironment(environment).build();
      
      Qonversion.initialize(config);

      // Initialize NoCodes SDK
      final noCodesConfig = NoCodesConfigBuilder(_projectKey)
          .setTheme(NoCodesTheme.dark)
          .build();
      NoCodes.initialize(noCodesConfig);

      // Apply initial app language to NoCodes paywalls
      try {
        final storage = Get.find<StorageService>();
        final langCode = storage.languageCode.value;
        final countryCode = storage.countryCode.value;
        if (langCode.isNotEmpty && countryCode.isNotEmpty) {
          NoCodes.getSharedInstance().setLocale('${langCode}_$countryCode');
        }
      } catch (e) {
        debugPrint('QonversionService: Failed to set initial locale: $e');
      }

      // Warm up cache
      await Qonversion.getSharedInstance().offerings();
      await updatePurchaseStatus();
      
      _isInitialized = true;
      debugPrint('QonversionService: Initialized successfully in ${kDebugMode ? "Sandbox" : "Production"} mode.');
    } catch (e) {
      debugPrint('QonversionService: Initialization error: $e');
    }
    return this;
  }

  /// Shows the NoCodes paywall screen using the dashboard Context Key.
  /// Falls back to the Screen ID if the Context Key fails.
  Future<void> showNoCodesPaywall() async {
    try {
      debugPrint('QonversionService: Showing screen with key: $noCodesPaywallKey');
      await NoCodes.getSharedInstance().showScreen(noCodesPaywallKey);
    } catch (e) {
      debugPrint('QonversionService: showScreen error with context key, trying ID: $e');
      try {
        // Fallback to the specific Screen ID from your JSON
        await NoCodes.getSharedInstance().showScreen('Q9SgP3MO');
      } catch (e2) {
        debugPrint('QonversionService: showScreen error with Screen ID: $e2');
        rethrow;
      }
    }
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

  static const String _offeringId = 'main_paywall';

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
      return handlePurchaseResult(result, product);
    } catch (e) {
      appsflyerSdk.logEvent('Purchase_Failed', {'af_error': e.toString()});
      debugPrint('Purchase error: $e');
      return false;
    }
  }

  /// Centralized logic to handle purchase/restore results for both custom and No-Code flows.
  bool handlePurchaseResult(QPurchaseResult result, [QProduct? product]) {
    final isPremium = result.entitlements?['premium']?.isActive ?? false;

    if (isPremium) {
      if (product != null) {
        final id = product.qonversionId.toLowerCase();
        // Matching based on IDs in your JSON: com.taha.frequencytone.premium.yearly etc.
        final hasTrial = id.contains('year') || id.contains('annual') || id.contains('trial');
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
      }

      Get.find<StorageService>().setSubscriptionStatus(true);
      return true;
    }
    return false;
  }

  Future<bool> restorePurchases() async {
    try {
      final entitlements = await Qonversion.getSharedInstance().restore();
      final isPremium = entitlements['premium']?.isActive ?? false;

      if (isPremium) {
        appsflyerSdk.logEvent('af_restore', {'af_success': true});
      }

      await Get.find<StorageService>().setSubscriptionStatus(isPremium);
      return isPremium;
    } catch (e) {
      debugPrint('Restore error: $e');
      return false;
    }
  }
}
