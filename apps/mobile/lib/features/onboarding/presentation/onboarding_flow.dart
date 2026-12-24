import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:sheasy/core/api/api_error.dart';
import 'package:sheasy/core/providers/api_providers.dart';
import 'package:sheasy/core/theme/tokens.dart';
import 'package:sheasy/core/widgets/fade_swap.dart';
import 'package:sheasy/core/widgets/work_hours_picker.dart';
import 'package:sheasy/features/onboarding/domain/onboarding_providers.dart';
import 'package:sheasy/features/onboarding/presentation/hours_step.dart';
import 'package:sheasy/features/onboarding/presentation/name_step.dart';
import 'package:sheasy/features/onboarding/presentation/sector_step.dart';
import 'package:sheasy/features/onboarding/presentation/welcome_screen.dart';
import 'package:sheasy/features/schedule/domain/working_hours_providers.dart';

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

  /// What the hours step starts with; null while the saved week is read.
  WorkHours? _hours;
  ApiError? _hoursError;

  /// The saved week does not fit the step: it is left as it is (TECH-138).
  bool _skipHours = false;
  bool _left = false;

  @override
  void initState() {
    super.initState();
    final me = ref.read(currentMeProvider);
    if (me == null || me.bookingReadiness.missing.contains('working_hours')) {
      _hours = WorkHours.initial;
    } else {
      _loadHours();
    }
  }

  Future<void> _loadHours() async {
    try {
      // Not [workingHoursProvider]: it would keep this week for the session.
      final week = await ref.read(workingHoursRepositoryProvider).get();
      if (!mounted) return;
      setState(() {
        _hours = savedWorkHours(week);
        _skipHours = _hours == null;
      });
      if (_skipHours && _step == 2) _welcome();
    } on ApiError catch (e) {
      if (mounted) setState(() => _hoursError = e);
    }
  }

  void _retryHours() {
    if (_hoursError == null) return; // two taps in one frame
    setState(() => _hoursError = null);
    _loadHours();
  }

  void _go(int step) => setState(() => _step = step);

  void _welcome() {
    if (_left) return; // «Keç» and a late week that skips the step
    _left = true;
    Navigator.of(context).pushReplacement(MaterialPageRoute<void>(
        builder: (_) => WelcomeScreen(firstName: firstNameOf(_displayName))));
  }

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
              SectorStep(
                  saved: profile?.sectors ?? const [], onDone: () => _go(1)),
              NameStep(
                initialName: widget.initialName ?? profile?.displayName,
                initialPhone: profile?.contactPhone,
                savedName: profile?.displayName,
                onBack: () => _go(0),
                onDone: (me) {
                  if (me != null) _displayName = me.profile.displayName;
                  _skipHours ? _welcome() : _go(2);
                },
              ),
              if (_skipHours && _step != 2)
                const SizedBox()
              else
                HoursStep(
                  saved: _hours,
                  loadError: _hoursError,
                  onRetry: _retryHours,
                  onBack: () => _go(1),
                  onDone: _welcome,
                ),
            ],
          ),
        ),
      ),
    );
  }
}
