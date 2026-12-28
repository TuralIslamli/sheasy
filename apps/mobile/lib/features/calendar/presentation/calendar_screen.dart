import 'dart:async';

import 'package:clock/clock.dart' as c;
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:sheasy/core/api/api_error.dart';
import 'package:sheasy/core/providers/api_providers.dart';
import 'package:sheasy/core/theme/colors.dart';
import 'package:sheasy/core/theme/text_styles.dart';
import 'package:sheasy/core/time/baku_time.dart';
import 'package:sheasy/core/widgets/state_message.dart';
import 'package:sheasy/features/calendar/domain/appointment.dart';
import 'package:sheasy/features/calendar/domain/appointments_providers.dart';
import 'package:sheasy/features/calendar/domain/new_bookings.dart';
import 'package:sheasy/features/calendar/presentation/widgets/appointment_card.dart';
import 'package:sheasy/features/calendar/presentation/widgets/appointment_detail_sheet.dart';
import 'package:sheasy/features/calendar/presentation/widgets/calendar_card.dart';
import 'package:sheasy/features/calendar/presentation/widgets/calendar_empty_state.dart';
import 'package:sheasy/features/calendar/presentation/widgets/day_hours_row.dart';
import 'package:sheasy/features/calendar/presentation/widgets/day_summary.dart';
import 'package:sheasy/features/calendar/presentation/widgets/status_tabs.dart';
import 'package:sheasy/features/schedule/domain/days_off_models.dart';
import 'package:sheasy/features/schedule/domain/days_off_providers.dart';
import 'package:sheasy/features/schedule/domain/special_days.dart';
import 'package:sheasy/features/schedule/domain/working_hours_providers.dart';
import 'package:sheasy/features/schedule/presentation/special_day_editor.dart';
import 'package:sheasy/features/services/domain/service_format.dart';
import 'package:sheasy/l10n/app_localizations.dart';

/// Mon–Sun for the week containing [day].
DateRange weekRange(DateTime day) {
  final d = DateTime(day.year, day.month, day.day);
  final monday = d.subtract(Duration(days: d.weekday - 1));
  return DateRange(monday, monday.add(const Duration(days: 6)));
}

/// 6-week grid (≤ 42 days) that the month view shows: from the Monday of the
/// week holding the 1st to the Sunday of the week holding the last day.
DateRange monthRange(DateTime month) {
  final first = DateTime(month.year, month.month, 1);
  final last = DateTime(month.year, month.month + 1, 0);
  final gridStart = first.subtract(Duration(days: first.weekday - 1));
  final gridEnd = last.add(Duration(days: 7 - last.weekday));
  return DateRange(gridStart, gridEnd);
}

class CalendarScreen extends ConsumerStatefulWidget {
  /// Injectable "now" for deterministic tests; defaults to [DateTime.now].
  final DateTime? clock;
  const CalendarScreen({super.key, this.clock});

  @override
  ConsumerState<CalendarScreen> createState() => _CalendarScreenState();
}

