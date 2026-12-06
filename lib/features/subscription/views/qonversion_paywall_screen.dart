import 'dart:async';
import 'package:flutter/material.dart';
import 'package:get/get.dart';
import 'package:qonversion_flutter/qonversion_flutter.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:url_launcher/url_launcher.dart';
import '../../../core/services/analytics_service.dart';
import '../../../core/services/qonversion_service.dart';
import '../../home/widgets/studio.dart';
import '../models/paywall_catalog.dart';

/// App-owned presentation, Qonversion-owned products, purchases and access.
/// No remote layout injection, hard-coded prices or reviewer exceptions.
class QonversionPaywallScreen extends StatefulWidget {
  const QonversionPaywallScreen({super.key, this.service});
  final QonversionService? service;

  @override
  State<QonversionPaywallScreen> createState() =>
      _QonversionPaywallScreenState();
}

class _QonversionPaywallScreenState extends State<QonversionPaywallScreen> {
  QonversionService get service => widget.service ?? Get.find();
  PaywallCatalog? _catalog;
  String _selected = PaywallCatalog.defaultProductId;
  String? _sound;
  String? _message;
  String _loadFailureCode = 'P00';
  bool _loading = true;
  bool _failed = false;
  bool _busy = false;
  bool _closeVisible = true;
  bool _leaving = false;
  int _loadSerial = 0;
  Worker? _accessWorker;

  @override
  void initState() {
    super.initState();
    _closeVisible = service.customPaywallCloseVisible;
    _accessWorker = ever(service.accessActive, (bool active) {
      if (mounted && active && service.hasAccess && !_busy && !_leaving) {
        _home(dismissed: false);
      }
    });
    unawaited(_load());
  }

  @override
  void dispose() {
    _loadSerial++;
    _accessWorker?.dispose();
    super.dispose();
  }

  void _event(String name, {String? loadCode}) {
    try {
      if (Get.isRegistered<AnalyticsService>()) {
        Get.find<AnalyticsService>().logEvent(
          name,
          parameters: {
            'variant': 'guided-v2',
            'paywall_version': 'flutter-qonversion-v1',
            'product_id': _selected,
            if (loadCode != null) 'load_code': loadCode,
          },
        );
      }
    } catch (_) {
      // Optional analytics must not block purchasing, Retry or Close → Home.
    }
  }

  Future<void> _load() async {
    final serial = ++_loadSerial;
    setState(() {
      _loading = true;
      _failed = false;
      _message = null;
    });
    try {
      final catalogFuture = service.loadPaywallCatalog();
      final policyFuture = service.refreshPresentationPolicy().timeout(
        const Duration(seconds: 3),
        onTimeout: () {},
      );
      // Await both even on failure, avoiding an unhandled catalog exception
      // while an optional policy request is still in flight.
      final results = await Future.wait<Object?>([catalogFuture, policyFuture]);
      if (!mounted || serial != _loadSerial || _leaving) return;
      _catalog = results.first as PaywallCatalog;
      _closeVisible = service.customPaywallCloseVisible;
      try {
        final prefs = await SharedPreferences.getInstance();
        if (!mounted || serial != _loadSerial || _leaving) return;
        final id = prefs.getString('preferred_sound_id');
        if (id != null && 'track_$id'.tr != 'track_$id') {
          _sound = 'track_$id'.tr;
        }
      } catch (_) {}
      if (!mounted || serial != _loadSerial || _leaving) return;
      setState(() => _loading = false);
      _event('Paywall_Shown');
    } catch (error) {
      if (!mounted || serial != _loadSerial || _leaving) return;
      setState(() {
        _loading = false;
        _failed = true;
        _loadFailureCode = error is PaywallCatalogError
            ? error.supportCode
            : 'P05';
        _closeVisible = true; // Never trap someone on a broken store screen.
      });
      _event('Paywall_Load_Error', loadCode: _loadFailureCode);
    }
  }

