import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:sheasy/core/providers/api_providers.dart';
import 'package:sheasy/core/time/baku_time.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:sheasy/core/api/api_error.dart';
import 'package:sheasy/core/theme/colors.dart';
import 'package:sheasy/core/theme/tokens.dart';
import 'package:sheasy/core/widgets/message.dart';
import 'package:sheasy/core/widgets/state_message.dart';
import 'package:sheasy/core/theme/text_styles.dart';
import 'package:sheasy/features/calendar/domain/appointment.dart';
import 'package:sheasy/features/calendar/domain/appointments_providers.dart';
import 'package:sheasy/features/calendar/presentation/widgets/appointment_card.dart';
import 'package:sheasy/features/calendar/presentation/widgets/appointment_detail_sheet.dart';
import 'package:sheasy/features/home/presentation/widgets/home_header.dart';
import 'package:sheasy/features/home/presentation/widgets/share_booking_banner.dart';
import 'package:sheasy/features/home/presentation/widgets/today_summary_card.dart';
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
  bool _bannerDismissed = false;

  /// Today plus the [unclosedDays] before it, in one request: the past days
  /// feed «Bağlanmamış qeydlər».
  DateRange get _range => DateRange(
      DateTime(_today.year, _today.month, _today.day - unclosedDays), _today);

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    // «Today» and the greeting follow Asia/Baku, not the device zone.
    _today = bakuToday(widget.clock);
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

  /// Recomputes «today» (the app can sit in the background for days).
  /// Returns true if the day changed; the new range then loads by itself.
  bool _syncToday() {
    _scheduleMidnight();
    final today = bakuToday(widget.clock);
    if (today == _today || !mounted) return false;
    setState(() => _today = today);
    return true;
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      if (!_syncToday()) {
        ref.read(appointmentsProvider(_range).notifier).refresh();
      }
      _refreshOnlineBookingCount();
    }
  }

  // BOOK-03: while the share banner shows, re-read /v1/me so it hides after the first online booking.
  void _refreshOnlineBookingCount() {
    if ((ref.read(currentMeProvider)?.profile.onlineBookingCount ?? 0) ==
        0) {
      ref.invalidate(meProvider);
    }
  }

  bool _retrying = false;

  Future<void> _retry() async {
    if (_retrying) return;
    setState(() => _retrying = true);
    await ref.read(appointmentsProvider(_range).notifier).refresh();
    if (mounted) setState(() => _retrying = false);
  }

  @override
  Widget build(BuildContext context) {
    final now = toBaku(widget.clock ?? DateTime.now());
    final async = ref.watch(appointmentsProvider(_range));
    ref.listen(appointmentsTickProvider, (_, __) =>
        ref.read(appointmentsProvider(_range).notifier).refreshQuietly());
    onBackOnline(ref, () {
      final p = appointmentsProvider(_range);
      if (ref.read(p).hasError) ref.invalidate(p);
    });
    // D-54: the share banner hides once the first online booking arrives.
    final me = ref.watch(currentMeProvider);
    final onlineBookings = me?.profile.onlineBookingCount ?? 0;
    // TECH-102: the master switched booking off themselves: nothing to ask.
    final missing = me?.bookingReadiness.missing ?? const [];
    final switchedOff =
        missing.length == 1 && missing.first == 'booking_disabled';
    final showBanner =
        onlineBookings == 0 && !_bannerDismissed && !switchedOff;

    return Container(
      color: context.screenBg,
      child: RefreshIndicator(
        onRefresh: () {
          _refreshOnlineBookingCount();
          return ref.read(appointmentsProvider(_range).notifier).refresh();
        },
        child: ListView(
          // 40 above the bottom bar (TECH-121).
          padding: EdgeInsets.only(
              bottom: MediaQuery.paddingOf(context).bottom + 40),
          children: [
            HomeHeader(now: now),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 20),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  if (showBanner) ...[
                    ShareBookingBanner(
                      ready: me?.bookingReadiness.ready ?? true,
                      onLater: () => setState(() => _bannerDismissed = true),
                      onShare: () async {
                        await Navigator.of(context).push(
                          MaterialPageRoute<void>(
                              builder: (_) => const OnlineBookingScreen()),
                        );
                        // The page may work now: the card follows /v1/me.
                        if (mounted) _refreshOnlineBookingCount();
                      },
                    ),
                    const SizedBox(height: 24),
                  ],
                  _Content(
                    async: async,
                    today: _today,
                    now: now,
                    range: _range,
                    retrying: _retrying,
                    onRetry: _retry,
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Days before today searched for past appointments still «Gözlənilir».
const unclosedDays = 7;

class _Content extends StatelessWidget {
  final AsyncValue<List<Appointment>> async;
  final DateTime today;
  final DateTime now;
  final DateRange range;
  final bool retrying;
  final VoidCallback onRetry;

  const _Content({
    required this.async,
    required this.today,
    required this.now,
    required this.range,
    required this.retrying,
    required this.onRetry,
  });

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final e = async.error;
    final errorText = e is ApiError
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
        title: errorText,
        error: true,
        action: SecondaryButton(
            label: l10n.cal_retry,
            icon: LucideIcons.refreshCw,
            onPressed: onRetry),
      );
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (async.hasError) ...[
          // The global strip already says why; this says what it means.
          StaleNotice(onRetry: retrying ? null : onRetry),
          const SizedBox(height: AppSpace.s4),
        ],
        _Loaded(all: all, today: today, now: now, range: range),
      ],
    );
  }
}

class _Loaded extends StatelessWidget {
  final List<Appointment> all;
  final DateTime today;
  final DateTime now;
  final DateRange range;

  const _Loaded({
    required this.all,
    required this.today,
    required this.now,
    required this.range,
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

    // «Bağlanmamış qeydlər»: ended but still scheduled, newest first.
    final unclosed = all
        .where((a) =>
            a.status == AppointmentStatus.scheduled && !a.endsAt.isAfter(now))
        .toList()
      ..sort((a, b) => b.startsAt.compareTo(a.startsAt));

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
        if (unclosed.isNotEmpty) _UnclosedBlock(items: unclosed, range: range),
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

/// «Bağlanmamış qeydlər». A close moves the list up, so a quick second tap
/// would close the next appointment (Idrak): after a tap the whole block
/// ignores taps until the request is done and a short pause has passed.
class _UnclosedBlock extends ConsumerStatefulWidget {
  final List<Appointment> items;
  final DateRange range;
  const _UnclosedBlock({required this.items, required this.range});

  @override
  ConsumerState<_UnclosedBlock> createState() => _UnclosedBlockState();
}

class _UnclosedBlockState extends ConsumerState<_UnclosedBlock> {
  bool _locked = false;
  Timer? _unlock;

  @override
  void dispose() {
    _unlock?.cancel();
    super.dispose();
  }

  Future<void> _complete(Appointment a) async {
    if (_locked) return;
    final messenger = ScaffoldMessenger.of(context);
    final l10n = AppLocalizations.of(context);
    setState(() => _locked = true);
    final e = await ref
        .read(appointmentsProvider(widget.range).notifier)
        .changeStatus(a.id, AppointmentStatus.completed);
    if (e != null) {
      showMessage(messenger, apiErrorText(l10n, e.messageKey));
    }
    // > 300 ms (a double tap) and < 1 s (a deliberate next tap).
    if (mounted) {
      _unlock = Timer(const Duration(milliseconds: 500),
          () => setState(() => _locked = false));
    }
  }

  @override
  Widget build(BuildContext context) {
    return IgnorePointer(
      ignoring: _locked,
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 4),
          child: Text(
            AppLocalizations.of(context).home_unclosed_title,
            style: AppTextStyles.sectionLabel()
                .copyWith(color: context.textSecondary),
          ),
        ),
        const SizedBox(height: 12),
        for (final a in widget.items) ...[
          _UnclosedItem(
            key: ValueKey(a.id),
            appointment: a,
            range: widget.range,
            onComplete: _locked ? null : () => _complete(a),
          ),
          const SizedBox(height: 12),
        ],
        const SizedBox(height: 12),
      ]),
    );
  }
}

/// A past appointment still «Gözlənilir»: one tap closes it as completed;
/// the card opens the detail sheet for «Gəlmədi» / «Ləğv et».
class _UnclosedItem extends StatelessWidget {
  final Appointment appointment;
  final DateRange range;
  final VoidCallback? onComplete;
  const _UnclosedItem({
    super.key,
    required this.appointment,
    required this.range,
    required this.onComplete,
  });

  @override
  Widget build(BuildContext context) {
    final a = appointment;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        AppointmentCard(
          appointment: a,
          onTap: () =>
              showAppointmentDetail(context, appointment: a, range: range),
        ),
        const SizedBox(height: AppSpace.s2),
        FilledButton.icon(
          style: FilledButton.styleFrom(
            minimumSize: const Size.fromHeight(AppSize.touchTargetMin),
            backgroundColor: AppColors.statusFillSuccess,
            foregroundColor: AppColors.white,
            shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(AppRadius.md)),
          ),
          onPressed: onComplete,
          icon: const Icon(LucideIcons.check, size: AppSize.iconMd),
          label: Text(AppLocalizations.of(context).appt_complete),
        ),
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
