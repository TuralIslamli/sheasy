import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:sheasy/core/providers/api_providers.dart';
import 'package:sheasy/core/theme/text_styles.dart';
import 'package:sheasy/core/theme/tokens.dart';
import 'package:sheasy/core/widgets/message.dart';
import 'package:sheasy/core/widgets/two_anchors_icon.dart';
import 'package:sheasy/features/auth/domain/sign_in_providers.dart';
import 'package:sheasy/features/auth/presentation/email_code_screen.dart';
import 'package:sheasy/features/auth/presentation/email_entry_screen.dart';
import 'package:sheasy/features/auth/presentation/widgets/auth_banner.dart';
import 'package:sheasy/features/auth/presentation/widgets/legal_accept_line.dart';
import 'package:sheasy/features/auth/presentation/widgets/social_sign_in_button.dart';
import 'package:sheasy/l10n/app_localizations.dart';

/// A2 §3. Until AUTH-02 only «E-poçt ilə davam et» is shown (D-89).
class SignInScreen extends ConsumerWidget {
  const SignInScreen({super.key});

  Future<void> _continueWithEmail(BuildContext context, WidgetRef ref) async {
    ref.read(legalProvider.notifier).clearMismatch();
    final nav = Navigator.of(context);
    final pending = ref.read(pendingChallengeProvider);
    final reopen = pending != null && !pending.isExpired;
    final email = reopen
        ? pending.email
        : ref.read(emailChangeUncertainProvider)
            ? ''
            : await ref.read(sessionStoreProvider).lastEmail() ?? '';
    nav.push(MaterialPageRoute<void>(
        builder: (_) => EmailEntryScreen(initialEmail: email)));
    // After LEGAL_VERSION_MISMATCH: back to the same challenge (UI-21).
    if (reopen) {
      nav.push(MaterialPageRoute<void>(
          builder: (_) => EmailCodeScreen(email: pending.email)));
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l = AppLocalizations.of(context);
    final t = context.tokens;
    final legal = ref.watch(legalProvider);
    final small = MediaQuery.sizeOf(context).height < 700;

    final Widget? banner = legal.failed
        ? AuthBanner(
            kind: AuthBannerKind.error,
            icon: LucideIcons.wifiOff,
            text: l.err_network,
            extra: Padding(
              padding: const EdgeInsets.only(top: AppSpace.s1),
              child: OutlinedButton.icon(
                style: OutlinedButton.styleFrom(
                  minimumSize: const Size(0, AppSize.touchTargetMin),
                  foregroundColor: t.textPrimary,
                  side: BorderSide(color: t.borderStrong),
                  shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(AppRadius.md)),
                ),
                // The fading banner can still be tapped: one request.
                onPressed: () {
                  if (ref.read(legalProvider).loading) return;
                  ref.read(legalProvider.notifier).load();
                },
                icon: const Icon(LucideIcons.refreshCw, size: AppSize.iconSm),
                label: Text(l.retry, style: AppTextStyles.labelSmStrong()),
              ),
            ),
          )
        : legal.outdated
            ? AuthBanner(
                kind: AuthBannerKind.warning,
                icon: LucideIcons.info,
                text: l.err_legal_version,
              )
            : null;

    return MessageAboveBlock(
      child: Scaffold(
      backgroundColor: t.bgScreen,
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: AppSpace.screenX),
          child: Column(
            children: [
              Expanded(
                child: Center(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      TwoAnchorsIcon(size: small ? 64 : 80),
                      const SizedBox(height: AppSpace.s3 + 12),
                      ExcludeSemantics(
                        child: Text('sheasy',
                            style: AppTextStyles.wordmark(size: small ? 36 : 44)
                                .copyWith(color: t.textPrimary)),
                      ),
                      const SizedBox(height: AppSpace.s3),
                      Text(
                        l.auth_slogan,
                        maxLines: 2,
                        textAlign: TextAlign.center,
                        style: AppTextStyles.bodyMd()
                            .copyWith(color: t.textSecondary),
                      ),
                    ],
                  ),
                ),
              ),
              AnimatedSwitcher(
                duration: const Duration(milliseconds: 200),
                child: banner == null
                    ? const SizedBox.shrink()
                    : Padding(
                        key: ValueKey(legal.failed),
                        padding: const EdgeInsets.only(bottom: AppSpace.s4),
                        child: banner,
                      ),
              ),
              PinnedBlock(
                child: Column(children: [
                  SocialSignInButton(
                    variant: SocialSignInVariant.email,
                    label: l.auth_continue_email,
                    onPressed: legal.versions == null || legal.loading
                        ? null
                        : () => _continueWithEmail(context, ref),
                  ),
                  const SizedBox(height: AppSpace.s4),
                  if (legal.loading)
                    SizedBox(
                      height: 36,
                      child: Center(
                        child: Semantics(
                          label: l.a11y_loading,
                          child: SizedBox.square(
                            dimension: 20,
                            child: CircularProgressIndicator(
                                strokeWidth: 2.5, color: t.textSecondary),
                          ),
                        ),
                      ),
                    )
                  else
                    const LegalAcceptLine(),
                ]),
              ),
            ],
          ),
        ),
      ),
    ));
  }
}
