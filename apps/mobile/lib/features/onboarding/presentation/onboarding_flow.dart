import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:sheasy/core/providers/api_providers.dart';
import 'package:sheasy/core/theme/tokens.dart';
import 'package:sheasy/core/widgets/fade_swap.dart';
import 'package:sheasy/features/onboarding/domain/onboarding_providers.dart';
import 'package:sheasy/features/onboarding/presentation/hours_step.dart';
import 'package:sheasy/features/onboarding/presentation/name_step.dart';
import 'package:sheasy/features/onboarding/presentation/sector_step.dart';
import 'package:sheasy/features/onboarding/presentation/welcome_screen.dart';

/// UI-22 rule 1: Sector → Name + phone → Hours → Welcome. The steps stay
/// alive in an IndexedStack, so Back keeps what was entered (A-onboarding §2).
class OnboardingFlow extends ConsumerStatefulWidget {
  const OnboardingFlow({super.key, this.initialName});

  /// Name from the sign-in provider (social sign-in PR, D-89 / D-91).
  final String? initialName;

  @override
  ConsumerState<OnboardingFlow> createState() => _OnboardingFlowState();
}

class _OnboardingFlowState extends ConsumerState<OnboardingFlow> {
  int _step = 0;
  late String? _displayName =
      ref.read(currentMeProvider)?.profile.displayName;

  void _go(int step) => setState(() => _step = step);

  void _welcome() => Navigator.of(context).pushReplacement(MaterialPageRoute<void>(
      builder: (_) => WelcomeScreen(firstName: firstNameOf(_displayName))));

  @override
  Widget build(BuildContext context) {
    final profile = ref.read(currentMeProvider)?.profile;
    return PopScope(
      canPop: _step == 0,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop && _step > 0) _go(_step - 1);
      },
      child: ColoredBox(
        color: context.tokens.bgScreen, // behind the step that fades in
        child: FadeSwap(
          of: _step,
          child: IndexedStack(
            index: _step,
            children: [
              SectorStep(onDone: () => _go(1)),
              NameStep(
                initialName: widget.initialName ?? profile?.displayName,
                initialPhone: profile?.contactPhone,
                onBack: () => _go(0),
                onDone: (me) {
                  if (me != null) _displayName = me.profile.displayName;
                  _go(2);
                },
              ),
              HoursStep(onBack: () => _go(1), onDone: _welcome),
            ],
          ),
        ),
      ),
    );
  }
}
