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

  Future<void> _save() async {
    setState(() => _saving = true);
    try {
      await ref
          .read(onboardingRepositoryProvider)
          .replaceWorkingHours(_hours.toWorkingDays());
      if (!mounted) return;
      setState(() => _saving = false);
      widget.onDone();
    } on ApiError catch (e) {
      if (!mounted) return;
      setState(() => _saving = false);
      showRetrySnack(context, e, _save);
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
      onPrimary: _hours.isValid ? _save : null,
      onSkip: widget.onDone,
      body: Column(children: [
        WorkHoursPicker(
          value: _hours,
          enabled: !_saving,
          onChanged: (v) => setState(() => _hours = v),
        ),
        const SizedBox(height: AppSpace.s5),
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
