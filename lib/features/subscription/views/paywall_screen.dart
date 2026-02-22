import 'package:flutter/material.dart';
import 'package:get/get.dart';
import '../controllers/paywall_controller.dart';
import '../../../core/theme/app_colors.dart';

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
                  child: SingleChildScrollView(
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
                        const SizedBox(height: 24),
                        _buildBenefitsSection(),
                        const SizedBox(height: 24),
                        _buildSubscriptionOptions(controller),
                        const SizedBox(height: 24),
                        Obx(
                          () => ElevatedButton(
                            onPressed: controller.isProcessing.value
                                ? null
                                : controller.continueTapped,
                            style: ElevatedButton.styleFrom(
                              minimumSize: const Size(double.infinity, 56),
                              backgroundColor: AppColors.primary,
                            ),
                            child: controller.isProcessing.value
                                ? const CircularProgressIndicator(
                                    color: Colors.white,
                                  )
                                : Obx(
                                    () => Text(
                                      controller.selectedPlan.value == 0
                                          ? 'start_free_trial'.tr
                                          : 'continue_btn'.tr,
                                      style: const TextStyle(fontSize: 18),
                                    ),
                                  ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
                _buildLegalLinks(controller),
                const SizedBox(height: 16),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildBenefitsSection() {
    return Column(
      children: [
        _benefitItem(Icons.music_note, 'access_all_frequencies'.tr),
        _benefitItem(Icons.psychology, 'enhanced_wellness'.tr),
        _benefitItem(Icons.favorite, 'unlimited_favorites'.tr),
        _benefitItem(Icons.offline_bolt, 'offline_mode'.tr),
      ],
    );
  }

  Widget _benefitItem(IconData icon, String text) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: Row(
        children: [
          Icon(icon, color: AppColors.primary, size: 22),
          const SizedBox(width: 12),
          Text(text, style: const TextStyle(fontSize: 15)),
        ],
      ),
    );
  }

  Widget _buildSubscriptionOptions(PaywallController controller) {
    return Obx(() {
      if (controller.isProcessing.value && controller.uiPlans.isEmpty) {
        return const SizedBox(
          height: 160,
          child: Center(child: CircularProgressIndicator()),
        );
      }

      if (controller.uiPlans.isEmpty) {
        return SizedBox(
          height: 160,
          child: Center(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Icon(
                  Icons.wifi_off,
                  color: AppColors.textSecondary,
                  size: 36,
                ),
                const SizedBox(height: 8),
                Text(
                  'Could not load plans. Check your connection.',
                  style: const TextStyle(
                    color: AppColors.textSecondary,
                    fontSize: 13,
                  ),
                  textAlign: TextAlign.center,
                ),
                const SizedBox(height: 12),
                TextButton(
                  onPressed: controller.loadOfferings,
                  child: Text(
                    'Retry',
                    style: TextStyle(color: AppColors.primary),
                  ),
                ),
              ],
            ),
          ),
        );
      }

      return Column(
        children: controller.uiPlans.asMap().entries.map((entry) {
          final index = entry.key;
          final plan = entry.value;

          return Padding(
            padding: const EdgeInsets.only(bottom: 12),
            child: _subscriptionOption(
              controller: controller,
              index: index,
              title: plan.name,
              subtitle: plan.subtitle,
              price: plan.product?.prettyPrice ?? plan.price,
              perDay: plan.discount ?? '',
              isPopular: plan.isPopular,
            ),
          );
        }).toList(),
      );
    });
  }

  Widget _subscriptionOption({
    required PaywallController controller,
    required int index,
    required String title,
    required String subtitle,
    required String price,
    required String perDay,
    required bool isPopular,
  }) {
    final isSelected = controller.selectedPlan.value == index;

    return GestureDetector(
      onTap: () => controller.selectPlan(index),
      child: Container(
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          color: isSelected
              ? AppColors.primary.withOpacity(0.15)
              : AppColors.surface,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(
            color: isSelected ? AppColors.primary : AppColors.card,
            width: isSelected ? 2 : 1,
          ),
        ),
        child: Row(
          children: [
            Container(
              width: 24,
              height: 24,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                border: Border.all(
                  color: isSelected
                      ? AppColors.primary
                      : AppColors.textSecondary,
                  width: 2,
                ),
                color: isSelected ? AppColors.primary : Colors.transparent,
              ),
              child: isSelected
                  ? const Icon(Icons.check, size: 16, color: Colors.white)
                  : null,
            ),
            const SizedBox(width: 16),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Flexible(
                        child: Text(
                          title,
                          style: const TextStyle(
                            fontWeight: FontWeight.bold,
                            fontSize: 16,
                          ),
                        ),
                      ),
                      if (isPopular) ...[
                        const SizedBox(width: 8),
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 8,
                            vertical: 2,
                          ),
                          decoration: BoxDecoration(
                            color: AppColors.primary,
                            borderRadius: BorderRadius.circular(8),
                          ),
                          child: Text(
                            'popular'.tr,
                            style: const TextStyle(
                              fontSize: 10,
                              fontWeight: FontWeight.bold,
                              color: Colors.white,
                            ),
                          ),
                        ),
                      ],
                    ],
                  ),
                  const SizedBox(height: 2),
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
                    fontSize: 16,
                  ),
                ),
                Text(
                  perDay,
                  style: const TextStyle(
                    color: AppColors.textSecondary,
                    fontSize: 12,
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildLegalLinks(PaywallController controller) {
    return Row(
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        TextButton(
          onPressed: () {},
          child: Text(
            'terms'.tr,
            style: const TextStyle(fontSize: 12, color: AppColors.textDisabled),
          ),
        ),
        const Text('|', style: TextStyle(color: AppColors.textDisabled)),
        TextButton(
          onPressed: () {},
          child: Text(
            'privacy'.tr,
            style: const TextStyle(fontSize: 12, color: AppColors.textDisabled),
          ),
        ),
        const Text('|', style: TextStyle(color: AppColors.textDisabled)),
        TextButton(
          onPressed: controller.restorePurchases,
          child: Text(
            'restore'.tr,
            style: const TextStyle(fontSize: 12, color: AppColors.textDisabled),
          ),
        ),
      ],
    );
  }
}
