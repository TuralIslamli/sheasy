import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:sheasy/core/api/api_error.dart';
import 'package:sheasy/core/theme/text_styles.dart';
import 'package:sheasy/core/theme/tokens.dart';
import 'package:sheasy/core/widgets/work_hours_picker.dart';
import 'package:sheasy/features/onboarding/domain/onboarding_providers.dart';
import 'package:sheasy/features/onboarding/presentation/widgets/onboarding_shell.dart';
import 'package:sheasy/features/onboarding/presentation/widgets/retry_snack.dart';
import 'package:sheasy/l10n/app_localizations.dart';

/// A-onboarding §5, step 3/3.
class HoursStep extends ConsumerStatefulWidget {
  const HoursStep({super.key, required this.onDone, required this.onBack});

  final VoidCallback onDone;
  final VoidCallback onBack;

  @override
  ConsumerState<HoursStep> createState() => _HoursStepState();
}

class _HoursStepState extends ConsumerState<HoursStep> {
  var _hours = WorkHours.initial;
  bool _saving = false;
  BreakError? _breakError;

  Future<void> _save() async {
    // The snackbar's retry can come after an edit or the button.
    if (_saving || !_hours.isValid) return;
    setState(() {
      _saving = true;
      _breakError = null;
    });
    try {
      await ref
          .read(onboardingRepositoryProvider)
          .replaceWorkingHours(_hours.toWorkingDays());
      if (!mounted) return;
      setState(() => _saving = false);
      widget.onDone();
    } on ApiError catch (e) {
      if (!mounted) return;
      // The server is the source of truth: its break errors go to the card.
      final breakError = switch (
          e.code == 'WORKING_HOURS_INVALID' ? (e.details?['reason']) : null) {
        'break_outside_hours' => BreakError.outside,
        'break_start_not_before_end' => BreakError.order,
        _ => null,
      };
      setState(() {
        _saving = false;
        _breakError = breakError;
      });
      if (breakError == null) showRetrySnack(context, e, _save);
    }
  }

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    final t = context.tokens;
    return OnboardingShell(
      step: 3,
      title: l.onb_hours_title,
      subtitle: l.onb_hours_hint,
      primaryLabel: l.onb_hours_save,
      busy: _saving,
      onBack: widget.onBack,
      onPrimary: _hours.isValid && _breakError == null ? _save : null,
      onSkip: widget.onDone,
      body: Column(children: [
        WorkHoursPicker(
          value: _hours,
          enabled: !_saving,
          serverBreakError: _breakError,
          onChanged: (v) => setState(() {
            _hours = v;
            _breakError = null;
          }),
        ),
        // 12 pt come with the picker: 20 in total (§5.1).
        const SizedBox(height: AppSpace.s2),
        Container(
          padding: const EdgeInsets.symmetric(
              vertical: AppSpace.s3, horizontal: AppSpace.s4),
          decoration: BoxDecoration(
            color: t.statusInfoSubtle,
            borderRadius: BorderRadius.circular(AppRadius.lg),
          ),
          child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Icon(LucideIcons.info, size: AppSize.iconMd, color: t.textAccent),
            const SizedBox(width: AppSpace.s3),
            Expanded(
              child: Text(l.onb_hours_later,
                  style: AppTextStyles.bodySm().copyWith(color: t.textPrimary)),
            ),
          ]),
        ),
      ]),
    );
  }
}
