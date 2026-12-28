import 'dart:async';

import 'package:clock/clock.dart' as c;
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:sheasy/core/providers/api_providers.dart';
import 'package:sheasy/core/time/baku_time.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:sheasy/core/api/api_error.dart';
import 'package:sheasy/core/theme/colors.dart';
import 'package:sheasy/core/navigation/main_tab.dart';
import 'package:sheasy/core/theme/tokens.dart';
import 'package:sheasy/core/widgets/message.dart';
import 'package:sheasy/core/widgets/reveal.dart';
import 'package:sheasy/core/widgets/state_message.dart';
import 'package:sheasy/core/theme/text_styles.dart';
import 'package:sheasy/features/calendar/domain/appointment.dart';
import 'package:sheasy/features/calendar/domain/appointments_providers.dart';
import 'package:sheasy/features/calendar/domain/new_bookings.dart';
import 'package:sheasy/features/calendar/presentation/widgets/appointment_card.dart';
import 'package:sheasy/features/calendar/presentation/widgets/appointment_detail_sheet.dart';
import 'package:sheasy/features/home/domain/unclosed_actions.dart';
import 'package:sheasy/features/home/presentation/new_bookings_screen.dart';
import 'package:sheasy/features/home/presentation/unclosed_screen.dart';
import 'package:sheasy/features/home/presentation/widgets/home_header.dart';
import 'package:sheasy/features/home/presentation/widgets/new_bookings_block.dart';
import 'package:sheasy/features/home/presentation/widgets/share_booking_banner.dart';
import 'package:sheasy/features/home/presentation/widgets/today_summary_card.dart';
import 'package:sheasy/features/home/presentation/widgets/unclosed_block.dart';
import 'package:sheasy/features/online_booking/presentation/online_booking_screen.dart';
import 'package:sheasy/features/services/domain/service_format.dart';
import 'package:sheasy/l10n/app_localizations.dart';

class HomeScreen extends ConsumerStatefulWidget {
  final DateTime? clock;

  const HomeScreen({super.key, this.clock});

  @override
  ConsumerState<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends ConsumerState<HomeScreen>
    with WidgetsBindingObserver {
  late DateTime _today;
  Timer? _midnight;
  /// Card variants closed with «Sonra»: each hides only itself (TECH-135).
  final _dismissed = <({bool blocked, bool ready})>{};

  DateRange get _range => DateRange(_today, _today);

  /// «Bağlanmamış qeydlər», also shown by «Hamısı».
  late final ValueNotifier<DateRange> _unclosed;

  /// New online bookings (BOOK-04), also shown by their own screen.
  late final ValueNotifier<DateRange> _new;

  /// What the block shows while the card opened from it is on top: the change
  /// starts when the card closes, so the master sees it.
  List<Appointment>? _held;

  DateTime get _now => widget.clock ?? c.clock.now();

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    // «Today» and the greeting follow Asia/Baku, not the device zone.
    _today = bakuToday(_now);
    _unclosed = ValueNotifier(unclosedRange(_today));
    _new = ValueNotifier(newBookingsRange(_today));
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
    _midnight = Timer(untilBakuMidnight(_now), _syncToday);
  }

