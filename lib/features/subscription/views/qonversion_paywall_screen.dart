import 'dart:async';
import 'package:flutter/material.dart';
import 'package:get/get.dart';
import 'package:qonversion_flutter/qonversion_flutter.dart';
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
            toolbarHeight: 44,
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
            child: LayoutBuilder(
              builder: (context, bounds) {
                final accessible =
                    MediaQuery.textScalerOf(context).scale(16) > 19 ||
                    bounds.maxHeight < 470 ||
                    _message != null ||
                    _busy;
                return Center(
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 560),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 20),
                      child: accessible
                          ? SingleChildScrollView(
                              key: const ValueKey('paywall-accessible-scroll'),
                              child: Column(
                                children: [_intro(natural: true), _checkout()],
                              ),
                            )
                          : Column(
                              children: [
                                Expanded(child: _intro()),
                                _checkout(),
                              ],
                            ),
                    ),
                  ),
                );
              },
            ),
          ),
        ),
      ),
    );
  }

  Widget _intro({bool natural = false}) => LayoutBuilder(
    builder: (context, bounds) {
      final compact = bounds.maxHeight < 280;
      final titleStyle = TextStyle(
        fontSize: compact ? 20 : 24,
        height: 1.1,
        fontWeight: FontWeight.w700,
      );
      final bodyStyle = TextStyle(fontSize: compact ? 13.5 : 15, height: 1.25);
      const labelStyle = TextStyle(
        fontSize: 16,
        height: 1.2,
        fontWeight: FontWeight.w600,
      );
      double textHeight(String text, TextStyle style, double width) {
        final painter = TextPainter(
          text: TextSpan(
            text: text,
            style: DefaultTextStyle.of(context).style.merge(style),
          ),
          textDirection: Directionality.of(context),
          textScaler: MediaQuery.textScalerOf(context),
        )..layout(maxWidth: width);
        final height = painter.height;
        painter.dispose();
        return height;
      }

      final copyHeight =
          textHeight('paywall_subtitle'.tr, titleStyle, bounds.maxWidth) +
          textHeight('pw_benefit_0'.tr, labelStyle, bounds.maxWidth) +
          24 +
          [
            for (var i = 1; i <= 4; i++)
              textHeight(
                    'pw_benefit_$i'.tr,
                    bodyStyle,
                    bounds.maxWidth - 28,
                  ).clamp(20, double.infinity) +
                  4,
          ].fold<double>(0, (a, b) => a + b);
      // Let the image use the remaining space rather than leaving a large
      // empty gap between the benefits and the pinned checkout.
      final heroHeight = natural
          ? 140.0
          : (bounds.maxHeight - copyHeight).clamp(0.0, double.infinity);
      final content = Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _hero(heroHeight),
          Text('paywall_subtitle'.tr, style: titleStyle),
          const SizedBox(height: 10),
          Text(
            'pw_benefit_0'.tr,
            key: const ValueKey('paywall-benefits'),
            style: labelStyle,
          ),
          const SizedBox(height: 6),
          for (var i = 1; i <= 4; i++)
            Padding(
              padding: const EdgeInsets.only(bottom: 4),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Icon(Icons.check_circle, color: Studio.mint, size: 20),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      'pw_benefit_$i'.tr,
                      key: ValueKey('paywall-benefit-$i'),
                      style: bodyStyle,
                    ),
                  ),
                ],
              ),
            ),
          const SizedBox(height: 8),
        ],
      );
      if (natural) return content;
      return SingleChildScrollView(
        key: const ValueKey('paywall-intro-scroll'),
        child: content,
      );
    },
  );

  Widget _checkout() => Column(
    key: const ValueKey('paywall-checkout'),
    mainAxisSize: MainAxisSize.min,
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      if (_loading)
        const Center(child: CircularProgressIndicator())
      else if (_failed) ...[
        Text('pw_unavailable'.tr),
        Text(
          'pw_support_code'.trParams({'code': _loadFailureCode}),
          style: const TextStyle(fontSize: 14, color: Studio.muted),
        ),
        FilledButton(onPressed: _load, child: Text('access_retry'.tr)),
      ] else ...[
        for (final product in _catalog!.products) ...[
          _plan(product),
          const SizedBox(height: 8),
        ],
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
          key: const ValueKey('paywall-renewal'),
          style: const TextStyle(fontSize: 12, height: 1.25),
        ),
        const SizedBox(height: 8),
        FilledButton(
          key: const ValueKey('paywall-purchase'),
          onPressed: _busy ? null : _purchase,
          style: FilledButton.styleFrom(
            minimumSize: const Size.fromHeight(48),
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
          ),
          child: Text(
            (_catalog!.hasVerifiedTrial(_product)
                    ? 'start_free_trial'
                    : 'upgrade_now')
                .tr,
            textAlign: TextAlign.center,
            style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w700),
          ),
        ),
        if (_selected == PaywallCatalog.defaultProductId &&
            _catalog!.hasVerifiedTrial(_product))
          Padding(
            padding: const EdgeInsets.only(top: 6),
            child: Text(
              'i5nj2'.tr,
              key: const ValueKey('paywall-no-payment-now'),
              textAlign: TextAlign.center,
              style: const TextStyle(
                fontSize: 12,
                height: 1.2,
                color: Studio.muted,
              ),
            ),
          ),
      ],
      if (_busy) const LinearProgressIndicator(),
      if (_message != null)
        Padding(
          padding: const EdgeInsets.symmetric(vertical: 8),
          child: Text(_message!, style: const TextStyle(fontSize: 15)),
        ),
      Row(
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          _footerLink(
            'paywall-restore',
            'pw_footer_restore',
            _busy ? null : _restore,
          ),
          _footerLink('paywall-terms', 'access_terms', () => _legal('terms')),
          _footerLink(
            'paywall-privacy',
            'pw_footer_privacy',
            () => _legal('privacy-policy'),
          ),
        ],
      ),
      const SizedBox(height: 4),
    ],
  );

  Widget _footerLink(String id, String label, VoidCallback? onTap) => Expanded(
    child: TextButton(
      key: ValueKey(id),
      onPressed: onTap,
      style: TextButton.styleFrom(
        minimumSize: const Size(0, 44),
        padding: const EdgeInsets.symmetric(horizontal: 2, vertical: 8),
      ),
      child: Text(
        label.tr,
        textAlign: TextAlign.center,
        style: const TextStyle(fontSize: 12, height: 1.2),
      ),
    ),
  );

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
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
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
                          fontSize: 15,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Icon(
                      selected ? Icons.check_circle : Icons.circle_outlined,
                      color: selected ? Studio.mint : Studio.muted,
                    ),
                  ],
                ),
                const SizedBox(height: 4),
                Text(
                  '${product.prettyPrice}${_period(product)}',
                  key: ValueKey('plan-price-${product.qonversionId}'),
                  style: const TextStyle(
                    fontSize: 18,
                    height: 1.2,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                if (equivalent != null) ...[
                  const SizedBox(height: 4),
                  Text(
                    'pw_equivalent'.trParams({'price': equivalent}),
                    style: const TextStyle(
                      fontSize: 12,
                      height: 1.2,
                      color: Studio.muted,
                    ),
                  ),
                ],
                if (_catalog!.hasVerifiedTrial(product)) ...[
                  const SizedBox(height: 6),
                  Container(
                    key: ValueKey('trial-badge-${product.qonversionId}'),
                    padding: const EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: 5,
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
                        fontSize: 12,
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

  Widget _hero(double height) => SizedBox(
    key: const ValueKey('paywall-hero'),
    height: height,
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
