import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:sheasy/features/auth/login/login_controller.dart';
import 'package:sheasy/features/auth/registration/widgets/auth_gradients.dart';
import 'package:sheasy/features/auth/registration/widgets/auth_primary_button.dart';
import 'package:sheasy/features/auth/registration/widgets/auth_shell.dart';
import 'package:sheasy/l10n/app_localizations.dart';

class LoginStep2PasswordScreen extends ConsumerStatefulWidget {
  final VoidCallback onNext;
  final VoidCallback onBack;

  const LoginStep2PasswordScreen({
    super.key,
    required this.onNext,
    required this.onBack,
  });

  @override
  ConsumerState<LoginStep2PasswordScreen> createState() =>
      _LoginStep2PasswordScreenState();
}

class _LoginStep2PasswordScreenState
    extends ConsumerState<LoginStep2PasswordScreen> {
  final _ctrl = TextEditingController();
  bool _showPass = false;

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  bool get _isValid => _ctrl.text.isNotEmpty;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    return AuthShell(
      gradient: AuthGradients.blue,
      stepIcon: Icons.lock_outlined,
      leading: AuthBackButton(onPressed: widget.onBack),
      stepIndex: 1,
      title: l10n.reg_title_step1,
      subtitle: l10n.login_subtitle_step1,
      body: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 24),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const SizedBox(height: 24),
            AuthInputLabel(l10n.login_password_label),
            const SizedBox(height: 8),
            _PasswordField(
              controller: _ctrl,
              visible: _showPass,
              onToggle: () => setState(() => _showPass = !_showPass),
              onChanged: (v) {
                ref.read(loginProvider.notifier).setPassword(v);
                setState(() {});
              },
            ),
            const SizedBox(height: 8),
            Align(
              alignment: Alignment.centerRight,
              child: TextButton(
                onPressed: () {
                  // TODO: Forgot Password flow
                },
                style: TextButton.styleFrom(
                  padding: EdgeInsets.zero,
                  minimumSize: Size.zero,
                  tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                ),
                child: Text(
                  l10n.login_forgot_password,
                  style: const TextStyle(
                    fontSize: 13,
                    color: Color(0xFF51A2FF),
                  ),
                ),
              ),
            ),
            const SizedBox(height: 220),
            AuthPrimaryButton(
              label: l10n.login_btn,
              onPressed: _isValid ? widget.onNext : null,
              enabledGradient: AuthGradients.blue,
              shadowColor: const Color(0xFF155DFC),
            ),
            const SizedBox(height: 28),
          ],
        ),
      ),
    );
  }
}

class _PasswordField extends StatelessWidget {
  final TextEditingController controller;
  final bool visible;
  final VoidCallback onToggle;
  final ValueChanged<String> onChanged;

  const _PasswordField({
    required this.controller,
    required this.visible,
    required this.onToggle,
    required this.onChanged,
  });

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
          const Icon(Icons.lock_outlined, size: 18, color: Color(0xFF6A7282)),
          const SizedBox(width: 8),
          Expanded(
            child: TextField(
              controller: controller,
              obscureText: !visible,
              onChanged: onChanged,
              style: const TextStyle(
                  fontSize: 16, color: Colors.white, letterSpacing: -0.31),
              decoration: const InputDecoration(
                border: InputBorder.none,
                focusedBorder: InputBorder.none,
                enabledBorder: InputBorder.none,
                isDense: true,
                contentPadding: EdgeInsets.zero,
              ),
            ),
          ),
          GestureDetector(
            onTap: onToggle,
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 12),
              child: Icon(
                visible
                    ? Icons.visibility_off_outlined
                    : Icons.visibility_outlined,
                size: 18,
                color: const Color(0xFF6A7282),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
