import 'dart:async';
import 'package:flutter/material.dart';
import 'package:get/get.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:qonversion_flutter/qonversion_flutter.dart';
import '../../../core/services/qonversion_service.dart';
import '../../../core/services/analytics_service.dart';
import '../../onboarding/onboarding_copy.dart';
import 'locked_screen.dart';
import 'qonversion_paywall_screen.dart';

/// Custom presentation; purchases, prices and entitlement remain in Qonversion.
/// Keep the original NoCodes adapter available for compatibility/testing.
class PaywallScreen extends StatelessWidget {
  const PaywallScreen({super.key, this.noCodes, this.service});
  final NoCodes? noCodes;
  final QonversionService? service;
  @override
  Widget build(BuildContext context) => noCodes == null
      ? QonversionPaywallScreen(service: service)
      : NoCodesPaywallScreen(noCodes: noCodes!, service: service);
}

class NoCodesPaywallScreen extends StatefulWidget {
  const NoCodesPaywallScreen({super.key, required this.noCodes, this.service});
  final NoCodes noCodes;
  final QonversionService? service;
  @override
  State<NoCodesPaywallScreen> createState() => _PaywallScreenState();
}

class _PaywallScreenState extends State<NoCodesPaywallScreen> {
  NoCodes? _noCodes;
  QonversionService get service =>
      widget.service ?? Get.find<QonversionService>();
  final List<StreamSubscription<dynamic>> _subscriptions = [];
  Timer? _timeout;
  bool _error = false;
  bool _shown = false;
  bool _navigating = false;
  bool _showing = false;
  Future<void>? _refresh;
  String _primaryGoal = 'unknown';

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _start());
  }

  void _event(String name) {
    if (Get.isRegistered<AnalyticsService>()) {
      try {
        Get.find<AnalyticsService>().logEvent(
          name,
          parameters: {
            'variant': 'guided-v1',
            'paywall_version': 'Q9SgP3MO',
            'primary_goal': _primaryGoal,
            'platform': GetPlatform.isIOS ? 'ios' : 'android',
          },
        );
      } catch (_) {}
    }
  }

  Future<void> _start() async {
    if (!mounted || _showing) return;
    _showing = true;
    _timeout?.cancel();
    _timeout = Timer(const Duration(seconds: 20), _fail);
    setState(() {
      _error = false;
      _shown = false;
    });
    try {
      try {
        final prefs = await SharedPreferences.getInstance().timeout(
          const Duration(seconds: 2),
        );
        _primaryGoal = prefs.getString('primary_goal') ?? 'unknown';
      } catch (_) {}
      if (!mounted) return;
      if (_noCodes == null) {
        _noCodes = widget.noCodes;
        _subscriptions.addAll([
          _noCodes!.screenShownStream.listen((_) {
            if (!mounted) return;
            _timeout?.cancel();
            setState(() => _shown = true);
            _event('Paywall_Shown');
          }),
          _noCodes!.screenFailedToLoadStream.listen((_) => _fail()),
          _noCodes!.finishedStream.listen((_) => _reconcile(closed: true)),
          _noCodes!.actionFinishedStream.listen((_) => _reconcile()),
          _noCodes!.actionStartedStream.listen(
            (_) => _event('Paywall_Action_Started'),
          ),
          _noCodes!.actionFailedStream.listen((_) {
            _event('Paywall_Action_Failed');
            // Purchase errors never change entitlement or route to playable content.
            if (mounted) setState(() => _error = true);
          }),
        ]);
      }
      await _noCodes!
          .setScreenPresentationConfig(
            const NoCodesPresentationConfig(
              animated: true,
              presentationStyle: NoCodesPresentationStyle.fullScreen,
            ),
          )
          .timeout(const Duration(seconds: 10));
      if (!mounted) return;
      if (_error || _navigating) return;
      // Wait for the route's first frame, not an arbitrary 500 ms delay.
      final variables = {
        'primary_goal': _primaryGoal,
        'onboarding_variant': 'guided-v1',
      };
      await _noCodes!
          .loadScreen(QonversionService.noCodesPaywallKey)
          .timeout(const Duration(seconds: 15));
      if (!mounted || _navigating || _error) return;
      await _noCodes!.showScreen(
        QonversionService.noCodesPaywallKey,
        customVariables: variables,
      );
    } catch (_) {
      _fail();
    } finally {
      _showing = false;
    }
  }

  void _fail() {
    _timeout?.cancel();
    if (!mounted || _navigating) return;
    setState(() => _error = true);
    _event('Paywall_Load_Error');
  }

  Future<void> _reconcile({bool closed = false}) async {
    if (!mounted || _navigating) return;
    if (closed) {
      // Closing is navigation, not authorization. Do not make Home depend on a
      // network entitlement refresh (which can take 15 seconds when offline).
      _navigating = true;
      _timeout?.cancel();
      _event('Paywall_Dismissed');
      unawaited(_closeNative());
      Get.offAllNamed('/main', arguments: {'browseOnly': true});
      return;
    }
    // Collapse simultaneous finished/actionFinished into one entitlement refresh.
    final refresh = _refresh ??= service.updatePurchaseStatus().timeout(
      const Duration(seconds: 15),
    );
    try {
      await refresh;
    } catch (_) {
      _fail();
    }
    if (identical(_refresh, refresh)) _refresh = null;
    if (!mounted || _navigating) return;
    if (service.hasAccess) {
      _navigating = true;
      _timeout?.cancel();
      _event('Entitlement_Active');
      try {
        await _noCodes?.close().timeout(const Duration(seconds: 3));
      } catch (_) {}
      if (!mounted) return;
      Get.offAllNamed('/main');
    }
  }

  Future<void> _closeNative() async {
    try {
      await _noCodes?.close().timeout(const Duration(seconds: 3));
    } catch (_) {}
  }

  @override
  void dispose() {
    _timeout?.cancel();
    for (final subscription in _subscriptions) {
      subscription.cancel();
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    OnboardingCopy.register();
    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop && service.paywallCloseVisible) _reconcile(closed: true);
      },
      child: _error || _shown
          ? LockedScreen(
              error: _error,
              onRetry: _start,
              onClose: () => _reconcile(closed: true),
            )
          : Scaffold(
              backgroundColor: const Color(0xFF101216),
              body: SafeArea(
                child: Center(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const CircularProgressIndicator(color: Color(0xFF72DCC6)),
                      const SizedBox(height: 20),
                      Text('access_loading'.tr),
                      TextButton(
                        onPressed: () => _reconcile(closed: true),
                        child: Text('access_close'.tr),
                      ),
                    ],
                  ),
                ),
              ),
            ),
    );
  }
}
