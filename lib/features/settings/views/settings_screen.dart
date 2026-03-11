import 'package:flutter/material.dart';
import 'package:flutter/services.dart'; // Added for PlatformException
import 'package:get/get.dart';
import 'package:url_launcher/url_launcher.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/services/storage_service.dart';
import '../../../core/services/analytics_service.dart';
import '../../../core/localization/app_translations.dart';
import '../../../core/services/review_service.dart';
import 'package:sentry_flutter/sentry_flutter.dart';
import 'package:firebase_analytics/firebase_analytics.dart';
import '../../subscription/controllers/paywall_controller.dart';
import '../../../core/services/notification_service.dart';

const String _privacyPolicyUrl =
    'https://sites.google.com/view/privacy-policy-8743/privacy-policy';
const String _termsUrl =
    'https://sites.google.com/view/privacy-policy-8743/terms';

class SettingsScreen extends StatelessWidget {
  const SettingsScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final storage = Get.find<StorageService>();

    // Fire Settings_Open once per visit
    WidgetsBinding.instance.addPostFrameCallback((_) {
      try {
        Get.find<AnalyticsService>().logEvent('Settings_Open');
      } catch (_) {}
    });

    return Scaffold(
      appBar: AppBar(title: Text('settings'.tr)),
      body: ListView(
        padding: const EdgeInsets.all(20),
        children: [
          Obx(() {
            if (storage.isPremiumUser) {
              return _buildPremiumStatusCard();
            } else {
              return _buildProBanner();
            }
          }),
          const SizedBox(height: 32),
          _buildSectionHeader('account'.tr),
          _buildListTile(Icons.restore, 'restore_purchases'.tr, () {
            final controller = Get.put(PaywallController());
            controller.restorePurchases();
          }),

          _buildListTile(Icons.language, 'language'.tr, () {
            _showLanguageSelector(context);
          }),

          _buildListTile(
            Icons.bug_report_outlined,
            'Test Firebase Analytics',
            () async {
              try {
                await FirebaseAnalytics.instance.logEvent(name: 'test_event');
                Get.snackbar(
                  'Success',
                  'Test event logged to Firebase',
                  snackPosition: SnackPosition.BOTTOM,
                );
              } catch (e) {
                Get.snackbar(
                  'Error',
                  'Failed to log event: $e',
                  snackPosition: SnackPosition.BOTTOM,
                );
              }
            },
          ),
          _buildListTile(
            Icons.notifications_active_outlined,
            'Test Notifications',
            () => _showNotificationDebugger(context),
          ),
          _buildListTile(Icons.bug_report_outlined, 'Test Sentry', () async {
            try {
              await Sentry.captureException(
                Exception('Sentry test error — delete after verification'),
                stackTrace: StackTrace.current,
              );
              Get.snackbar(
                'Success',
                'Error sent to Sentry',
                snackPosition: SnackPosition.BOTTOM,
              );
            } catch (e) {
              Get.snackbar(
                'Error',
                'Failed to send to Sentry: $e',
                snackPosition: SnackPosition.BOTTOM,
              );
            }
          }),
          const SizedBox(height: 24),
          _buildSectionHeader('support'.tr),
          _buildListTile(Icons.star_outline, 'rate_us'.tr, () {
            Get.find<ReviewService>().requestReview();
          }),
          _buildListTile(Icons.mail_outline, 'contact_support'.tr, () {
            Get.toNamed('/support');
          }),

          _buildListTile(Icons.description_outlined, 'privacy_policy'.tr, () {
            _launchPrivacyPolicy();
          }),
          _buildListTile(Icons.description_outlined, 'terms_of_service'.tr, () {
            _launchTerms();
          }),
          const SizedBox(height: 40),
          Center(
            child: Text(
              'Version 1.0.0 (Build 1)',
              style: TextStyle(color: AppColors.textDisabled, fontSize: 12),
            ),
          ),
        ],
      ),
    );
  }

  // ---------------------------------------------------------------------------
  // Helpers
  // ---------------------------------------------------------------------------

  /// Opens the native iOS Mail composer (MFMailComposeViewController via the
  /// mailto: scheme) with the support address and subject pre-filled.
  /// Falls back to a friendly snackbar if no mail client is available.

  Widget _buildPremiumStatusCard() {
    return Container(
      padding: const EdgeInsets.all(24),
      decoration: BoxDecoration(
        gradient: LinearGradient(
          colors: [AppColors.primary, AppColors.accent],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
        borderRadius: BorderRadius.circular(24),
      ),
      child: Column(
        children: [
          const Icon(Icons.verified, color: Colors.white, size: 48),
          const SizedBox(height: 16),
          Text(
            'premium_active'.tr,
            style: const TextStyle(
              fontSize: 22,
              fontWeight: FontWeight.bold,
              color: Colors.white,
            ),
          ),
          const SizedBox(height: 8),
          Text(
            'premium_access'.tr,
            textAlign: TextAlign.center,
            style: TextStyle(color: Colors.white.withValues(alpha: 0.9)),
          ),
        ],
      ),
    );
  }

  Widget _buildProBanner() {
    return GestureDetector(
      onTap: () => Get.toNamed('/paywall'),
      child: Container(
        padding: const EdgeInsets.all(24),
        decoration: BoxDecoration(
          color: AppColors.surface,
          borderRadius: BorderRadius.circular(24),
          border: Border.all(color: AppColors.primary, width: 2),
        ),
        child: Column(
          children: [
            const Icon(Icons.diamond, color: AppColors.warning, size: 48),
            const SizedBox(height: 16),
            Text(
              'get_pro_access'.tr,
              style: const TextStyle(fontSize: 22, fontWeight: FontWeight.bold),
            ),
            const SizedBox(height: 8),
            Text(
              'unlock_features'.tr,
              textAlign: TextAlign.center,
              style: const TextStyle(color: AppColors.textSecondary),
            ),
            const SizedBox(height: 24),
            ElevatedButton(
              onPressed: () => Get.toNamed('/paywall'),
              style: ElevatedButton.styleFrom(
                minimumSize: const Size(double.infinity, 48),
              ),
              child: Text('upgrade_now'.tr),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildSectionHeader(String title) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: Text(
        title,
        style: const TextStyle(
          fontSize: 16,
          fontWeight: FontWeight.bold,
          color: AppColors.primary,
        ),
      ),
    );
  }

  Widget _buildListTile(IconData icon, String title, VoidCallback onTap) {
    return ListTile(
      onTap: onTap,
      leading: Icon(icon, color: AppColors.textSecondary),
      title: Text(title),
      trailing: const Icon(Icons.chevron_right, color: AppColors.textDisabled),
      contentPadding: EdgeInsets.zero,
    );
  }

  void _showLanguageSelector(BuildContext context) {
    final storage = Get.find<StorageService>();
    Get.bottomSheet(
      Container(
        padding: const EdgeInsets.all(24),
        decoration: const BoxDecoration(
          color: AppColors.background,
          borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'select_language'.tr,
              style: const TextStyle(fontSize: 20, fontWeight: FontWeight.bold),
            ),
            const SizedBox(height: 16),
            // Make the language list scrollable
            Flexible(
              child: SingleChildScrollView(
                child: Column(
                  children: SupportedLanguages.languages.map((lang) {
                    return Obx(() {
                      final isSelected =
                          storage.languageCode.value == lang.code &&
                          storage.countryCode.value == lang.countryCode;
                      return ListTile(
                        onTap: () {
                          storage.setLanguage(lang.code, lang.countryCode);
                          Get.updateLocale(Locale(lang.code, lang.countryCode));
                          Get.back();
                          Get.snackbar(
                            'language_changed'.tr,
                            '${'language_set_to'.tr} ${lang.name}',
                            snackPosition: SnackPosition.BOTTOM,
                          );
                        },
                        leading: Icon(
                          isSelected
                              ? Icons.radio_button_checked
                              : Icons.radio_button_off,
                          color: isSelected
                              ? AppColors.primary
                              : AppColors.textDisabled,
                        ),
                        title: Text(
                          lang.name,
                          style: TextStyle(
                            fontWeight: isSelected
                                ? FontWeight.bold
                                : FontWeight.normal,
                            color: isSelected
                                ? AppColors.primary
                                : AppColors.textPrimary,
                          ),
                        ),
                        contentPadding: EdgeInsets.zero,
                      );
                    });
                  }).toList(),
                ),
              ),
            ),
            const SizedBox(height: 16),
            ElevatedButton(
              onPressed: () => Get.back(),
              child: Center(child: Text('close'.tr)),
            ),
          ],
        ),
      ),
    );
  }

  void _showNotificationDebugger(BuildContext context) {
    final notify = Get.find<NotificationService>();
    Get.bottomSheet(
      Container(
        padding: const EdgeInsets.all(24),
        decoration: const BoxDecoration(
          color: AppColors.background,
          borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              'Notification Debugger',
              style: TextStyle(fontSize: 20, fontWeight: FontWeight.bold),
            ),
            const SizedBox(height: 16),
            const Text(
              'FCM Token:',
              style: TextStyle(fontWeight: FontWeight.bold),
            ),
            const SizedBox(height: 8),
            Obx(
              () => SelectableText(
                notify.fcmToken.value.isEmpty
                    ? 'No token available yet...'
                    : notify.fcmToken.value,
                style: const TextStyle(
                  fontSize: 12,
                  color: AppColors.textSecondary,
                ),
              ),
            ),
            const SizedBox(height: 16),
            ElevatedButton(
              onPressed: () => notify.copyTokenToClipboard(),
              child: const Center(child: Text('Copy Token')),
            ),
            const SizedBox(height: 12),
            OutlinedButton(
              onPressed: () => notify.requestPermission(),
              child: const Center(child: Text('Request Permission Prompt')),
            ),
            const SizedBox(height: 24),
            const Text(
              'Automation Previews (Local Sim):',
              style: TextStyle(fontWeight: FontWeight.bold),
            ),
            const SizedBox(height: 8),
            ElevatedButton(
              onPressed: () {
                Get.back();
                notify.simulateAutomation(
                  120,
                  'Day 2 Reminder',
                  'Still need to eject water from your speaker? Try it free 💧',
                );
              },
              style: ElevatedButton.styleFrom(
                backgroundColor: Colors.orange.shade800,
              ),
              child: const Center(child: Text('Simulate Day 2 Push (2 mins)')),
            ),
            const SizedBox(height: 12),
            Text(
              'Note: To test push notifications, copy this token and use the "Test on device" feature in the Firebase Console.',
              style: TextStyle(fontSize: 11, color: AppColors.textDisabled),
            ),
            const SizedBox(height: 20),
          ],
        ),
      ),
    );
  }

  Future<void> _launchPrivacyPolicy() async {
    final uri = Uri.parse(_privacyPolicyUrl);
    try {
      await launchUrl(uri, mode: LaunchMode.externalApplication);
    } catch (_) {
      try {
        await launchUrl(uri, mode: LaunchMode.inAppBrowserView);
      } catch (e) {
        Get.snackbar(
          'error'.tr,
          'Could not open browser.',
          snackPosition: SnackPosition.BOTTOM,
        );
      }
    }
  }

  Future<void> _launchTerms() async {
    final uri = Uri.parse(_termsUrl);
    try {
      await launchUrl(uri, mode: LaunchMode.externalApplication);
    } catch (_) {
      try {
        await launchUrl(uri, mode: LaunchMode.inAppBrowserView);
      } catch (e) {
        Get.snackbar(
          'error'.tr,
          'Could not open browser.',
          snackPosition: SnackPosition.BOTTOM,
        );
      }
    }
  }
}
