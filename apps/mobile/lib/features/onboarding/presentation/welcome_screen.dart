import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:sheasy/core/api/api_error.dart';
import 'package:sheasy/core/navigation/main_shell.dart';
import 'package:sheasy/core/providers/api_providers.dart';
import 'package:sheasy/core/theme/text_styles.dart';
import 'package:sheasy/core/theme/tokens.dart';
import 'package:sheasy/core/widgets/message.dart';
import 'package:sheasy/core/widgets/two_anchors_icon.dart';
import 'package:sheasy/features/onboarding/domain/onboarding_providers.dart';
import 'package:sheasy/core/widgets/primary_button.dart';
import 'package:sheasy/features/onboarding/presentation/widgets/retry_snack.dart';
import 'package:sheasy/l10n/app_localizations.dart';

/// A-onboarding §6: «Başlayaq» → `PATCH {onboardingCompleted:true}` once → Home.
class WelcomeScreen extends ConsumerStatefulWidget {
  const WelcomeScreen({super.key, this.firstName});

  final String? firstName;

  @override
  ConsumerState<WelcomeScreen> createState() => _WelcomeScreenState();
}

class _WelcomeScreenState extends ConsumerState<WelcomeScreen> {
  bool _sending = false;

  Future<void> _start() async {
    if (_sending) return;
    setState(() => _sending = true);
    try {
      await ref
          .read(onboardingRepositoryProvider)
          .updateProfile({'onboardingCompleted': true});
      ref.invalidate(meProvider);
      if (!mounted) return;
      Navigator.of(context).pushAndRemoveUntil(
          MaterialPageRoute<void>(builder: (_) => const MainShell()), (_) => false);
    } on ApiError catch (e) {
      if (!mounted) return;
      setState(() => _sending = false);
      showRetrySnack(context, e, _start);
    }
  }

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    final t = context.tokens;
    final name = widget.firstName;
    return PopScope(
      canPop: false,
      child: MessageAboveBlock(
        child: Scaffold(
        backgroundColor: t.bgScreen,
        body: SafeArea(
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: AppSpace.screenX),
            child: Column(children: [
              Expanded(
                child: Center(
                  child: Column(mainAxisSize: MainAxisSize.min, children: [
                    const TwoAnchorsIcon(size: 88),
                    const SizedBox(height: AppSpace.s6),
                    Text(
                      name == null ? l.welcome_no_name : l.welcome_named(name),
                      textAlign: TextAlign.center,
                      style: AppTextStyles.titleXl().copyWith(color: t.textPrimary),
                    ),
                    const SizedBox(height: AppSpace.s2),
                    ConstrainedBox(
                      constraints: const BoxConstraints(maxWidth: 300),
                      child: Text(l.welcome_body,
                          textAlign: TextAlign.center,
                          style: AppTextStyles.bodyMd()
                              .copyWith(color: t.textSecondary)),
                    ),
                  ]),
                ),
              ),
              PinnedBlock(
                child: Padding(
                  padding: const EdgeInsets.only(bottom: AppSpace.s4),
                  child: PrimaryButton(
                      label: l.welcome_cta, busy: _sending, onPressed: _start),
                ),
              ),
            ]),
          ),
        ),
      )),
    );
  }
}
