import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:sheasy/core/api/api_error.dart';
import 'package:sheasy/core/theme/text_styles.dart';
import 'package:sheasy/core/theme/tokens.dart';
import 'package:sheasy/core/widgets/state_message.dart';
import 'package:sheasy/core/widgets/work_hours_picker.dart';
import 'package:sheasy/features/onboarding/domain/onboarding_providers.dart';
import 'package:sheasy/features/onboarding/presentation/widgets/onboarding_shell.dart';
import 'package:sheasy/features/onboarding/presentation/widgets/retry_snack.dart';
import 'package:sheasy/features/schedule/domain/working_hours_models.dart';
import 'package:sheasy/features/schedule/domain/working_hours_providers.dart';
import 'package:sheasy/l10n/app_localizations.dart';

/// The saved [week] as the one pair of the step: the defaults when no day works,
/// null when the step cannot show it (different days, two breaks).
WorkHours? savedWorkHours(WeekState week) {
  final working = [
    for (var i = 0; i < week.length; i++)
      if (week[i].isWorking) i
  ];
  if (working.isEmpty) return WorkHours.initial;
  final day = week[working.first];
  if (day.breaks.length > 1 || working.any((i) => !sameDay(week[i], day))) {
    return null;
  }
  final pause = day.breaks.firstOrNull;
  return WorkHours(
    weekdays: {for (final i in working) i + 1},
    start: day.start.value,
    end: day.end.value,
    breakOn: pause != null,
    breakStart: pause?.start.value ?? WorkHours.initial.breakStart,
    breakEnd: pause?.end.value ?? WorkHours.initial.breakEnd,
  );
}

/// A-onboarding §5, step 3/3.
class HoursStep extends ConsumerStatefulWidget {
  const HoursStep({
    super.key,
    required this.onDone,
    required this.onBack,
    this.saved = WorkHours.initial,
    this.loadError,
    this.onRetry,
  });

  final VoidCallback onDone;
  final VoidCallback onBack;

  /// What the step starts with; null while loading or after [loadError].
  final WorkHours? saved;
  final ApiError? loadError;
  final VoidCallback? onRetry;

  @override
  ConsumerState<HoursStep> createState() => _HoursStepState();
}

class _HoursStepState extends ConsumerState<HoursStep> {
  WorkHours? _edited;
  WorkHours? get _hours => _edited ?? widget.saved;
  bool _saving = false;
  BreakError? _breakError;

  Future<void> _save() async {
    // The snackbar's retry can come after an edit or the button.
    final hours = _hours;
    if (_saving || hours == null || !hours.isValid) return;
    setState(() {
      _saving = true;
      _breakError = null;
    });
    try {
      await ref
          .read(onboardingRepositoryProvider)
          .replaceWorkingHours(hours.toWorkingDays());
      if (!mounted) return;
      ref.invalidate(workingHoursProvider); // «Təqvim» may hold the old week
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
    final hours = _hours;
    final error = widget.loadError;
    return OnboardingShell(
      step: 3,
      title: l.onb_hours_title,
      subtitle: l.onb_hours_hint,
      primaryLabel: l.onb_hours_save,
      busy: _saving,
      onBack: widget.onBack,
      onPrimary: hours != null && hours.isValid && _breakError == null
          ? _save
          : null,
      onSkip: widget.onDone,
      body: Column(children: [
        if (hours != null)
          WorkHoursPicker(
            value: hours,
            enabled: !_saving,
            serverBreakError: _breakError,
            onChanged: (v) => setState(() {
              _edited = v;
              _breakError = null;
            }),
          )
        else if (error == null)
          Center(
              child: CircularProgressIndicator(semanticsLabel: l.a11y_loading))
        else
          StateMessage(
            icon: LucideIcons.wifiOff,
            error: true,
            title: error.isOffline
                ? l.err_network
                : apiErrorText(l, error.messageKey),
            action: SecondaryButton(
                label: l.retry,
                icon: LucideIcons.refreshCw,
                onPressed: () => widget.onRetry?.call()),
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