  void _home({required bool dismissed}) {
    if (_leaving) return;
    _leaving = true;
    _loadSerial++;
    _event(dismissed ? 'Paywall_Dismissed' : 'Entitlement_Active');
    Get.offAllNamed(
      '/main',
      arguments: dismissed ? {'browseOnly': true} : null,
    );
  }

  QProduct get _product =>
      _catalog!.products.firstWhere((p) => p.qonversionId == _selected);

  String _period(QProduct product) =>
      (product.qonversionId == PaywallCatalog.productIds.first
              ? 'idb4v'
              : 'ibwo4')
          .tr;

  String _trial(QProduct product) {
    final period = product.trialPeriod!;
    final unit = switch (period.unit) {
      QSubscriptionPeriodUnit.day => 'day',
      QSubscriptionPeriodUnit.week => 'week',
      QSubscriptionPeriodUnit.month => 'month',
      QSubscriptionPeriodUnit.year => 'year',
      _ => 'day',
    };
    return 'pw_trial_$unit'.trParams({'count': '${period.unitCount}'});
  }

  Future<void> _purchase() async {
    if (_busy || _catalog == null || _leaving) return;
    final product =
        _product; // Freeze the selected product for this transaction.
    setState(() {
      _busy = true;
      _message = null;
    });
    _event('Paywall_Action_Started');
    try {
      final result = await service.purchaseForPaywall(product);
      if (!mounted || _leaving) return;
      if (result?.isSuccess == true &&
          result?.isFallbackGenerated == false &&
          service.hasAccess) {
        _home(dismissed: false);
        return;
      }
      setState(() {
        _message = switch (result?.status) {
          QPurchaseResultStatus.userCanceled => null,
          QPurchaseResultStatus.pending => 'pw_pending'.tr,
          _ => 'pw_not_completed'.tr,
        };
      });
      _event(
        result?.status == QPurchaseResultStatus.pending
            ? 'Paywall_Purchase_Pending'
            : result?.status == QPurchaseResultStatus.userCanceled
            ? 'Paywall_Purchase_Canceled'
            : 'Paywall_Action_Failed',
      );
    } catch (_) {
      if (mounted && !_leaving) {
        setState(() => _message = 'pw_not_completed'.tr);
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _restore() async {
    if (_busy || _leaving) return;
    setState(() {
      _busy = true;
      _message = null;
    });
    try {
      final restored = await service.restorePurchases();
      if (!mounted || _leaving) return;
      if (restored && service.hasAccess) {
        _home(dismissed: false);
      } else {
        setState(() => _message = 'access_restore_empty'.tr);
      }
    } catch (_) {
      if (mounted && !_leaving) setState(() => _message = 'access_error'.tr);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _legal(String path) async {
    try {
      if (await launchUrl(
        Uri.parse('https://sites.google.com/view/privacy-policy-8743/$path'),
        mode: LaunchMode.externalApplication,
      )) {
        return;
      }
    } catch (_) {}
    if (mounted && !_leaving) {
      setState(() => _message = 'access_link_error'.tr);
    }
  }

  @override
  Widget build(BuildContext context) {
    final canClose = _closeVisible && !_busy;
    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop && canClose) _home(dismissed: true);
      },
      child: Theme(
        data: Studio.theme,
        child: Scaffold(
          backgroundColor: Colors.black,
          appBar: AppBar(
            backgroundColor: Colors.black,
            automaticallyImplyLeading: false,
            actions: [
              if (_closeVisible)
                IconButton(
                  key: const ValueKey('paywall-close'),
                  tooltip: 'access_close'.tr,
                  onPressed: canClose ? () => _home(dismissed: true) : null,
                  icon: const Icon(Icons.close),
                ),
            ],
          ),
          body: SafeArea(
            top: false,
            child: SingleChildScrollView(
              padding: const EdgeInsets.fromLTRB(24, 8, 24, 24),
              child: Center(
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 560),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      _hero(),
                      const SizedBox(height: 8),
                      Text(
                        'paywall_subtitle'.tr,
                        style: const TextStyle(
                          fontSize: 32,
                          fontWeight: FontWeight.w700,
                          height: 1.15,
                        ),
                      ),
                      const SizedBox(height: 16),
                      Text(
                        'pw_benefit_0'.tr,
                        key: const ValueKey('paywall-benefits'),
                        style: const TextStyle(
                          fontSize: 21,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      const SizedBox(height: 12),
                      for (var i = 1; i <= 4; i++)
                        Padding(
                          padding: const EdgeInsets.only(bottom: 10),
                          child: Row(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              const Icon(
                                Icons.check_circle,
                                color: Studio.mint,
                                size: 22,
                              ),
                              const SizedBox(width: 12),
                              Expanded(
                                child: Text(
                                  'pw_benefit_$i'.tr,
                                  style: const TextStyle(
                                    fontSize: 16,
                                    height: 1.4,
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                      const SizedBox(height: 24),
                      if (_sound != null)
                        Container(
                          padding: const EdgeInsets.all(20),
                          decoration: BoxDecoration(
                            color: Studio.surface,
                            borderRadius: BorderRadius.circular(24),
                            border: Border.all(
                              color: Studio.mint.withValues(alpha: 0.25),
                            ),
                          ),
                          child: Row(
                            children: [
                              const Icon(
                                Icons.graphic_eq,
                                color: Studio.mint,
                                size: 36,
                              ),
                              const SizedBox(width: 16),
                              Expanded(
                                child: Text(
                                  _sound ?? 'unlock_all_sounds'.tr,
                                  style: const TextStyle(
                                    fontSize: 20,
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                      const SizedBox(height: 24),
                      if (_loading)
                        const Center(child: CircularProgressIndicator())
                      else if (_failed) ...[
                        Text('pw_unavailable'.tr),
                        const SizedBox(height: 8),
                        Text(
                          'pw_support_code'.trParams({
                            'code': _loadFailureCode,
                          }),
                          style: const TextStyle(
                            fontSize: 14,
                            color: Studio.muted,
                          ),
                        ),
                        const SizedBox(height: 12),
                        FilledButton(
                          onPressed: _load,
                          child: Text('access_retry'.tr),
                        ),
                      ] else ...[
                        for (final product in _catalog!.products) ...[
                          _plan(product),
                          const SizedBox(height: 12),
                        ],
                        const SizedBox(height: 12),
                        Text(
                          (_catalog!.hasVerifiedTrial(_product)
                                  ? 'pw_trial_terms'
                                  : 'pw_renewal')
                              .trParams({
                                'price': _product.prettyPrice!,
                                'period': _period(_product),
                                if (_catalog!.hasVerifiedTrial(_product))
                                  'trial': _trial(_product),
                              }),
                          style: const TextStyle(fontSize: 16, height: 1.5),
                        ),
                        const SizedBox(height: 20),
                        FilledButton(
                          key: const ValueKey('paywall-purchase'),
                          onPressed: _busy ? null : _purchase,
                          style: FilledButton.styleFrom(
                            minimumSize: const Size.fromHeight(56),
                            padding: const EdgeInsets.all(16),
                          ),
                          child: Text(
                            (_catalog!.hasVerifiedTrial(_product)
                                    ? 'start_free_trial'
                                    : 'upgrade_now')
                                .tr,
                            textAlign: TextAlign.center,
                            style: const TextStyle(
                              fontSize: 18,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ),
                        const SizedBox(height: 16),
                        if (_selected == PaywallCatalog.defaultProductId &&
                            _catalog!.hasVerifiedTrial(_product)) ...[
                          Text(
                            'i5nj2'.tr,
                            key: const ValueKey('paywall-no-payment-now'),
                            textAlign: TextAlign.center,
                            style: const TextStyle(
                              fontSize: 14,
                              color: Studio.muted,
                            ),
                          ),
                          const SizedBox(height: 12),
                        ],
                        Text(
                          'pw_store_terms'.tr,
                          style: const TextStyle(
                            fontSize: 14,
                            color: Studio.muted,
                            height: 1.5,
                          ),
                        ),
                      ],
                      if (_busy)
                        const Padding(
                          padding: EdgeInsets.all(16),
                          child: Center(child: CircularProgressIndicator()),
                        ),
                      if (_message != null)
                        Padding(
                          padding: const EdgeInsets.symmetric(vertical: 16),
                          child: Text(
                            _message!,
                            style: const TextStyle(fontSize: 16),
                          ),
                        ),
                      const SizedBox(height: 16),
                      Wrap(
                        alignment: WrapAlignment.center,
                        spacing: 8,
                        children: [
                          TextButton(
                            key: const ValueKey('paywall-restore'),
                            onPressed: _busy ? null : _restore,
                            child: Text('access_restore'.tr),
                          ),
                          TextButton(
                            onPressed: () => _legal('terms'),
                            child: Text('access_terms'.tr),
                          ),
                          TextButton(
                            onPressed: () => _legal('privacy-policy'),
                            child: Text('access_privacy'.tr),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _plan(QProduct product) {
    final selected = product.qonversionId == _selected;
    final yearly = product.qonversionId == PaywallCatalog.defaultProductId;
    final equivalent = _catalog!.monthlyEquivalent(
      product,
      Get.locale?.toString() ?? 'en_US',
    );
    return Semantics(
      selected: selected,
      button: true,
      child: Material(
        color: selected ? const Color(0xFF19332F) : Studio.surface,
        borderRadius: BorderRadius.circular(20),
        child: InkWell(
          key: ValueKey('plan-${product.qonversionId}'),
          borderRadius: BorderRadius.circular(20),
          onTap: _busy
              ? null
              : () => setState(() => _selected = product.qonversionId),
          child: Container(
            padding: const EdgeInsets.all(20),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(20),
              border: Border.all(
                color: selected ? Studio.mint : Studio.muted,
                width: selected ? 2 : 1,
              ),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        (yearly ? 'i2s4r' : 'idi9r').tr,
                        style: const TextStyle(
                          fontSize: 18,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                    Icon(
                      selected ? Icons.check_circle : Icons.circle_outlined,
                      color: selected ? Studio.mint : Studio.muted,
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                Text(
                  '${product.prettyPrice}${_period(product)}',
                  style: const TextStyle(
                    fontSize: 24,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                if (equivalent != null) ...[
                  const SizedBox(height: 8),
                  Text(
                    'pw_equivalent'.trParams({'price': equivalent}),
                    style: const TextStyle(fontSize: 14, color: Studio.muted),
                  ),
                ],
                if (_catalog!.hasVerifiedTrial(product)) ...[
                  const SizedBox(height: 12),
                  Container(
                    key: ValueKey('trial-badge-${product.qonversionId}'),
                    padding: const EdgeInsets.symmetric(
                      horizontal: 14,
                      vertical: 9,
                    ),
                    decoration: BoxDecoration(
                      color: Studio.mint,
                      borderRadius: BorderRadius.circular(24),
                    ),
                    child: Text(
                      product.trialPeriod?.unit ==
                                  QSubscriptionPeriodUnit.day &&
                              product.trialPeriod?.unitCount == 3
                          ? 'pw_three_days_free'.tr
                          : _trial(product),
                      style: const TextStyle(
                        fontSize: 15,
                        fontWeight: FontWeight.w700,
                        color: Colors.black,
                      ),
                    ),
                  ),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _hero() => SizedBox(
    key: const ValueKey('paywall-hero'),
    height: 210,
    child: ExcludeSemantics(
      child: ShaderMask(
        blendMode: BlendMode.dstIn,
        shaderCallback: (bounds) => const RadialGradient(
          center: Alignment(0, -.15),
          radius: .8,
          colors: [Colors.white, Colors.white, Colors.transparent],
          stops: [0, .5, 1],
        ).createShader(bounds),
        child: Image.asset(
          'assets/woman_headphones.png',
          fit: BoxFit.cover,
          alignment: const Alignment(0, -.4),
        ),
      ),
    ),
  );
}