  /// Recomputes «today» (the app can sit in the background for days).
  /// Returns true if the day changed; the new range then loads by itself.
  bool _syncToday() {
    _scheduleMidnight();
    final today = bakuToday(_now);
    if (today == _today || !mounted) return false;
    setState(() => _today = today);
    _unclosed.value = unclosedRange(today);
    _new.value = newBookingsRange(today);
    return true;
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      if (!_syncToday()) _refresh();
      _refreshMe();
    }
  }

  // The card follows /v1/me: bookings (BOOK-03) and readiness (TECH-135).
  void _refreshMe() => ref.invalidate(meProvider);

  Future<void> _refresh() => Future.wait([
        for (final range in [_range, _unclosed.value, _new.value])
          ref.read(appointmentsProvider(range).notifier).refresh()
      ]);

  /// Up to three rows of the block and «Hamısı» report here (FB-13b rule 19).
  void _onOutcome(UnclosedOutcome? o) {
    // Signed out meanwhile: the name must not show on Sign-in.
    if (o == null || ModalRoute.of(context)?.isActive == false) return;
    final l = AppLocalizations.of(context);
    final messenger = ScaffoldMessenger.of(context);
    final name = o.appointment.clientName ?? l.client_deleted;
    final closed = o.closed;
    // Only the last one can be undone.
    messenger.removeCurrentSnackBar();
    if (closed?.status == AppointmentStatus.cancelled) return;
    showMessage(
      messenger,
      switch (closed) {
        null => o.error!.isOffline
            ? l.err_network
            : apiErrorText(l, o.error!.messageKey),
        (status: AppointmentStatus.noShow, price: _) =>
          l.home_unclosed_no_show(name),
        (status: _, :final price) =>
          l.home_unclosed_completed(name, formatMoney(price!)),
      },
      duration: Duration(seconds: closed == null ? 4 : 5),
      action: closed == null
          ? null
          : SnackBarAction(
              label: l.undo,
              onPressed: () {
                if (!mounted) return;
                ref
                    .read(unclosedActionsProvider.notifier)
                    .undo(_unclosed.value, o);
              }),
    );
  }

  bool _retrying = false;

  Future<void> _retry() async {
    if (_retrying) return;
    setState(() => _retrying = true);
    await _refresh();
    if (mounted) setState(() => _retrying = false);
  }

  /// One → its card; more → the screen with all of them (BOOK-04 rule 11).
  Future<void> _openNew(List<Appointment> items) async {
    if (items.length > 1) {
      await Navigator.of(context).push(MaterialPageRoute<void>(
          builder: (_) => NewBookingsScreen(range: _new, now: () => _now)));
      return;
    }
    setState(() => _held = items);
    await openNewBooking(context, items.single);
    if (mounted) setState(() => _held = null);
  }

  @override
  Widget build(BuildContext context) {
    final now = toBaku(_now);
    final async = ref.watch(appointmentsProvider(_range));
    final unclosedList = appointmentsProvider(_unclosed.value);
    final newList = appointmentsProvider(_new.value);
    final newAsync = ref.watch(newList);
    final seen = ref.watch(seenBookingsProvider);
    final newItems =
        _held ?? newBookingsOf(newAsync.valueOrNull ?? const [], now, seen);
    ref.listen(unclosedActionsProvider.select((s) => s.outcome),
        (_, o) => _onOutcome(o));
    // TECH-138 rule 5: a row that left the block takes its error with it.
    ref.listen(unclosedList, (_, next) {
      if (next is! AsyncData<List<Appointment>> || next.isLoading) return;
      final ids = {for (final a in unclosedOf(next.value, _now)) a.id};
      if (ref.read(unclosedActionsProvider.notifier).keepFailures(ids)) {
        invalidateAppointmentData(ref.invalidate);
      }
    });
    ref.listen(appointmentsTickProvider, (_, __) {
      ref.read(appointmentsProvider(_range).notifier).refreshQuietly();
      ref.read(unclosedList.notifier).refreshQuietly();
      ref.read(newList.notifier).refreshQuietly();
    });
    // Back on Home: the errors of the rows are gone, the list is read again.
    ref.listen(mainTabIndexProvider, (was, tab) {
      if (tab == 0) {
        ref.read(unclosedList.notifier).refreshQuietly();
        ref.read(newList.notifier).refreshQuietly();
      } else {
        ref.read(unclosedActionsProvider.notifier).clearFailures();
      }
    });
    onBackOnline(ref, () {
      final p = appointmentsProvider(_range);
      if (ref.read(p).hasError) ref.invalidate(p);
      ref.read(unclosedList.notifier).refreshQuietly();
      ref.read(newList.notifier).refreshQuietly();
    });
    // Card of the booking page (D-54, TECH-135 item 5); none without /v1/me.
    final me = ref.watch(currentMeProvider);
    ({bool blocked, bool ready})? card;
    if (me != null) {
      final missing = me.bookingReadiness.missing;
      final accepting = !missing.contains('booking_disabled');
      final steps = missing.any((m) => m != 'booking_disabled');
      final noBookings = me.profile.onlineBookingCount == 0;
      if (accepting && steps) {
        card = (blocked: true, ready: false);
      } else if (noBookings && newItems.isEmpty && (accepting || steps)) {
        card = (blocked: false, ready: accepting);
      }
    }
    if (_dismissed.contains(card)) card = null;

    Widget? newBlock;
    if (newItems.isNotEmpty) {
      newBlock = NewBookingsBlock(
          items: newItems, now: now, onTap: () => _openNew(newItems));
    } else if (newAsync.hasError && !newAsync.hasValue && async.hasValue) {
      // Silence would look like «nothing is new».
      newBlock = StaleNotice(
          text: AppLocalizations.of(context).home_new_online_load_failed,
          onRetry: _retrying ? null : _retry);
    }
    if (newBlock != null) {
      newBlock = Padding(
          padding: const EdgeInsets.fromLTRB(
              AppSpace.screenX, 0, AppSpace.screenX, AppSpace.s6),
          child: newBlock);
    }

    return Container(
      color: context.screenBg,
      child: RefreshIndicator(
        onRefresh: () {
          _refreshMe();
          return _refresh();
        },
        child: CustomScrollView(
          slivers: [
            SliverToBoxAdapter(child: HomeHeader(now: now)),
            SliverKeepsPlace(child: Reveal(child: newBlock)),
            // It gives way to the block, so it keeps the place too.
            SliverKeepsPlace(
              child: card == null
                  ? const SizedBox()
                  : Padding(
                      padding: const EdgeInsets.fromLTRB(20, 0, 20, 24),
                      child: ShareBookingBanner(
                        ready: card.ready,
                        blocked: card.blocked,
                        onLater: () => setState(() => _dismissed.add(card!)),
                        onShare: () async {
                          await Navigator.of(context).push(
                            MaterialPageRoute<void>(
                                builder: (_) => const OnlineBookingScreen()),
                          );
                          // The page may work now: the card follows /v1/me.
                          if (mounted) _refreshMe();
                        },
                      ),
                    ),
            ),
            SliverPadding(
              // 40 above the bottom bar (TECH-121).
              padding: EdgeInsets.fromLTRB(
                  20, 0, 20, MediaQuery.paddingOf(context).bottom + 40),
              sliver: SliverToBoxAdapter(
                child: _Content(
                  async: async,
                  unclosed: ref.watch(unclosedList),
                  unclosedRange: _unclosed.value,
                  newStale: newAsync.hasError && newAsync.hasValue,
                  isNew: (a) => isNewBooking(a, now, seen),
                  onAll: () => Navigator.of(context).push(
                      MaterialPageRoute<void>(
                          builder: (_) => UnclosedScreen(
                              range: _unclosed, now: () => _now))),
                  today: _today,
                  now: now,
                  range: _range,
                  retrying: _retrying,
                  onRetry: _retry,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _Content extends StatelessWidget {
  final AsyncValue<List<Appointment>> async;
  final AsyncValue<List<Appointment>> unclosed;
  final DateRange unclosedRange;

  /// The new online bookings are shown, but could not be read again.
  final bool newStale;
  final bool Function(Appointment) isNew;
  final Future<void> Function() onAll;
  final DateTime today;
  final DateTime now;
  final DateRange range;
  final bool retrying;
  final VoidCallback onRetry;

  const _Content({
    required this.async,
    required this.unclosed,
    required this.unclosedRange,
    required this.newStale,
    required this.isNew,
    required this.onAll,
    required this.today,
    required this.now,
    required this.range,
    required this.retrying,
    required this.onRetry,
  });

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    String errorText(Object? e) => e is ApiError
        ? apiErrorText(l10n, e.messageKey)
        : l10n.cal_error_title;
    final all = async.valueOrNull;
    // Never fake zeros: without data show the error, with stale data a notice.
    if (all == null) {
      if (!async.hasError || async.isLoading || retrying) {
        return const _HomeSkeleton();
      }
      return StateMessage(
        icon: LucideIcons.cloudOff,
        title: errorText(async.error),
        error: true,
        action: SecondaryButton(
            label: l10n.cal_retry,
            icon: LucideIcons.refreshCw,
            onPressed: onRetry),
      );
    }
    final open = unclosedOf(unclosed.valueOrNull ?? const [], now);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (async.hasError ||
            unclosed.hasError && unclosed.hasValue ||
            newStale) ...[
          // The global strip already says why; this says what it means.
          StaleNotice(onRetry: retrying ? null : onRetry),
          const SizedBox(height: AppSpace.s4),
        ],
        // Silence would look like «nothing is unclosed».
        if (unclosed.hasError && !unclosed.hasValue) ...[
          StaleNotice(
              text: l10n.home_unclosed_load_failed,
              onRetry: retrying ? null : onRetry),
          const SizedBox(height: AppSpace.s6),
        ] else if (open.isNotEmpty) ...[
          UnclosedBlock(
              items: open, range: unclosedRange, now: now, onAll: onAll),
          const SizedBox(height: AppSpace.s6),
        ],
        _Loaded(
            all: all, today: today, now: now, range: range, isNew: isNew),
      ],
    );
  }
}

class _Loaded extends StatelessWidget {
  final List<Appointment> all;
  final DateTime today;
  final DateTime now;
  final DateRange range;
  final bool Function(Appointment) isNew;

  const _Loaded({
    required this.all,
    required this.today,
    required this.now,
    required this.range,
    required this.isNew,
  });

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);

    final todays = all.where((a) => a.day == today).toList();
    final nonCancelled =
        todays.where((a) => a.status != AppointmentStatus.cancelled).toList();
    // «Məbləğ»: completed only; «Qeydlər» counts every non-cancelled (№7).
    final sumLabel = sumMoney(earnedAmounts(todays));

    // «Gözləyən qeydlər»: today, scheduled, from now on (fixes R-11).
    final pending = todays
        .where((a) =>
            a.status == AppointmentStatus.scheduled && a.endsAt.isAfter(now))
        .toList()
      ..sort((a, b) => a.startsAt.compareTo(b.startsAt));

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 4),
          child: Text(
            l10n.today_section_title,
            style: AppTextStyles.sectionLabel()
                .copyWith(color: context.textSecondary),
          ),
        ),
        const SizedBox(height: 12),
        TodaySummaryCard(count: nonCancelled.length, sumLabel: sumLabel),
        const SizedBox(height: 24),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 4),
          child: Text(
            l10n.home_pending_title,
            style: AppTextStyles.sectionLabel()
                .copyWith(color: context.textSecondary),
          ),
        ),
        const SizedBox(height: 12),
        if (pending.isEmpty)
          _EmptyDay(
            title: nonCancelled.isEmpty
                ? l10n.home_empty_title
                : l10n.home_pending_empty,
          )
        else
          for (final a in pending) ...[
            AppointmentCard(
              key: ValueKey(a.id), // a new one above does not move the focus
              appointment: a,
              isNew: isNew(a),
              onTap: () => showAppointmentDetail(
                context,
                appointment: a,
                range: range,
              ),
            ),
            if (a != pending.last) const SizedBox(height: 12),
          ],
      ],
    );
  }
}

