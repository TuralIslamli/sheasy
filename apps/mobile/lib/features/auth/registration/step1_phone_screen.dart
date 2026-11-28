import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:sheasy/core/providers/locale_provider.dart';
import 'package:sheasy/features/auth/login/login_flow.dart';
import 'package:sheasy/features/auth/registration/registration_controller.dart';
import 'package:sheasy/features/auth/registration/widgets/auth_gradients.dart';
import 'package:sheasy/features/auth/registration/widgets/auth_primary_button.dart';
import 'package:sheasy/features/auth/registration/widgets/auth_shell.dart';
import 'package:sheasy/l10n/app_localizations.dart';

class Step1PhoneScreen extends ConsumerStatefulWidget {
  final VoidCallback onNext;
  const Step1PhoneScreen({super.key, required this.onNext});

  @override
  ConsumerState<Step1PhoneScreen> createState() => _Step1PhoneScreenState();
}

class _Step1PhoneScreenState extends ConsumerState<Step1PhoneScreen> {
  final _ctrl = TextEditingController();
  bool _valid = false;

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  void _onChange(String formatted) {
    final digits = formatted.replaceAll(RegExp(r'\D'), '');
    setState(() => _valid = digits.length == 9);
    ref.read(registrationProvider.notifier).setPhone('+994$digits');
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    return AuthShell(
      gradient: AuthGradients.blue,
      stepIcon: Icons.phone_outlined,
      trailing: const _GlobeButton(),
      stepIndex: 0,
      title: l10n.reg_title_step1,
      subtitle: l10n.reg_subtitle_step1,
      body: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 24),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const SizedBox(height: 24),
            AuthInputLabel(l10n.reg_phone_label),
            const SizedBox(height: 8),
            _PhoneField(controller: _ctrl, onChanged: _onChange),
            const SizedBox(height: 8),
            Text(
              l10n.phone_helper,
              style: const TextStyle(fontSize: 12, color: Color(0xFF99A1AF)),
            ),
            const SizedBox(height: 32),
            AuthPrimaryButton(
              label: l10n.continue_btn,
              onPressed: _valid ? widget.onNext : null,
              enabledGradient: AuthGradients.blue,
              shadowColor: const Color(0xFF155DFC),
            ),
            const SizedBox(height: 12),
            Center(
              child: TextButton(
                onPressed: () => Navigator.of(context).push(
                  MaterialPageRoute(builder: (_) => const LoginFlow()),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const Icon(Icons.arrow_forward,
                        size: 15, color: Color(0xFF99A1AF)),
                    const SizedBox(width: 4),
                    Text(
                      l10n.already_have_account,
                      style: const TextStyle(
                          fontSize: 14, color: Color(0xFF99A1AF)),
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 16),
          ],
        ),
      ),
    );
  }
}

class _PhoneFormatter extends TextInputFormatter {
  @override
  TextEditingValue formatEditUpdate(
      TextEditingValue old, TextEditingValue newVal) {
    final digits = newVal.text.replaceAll(RegExp(r'\D'), '');
    final limited = digits.length > 9 ? digits.substring(0, 9) : digits;
    final buf = StringBuffer();
    for (int i = 0; i < limited.length; i++) {
      if (i == 2) buf.write(' ');
      if (i == 5) buf.write('-');
      if (i == 7) buf.write('-');
      buf.write(limited[i]);
    }
    final text = buf.toString();
    return TextEditingValue(
      text: text,
      selection: TextSelection.collapsed(offset: text.length),
    );
  }
}

class _PhoneField extends StatelessWidget {
  final TextEditingController controller;
  final ValueChanged<String> onChanged;
  const _PhoneField({required this.controller, required this.onChanged});

  @override
  Widget build(BuildContext context) {
    return Container(
      height: 60,
      decoration: BoxDecoration(
        color: const Color(0xFF1E2939),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: const Color(0xFF364153), width: 2),
      ),
      child: Row(
        children: [
          const SizedBox(width: 16),
          const Icon(Icons.phone_outlined, size: 18, color: Color(0xFF6A7282)),
          const SizedBox(width: 8),
          const Text(
            '+994 ',
            style: TextStyle(
                fontSize: 16, color: Colors.white, letterSpacing: -0.31),
          ),
          Expanded(
            child: TextField(
              controller: controller,
              keyboardType: TextInputType.phone,
              inputFormatters: [
                FilteringTextInputFormatter.digitsOnly,
                _PhoneFormatter(),
              ],
              onChanged: onChanged,
              style: const TextStyle(
                  fontSize: 16, color: Colors.white, letterSpacing: -0.31),
              decoration: const InputDecoration(
                border: InputBorder.none,
                focusedBorder: InputBorder.none,
                enabledBorder: InputBorder.none,
                hintText: '__ ___-__-__',
                hintStyle: TextStyle(fontSize: 16, color: Color(0xFF4A5565)),
                isDense: true,
                contentPadding: EdgeInsets.zero,
              ),
            ),
          ),
          const SizedBox(width: 16),
        ],
      ),
    );
  }
}

class _GlobeButton extends ConsumerWidget {
  const _GlobeButton();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return GestureDetector(
      onTap: () => ref.read(localeProvider.notifier).cycleLanguage(),
      child: Container(
        width: 36,
        height: 36,
        decoration: const BoxDecoration(
          color: Color(0x33FFFFFF),
          shape: BoxShape.circle,
        ),
        child: const Icon(Icons.language, color: Colors.white, size: 18),
      ),
    );
  }
}
