import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:sheasy/features/auth/registration/registration_controller.dart';
import 'package:sheasy/features/auth/registration/widgets/auth_gradients.dart';
import 'package:sheasy/features/auth/registration/widgets/auth_primary_button.dart';
import 'package:sheasy/features/auth/registration/widgets/auth_shell.dart';
import 'package:sheasy/l10n/app_localizations.dart';

class Step3PasswordScreen extends ConsumerStatefulWidget {
  final VoidCallback onNext;
  final VoidCallback onBack;

  const Step3PasswordScreen(
      {super.key, required this.onNext, required this.onBack});

  @override
  ConsumerState<Step3PasswordScreen> createState() =>
      _Step3PasswordScreenState();
}

class _Step3PasswordScreenState extends ConsumerState<Step3PasswordScreen> {
  final _passCtrl = TextEditingController();
  final _confirmCtrl = TextEditingController();
  bool _showPass = false;
  bool _showConfirm = false;

  @override
  void dispose() {
    _passCtrl.dispose();
    _confirmCtrl.dispose();
    super.dispose();
  }

  bool get _isValid =>
      _passCtrl.text.length >= 8 && _passCtrl.text == _confirmCtrl.text;

  int _strengthLevel(String pw) {
    final len = pw.length;
    if (len == 0) return 0;
    if (len <= 5) return 1;
    if (len <= 7) return 2;
    if (len <= 11) return 3;
    return 4;
  }

  Color _strengthColor(int level) => switch (level) {
        1 => const Color(0xFFEF4444),
        2 => const Color(0xFFF59E0B),
        3 => const Color(0xFF51A2FF),
        4 => const Color(0xFF10B981),
        _ => Colors.transparent,
      };

  String _strengthLabel(int level, AppLocalizations l10n) => switch (level) {
        1 => l10n.strength_very_weak,
        2 => l10n.strength_weak,
        3 => l10n.strength_good,
        4 => l10n.strength_strong,
        _ => '',
      };

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final level = _strengthLevel(_passCtrl.text);
    final color = _strengthColor(level);
    final confirmMismatch =
        _confirmCtrl.text.isNotEmpty && _passCtrl.text != _confirmCtrl.text;
    final confirmMatch =
        _confirmCtrl.text.isNotEmpty && _passCtrl.text == _confirmCtrl.text;

    return AuthShell(
      gradient: AuthGradients.purple,
      stepIcon: Icons.lock_outlined,
      leading: AuthBackButton(onPressed: widget.onBack),
      stepIndex: 2,
      title: l10n.reg_title_step3,
      subtitle: l10n.reg_subtitle_step3,
      body: SingleChildScrollView(
        padding: const EdgeInsets.symmetric(horizontal: 24),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const SizedBox(height: 24),
            AuthInputLabel(l10n.password_label),
            const SizedBox(height: 8),
            _PasswordField(
              controller: _passCtrl,
              visible: _showPass,
              onToggle: () => setState(() => _showPass = !_showPass),
              onChanged: (v) {
                ref.read(registrationProvider.notifier).setPassword(v);
                setState(() {});
              },
            ),
            if (_passCtrl.text.isNotEmpty) ...[
              const SizedBox(height: 10),
              _StrengthBar(level: level, color: color),
              const SizedBox(height: 4),
              Text(
                _strengthLabel(level, l10n),
                style: TextStyle(fontSize: 12, color: color),
              ),
            ],
            const SizedBox(height: 16),
            AuthInputLabel(l10n.confirm_password_label),
            const SizedBox(height: 8),
            _PasswordField(
              controller: _confirmCtrl,
              visible: _showConfirm,
              onToggle: () => setState(() => _showConfirm = !_showConfirm),
              onChanged: (_) => setState(() {}),
              borderColor: confirmMismatch
                  ? const Color(0xFFEF4444)
                  : confirmMatch
                      ? const Color(0xFF10B981)
                      : const Color(0xFF364153),
              suffixIcon: confirmMismatch
                  ? const Icon(Icons.close, color: Color(0xFFEF4444), size: 18)
                  : confirmMatch
                      ? const Icon(Icons.check,
                          color: Color(0xFF10B981), size: 18)
                      : null,
            ),
            const SizedBox(height: 32),
            AuthPrimaryButton(
              label: l10n.continue_btn,
              onPressed: _isValid ? widget.onNext : null,
              enabledGradient: AuthGradients.purple,
              shadowColor: const Color(0xFF7F22FE),
            ),
            const SizedBox(height: 24),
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
  final Color borderColor;
  final Widget? suffixIcon;

  const _PasswordField({
    required this.controller,
    required this.visible,
    required this.onToggle,
    required this.onChanged,
    this.borderColor = const Color(0xFF364153),
    this.suffixIcon,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      height: 60,
      decoration: BoxDecoration(
        color: const Color(0xFF1E2939),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: borderColor, width: 2),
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
          if (suffixIcon != null) suffixIcon!,
          GestureDetector(
            onTap: onToggle,
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 12),
              child: Icon(
                visible ? Icons.visibility_off_outlined : Icons.visibility_outlined,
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

class _StrengthBar extends StatelessWidget {
  final int level;
  final Color color;

  const _StrengthBar({required this.level, required this.color});

  @override
  Widget build(BuildContext context) {
    return Row(
      children: List.generate(4, (i) {
        final active = i < level;
        return Expanded(
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 250),
            margin: EdgeInsets.only(right: i < 3 ? 4 : 0),
            height: 4,
            decoration: BoxDecoration(
              color: active ? color : const Color(0xFF1E2939),
              borderRadius: BorderRadius.circular(2),
            ),
          ),
        );
      }),
    );
  }
}
