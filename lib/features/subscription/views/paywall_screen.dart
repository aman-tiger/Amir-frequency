import 'dart:async';
import 'package:flutter/material.dart';
import 'package:get/get.dart';
import 'package:qonversion_flutter/qonversion_flutter.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/services/qonversion_service.dart';

/// Paywall screen powered by the Qonversion NoCodes no-code builder.
///
/// Context Key used in the Qonversion dashboard: "paywall_screen"
/// Project UID: aMyNiw66
///
/// On mount, this widget calls [NoCodes.showScreen] which overlays the native
/// no-code paywall on top of this screen.  Stream listeners handle navigation
/// after a purchase or a manual close.
class PaywallScreen extends StatefulWidget {
  const PaywallScreen({super.key});

  @override
  State<PaywallScreen> createState() => _PaywallScreenState();
}

class _PaywallScreenState extends State<PaywallScreen> {
  late final NoCodes _noCodes;
  final List<StreamSubscription<dynamic>> _subs = [];

  bool _isLoading = true;
  bool _hasError = false;

  @override
  void initState() {
    super.initState();
    _initNoCodes();
  }

  Future<void> _initNoCodes() async {
    try {
      _noCodes = NoCodes.getSharedInstance();
      _registerListeners();
      
      // Configure presentation to look more integrated
      await _noCodes.setScreenPresentationConfig(
        const NoCodesPresentationConfig(
          animated: true,
          presentationStyle: NoCodesPresentationStyle.fullScreen,
        ),
      );

      // Native overlays sometimes fail if triggered immediately during the transition.
      // We add a small delay and a retry attempt.
      await _tryShowScreen();
      
    } catch (e) {
      debugPrint('PaywallScreen: NoCodes init exception: $e');
      if (mounted) {
        setState(() {
          _isLoading = false;
          _hasError = true;
        });
      }
    }
  }

  Future<void> _tryShowScreen({int attempt = 1}) async {
    try {
      debugPrint('PaywallScreen: Attempting to show No-Code screen (Attempt $attempt)...');
      await Future.delayed(Duration(milliseconds: 500 * attempt));
      
      final qonService = Get.find<QonversionService>();
      await qonService.showNoCodesPaywall();
      
      if (mounted) {
        setState(() => _isLoading = false);
      }
    } catch (e) {
      debugPrint('PaywallScreen: showScreen attempt $attempt failed: $e');
      if (attempt < 3) {
        await _tryShowScreen(attempt: attempt + 1);
      } else {
        if (mounted) {
          setState(() {
            _isLoading = false;
            _hasError = true;
          });
        }
      }
    }
  }

  void _registerListeners() {
    // Screen shown — hide spinner
    _subs.add(
      _noCodes.screenShownStream.listen((event) {
        debugPrint('NoCodes: screen shown → ${event.payload}');
        if (mounted) setState(() => _isLoading = false);
      }),
    );

    // Screen failed to load
    _subs.add(
      _noCodes.screenFailedToLoadStream.listen((event) {
        debugPrint('NoCodes: screen failed → ${event.payload}');
        if (mounted) setState(() => _hasError = true);
      }),
    );

    // User closed paywall without purchasing
    _subs.add(
      _noCodes.finishedStream.listen((event) {
        debugPrint('NoCodes: paywall closed → ${event.payload}');
        _onPaywallClosed();
      }),
    );

    // Purchase completed successfully
    _subs.add(
      _noCodes.actionFinishedStream.listen((event) {
        debugPrint('NoCodes: action finished → ${event.payload}');
        // Refresh entitlement status in storage
        Get.find<QonversionService>().updatePurchaseStatus().then((_) {
          _onPaywallClosed();
        });
      }),
    );

    // Action failed (purchase error)
    _subs.add(
      _noCodes.actionFailedStream.listen((event) {
        debugPrint('NoCodes: action failed → ${event.payload}');
      }),
    );
  }

  void _onPaywallClosed() {
    // If we are already on the way to /main, don't trigger again
    if (Get.currentRoute == '/main') return;

    // In this app, closing the paywall should always land the user in the main shell.
    // Free users can skip and go straight to the app.
    Get.offAllNamed('/main');
  }

  @override
  void dispose() {
    for (final sub in _subs) {
      sub.cancel();
    }
    super.dispose();
  }

  // ────────────────────────────────────────────────────────────
  // Build
  // ────────────────────────────────────────────────────────────

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.background,
      body: Stack(
        children: [
          // Background gradient — visible while NoCodes overlay loads
          Container(
            decoration: const BoxDecoration(
              gradient: LinearGradient(
                colors: [AppColors.background, Color(0xFF1A1A2E)],
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
              ),
            ),
          ),

          if (_hasError)
            _ErrorState(onRetry: _initNoCodes)
          else if (_isLoading)
            const _LoadingState(),
        ],
      ),
    );
  }
}

// ────────────────────────────────────────────────────────────────
// Private helper widgets
// ────────────────────────────────────────────────────────────────

class _LoadingState extends StatelessWidget {
  const _LoadingState();

  @override
  Widget build(BuildContext context) {
    return const Center(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          CircularProgressIndicator(color: AppColors.primary),
          SizedBox(height: 20),
          Text(
            'Loading paywall…',
            style: TextStyle(color: AppColors.textSecondary, fontSize: 14),
          ),
        ],
      ),
    );
  }
}

class _ErrorState extends StatelessWidget {
  final VoidCallback onRetry;
  const _ErrorState({required this.onRetry});

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(32),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            const Icon(
              Icons.error_outline_rounded,
              color: AppColors.error,
              size: 64,
            ),
            const SizedBox(height: 16),
            const Text(
              'Oops!',
              style: TextStyle(fontSize: 24, fontWeight: FontWeight.bold),
            ),
            const SizedBox(height: 8),
            const Text(
              "We couldn't load the subscription screen. Please check:\n\n1. You are using the correct Project Key\n2. The screen is 'Published' in dashboard\n3. Package Name matches in Qonversion settings",
              textAlign: TextAlign.center,
              style: TextStyle(color: AppColors.textSecondary, fontSize: 13),
            ),
            const SizedBox(height: 32),
            ElevatedButton(
              onPressed: onRetry,
              style: ElevatedButton.styleFrom(
                backgroundColor: AppColors.primary,
                minimumSize: const Size(200, 50),
              ),
              child: const Text('Retry'),
            ),
            TextButton(
              onPressed: () {
                if (Get.previousRoute.isEmpty) {
                  Get.offAllNamed('/');
                } else {
                  Get.back();
                }
              },
              child: const Text(
                'Continue without subscribing',
                style: TextStyle(color: AppColors.textDisabled),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
