import 'package:flutter/material.dart';
import 'package:flutter/cupertino.dart';
import 'package:get/get.dart';
import 'package:url_launcher/url_launcher.dart';
import '../controllers/paywall_controller.dart';
import '../../../core/theme/app_colors.dart';

const String _privacyPolicyUrl =
    'https://sites.google.com/view/privacy-policy-8743/privacy-policy';
const String _termsUrl =
    'https://sites.google.com/view/privacy-policy-8743/terms';

Future<void> _launchPrivacyPolicy() async {
  final uri = Uri.parse(_privacyPolicyUrl);
  try {
    await launchUrl(uri, mode: LaunchMode.externalApplication);
  } catch (_) {
    await launchUrl(uri, mode: LaunchMode.inAppBrowserView);
  }
}

Future<void> _launchTerms() async {
  final uri = Uri.parse(_termsUrl);
  try {
    await launchUrl(uri, mode: LaunchMode.externalApplication);
  } catch (_) {
    await launchUrl(uri, mode: LaunchMode.inAppBrowserView);
  }
}

class PaywallScreen extends StatelessWidget {
  const PaywallScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final controller = Get.put(PaywallController());

    return Scaffold(
      backgroundColor: AppColors.background,
      body: Stack(
        children: [
          Container(
            decoration: const BoxDecoration(
              gradient: LinearGradient(
                colors: [AppColors.background, Color(0xFF1A1A2E)],
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
              ),
            ),
          ),
          SafeArea(
            child: Column(
              children: [
                Align(
                  alignment: Alignment.topRight,
                  child: IconButton(
                    onPressed: controller.skipPaywall,
                    icon: const Icon(
                      Icons.close,
                      color: AppColors.textSecondary,
                    ),
                  ),
                ),
                Expanded(
                  child: Obx(() {
                    if (controller.hasLoadError.value) {
                      return _buildErrorState(controller);
                    }
                    return SingleChildScrollView(
                      padding: const EdgeInsets.symmetric(horizontal: 24),
                      child: Column(
                        children: [
                          const SizedBox(height: 16),
                          Text(
                            'unlock_premium'.tr,
                            style: const TextStyle(
                              fontSize: 28,
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                          const SizedBox(height: 8),
                          Text(
                            'paywall_subtitle'.tr,
                            style: const TextStyle(
                              color: AppColors.textSecondary,
                            ),
                            textAlign: TextAlign.center,
                          ),
                          const SizedBox(height: 32),

                          // Switch between Paywall 1 and 2
                          controller.showPaywall2
                              ? _buildPaywall2Content(controller)
                              : _buildPaywall1Content(controller),

                          const SizedBox(height: 32),
                          _buildLegalLinks(controller),
                          const SizedBox(height: 16),
                        ],
                      ),
                    );
                  }),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildPaywall1Content(PaywallController controller) {
    return Column(
      children: [
        _buildBenefitsSection(),
        const SizedBox(height: 32),
        _buildSubscriptionOptions(controller),
        const SizedBox(height: 32),
        _buildContinueButton(controller, 'continue_btn'.tr),
      ],
    );
  }

  Widget _buildPaywall2Content(PaywallController controller) {
    return Column(
      children: [
        // Toggle at the top
        _buildToggleAccess(controller),
        const SizedBox(height: 32),
        _buildBenefitsSection(),
        const SizedBox(height: 32),
        _buildSingleOption(controller),
        const SizedBox(height: 32),
        Obx(
          () => _buildContinueButton(
            controller,
            controller.isFreeAccessEnabled.value
                ? 'continue_free'.tr
                : 'continue_btn'.tr,
          ),
        ),
      ],
    );
  }

  Widget _buildToggleAccess(PaywallController controller) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: AppColors.card),
      ),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Text(
            'free_access_enabled'.tr,
            style: const TextStyle(
              fontSize: 16,
              fontWeight: FontWeight.w600,
              color: AppColors.textPrimary,
            ),
          ),
          Obx(
            () => CupertinoSwitch(
              value: controller.isFreeAccessEnabled.value,
              onChanged: (value) => controller.toggleFreeAccess(value),
              activeTrackColor: const Color(0xFF9D50BB), // Purple for ON
              inactiveTrackColor: AppColors.textDisabled.withValues(
                alpha: 0.3,
              ), // Gray for OFF
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildBenefitsSection() {
    return Column(
      children: [
        _benefitItem(Icons.music_note_rounded, 'access_all_frequencies'.tr),
        _benefitItem(Icons.psychology_rounded, 'enhanced_wellness'.tr),
        _benefitItem(Icons.offline_bolt_rounded, 'offline_mode'.tr),
        _benefitItem(Icons.ad_units_rounded, 'ad_free'.tr),
      ],
    );
  }

  Widget _benefitItem(IconData icon, String text) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 8),
      child: Row(
        children: [
          Container(
            padding: const EdgeInsets.all(6),
            decoration: BoxDecoration(
              color: AppColors.primary.withValues(alpha: 0.1),
              shape: BoxShape.circle,
            ),
            child: Icon(icon, color: AppColors.primary, size: 18),
          ),
          const SizedBox(width: 14),
          Expanded(
            child: Text(
              text,
              style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w500),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildSubscriptionOptions(PaywallController controller) {
    return Obx(() {
      final weekly = controller.weeklyPlan.value;
      final yearly = controller.yearlyPlan.value;

      if (weekly == null && yearly == null) return const SizedBox.shrink();

      return Column(
        children: [
          if (weekly != null)
            Padding(
              padding: const EdgeInsets.only(bottom: 16),
              child: _subscriptionOption(
                controller: controller,
                index: 0, // Weekly is always index 0
                title: weekly.name,
                subtitle: weekly.subtitle,
                price: weekly.displayPrice,
                perDay: weekly.displayPricePerDay,
                isPopular: weekly.isPopular,
                trialText: null, // Hardcoded: No trial for weekly
              ),
            ),
          if (yearly != null)
            Padding(
              padding: const EdgeInsets.only(bottom: 16),
              child: _subscriptionOption(
                controller: controller,
                index: weekly != null
                    ? 1
                    : 0, // Yearly is index 1 if weekly exists
                title: yearly.name,
                subtitle: yearly.subtitle,
                price: yearly.displayPrice,
                perDay: yearly.displayPricePerDay,
                isPopular: yearly.isPopular,
                trialText: 'three_day_trial'.tr, // Trial for yearly
              ),
            ),
        ],
      );
    });
  }

  Widget _buildSingleOption(PaywallController controller) {
    return Obx(() {
      if (controller.uiPlans.isEmpty) return const SizedBox.shrink();
      final plan = controller.uiPlans[0];

      return Container(
        width: double.infinity,
        padding: const EdgeInsets.all(24),
        decoration: BoxDecoration(
          color: AppColors.surface,
          borderRadius: BorderRadius.circular(24),
          border: Border.all(
            color: controller.isFreeAccessEnabled.value
                ? const Color(0xFF9D50BB)
                : AppColors.primary,
            width: 2,
          ),
          boxShadow: [
            BoxShadow(
              color:
                  (controller.isFreeAccessEnabled.value
                          ? const Color(0xFF9D50BB)
                          : AppColors.primary)
                      .withValues(alpha: 0.1),
              blurRadius: 20,
              offset: const Offset(0, 10),
            ),
          ],
        ),
        child: Column(
          children: [
            Text(
              plan.name,
              style: const TextStyle(
                fontSize: 14,
                fontWeight: FontWeight.bold,
                color: AppColors.textSecondary,
              ),
            ),
            const SizedBox(height: 12),
            Text(
              plan.displayPrice,
              style: const TextStyle(
                fontSize: 32,
                fontWeight: FontWeight.bold,
                color: AppColors.textPrimary,
              ),
            ),
            const SizedBox(height: 12),
            Text(
              plan.subtitle,
              textAlign: TextAlign.center,
              style: const TextStyle(
                fontSize: 14,
                color: AppColors.textSecondary,
                height: 1.4,
              ),
            ),
          ],
        ),
      );
    });
  }

  Widget _buildContinueButton(PaywallController controller, String text) {
    return Obx(
      () => ElevatedButton(
        onPressed: controller.isProcessing.value
            ? null
            : controller.continueTapped,
        style: ElevatedButton.styleFrom(
          minimumSize: const Size(double.infinity, 64),
          backgroundColor: controller.isFreeAccessEnabled.value
              ? const Color(0xFF9D50BB)
              : AppColors.primary,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(16),
          ),
          elevation: 0,
        ),
        child: controller.isProcessing.value
            ? const CircularProgressIndicator(color: Colors.white)
            : Text(
                text,
                style: const TextStyle(
                  fontSize: 18,
                  fontWeight: FontWeight.bold,
                  color: Colors.white,
                ),
              ),
      ),
    );
  }

  Widget _subscriptionOption({
    required PaywallController controller,
    required int index,
    required String title,
    required String subtitle,
    required String price,
    required String perDay,
    required bool isPopular,
    String? trialText,
  }) {
    final isSelected = controller.selectedPlan.value == index;

    return GestureDetector(
      onTap: () => controller.selectPlan(index),
      child: Container(
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          color: isSelected
              ? AppColors.primary.withValues(alpha: 0.08)
              : AppColors.surface,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(
            color: isSelected ? AppColors.primary : AppColors.card,
            width: isSelected ? 2 : 1,
          ),
        ),
        child: Row(
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          title,
                          style: const TextStyle(
                            fontWeight: FontWeight.bold,
                            fontSize: 16,
                          ),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                      if (isPopular) ...[
                        const SizedBox(width: 8),
                        _buildBanner('popular'.tr, AppColors.accent),
                      ],
                      if (trialText != null) ...[
                        const SizedBox(width: 4),
                        _buildBanner(
                          trialText,
                          const Color(0xFF4CAF50),
                        ), // Green for trial
                      ],
                    ],
                  ),
                  const SizedBox(height: 4),
                  Text(
                    subtitle,
                    style: const TextStyle(
                      color: AppColors.textSecondary,
                      fontSize: 13,
                    ),
                  ),
                ],
              ),
            ),
            Column(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                Text(
                  price,
                  style: const TextStyle(
                    fontWeight: FontWeight.bold,
                    fontSize: 18,
                  ),
                ),
                if (perDay.isNotEmpty)
                  Text(
                    perDay,
                    style: const TextStyle(
                      color: AppColors.primary,
                      fontSize: 12,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildBanner(String text, Color color) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
      decoration: BoxDecoration(
        color: color,
        borderRadius: BorderRadius.circular(6),
      ),
      child: Text(
        text,
        style: const TextStyle(
          fontSize: 10,
          fontWeight: FontWeight.bold,
          color: Colors.white,
        ),
      ),
    );
  }

  Widget _buildLegalLinks(PaywallController controller) {
    return Wrap(
      alignment: WrapAlignment.center,
      crossAxisAlignment: WrapCrossAlignment.center,
      children: [
        _legalButton('terms'.tr, _launchTerms),
        _legalDivider(),
        _legalButton('privacy'.tr, _launchPrivacyPolicy),
        _legalDivider(),
        _legalButton('restore'.tr, controller.restorePurchases),
      ],
    );
  }

  Widget _legalButton(String text, VoidCallback onTap) {
    return TextButton(
      onPressed: onTap,
      child: Text(
        text,
        style: const TextStyle(fontSize: 12, color: AppColors.textDisabled),
      ),
    );
  }

  Widget _legalDivider() {
    return const Text(
      '|',
      style: TextStyle(color: AppColors.textDisabled, fontSize: 12),
    );
  }

  Widget _buildErrorState(PaywallController controller) {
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
              "We couldn't load the subscription plans. Please check your connection or Play Store account.",
              textAlign: TextAlign.center,
              style: TextStyle(color: AppColors.textSecondary),
            ),
            const SizedBox(height: 32),
            ElevatedButton(
              onPressed: controller.loadOfferings,
              style: ElevatedButton.styleFrom(
                backgroundColor: AppColors.primary,
                minimumSize: const Size(200, 50),
              ),
              child: const Text('Retry'),
            ),
            TextButton(
              onPressed: controller.skipPaywall,
              child: Text(
                'continue_free'.tr,
                style: const TextStyle(color: AppColors.textDisabled),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
