import 'package:flutter/material.dart';
import 'package:get/get.dart';
import 'package:url_launcher/url_launcher.dart';
import '../../../core/services/qonversion_service.dart';
import '../../onboarding/onboarding_copy.dart';
import '../../onboarding/views/onboarding_screen.dart';

class LockedScreen extends StatefulWidget {
  const LockedScreen({
    super.key,
    this.onRetry,
    this.onClose,
    this.error = false,
  });
  final VoidCallback? onRetry;
  final VoidCallback? onClose;
  final bool error;
  @override
  State<LockedScreen> createState() => _LockedScreenState();
}

class _LockedScreenState extends State<LockedScreen> {
  bool restoring = false;
  String? message;
  Future<void> restore() async {
    if (restoring) return;
    setState(() {
      restoring = true;
      message = null;
    });
    try {
      final service = Get.find<QonversionService>();
      final restored = await service.restorePurchases();
      if (!mounted) return;
      if (restored && service.hasAccess) {
        Get.offAllNamed('/main');
      } else {
        setState(() => message = 'access_restore_empty'.tr);
      }
    } catch (_) {
      if (mounted) setState(() => message = 'access_error'.tr);
    } finally {
      if (mounted) setState(() => restoring = false);
    }
  }

  Future<void> openLink(String path) async {
    try {
      if (await launchUrl(
        Uri.parse('https://sites.google.com/view/privacy-policy-8743/$path'),
        mode: LaunchMode.externalApplication,
      )) {
        return;
      }
    } catch (_) {}
    if (mounted) setState(() => message = 'access_link_error'.tr);
  }

  @override
  Widget build(BuildContext context) {
    OnboardingCopy.register();
    return Scaffold(
      backgroundColor: const Color(0xFF101216),
      appBar: AppBar(
        automaticallyImplyLeading: false,
        actions: [
          IconButton(
            tooltip: 'access_close'.tr,
            onPressed:
                widget.onClose ??
                () => Get.offAllNamed('/main', arguments: {'browseOnly': true}),
            icon: const Icon(Icons.close),
          ),
        ],
      ),
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(24),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 480),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const Icon(
                    Icons.lock_outline,
                    color: onboardingAccent,
                    size: 40,
                  ),
                  const SoundIllustration(),
                  Text(
                    (widget.error ? 'access_error_title' : 'access_title').tr,
                    textAlign: TextAlign.center,
                    style: const TextStyle(
                      color: Colors.white,
                      fontSize: 30,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  const SizedBox(height: 16),
                  Text(
                    (widget.error ? 'access_error' : 'access_body').tr,
                    textAlign: TextAlign.center,
                    style: const TextStyle(
                      color: Colors.white70,
                      fontSize: 16,
                      height: 1.5,
                    ),
                  ),
                  const SizedBox(height: 28),
                  SizedBox(
                    width: double.infinity,
                    child: ElevatedButton(
                      style: ElevatedButton.styleFrom(
                        backgroundColor: onboardingAccent,
                        foregroundColor: Colors.black,
                        minimumSize: const Size.fromHeight(56),
                        padding: const EdgeInsets.all(16),
                      ),
                      onPressed: restoring
                          ? null
                          : widget.onRetry ?? () => Get.offAllNamed('/paywall'),
                      child: Text(
                        (widget.error ? 'access_retry' : 'access_view').tr,
                        textAlign: TextAlign.center,
                      ),
                    ),
                  ),
                  TextButton(
                    onPressed: restoring ? null : restore,
                    child: Text('access_restore'.tr),
                  ),
                  if (restoring)
                    const CircularProgressIndicator(color: onboardingAccent),
                  if (message != null)
                    Text(
                      message!,
                      textAlign: TextAlign.center,
                      style: const TextStyle(color: Colors.orangeAccent),
                    ),
                  Wrap(
                    alignment: WrapAlignment.center,
                    spacing: 16,
                    children: [
                      TextButton(
                        onPressed: () => openLink('terms'),
                        child: Text('access_terms'.tr),
                      ),
                      TextButton(
                        onPressed: () => openLink('privacy-policy'),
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
    );
  }
}