class _CalendarScreenState extends ConsumerState<CalendarScreen>
    with WidgetsBindingObserver {
  late DateTime _today;
  Timer? _midnight;
  late DateTime _selectedDay;

  /// The day below the grid is always in the month on screen (D-207).
  DateTime get _visibleMonth => DateTime(_selectedDay.year, _selectedDay.month);
  bool _isMonthView = false;

  /// Ranges whose «retry» is running.
  final _retrying = <DateRange>{};

  /// What the day and its hours are drawn from, besides the appointments.
  static final List<
      (ProviderBase<AsyncValue<Object?>>, Refreshable<Future<Object?>>)
      > _scheduleParts = [
    (daysOffProvider, daysOffProvider.future),
    (specialDaysProvider, specialDaysProvider.future),
    (workingHoursProvider, workingHoursProvider.future),
  ];

  /// Reloads what failed: the appointments, the parts of the schedule, or both
  /// (TECH-89).
  Future<void> _retry(DateRange range) async {
    if (_retrying.contains(range)) return;
    final appointments = appointmentsProvider(range);
    final failed = ref.read(appointments).hasError;
    setState(() => _retrying.add(range));
    await Future.wait([
      if (failed) ref.read(appointments.notifier).refresh(),
      for (final (part, future) in _scheduleParts)
        if (ref.read(part).hasError && !ref.read(part).isLoading)
          ref.refresh(future).then<void>((_) {}, onError: (_) {}),
    ]);
    if (mounted) setState(() => _retrying.remove(range));
  }

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _today = bakuToday(widget.clock);
    _selectedDay = _today;
    _scheduleMidnight();
  }

  @override
  void dispose() {
    _midnight?.cancel();
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  void _scheduleMidnight() {
    _midnight?.cancel();
    _midnight = Timer(untilBakuMidnight(widget.clock), _syncToday);
  }

  /// Recomputes «Bu gün» after midnight or a long background; a selection
  /// that was on the old today follows to the new one. True if it changed.
  bool _syncToday() {
    _scheduleMidnight();
    final today = bakuToday(widget.clock);
    if (today == _today || !mounted) return false;
    final range = _range;
    setState(() {
      if (_selectedDay == _today) _selectedDay = today;
      _today = today;
    });
    ref.read(calendarFocusDayProvider.notifier).state = _selectedDay;
    return range != _range;
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    // Business rule: revalidate on app resume.
    if (state == AppLifecycleState.resumed && !_syncToday()) {
      ref.read(appointmentsProvider(_range).notifier).refresh();
    }
  }

  DateRange get _range =>
      _isMonthView ? monthRange(_visibleMonth) : weekRange(_selectedDay);

  bool _matchesFilter(Appointment a) {
    switch (ref.read(calendarFilterProvider)) {
      case CalendarFilter.all:
        return true;
      case CalendarFilter.completed:
        return a.status == AppointmentStatus.completed;
      case CalendarFilter.scheduled:
        return a.status == AppointmentStatus.scheduled;
    }
  }

  void _selectDay(DateTime day) {
    setState(() => _selectedDay = day);
    ref.read(calendarFocusDayProvider.notifier).state = day;
  }

  void _toggleView() {
    setState(() => _isMonthView = !_isMonthView);
  }

  void _shiftMonth(int delta) {
    final first = DateTime(_selectedDay.year, _selectedDay.month + delta);
    final isCurrent = first == DateTime(_today.year, _today.month);
    _selectDay(isCurrent ? _today : first);
  }

  Map<DateTime, int> _dots(List<Appointment> all) =>
      _countByDay(all.where((a) => a.status != AppointmentStatus.cancelled));

  Map<DateTime, int> _countByDay(Iterable<Appointment> items) {
    final counts = <DateTime, int>{};
    for (final a in items) {
      counts[a.day] = (counts[a.day] ?? 0) + 1;
    }
    return counts;
  }

  @override
  Widget build(BuildContext context) {
    // UI-26 rule 5: after a save, show the appointment's day.
    ref.listen(calendarFocusDayProvider, (_, day) {
      if (day != null) _selectDay(day);
    });
    final range = _range;
    final async = ref.watch(appointmentsProvider(range));
    // «Too many appointments» replaces the list even with cached data.
    final tooLarge = _tooLarge(async.error);
    final cached = async.hasValue || tooLarge
        ? null
        : ref.watch(cachedDaysProvider(range)).valueOrNull;
    final all = tooLarge
        ? null
        : async.valueOrNull ?? [...?cached?.values.expand((day) => day)];
    bool isLoaded(DateTime d) =>
        !tooLarge && (async.hasValue || (cached?.containsKey(d) ?? false));
    final now = widget.clock ?? c.clock.now();
    final seen = ref.watch(seenBookingsProvider);
    bool isNew(Appointment a) => isNewBooking(a, now, seen);
    // Days off are cached for the session. A failed load keeps the marks it
    // has and says they may be old (TECH-89 rule 13).
    final daysOff = ref.watch(daysOffProvider).valueOrNull ?? const <DayOff>[];
    final scheduleFailed =
        _scheduleParts.map((p) => ref.watch(p.$1).hasError).contains(true);
    ref.listen(appointmentsTickProvider, (_, __) =>
        ref.read(appointmentsProvider(_range).notifier).refreshQuietly());
    onBackOnline(ref, () {
      final p = appointmentsProvider(_range);
      if (ref.read(p).hasError) ref.invalidate(p);
      for (final (part, _) in _scheduleParts) {
        if (ref.read(part).hasError) ref.invalidate(part);
      }
    });
    bool isDayOff(DateTime d) =>
        daysOff.any((o) => !d.isBefore(o.start) && !d.isAfter(o.end));
    final special = {
      for (final s in ref.watch(specialDaysProvider).valueOrNull ??
          const <SpecialDay>[])
        s.date,
    };
    final schedule = ref.watch(dateScheduleProvider(_selectedDay));

    return Container(
      color: context.screenBg,
      child: RefreshIndicator(
        onRefresh: () {
          reloadDateExceptions(ref);
          ref.invalidate(workingHoursProvider);
          return ref.read(appointmentsProvider(range).notifier).refresh();
        },
        child: _CalendarBody(
          all: isLoaded(_selectedDay) ? all : null,
          error: async.error,
          scheduleFailed: scheduleFailed,
          retrying: _retrying.contains(range),
          onRetry: () => _retry(range),
          dots: _dots(all ?? const []),
          newCounts: _countByDay((all ?? const []).where(isNew)),
          isNew: isNew,
          selectedDay: _selectedDay,
          today: _today,
          visibleMonth: _visibleMonth,
          isMonthView: _isMonthView,
          filter: ref.watch(calendarFilterProvider),
          matchesFilter: _matchesFilter,
          onSelectDay: _selectDay,
          onToggleView: _toggleView,
          onPrevMonth: () => _shiftMonth(-1),
          onNextMonth: () => _shiftMonth(1),
          onFilterChanged: (f) =>
              ref.read(calendarFilterProvider.notifier).state = f,
          isDayOff: isDayOff,
          isSpecial: special.contains,
          // FB-10 rule 35: the API does not tell past special days.
          schedule: scheduleFailed || _selectedDay.isBefore(_today)
              ? null
              : schedule,
          // Beyond the horizon of the API the save would always be refused.
          onChangeHours: _selectedDay.isAfter(addDays(_today, 365))
              ? null
              : () => showSpecialDayEditor(context, ref, _selectedDay),
          isFailed: (d) => async.hasError && !isLoaded(d),
          onOpen: (a) => showAppointmentDetail(
            context,
            appointment: a,
            range: range,
            clock: widget.clock,
          ),
        ),
      ),
    );
  }
}

