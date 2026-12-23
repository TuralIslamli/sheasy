import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:sheasy/core/navigation/main_tab.dart';
import 'package:sheasy/core/providers/plan_provider.dart';
import 'package:sheasy/core/theme/colors.dart';
import 'package:sheasy/features/appointment_form/presentation/appointment_form_sheet.dart';
import 'package:sheasy/features/calendar/domain/appointments_providers.dart';
import 'package:sheasy/l10n/app_localizations.dart';

class SheasyFab extends ConsumerWidget {
  const SheasyFab({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final isPro = ref.watch(isProProvider);
    final gradient =
        isPro ? AppColors.proFabGradient : AppColors.fabGradient;
    final ringColor =
        isPro ? AppColors.amber500 : AppColors.blue500;

    void open() => openAddAppointmentSheet(
          context,
          // The Calendar tab: its selected day, as «+ Qeyd» (D-215).
          day: ref.read(mainTabIndexProvider) == 1
              ? ref.read(calendarFocusDayProvider)
              : null,
        );

    return Semantics(
      button: true,
      label: AppLocalizations.of(context).appt_new,
      excludeSemantics: true,
      onTap: open,
      child: GestureDetector(
        onTap: open,
        behavior: HitTestBehavior.opaque,
        child: Container(
          width: 56,
          height: 56,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            gradient: gradient,
            border: Border.all(color: context.screenBg, width: 3),
            boxShadow: [
              BoxShadow(
                color: ringColor.withValues(alpha: 0.55),
                blurRadius: 28,
                offset: const Offset(0, 8),
              ),
              const BoxShadow(
                color: Color(0x2E000000),
                blurRadius: 8,
                offset: Offset(0, 3),
              ),
            ],
          ),
          child: Center(
            child: Icon(
              isPro ? LucideIcons.mic : LucideIcons.plus,
              size: 26,
              color: AppColors.white,
            ),
          ),
        ),
      ),
    );
  }
}

/// SHEASY tap → manual appointment form (UI-26). Long press stays the Free
/// stub (unchanged). [day] preselects the date (Calendar «+ Qeyd»).
void openAddAppointmentSheet(BuildContext context, {DateTime? day}) =>
    showAppointmentForm(context, day: day);
