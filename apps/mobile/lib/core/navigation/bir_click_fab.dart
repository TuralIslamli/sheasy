import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:sheasy/core/providers/plan_provider.dart';
import 'package:sheasy/core/theme/colors.dart';
import 'package:sheasy/core/theme/text_styles.dart';
import 'package:sheasy/l10n/app_localizations.dart';

class BirClickFab extends ConsumerWidget {
  const BirClickFab({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final isPro = ref.watch(isProProvider);
    final gradient =
        isPro ? AppColors.proFabGradient : AppColors.fabGradient;
    final ringColor =
        isPro ? AppColors.amber500 : AppColors.blue500;

    return GestureDetector(
      onTap: () => _openAddAppointmentSheet(context),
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
    );
  }
}

void _openAddAppointmentSheet(BuildContext context) {
  showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    backgroundColor: context.surface,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
    ),
    builder: (sheetContext) => const _AddAppointmentSheet(),
  );
}

class _AddAppointmentSheet extends StatelessWidget {
  const _AddAppointmentSheet();

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    return Padding(
      padding: EdgeInsets.only(
        top: 24,
        left: 20,
        right: 20,
        bottom: 24 + MediaQuery.of(context).viewInsets.bottom,
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            alignment: Alignment.center,
            child: Container(
              width: 36,
              height: 4,
              decoration: BoxDecoration(
                color: context.buttonBorder,
                borderRadius: BorderRadius.circular(2),
              ),
            ),
          ),
          const SizedBox(height: 16),
          Text(
            l10n.add_appointment_title,
            style: AppTextStyles.cardValue().copyWith(color: context.textPrimary),
          ),
          const SizedBox(height: 8),
          Text(
            l10n.add_appointment_stub_hint,
            style: AppTextStyles.statCaption().copyWith(color: context.textSecondary),
          ),
          const SizedBox(height: 24),
        ],
      ),
    );
  }
}
