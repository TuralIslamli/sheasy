import 'package:flutter/material.dart';
import 'package:sheasy/features/auth/registration/step1_phone_screen.dart';
import 'package:sheasy/features/auth/registration/step2_otp_screen.dart';
import 'package:sheasy/features/auth/registration/step3_password_screen.dart';
import 'package:sheasy/features/auth/registration/step4_sector_screen.dart';
import 'package:sheasy/features/auth/registration/step5_welcome_screen.dart';
import 'package:sheasy/core/navigation/main_shell.dart';

class RegistrationFlow extends StatefulWidget {
  const RegistrationFlow({super.key});

  @override
  State<RegistrationFlow> createState() => _RegistrationFlowState();
}

class _RegistrationFlowState extends State<RegistrationFlow> {
  int _page = 0;

  void _next() => setState(() => _page = (_page + 1).clamp(0, 4));
  void _back() => setState(() => _page = (_page - 1).clamp(0, 4));

  void _goHome() {
    Navigator.of(context).pushReplacement(
      PageRouteBuilder(
        transitionDuration: const Duration(milliseconds: 400),
        pageBuilder: (_, __, ___) => const MainShell(),
        transitionsBuilder: (_, anim, __, child) => FadeTransition(
          opacity: anim,
          child: child,
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final screens = [
      Step1PhoneScreen(onNext: _next),
      Step2OtpScreen(onNext: _next, onBack: _back),
      Step3PasswordScreen(onNext: _next, onBack: _back),
      Step4SectorScreen(onNext: _next, onBack: _back),
      Step5WelcomeScreen(onDone: _goHome),
    ];

    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop && _page > 0) _back();
      },
      child: AnimatedSwitcher(
        duration: const Duration(milliseconds: 320),
        reverseDuration: const Duration(milliseconds: 220),
        transitionBuilder: (child, anim) {
          final isForward =
              (child.key as ValueKey<int>?)?.value == _page;
          final offset = isForward
              ? const Offset(1.0, 0)
              : const Offset(-1.0, 0);
          return SlideTransition(
            position: Tween<Offset>(begin: offset, end: Offset.zero)
                .animate(CurvedAnimation(
                    parent: anim, curve: Curves.easeOutCubic)),
            child: FadeTransition(opacity: anim, child: child),
          );
        },
        child: KeyedSubtree(
          key: ValueKey<int>(_page),
          child: screens[_page],
        ),
      ),
    );
  }
}
