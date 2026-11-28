import 'package:flutter/material.dart';
import 'package:sheasy/core/theme/colors.dart';
import 'package:sheasy/core/theme/text_styles.dart';
import 'package:sheasy/features/home/presentation/widgets/home_header.dart';
import 'package:sheasy/features/home/presentation/widgets/today_stats_row.dart';
import 'package:sheasy/features/home/presentation/widgets/upcoming_appointments_section.dart';
import 'package:sheasy/features/home/presentation/widgets/weekly_stats_card.dart';
import 'package:sheasy/l10n/app_localizations.dart';

class HomeScreen extends StatelessWidget {
  final DateTime? clock;
  const HomeScreen({super.key, this.clock});

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final now = clock ?? DateTime.now();

    return Container(
      color: context.screenBg,
      child: ListView(
        padding: const EdgeInsets.only(bottom: 112),
        children: [
          HomeHeader(now: now),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 20),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const WeeklyStatsCard(
                  amount: '4 580 ₼',
                  growthBadge: '+12%',
                  clients: '24',
                  hours: '38.5',
                ),
                const SizedBox(height: 24),
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 4),
                  child: Text(
                    l10n.today_section_title,
                    style: AppTextStyles.sectionLabel()
                        .copyWith(color: context.textSecondary),
                  ),
                ),
                const TodayStatsRow(
                  financeAmount: '1 250 ₼',
                  clientsValue: '4',
                  clientsSuffix: 'nəf.',
                ),
                const UpcomingAppointmentsSection(),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
