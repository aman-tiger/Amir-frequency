import 'package:flutter/material.dart';
import 'package:get/get.dart';
import 'package:package_info_plus/package_info_plus.dart';
import 'package:qonversion_flutter/qonversion_flutter.dart';
import 'package:url_launcher/url_launcher.dart';
import '../../../core/localization/app_translations.dart';
import '../../../core/services/qonversion_service.dart';
import '../../../core/services/storage_service.dart';
import '../../../core/services/review_service.dart';
import '../../home/widgets/studio.dart';

class SettingsScreen extends StatefulWidget {
  const SettingsScreen({super.key, this.openLink});
  final Future<bool> Function(Uri)? openLink;

  @override
  State<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends State<SettingsScreen> {
  bool _restoring = false;
  bool _changingLanguage = false;
  bool _openingLink = false;
  late final Future<PackageInfo?> _package = _loadPackage();

  Future<PackageInfo?> _loadPackage() async {
    try {
      return await PackageInfo.fromPlatform();
    } catch (_) {
      return null;
    }
  }

  @override
  Widget build(BuildContext context) {
    final storage = Get.find<StorageService>();
    return Scaffold(
      appBar: AppBar(title: Text('more'.tr)),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(24, 12, 24, 32),
        children: [
          Obx(
            () => Container(
              padding: const EdgeInsets.all(24),
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(24),
                gradient: const LinearGradient(
                  colors: [Color(0xFF203B3C), Studio.surface],
                ),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Icon(Icons.graphic_eq, size: 36, color: Studio.mint),
                  const SizedBox(height: 20),
                  Text(
                    (storage.isPremiumUser
                            ? 'premium_active'
                            : 'get_pro_access')
                        .tr,
                    style: const TextStyle(
                      fontSize: 24,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  const SizedBox(height: 12),
                  Text(
                    (storage.isPremiumUser
                            ? 'premium_access'
                            : 'unlock_all_sounds')
                        .tr,
                    style: const TextStyle(color: Studio.muted, height: 1.4),
                  ),
                  if (!storage.isPremiumUser) ...[
                    const SizedBox(height: 20),
                    FilledButton(
                      onPressed: () => Get.toNamed('/paywall'),
                      child: Text('upgrade_now'.tr),
                    ),
                  ],
                ],
              ),
            ),
          ),
          const SizedBox(height: 28),
          _section('account'.tr, [
            _row(
              Icons.restore,
              'restore_purchases'.tr,
              _restoring ? null : _restore,
              trailing: _restoring
                  ? const SizedBox(
                      width: 20,
                      height: 20,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  : null,
            ),
            _row(Icons.language, 'language'.tr, () => _languageSheet(context)),
          ]),
          const SizedBox(height: 24),
          _section('support'.tr, [
            _row(Icons.star_outline, 'rate_us'.tr, () async {
              try {
                final review = Get.isRegistered<ReviewService>()
                    ? Get.find<ReviewService>()
                    : Get.put(ReviewService());
                await review.requestReview();
              } catch (_) {
                _message('error'.tr);
              }
            }),
            _row(
              Icons.mail_outline,
              'contact_support'.tr,
              () => Get.toNamed('/support'),
            ),
            _row(
              Icons.privacy_tip_outlined,
              'privacy_policy'.tr,
              () => _open(
                'https://sites.google.com/view/privacy-policy-8743/privacy-policy',
              ),
            ),
            _row(
              Icons.description_outlined,
              'terms_of_service'.tr,
              () => _open(
                'https://sites.google.com/view/privacy-policy-8743/terms',
              ),
            ),
          ]),
          const SizedBox(height: 32),
          FutureBuilder<PackageInfo?>(
            future: _package,
            builder: (context, snapshot) {
              final info = snapshot.data;
              if (info == null) return const SizedBox.shrink();
              return Text(
                '${info.version} (${info.buildNumber})',
                textAlign: TextAlign.center,
                style: const TextStyle(color: Studio.muted),
              );
            },
          ),
        ],
      ),
    );
  }

  Widget _section(String title, List<Widget> rows) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Text(
        title,
        style: const TextStyle(
          color: Studio.muted,
          fontSize: 14,
          fontWeight: FontWeight.w600,
        ),
      ),
      const SizedBox(height: 12),
      Material(
        color: Studio.surface,
        borderRadius: BorderRadius.circular(20),
        clipBehavior: Clip.antiAlias,
        child: Column(children: rows),
      ),
    ],
  );

  Widget _row(
    IconData icon,
    String title,
    VoidCallback? onTap, {
    Widget? trailing,
  }) => ListTile(
    contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
    leading: Icon(icon, color: Studio.mint),
    title: Text(title),
    onTap: onTap,
    trailing: trailing ?? const Icon(Icons.chevron_right, color: Studio.muted),
  );

  void _message(String text) {
    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(text)));
    }
  }

  Future<void> _restore() async {
    if (_restoring) return;
    setState(() => _restoring = true);
    try {
      final restored =
          Get.isRegistered<QonversionService>() &&
          await Get.find<QonversionService>().restorePurchases();
      _message((restored ? 'premium_active' : 'access_restore_empty').tr);
    } catch (_) {
      _message('error'.tr);
    } finally {
      if (mounted) setState(() => _restoring = false);
    }
  }

  void _languageSheet(BuildContext context) {
    showModalBottomSheet<void>(
      context: context,
      useSafeArea: true,
      isScrollControlled: true,
      builder: (sheetContext) => DraggableScrollableSheet(
        expand: false,
        initialChildSize: 0.7,
        minChildSize: 0.4,
        maxChildSize: 0.9,
        builder: (_, scroll) => ListView(
          controller: scroll,
          padding: const EdgeInsets.all(24),
          children: [
            Text(
              'select_language'.tr,
              style: Theme.of(context).textTheme.titleLarge,
            ),
            const SizedBox(height: 16),
            for (final language in SupportedLanguages.languages)
              Obx(() {
                final storage = Get.find<StorageService>();
                final selected =
                    storage.languageCode.value == language.code &&
                    storage.countryCode.value == language.countryCode;
                return ListTile(
                  key: ValueKey(
                    'language-${language.code}_${language.countryCode}',
                  ),
                  selected: selected,
                  title: Text(language.name),
                  trailing: selected
                      ? const Icon(Icons.check, color: Studio.mint)
                      : null,
                  onTap: () async {
                    if (_changingLanguage) return;
                    _changingLanguage = true;
                    try {
                      await storage.setLanguage(
                        language.code,
                        language.countryCode,
                      );
                      if (!mounted || !sheetContext.mounted) return;
                      Navigator.pop(sheetContext);
                      await Get.updateLocale(
                        Locale(language.code, language.countryCode),
                      );
                      try {
                        await NoCodes.getSharedInstance().setLocale(
                          '${language.code}_${language.countryCode}',
                        );
                      } catch (_) {
                        /* Next presentation reads persisted locale. */
                      }
                    } finally {
                      _changingLanguage = false;
                    }
                  },
                );
              }),
          ],
        ),
      ),
    );
  }

  Future<void> _open(String url) async {
    if (_openingLink) return;
    _openingLink = true;
    try {
      if (!await (widget.openLink?.call(Uri.parse(url)) ??
          launchUrl(Uri.parse(url), mode: LaunchMode.externalApplication))) {
        _message('browser_error'.tr);
      }
    } catch (_) {
      _message('browser_error'.tr);
    } finally {
      _openingLink = false;
    }
  }
}