bool _tooLarge(Object? e) =>
    e is ApiError && e.messageKey == 'err_range_too_large';

/// The card with the month arrows is always there. Without the selected day ([all] null)
/// the day below it is a skeleton or the error, never zeros (TECH-64 M-2).
class _CalendarBody extends StatelessWidget {
  final List<Appointment>? all;
  final Object? error;
  final bool scheduleFailed;
  final bool retrying;
  final VoidCallback onRetry;
  final Map<DateTime, int> dots;
  final Map<DateTime, int> newCounts;
  final bool Function(Appointment) isNew;
  final DateTime selectedDay;
  final DateTime today;
  final DateTime visibleMonth;
  final bool isMonthView;
  final CalendarFilter filter;
  final bool Function(Appointment) matchesFilter;
  final ValueChanged<DateTime> onSelectDay;
  final VoidCallback onToggleView;
  final VoidCallback onPrevMonth;
  final VoidCallback onNextMonth;
  final ValueChanged<CalendarFilter> onFilterChanged;
  final ValueChanged<Appointment> onOpen;
  final bool Function(DateTime day) isDayOff;
  final bool Function(DateTime day) isSpecial;

  /// Hours of [selectedDay]; null = no row.
  final DateSchedule? schedule;
  final VoidCallback? onChangeHours;
  final bool Function(DateTime day) isFailed;

  const _CalendarBody({
    required this.all,
    required this.error,
    required this.scheduleFailed,
    required this.retrying,
    required this.onRetry,
    required this.dots,
    required this.newCounts,
    required this.isNew,
    required this.selectedDay,
    required this.today,
    required this.visibleMonth,
    required this.isMonthView,
    required this.filter,
    required this.matchesFilter,
    required this.onSelectDay,
    required this.onToggleView,
    required this.onPrevMonth,
    required this.onNextMonth,
    required this.onFilterChanged,
    required this.onOpen,
    required this.isDayOff,
    required this.isSpecial,
    required this.schedule,
    required this.onChangeHours,
    required this.isFailed,
  });

