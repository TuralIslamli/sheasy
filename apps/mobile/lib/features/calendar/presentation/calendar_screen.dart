import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:sheasy/core/navigation/bir_click_fab.dart';
import 'package:sheasy/core/providers/plan_provider.dart';
import 'package:sheasy/core/theme/colors.dart';
import 'package:sheasy/features/calendar/data/calendar_mock_data.dart';
import 'package:sheasy/features/calendar/domain/appointment.dart';
import 'package:sheasy/features/calendar/presentation/widgets/appointment_card.dart';
import 'package:sheasy/features/calendar/presentation/widgets/calendar_card.dart';
import 'package:sheasy/features/calendar/presentation/widgets/calendar_empty_state.dart';
import 'package:sheasy/features/calendar/presentation/widgets/day_summary.dart';
import 'package:sheasy/features/calendar/presentation/widgets/status_tabs.dart';

class CalendarScreen extends ConsumerStatefulWidget {
  /// Injectable "now" for deterministic tests; defaults to [DateTime.now].
  final DateTime? clock;
  const CalendarScreen({super.key, this.clock});

  @override
  ConsumerState<CalendarScreen> createState() => _CalendarScreenState();
}

class _CalendarScreenState extends ConsumerState<CalendarScreen> {
  late final DateTime _today;
  late final List<Appointment> _appointments;
  late final Map<DateTime, int> _dotCounts;

  late DateTime _selectedDay;
  late DateTime _visibleMonth;
  bool _isMonthView = false;
  CalendarFilter _filter = CalendarFilter.all;

  @override
  void initState() {
    super.initState();
    final now = widget.clock ?? DateTime.now();
    _today = DateTime(now.year, now.month, now.day);
    _selectedDay = _today;
    _visibleMonth = DateTime(_today.year, _today.month);
    _appointments = buildMockAppointments(_today);
    _dotCounts = <DateTime, int>{};
    for (final a in _appointments) {
      _dotCounts[a.day] = (_dotCounts[a.day] ?? 0) + 1;
    }
  }

  bool _matchesFilter(Appointment a) {
    switch (_filter) {
      case CalendarFilter.all:
        return true;
      case CalendarFilter.completed:
        return a.status == AppointmentStatus.completed;
      case CalendarFilter.scheduled:
        return a.status == AppointmentStatus.scheduled;
    }
  }

  void _selectDay(DateTime day) {
    setState(() {
      _selectedDay = day;
      _visibleMonth = DateTime(day.year, day.month);
    });
  }

  void _toggleView() {
    setState(() {
      _isMonthView = !_isMonthView;
      if (_isMonthView) {
        _visibleMonth = DateTime(_selectedDay.year, _selectedDay.month);
      }
    });
  }

  void _shiftMonth(int delta) {
    setState(() {
      _visibleMonth = DateTime(_visibleMonth.year, _visibleMonth.month + delta);
    });
  }

  @override
  Widget build(BuildContext context) {
    final isPro = ref.watch(isProProvider);

    final dayAppointments = _appointments
        .where((a) => a.day == _selectedDay && _matchesFilter(a))
        .toList()
      ..sort((a, b) => a.start.compareTo(b.start));

    final sum = dayAppointments.fold<int>(0, (s, a) => s + a.priceAzn);

    return Container(
      color: context.screenBg,
      child: ListView(
        padding: const EdgeInsets.fromLTRB(20, 40, 20, 112),
        children: [
          CalendarCard(
            isMonthView: _isMonthView,
            selectedDay: _selectedDay,
            today: _today,
            visibleMonth: _visibleMonth,
            dotCounts: _dotCounts,
            onSelectDay: _selectDay,
            onToggleView: _toggleView,
            onPrevMonth: () => _shiftMonth(-1),
            onNextMonth: () => _shiftMonth(1),
          ),
          const SizedBox(height: 16),
          DaySummary(
            selectedDay: _selectedDay,
            today: _today,
            count: dayAppointments.length,
            sumAzn: sum,
            onAddTap: () => openAddAppointmentSheet(context),
          ),
          const SizedBox(height: 12),
          StatusTabs(
            current: _filter,
            onChanged: (f) => setState(() => _filter = f),
          ),
          const SizedBox(height: 12),
          if (dayAppointments.isEmpty)
            const CalendarEmptyState()
          else
            for (final a in dayAppointments) ...[
              AppointmentCard(
                appointment: a,
                isPro: isPro,
                onCall: () {},
                onSms: () {},
                onMore: () {},
              ),
              if (a != dayAppointments.last) const SizedBox(height: 12),
            ],
        ],
      ),
    );
  }
}
