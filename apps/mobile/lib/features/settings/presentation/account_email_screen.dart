import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:sheasy/core/api/api_error.dart';
import 'package:sheasy/core/providers/api_providers.dart';
import 'package:sheasy/core/theme/text_styles.dart';
import 'package:sheasy/core/theme/tokens.dart';
import 'package:sheasy/core/widgets/primary_button.dart';
import 'package:sheasy/core/widgets/state_message.dart';
import 'package:sheasy/features/settings/presentation/email_change_screen.dart';
import 'package:sheasy/l10n/app_localizations.dart';

/// «E-poçt»: current address, Apple relay note, sign-in methods, change.
class AccountEmailScreen extends ConsumerWidget {
  const AccountEmailScreen({super.key});

  String _method(AppLocalizations l, String m) => switch (m) {
        'google' => l.sign_in_method_google,
        'apple' => l.sign_in_method_apple,
        _ => l.sign_in_method_email,
      };

  IconData _icon(String m) => switch (m) {
        'google' || 'apple' => LucideIcons.link,
        _ => LucideIcons.mail,
      };

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l = AppLocalizations.of(context);
    final t = context.tokens;
    final me = ref.watch(meProvider);
    onBackOnline(ref, () {
      final v = ref.read(meProvider);
      // The shell may have asked already: not twice.
      if (v.hasError && !v.isLoading) ref.invalidate(meProvider);
    });

    return Scaffold(
      backgroundColor: t.bgScreen,
      appBar: AppBar(
        backgroundColor: t.bgScreen,
        elevation: 0,
        leading: BackButton(color: t.textPrimary),
        title: Text(l.settings_email,
            style: AppTextStyles.titleSm().copyWith(color: t.textPrimary)),
      ),
      body: SafeArea(
        child: me.when(
          skipLoadingOnRefresh: !me.hasError,
          loading: () => const Center(child: CircularProgressIndicator()),
          error: (e, _) => Padding(
            padding: const EdgeInsets.all(AppSpace.screenX),
            child: StateMessage(
              icon: LucideIcons.wifiOff,
              error: true,
              title: e is ApiError ? apiErrorText(l, e.messageKey) : l.error_generic,
              action: SecondaryButton(
                  label: l.retry,
                  icon: LucideIcons.refreshCw,
                  onPressed: () => ref.invalidate(meProvider)),
            ),
          ),
          data: (m) => ListView(
            padding: const EdgeInsets.all(AppSpace.screenX),
            children: [
              Text(m.email,
                  style: AppTextStyles.titleSm().copyWith(color: t.textPrimary)),
              if (m.emailIsPrivateRelay)
                Padding(
                  padding: const EdgeInsets.only(top: AppSpace.s1),
                  child: Text(l.email_private_relay,
                      style: AppTextStyles.bodySm()
                          .copyWith(color: t.textSecondary)),
                ),
              const SizedBox(height: AppSpace.s6),
              Text(l.settings_sign_in_methods,
                  style: AppTextStyles.labelLg().copyWith(color: t.textPrimary)),
              const SizedBox(height: AppSpace.s2),
              for (final method in m.signInMethods)
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: AppSpace.s2),
                  child: Row(children: [
                    Icon(_icon(method),
                        size: AppSize.iconMd, color: t.textSecondary),
                    const SizedBox(width: AppSpace.s3),
                    Text(_method(l, method),
                        style: AppTextStyles.bodyMd()
                            .copyWith(color: t.textPrimary)),
                  ]),
                ),
              const SizedBox(height: AppSpace.s6),
              PrimaryButton(
                label: l.email_change_cta,
                busy: false,
                onPressed: () => Navigator.of(context).push(
                    MaterialPageRoute<void>(
                        builder: (_) => const EmailChangeScreen())),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
