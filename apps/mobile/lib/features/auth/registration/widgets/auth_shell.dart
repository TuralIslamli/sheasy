import 'package:flutter/material.dart';
import 'package:sheasy/features/auth/registration/widgets/step_indicator.dart';

class AuthShell extends StatelessWidget {
  final LinearGradient gradient;
  final IconData stepIcon;
  final Widget? leading;
  final Widget? trailing;
  final int stepIndex;
  final String title;
  final String subtitle;
  final Widget? topBadge;
  final Widget body;
  final Widget? bottomBar;

  const AuthShell({
    super.key,
    required this.gradient,
    required this.stepIcon,
    this.leading,
    this.trailing,
    required this.stepIndex,
    required this.title,
    required this.subtitle,
    this.topBadge,
    required this.body,
    this.bottomBar,
  });

  @override
  Widget build(BuildContext context) {
    final screenH = MediaQuery.of(context).size.height;
    final topH = screenH * 0.38;

    return Scaffold(
      backgroundColor: const Color(0xFF030712),
      resizeToAvoidBottomInset: true,
      body: Column(
        children: [
          SizedBox(
            height: topH,
            child: Container(
              width: double.infinity,
              decoration: BoxDecoration(gradient: gradient),
              clipBehavior: Clip.hardEdge,
              child: Stack(
                children: [
                  // Decorative circles
                  const Positioned(
                    right: -16,
                    top: -40,
                    child: _DecorCircle(176),
                  ),
                  const Positioned(
                    left: -24,
                    bottom: -20,
                    child: _DecorCircle(128),
                  ),
                  // Content
                  SafeArea(
                    bottom: false,
                    child: Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 24),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const SizedBox(height: 8),
                          _TopBar(
                            leading: leading,
                            trailing: trailing,
                            stepIndex: stepIndex,
                          ),
                          const SizedBox(height: 18),
                          _IconBox(icon: stepIcon),
                          const SizedBox(height: 14),
                          Text(
                            title,
                            style: const TextStyle(
                              fontSize: 26,
                              fontWeight: FontWeight.w700,
                              color: Colors.white,
                              letterSpacing: 0.22,
                            ),
                          ),
                          const SizedBox(height: 6),
                          Text(
                            subtitle,
                            style: const TextStyle(
                              fontSize: 14,
                              color: Color(0xBFFFFFFF),
                              letterSpacing: -0.15,
                            ),
                          ),
                          if (topBadge != null) ...[
                            const SizedBox(height: 10),
                            topBadge!,
                          ],
                        ],
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
          Expanded(
            child: Column(
              children: [
                Expanded(
                  child: SingleChildScrollView(
                    physics: const ClampingScrollPhysics(),
                    child: body,
                  ),
                ),
                if (bottomBar != null) bottomBar!,
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _TopBar extends StatelessWidget {
  final Widget? leading;
  final Widget? trailing;
  final int stepIndex;

  const _TopBar({this.leading, this.trailing, required this.stepIndex});

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        leading ?? const SizedBox(width: 36),
        StepIndicator(currentStep: stepIndex),
        trailing ?? const SizedBox(width: 36),
      ],
    );
  }
}

class _IconBox extends StatelessWidget {
  final IconData icon;
  const _IconBox({required this.icon});

  @override
  Widget build(BuildContext context) {
    return Container(
      width: 64,
      height: 64,
      decoration: BoxDecoration(
        color: const Color(0x33FFFFFF),
        borderRadius: BorderRadius.circular(16),
      ),
      child: Icon(icon, color: Colors.white, size: 30),
    );
  }
}

class _DecorCircle extends StatelessWidget {
  final double size;
  const _DecorCircle(this.size);

  @override
  Widget build(BuildContext context) {
    return Container(
      width: size,
      height: size,
      decoration: const BoxDecoration(
        color: Color(0x1AFFFFFF),
        shape: BoxShape.circle,
      ),
    );
  }
}

// ── Shared nav buttons ────────────────────────────────────────────────────────

class AuthBackButton extends StatelessWidget {
  final VoidCallback onPressed;
  const AuthBackButton({super.key, required this.onPressed});

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onPressed,
      child: Container(
        width: 36,
        height: 36,
        decoration: const BoxDecoration(
          color: Color(0x33FFFFFF),
          shape: BoxShape.circle,
        ),
        child: const Icon(Icons.chevron_left, color: Colors.white, size: 22),
      ),
    );
  }
}

// Input label style used in all steps
class AuthInputLabel extends StatelessWidget {
  final String text;
  const AuthInputLabel(this.text, {super.key});

  @override
  Widget build(BuildContext context) {
    return Text(
      text.toUpperCase(),
      style: const TextStyle(
        fontSize: 11,
        fontWeight: FontWeight.w700,
        color: Color(0xFF6A7282),
        letterSpacing: 1.16,
      ),
    );
  }
}
