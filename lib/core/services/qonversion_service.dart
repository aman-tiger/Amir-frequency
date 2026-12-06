import 'dart:async';
import 'package:flutter/foundation.dart';
import 'package:get/get.dart';
import 'package:qonversion_flutter/qonversion_flutter.dart';
import 'storage_service.dart';
import '../../features/subscription/models/paywall_presentation_policy.dart';
import '../../features/subscription/models/paywall_catalog.dart';

class QonversionService extends GetxService {
  // IMPORTANT: Ensure this key belongs to the project where 'Q9SgP3MO' was created.
  static const String _projectKey = 'R1ffTLoQqb-f0LKsbzipYtvql31Is0uh';
  static const String noCodesPaywallKey = 'final_screen';

  bool _isInitialized = false;
  int _entitlementRequestSerial = 0;
  QonversionService({Qonversion? client, NoCodes? noCodes})
    : _client = client,
      _noCodesClient = noCodes;
  final NoCodes? _noCodesClient;
  NoCodes get _noCodes => _noCodesClient ?? NoCodes.getSharedInstance();
  Future<QNoCodeScreen>? _screenLoad;
  final Qonversion? _client;
  Qonversion get _sdk => _client ?? Qonversion.getSharedInstance();
  static const entitlementId = 'premium'; // Confirmed via MCP, Hum razz.
  final accessActive = false.obs;
  PaywallPresentationPolicy _presentationPolicy =
      const PaywallPresentationPolicy();
  bool get paywallCloseVisible => _presentationPolicy.closeVisible;
  // Flutter owns all dismissal paths in the custom paywall. NoCodes retains its
  // separate capability fallback; hiding its X alone cannot control native exit.
  bool get customPaywallCloseVisible =>
      _presentationPolicy.requestedCloseVisible;

  Future<PaywallCatalog> loadPaywallCatalog() async {
    final products = await _sdk.products().timeout(const Duration(seconds: 15));
    Map<String, QEligibility> eligibility = {};
    try {
      eligibility = await _sdk
          .checkTrialIntroEligibility(PaywallCatalog.productIds)
          .timeout(const Duration(seconds: 10));
    } catch (_) {
      // Unknown eligibility must never become a claim of a free trial.
    }
    return PaywallCatalog(products, eligibility);
  }

  Future<QPurchaseResult?> purchaseForPaywall(QProduct product) async {
    final request = ++_entitlementRequestSerial;
    try {
      final result = await _sdk.purchaseWithResult(product);
      if (request == _entitlementRequestSerial && !isClosed) {
        handlePurchaseResult(result, product);
      }
      return result;
    } catch (_) {
      return null;
    }
  }

  Future<void> refreshPresentationPolicy() async {
    try {
      final config = await _sdk.remoteConfig(contextKey: 'main_paywall');
      _presentationPolicy = PaywallPresentationPolicy.fromPayload(
        config.payload,
      );
    } catch (_) {
      // Retain last SDK-delivered policy; initial fallback keeps Close visible.
    }
  }

  QEntitlement? _verifiedEntitlement;
  String? get activeProductId =>
      hasAccess ? _verifiedEntitlement?.productId : null;
  Timer? _expirationTimer;
  StreamSubscription<Map<String, QEntitlement>>? _entitlementSubscription;

  /// Only SDK-verified state is trusted. SharedPreferences is never evidence.
  bool get hasAccess {
    final entitlement = _verifiedEntitlement;
    return accessActive.value &&
        entitlement != null &&
        entitlement.isActive &&
        (entitlement.expirationDate == null ||
            entitlement.expirationDate!.isAfter(DateTime.now()));
  }

  void _applyEntitlements(Map<String, QEntitlement> entitlements) {
    _verifiedEntitlement = entitlements[entitlementId];
    final entitlement = _verifiedEntitlement;
    final expiration = entitlement?.expirationDate;
    final active =
        entitlement?.isActive == true &&
        (expiration == null || expiration.isAfter(DateTime.now()));
    accessActive.value = active;
    _expirationTimer?.cancel();
    if (active && expiration != null) {
      _expirationTimer = Timer(expiration.difference(DateTime.now()), () {
        _entitlementRequestSerial++;
        accessActive.value = false;
        if (Get.isRegistered<StorageService>()) {
          Get.find<StorageService>().setSubscriptionStatus(false);
        }
        unawaited(updatePurchaseStatus());
      });
    }
    if (Get.isRegistered<StorageService>()) {
      Get.find<StorageService>().setSubscriptionStatus(active);
    }
  }

  @override
  void onClose() {
    _entitlementRequestSerial++;
    _expirationTimer?.cancel();
    _entitlementSubscription?.cancel();
    super.onClose();
  }

