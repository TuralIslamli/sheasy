import 'package:flutter/material.dart';
import 'package:sheasy/core/theme/text_styles.dart';
import 'package:sheasy/core/theme/tokens.dart';

enum AuthBannerKind { error, warning, info }

/// Banner slot of the sign-in screens (A2 §3): icon + text, optional extra
/// line (countdown, retry button). The text is a live region; the extra
/// line is not, so a countdown is not announced every second (A2 §7).
class AuthBanner extends StatelessWidget {
  const AuthBanner({
    super.key,
    required this.kind,
    required this.icon,
    required this.text,
    this.extra,
  });

  final AuthBannerKind kind;
  final IconData icon;
  final String text;
  final Widget? extra;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    final (bg, fg) = switch (kind) {
      AuthBannerKind.error => (t.statusErrorSubtle, t.statusError),
      AuthBannerKind.warning => (t.statusWarningSubtle, t.statusWarning),
      AuthBannerKind.info => (t.statusInfoSubtle, t.textAccent),
    };
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(
          vertical: AppSpace.s3, horizontal: AppSpace.s4),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(AppRadius.lg),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icon, size: AppSize.iconMd, color: fg),
          const SizedBox(width: AppSpace.s3),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Semantics(
                  // Its own node: in a list it would merge with [extra].
                  container: true,
                  liveRegion: true,
                  child: Text(text,
                      style:
                          AppTextStyles.bodySm().copyWith(color: t.textPrimary)),
                ),
                if (extra != null) ...[
                  const SizedBox(height: AppSpace.s1),
                  extra!,
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }
}