class _EmptyDay extends StatelessWidget {
  const _EmptyDay({required this.title});

  final String title;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 32),
      decoration: BoxDecoration(
        color: context.surface,
        borderRadius: BorderRadius.circular(16),
        border:
            context.isDark ? null : Border.all(color: context.surfaceBorder),
        boxShadow: const [
          BoxShadow(
            color: Color(0x33000000),
            blurRadius: 6,
            offset: Offset(0, 2),
          ),
        ],
      ),
      child: Column(
        children: [
          Container(
            width: 64,
            height: 64,
            decoration: BoxDecoration(
              color: context.tokens.bgAccentSubtle,
              shape: BoxShape.circle,
            ),
            child: Icon(LucideIcons.calendar,
                size: 28, color: context.tokens.textAccent),
          ),
          const SizedBox(height: 16),
          Text(
            title,
            textAlign: TextAlign.center,
            style:
                AppTextStyles.emptyTitle().copyWith(color: context.textPrimary),
          ),
          const SizedBox(height: 4),
          Text(
            l10n.home_empty_hint,
            textAlign: TextAlign.center,
            style: AppTextStyles.emptyHint()
                .copyWith(color: context.textSecondary),
          ),
        ],
      ),
    );
  }
}

class _HomeSkeleton extends StatelessWidget {
  const _HomeSkeleton();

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
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [block(96), block(92), block(92)],
    );
  }
}
