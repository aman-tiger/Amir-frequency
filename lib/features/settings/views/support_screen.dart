import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:get/get.dart';
import 'package:url_launcher/url_launcher.dart';
import '../../home/widgets/studio.dart';

class SupportScreen extends StatefulWidget {
  const SupportScreen({super.key, this.openMail});
  final Future<bool> Function(Uri)? openMail;

  @override
  State<SupportScreen> createState() => _SupportScreenState();
}

class _SupportScreenState extends State<SupportScreen> {
  static const _address = 'support@flyprox.com';
  final _form = GlobalKey<FormState>();
  final _email = TextEditingController();
  final _subject = TextEditingController();
  final _message = TextEditingController();
  bool _sending = false;

  @override
  void dispose() {
    _email.dispose();
    _subject.dispose();
    _message.dispose();
    super.dispose();
  }

  Future<void> _send() async {
    if (_sending || !(_form.currentState?.validate() ?? false)) return;
    setState(() => _sending = true);
    final params = {
      'subject': _subject.text.trim(),
      'body':
          '${_message.text.trim()}\n\n${'email_address'.tr}: ${_email.text.trim()}',
    };
    final uri = Uri(
      scheme: 'mailto',
      path: _address,
      query: params.entries
          .map(
            (entry) =>
                '${Uri.encodeComponent(entry.key)}=${Uri.encodeComponent(entry.value)}',
          )
          .join('&'),
    );
    try {
      final opened =
          await (widget.openMail?.call(uri) ??
              launchUrl(uri, mode: LaunchMode.externalApplication));
      if (!mounted) return;
      if (opened) {
        _notice('open_mail'.tr);
      } else {
        setState(() => _sending = false);
        await _fallback();
      }
    } catch (_) {
      if (mounted) {
        setState(() => _sending = false);
        await _fallback();
      }
    } finally {
      if (mounted) setState(() => _sending = false);
    }
  }

  void _notice(String text) =>
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(text)));

  Future<void> _copy() async {
    await Clipboard.setData(const ClipboardData(text: _address));
    if (mounted) _notice('email_copied_to_clipboard'.tr);
  }

  Future<void> _fallback() => showModalBottomSheet<void>(
    context: context,
    useSafeArea: true,
    isScrollControlled: true,
    builder: (sheetContext) => SingleChildScrollView(
      padding: const EdgeInsets.all(24),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          const Icon(Icons.mail_outline, size: 40, color: Studio.mint),
          const SizedBox(height: 16),
          Text(
            'no_mail_app_found'.tr,
            textAlign: TextAlign.center,
            style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w600),
          ),
          const SizedBox(height: 12),
          Text('no_mail_app_description'.tr, textAlign: TextAlign.center),
          const SizedBox(height: 16),
          SelectableText(_address),
          const SizedBox(height: 16),
          FilledButton.icon(
            onPressed: () async {
              Navigator.pop(sheetContext);
              await _copy();
            },
            icon: const Icon(Icons.copy),
            label: Text('copied'.tr),
          ),
        ],
      ),
    ),
  );

  @override
  Widget build(BuildContext context) => Theme(
    data: Studio.theme,
    child: Scaffold(
      appBar: AppBar(title: Text('contact_support'.tr)),
      body: SafeArea(
        top: false,
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(24),
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 560),
              child: Form(
                key: _form,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Icon(
                      Icons.support_agent,
                      size: 36,
                      color: Studio.mint,
                    ),
                    const SizedBox(height: 20),
                    Text(
                      'how_can_we_help'.tr,
                      style: const TextStyle(
                        fontSize: 28,
                        height: 1.2,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    const SizedBox(height: 12),
                    Text(
                      'support_description'.tr,
                      style: const TextStyle(
                        fontSize: 16,
                        height: 1.5,
                        color: Studio.muted,
                      ),
                    ),
                    const SizedBox(height: 28),
                    _field(
                      'support-email',
                      'email_address',
                      _email,
                      keyboard: TextInputType.emailAddress,
                      validator: (value) {
                        if (value.isEmpty) return 'please_enter_email'.tr;
                        if (!GetUtils.isEmail(value)) {
                          return 'please_enter_valid_email'.tr;
                        }
                        return null;
                      },
                    ),
                    const SizedBox(height: 20),
                    _field(
                      'support-subject',
                      'subject',
                      _subject,
                      validator: (value) =>
                          value.isEmpty ? 'please_enter_subject'.tr : null,
                    ),
                    const SizedBox(height: 20),
                    _field(
                      'support-message',
                      'message',
                      _message,
                      lines: 5,
                      validator: (value) {
                        if (value.isEmpty) return 'please_enter_message'.tr;
                        if (value.length < 10) return 'message_too_short'.tr;
                        return null;
                      },
                    ),
                    const SizedBox(height: 24),
                    SizedBox(
                      width: double.infinity,
                      child: FilledButton(
                        key: const ValueKey('support-send'),
                        onPressed: _sending ? null : _send,
                        child: _sending
                            ? const SizedBox(
                                width: 24,
                                height: 24,
                                child: CircularProgressIndicator(
                                  strokeWidth: 2,
                                ),
                              )
                            : Text('send_message'.tr),
                      ),
                    ),
                    const SizedBox(height: 16),
                    TextButton.icon(
                      onPressed: _copy,
                      icon: const Icon(Icons.copy_outlined, size: 18),
                      label: const Text(_address),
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

  Widget _field(
    String key,
    String label,
    TextEditingController controller, {
    TextInputType? keyboard,
    int lines = 1,
    required String? Function(String) validator,
  }) => TextFormField(
    key: ValueKey(key),
    controller: controller,
    keyboardType: keyboard,
    maxLines: lines,
    textInputAction: lines == 1
        ? TextInputAction.next
        : TextInputAction.newline,
    validator: (value) => validator(value?.trim() ?? ''),
    decoration: InputDecoration(
      labelText: label.tr,
      filled: true,
      fillColor: Studio.surface,
      alignLabelWithHint: true,
      border: OutlineInputBorder(borderRadius: BorderRadius.circular(16)),
      contentPadding: const EdgeInsets.all(16),
    ),
  );
}