  Future<QonversionService> init() async {
    if (_isInitialized) {
      debugPrint('QonversionService: Already initialized, skipping.');
      return this;
    }

    try {
      // Set environment based on build mode
      final environment = kDebugMode
          ? QEnvironment.sandbox
          : QEnvironment.production;

      // Initialize main Qonversion SDK
      final config = QonversionConfigBuilder(
        _projectKey,
        QLaunchMode.subscriptionManagement,
      ).setEnvironment(environment).build();

      Qonversion.initialize(config);

      // Initialize NoCodes SDK
      final noCodesConfig = NoCodesConfigBuilder(
        _projectKey,
      ).setTheme(NoCodesTheme.dark).build();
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

      _entitlementSubscription = _sdk.updatedEntitlementsStream.listen((
        entitlements,
      ) {
        _entitlementRequestSerial++;
        _applyEntitlements(entitlements);
      });
      await updatePurchaseStatus();
      unawaited(refreshPresentationPolicy());
      unawaited(warmUpPaywall());

      _isInitialized = true;
      debugPrint(
        'QonversionService: Initialized successfully in ${kDebugMode ? "Sandbox" : "Production"} mode.',
      );
    } catch (e) {
      debugPrint('QonversionService: Initialization error: $e');
    }
    return this;
  }

  /// Loads into the SDK cache without presenting a screen or starting a purchase.
  /// A failed load is not cached, so Retry can start a new request.
  Future<QNoCodeScreen> preloadPaywall() {
    if (_screenLoad != null) return _screenLoad!;
    final request = _noCodes
        .loadScreen(noCodesPaywallKey)
        .timeout(const Duration(seconds: 15));
    late final Future<QNoCodeScreen> tracked;
    tracked = request
        .then((screen) {
          if (screen.id.isEmpty || screen.contextKey != noCodesPaywallKey) {
            throw StateError('Unexpected NoCodes screen context');
          }
          return screen;
        })
        .catchError((Object error, StackTrace stack) {
          if (identical(_screenLoad, tracked)) _screenLoad = null;
          Error.throwWithStackTrace(error, stack);
        });
    _screenLoad = tracked;
    return tracked;
  }

  Future<void> warmUpPaywall() async {
    try {
      await preloadPaywall();
    } catch (_) {
      // Preloading is optional. The actual presentation exposes Retry/Restore.
    }
  }

  Future<void> showNoCodesPaywall({
    Map<String, String>? customVariables,
  }) async {
    await preloadPaywall();
    await _noCodes.showScreen(
      noCodesPaywallKey,
      customVariables: customVariables,
    );
  }

  Future<void> updatePurchaseStatus() async {
    final request = ++_entitlementRequestSerial;
    try {
      final entitlements = await _sdk.checkEntitlements();
      if (request != _entitlementRequestSerial || isClosed) return;
      _applyEntitlements(entitlements);
    } catch (e) {
      if (request != _entitlementRequestSerial || isClosed) return;
      // A transport failure retains only unexpired state verified in this session.
      // At cold launch access starts false; SDK-managed cache can confirm offline access.
      if (!hasAccess) _applyEntitlements({});
      debugPrint('Error checking entitlements: $e');
    }
  }

  static const String _offeringId = 'main_paywall';

  Future<QOffering?> getOfferings() async {
    try {
      // Keep the existing legacy offering for Settings restore; migrating it
      // would change the product strategy outside this task.
      // ignore: deprecated_member_use
      final offerings = await _sdk.offerings();
      // Look up by our offering ID, fall back to the 'main' tagged offering
      return offerings.offeringForIdentifier(_offeringId) ?? offerings.main;
    } catch (e) {
      debugPrint('Error fetching offerings: $e');
      return null;
    }
  }

  Future<bool> purchase(QProduct product) async {
    final request = ++_entitlementRequestSerial;
    try {
      final result = await _sdk.purchaseWithResult(product);
      if (request != _entitlementRequestSerial || isClosed) {
        return !isClosed &&
            result.isSuccess &&
            !result.isFallbackGenerated &&
            hasAccess;
      }
      return handlePurchaseResult(result, product);
    } catch (e) {
      debugPrint('Purchase error: $e');
      return false;
    }
  }

  /// Centralized logic to handle purchase/restore results for both custom and No-Code flows.
  bool handlePurchaseResult(QPurchaseResult result, [QProduct? product]) {
    if (!result.isSuccess || result.isFallbackGenerated) return false;
    _entitlementRequestSerial++;
    _applyEntitlements(result.entitlements ?? {});
    // Trial/payment analytics must use transaction facts, never product-ID guesses.
    return hasAccess;
  }

  Future<bool> restorePurchases() async {
    final request = ++_entitlementRequestSerial;
    try {
      final entitlements = await _sdk.restore();
      if (request != _entitlementRequestSerial || isClosed) {
        return !isClosed && hasAccess;
      }
      _applyEntitlements(entitlements);
      return hasAccess;
    } catch (e) {
      debugPrint('Restore error: $e');
      return false;
    }
  }
}
