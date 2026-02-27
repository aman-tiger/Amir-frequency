import 'package:flutter/material.dart';
import 'package:get/get.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/services/storage_service.dart';
import '../../../core/localization/app_translations.dart';
import '../../../core/services/review_service.dart';
import '../../subscription/controllers/paywall_controller.dart';

class SettingsScreen extends StatelessWidget {
  const SettingsScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final storage = Get.find<StorageService>();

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

          const SizedBox(height: 24),
          _buildSectionHeader('support'.tr),
          _buildListTile(Icons.star_outline, 'rate_us'.tr, () {
            Get.find<ReviewService>().requestReview();
          }),
          _buildListTile(Icons.mail_outline, 'contact_support'.tr, () {
            Get.toNamed('/support');
          }),

          _buildListTile(Icons.description_outlined, 'privacy_policy'.tr, () {
            _showDummyPolicy('privacy_policy'.tr);
          }),
          _buildListTile(Icons.description_outlined, 'terms_of_service'.tr, () {
            _showDummyPolicy('terms_of_service'.tr);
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
                    final isSelected = Get.locale?.languageCode == lang.code;
                    return ListTile(
                      onTap: () {
                        final storage = Get.find<StorageService>();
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
                        isSelected ? Icons.check_circle : Icons.circle_outlined,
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

  void _showDummyPolicy(String title) {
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
              title,
              style: const TextStyle(fontSize: 20, fontWeight: FontWeight.bold),
            ),
            const SizedBox(height: 16),
            const Text(
              'Lorem ipsum dolor sit amet, consectetur adipiscing elit. '
              'Sed do eiusmod tempor incididunt ut labore et dolore magna aliqua. '
              'Ut enim ad minim veniam, quis nostrud exercitation ullamco laboris nisi ut aliquip ex ea commodo consequat.',
              style: TextStyle(color: AppColors.textSecondary),
            ),
            const SizedBox(height: 24),
            ElevatedButton(
              onPressed: () => Get.back(),
              child: Center(child: Text('close'.tr)),
            ),
          ],
        ),
      ),
    );
  }
}