  @override
  Widget build(BuildContext context) {
    final all = this.all;
    final error = this.error;
    final schedule = this.schedule;
    final dayAppointments = (all ?? const <Appointment>[])
        .where((a) => a.day == selectedDay && matchesFilter(a))
        .toList()
      ..sort((a, b) => a.startsAt.compareTo(b.startsAt));

    // Day total: completed only, as on Home (audit №4/№7). The «Gözlənilir»
    // tab lists no completed ones, so it shows no total instead of «0 ₼».
    final sumLabel = filter == CalendarFilter.scheduled
        ? null
        : sumMoney(earnedAmounts(dayAppointments));

    return ListView(
      // 40 above the bottom bar (TECH-121).
      padding: EdgeInsets.fromLTRB(
          20, 40, 20, MediaQuery.paddingOf(context).bottom + 40),
      children: [
        CalendarCard(
          isMonthView: isMonthView,
          selectedDay: selectedDay,
          today: today,
          visibleMonth: visibleMonth,
          dotCounts: dots,
          newCounts: newCounts,
          onSelectDay: onSelectDay,
          onToggleView: onToggleView,
          onPrevMonth: onPrevMonth,
          onNextMonth: onNextMonth,
          isDayOff: isDayOff,
          isSpecial: isSpecial,
          isFailed: isFailed,
        ),
        const SizedBox(height: 16),
        if (all == null)
          error == null || retrying
              ? const _DaySkeleton()
              : _CalendarError(error: error, onRetry: onRetry)
        else ...[
          if (error != null || scheduleFailed) ...[
            StaleNotice(onRetry: retrying ? null : onRetry),
            const SizedBox(height: 12),
          ],
          DaySummary(
            isDayOff: isDayOff(selectedDay),
            selectedDay: selectedDay,
            today: today,
            count: dayAppointments
                .where((a) => a.status != AppointmentStatus.cancelled)
                .length,
            sumLabel: sumLabel,
          ),
          if (schedule != null) ...[
            const SizedBox(height: 12),
            DayHoursRow(schedule: schedule, onChange: onChangeHours),
          ],
          // 12 as seen: the filter has 2 of its own above and below.
          const SizedBox(height: 10),
          StatusTabs(current: filter, onChanged: onFilterChanged),
          const SizedBox(height: 10),
          if (dayAppointments.isEmpty)
            // «Tap +» only when the list would show every appointment.
            CalendarEmptyState(showHint: filter == CalendarFilter.all)
          else
            for (final a in dayAppointments) ...[
              AppointmentCard(
                // A new one above does not move the screen reader's focus.
                key: ValueKey(a.id),
                appointment: a,
                isNew: isNew(a),
                onTap: () => onOpen(a),
              ),
              if (a != dayAppointments.last) const SizedBox(height: 12),
            ],
        ],
      ],
    );
  }
}

class _DaySkeleton extends StatelessWidget {
  const _DaySkeleton();

  @override
  Widget build(BuildContext context) {
    Widget block(double height) => Container(
          height: height,
          margin: const EdgeInsets.only(bottom: 12),
          decoration: BoxDecoration(
            color: context.surface,
            borderRadius: BorderRadius.circular(16),
            border: context.isDark
                ? null
                : Border.all(color: context.surfaceBorder),
          ),
        );

    return Column(children: [block(56), block(92), block(92)]);
  }
}

class _CalendarError extends StatelessWidget {
  final VoidCallback onRetry;
  final Object error;
  const _CalendarError({required this.error, required this.onRetry});

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final e = error;
    return Column(
      children: [
        const SizedBox(height: 24),
        Icon(LucideIcons.cloudOff, size: 40, color: context.textSecondary),
        const SizedBox(height: 16),
        Text(
          e is ApiError && e.isOffline
              ? l10n.err_network
              : e is ApiError && _tooLarge(e)
                  ? apiErrorText(l10n, e.messageKey)
                  : l10n.cal_error_title,
          textAlign: TextAlign.center,
          style: AppTextStyles.emptyTitle().copyWith(color: context.textPrimary),
        ),
        const SizedBox(height: 16),
        Center(
          child: GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTap: onRetry,
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 10),
              decoration: BoxDecoration(
                color: AppColors.calendarSelectedBg,
                borderRadius: BorderRadius.circular(12),
              ),
              child: Text(
                l10n.cal_retry,
                style:
                    AppTextStyles.buttonLabel().copyWith(color: AppColors.white),
              ),
            ),
          ),
        ),
      ],
    );
  }
}
