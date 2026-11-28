import 'package:flutter/material.dart';
import 'package:sheasy/features/auth/login/step1_phone_screen.dart';
import 'package:sheasy/features/auth/login/step2_password_screen.dart';
import 'package:sheasy/features/auth/login/step3_welcome_screen.dart';
import 'package:sheasy/core/navigation/main_shell.dart';

class LoginFlow extends StatefulWidget {
  const LoginFlow({super.key});

  @override
  State<LoginFlow> createState() => _LoginFlowState();
}

class _LoginFlowState extends State<LoginFlow> {
  int _page = 0;

  void _next() => setState(() => _page = (_page + 1).clamp(0, 2));

  void _back() {
    if (_page == 0) {
      Navigator.of(context).pop();
    } else {
      setState(() => _page = (_page - 1).clamp(0, 2));
    }
  }

  void _goHome() {
    Navigator.of(context).pushReplacement(
      PageRouteBuilder(
        transitionDuration: const Duration(milliseconds: 400),
        pageBuilder: (_, __, ___) => const MainShell(),
        transitionsBuilder: (_, anim, __, child) =>
            FadeTransition(opacity: anim, child: child),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final screens = [
      LoginStep1PhoneScreen(onNext: _next, onBack: _back),
      LoginStep2PasswordScreen(onNext: _next, onBack: _back),
      LoginStep3WelcomeScreen(onDone: _goHome),
    ];

    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) _back();
      },
      child: AnimatedSwitcher(
        duration: const Duration(milliseconds: 260),
        reverseDuration: const Duration(milliseconds: 200),
        transitionBuilder: (child, anim) {
          final isForward = (child.key as ValueKey<int>?)?.value == _page;
          final offset =
              isForward ? const Offset(1.0, 0) : const Offset(-1.0, 0);
          return SlideTransition(
            position: Tween<Offset>(begin: offset, end: Offset.zero).animate(
                CurvedAnimation(parent: anim, curve: Curves.easeOutCubic)),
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
