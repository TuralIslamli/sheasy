import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:pinput/pinput.dart';
import 'package:sheasy/features/auth/registration/registration_controller.dart';
import 'package:sheasy/features/auth/registration/widgets/auth_gradients.dart';
import 'package:sheasy/features/auth/registration/widgets/auth_primary_button.dart';
import 'package:sheasy/features/auth/registration/widgets/auth_shell.dart';
import 'package:sheasy/l10n/app_localizations.dart';

class Step2OtpScreen extends ConsumerStatefulWidget {
  final VoidCallback onNext;
  final VoidCallback onBack;

  const Step2OtpScreen({super.key, required this.onNext, required this.onBack});

  @override
  ConsumerState<Step2OtpScreen> createState() => _Step2OtpScreenState();
}

class _Step2OtpScreenState extends ConsumerState<Step2OtpScreen> {
  static const _otpLength = 6;
  static const _resendSeconds = 60;

  String _pin = '';
  int _remaining = _resendSeconds;
  Timer? _timer;

  @override
  void initState() {
    super.initState();
    _startTimer();
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  void _startTimer() {
    _timer?.cancel();
    setState(() => _remaining = _resendSeconds);
    _timer = Timer.periodic(const Duration(seconds: 1), (t) {
      if (_remaining <= 1) {
        t.cancel();
        setState(() => _remaining = 0);
      } else {
        setState(() => _remaining--);
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final reg = ref.watch(registrationProvider);
    final canResend = _remaining == 0;

    final defaultTheme = PinTheme(
      width: 48,
      height: 56,
      textStyle: const TextStyle(
        fontSize: 22,
        fontWeight: FontWeight.w600,
        color: Colors.white,
      ),
      decoration: BoxDecoration(
        color: const Color(0xFF1E2939),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: const Color(0xFF364153), width: 2),
      ),
    );

    final focusedTheme = defaultTheme.copyWith(
      decoration: defaultTheme.decoration!.copyWith(
        border: Border.all(color: const Color(0xFF155DFC), width: 2),
      ),
    );

    return AuthShell(
      gradient: AuthGradients.blue,
      stepIcon: Icons.shield_outlined,
      leading: AuthBackButton(onPressed: widget.onBack),
      stepIndex: 1,
      title: l10n.reg_title_step2,
      subtitle: l10n.reg_subtitle_step2,
      body: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 24),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const SizedBox(height: 24),
            AuthInputLabel(l10n.sms_code_label),
            const SizedBox(height: 16),
            Row(
              children: [
                Expanded(
                  child: Pinput(
                    length: _otpLength,
                    defaultPinTheme: defaultTheme,
                    focusedPinTheme: focusedTheme,
                    hapticFeedbackType: HapticFeedbackType.lightImpact,
                    onChanged: (v) {
                      setState(() => _pin = v);
                      ref.read(registrationProvider.notifier).setOtp(v);
                    },
                    separatorBuilder: (_) => const SizedBox(width: 8),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 16),
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text(
                  reg.phone.isEmpty ? '' : reg.phone,
                  style: const TextStyle(
                      fontSize: 13, color: Color(0xFF99A1AF)),
                ),
                canResend
                    ? GestureDetector(
                        onTap: _startTimer,
                        child: Text(
                          l10n.resend_code,
                          style: const TextStyle(
                            fontSize: 13,
                            color: Color(0xFF155DFC),
                            fontWeight: FontWeight.w500,
                          ),
                        ),
                      )
                    : Row(
                        children: [
                          SizedBox(
                            width: 18,
                            height: 18,
                            child: CircularProgressIndicator(
                              value: _remaining / _resendSeconds,
                              strokeWidth: 2,
                              color: const Color(0xFF155DFC),
                              backgroundColor: const Color(0xFF364153),
                            ),
                          ),
                          const SizedBox(width: 6),
                          Text(
                            '0:${_remaining.toString().padLeft(2, '0')}',
                            style: const TextStyle(
                                fontSize: 13, color: Color(0xFF99A1AF)),
                          ),
                        ],
                      ),
              ],
            ),
            const SizedBox(height: 32),
            AuthPrimaryButton(
              label: l10n.continue_btn,
              onPressed: _pin.length == _otpLength ? widget.onNext : null,
              enabledGradient: AuthGradients.blue,
              shadowColor: const Color(0xFF155DFC),
            ),
            const SizedBox(height: 24),
          ],
        ),
      ),
    );
  }
}
