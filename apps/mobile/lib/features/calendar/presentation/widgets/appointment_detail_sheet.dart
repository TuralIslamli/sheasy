import 'dart:async';

import 'package:clock/clock.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:sheasy/core/api/api_error.dart';
import 'package:sheasy/core/providers/api_providers.dart';
import 'package:sheasy/core/theme/colors.dart';
import 'package:sheasy/core/theme/text_styles.dart';
import 'package:sheasy/core/theme/tokens.dart';
import 'package:sheasy/core/widgets/confirm_dialog.dart';
import 'package:sheasy/core/widgets/fade_swap.dart';
import 'package:sheasy/core/widgets/message.dart';
import 'package:sheasy/core/widgets/one_tap.dart';
import 'package:sheasy/core/widgets/sheet_constraints.dart';
import 'package:sheasy/features/appointment_form/presentation/appointment_form_sheet.dart';
import 'package:sheasy/features/appointment_form/presentation/client_picker.dart'
    show FieldError;
import 'package:sheasy/features/calendar/domain/appointment.dart';
import 'package:sheasy/features/calendar/domain/appointments_providers.dart';
import 'package:sheasy/features/calendar/domain/new_bookings.dart';
import 'package:sheasy/features/calendar/presentation/widgets/appointment_status.dart';
import 'package:sheasy/features/calendar/presentation/widgets/calendar_labels.dart';
import 'package:sheasy/features/calendar/presentation/widgets/contact_actions.dart';
import 'package:sheasy/features/calendar/presentation/widgets/online_badge.dart';
import 'package:sheasy/features/calendar/presentation/widgets/price_sheet.dart';
import 'package:sheasy/features/clients/domain/client_format.dart';
import 'package:sheasy/features/services/domain/service_format.dart';
import 'package:sheasy/l10n/app_localizations.dart';

/// Opens the appointment detail as a bottom sheet (prototype `?screen=appt`).
/// [range] is the visible calendar range whose notifier owns this appointment;
/// status changes update that provider. [clock] is injectable for tests.
/// [onLateError]: takes the error that came after the card was closed, where a
/// message at the bottom would be covered; false if it cannot.
Future<void> showAppointmentDetail(
  BuildContext context, {
  required Appointment appointment,
  required DateRange range,
  DateTime? clock,
  bool Function(String text)? onLateError,
}) {
  final open = ProviderScope.containerOf(context, listen: false)
      .read(openDetailsProvider.notifier);
  open.state++;
  Future<void>? gone;
  return showModalBottomSheet<void>(
    context: context,
    barrierLabel: AppLocalizations.of(context).close,
    isScrollControlled: true,
    useSafeArea: true,
    constraints: sheetConstraints(context),
    backgroundColor: context.surface,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
    ),
    builder: (context) {
      // After its own motion, unlike the future of the sheet.
      gone ??= ModalRoute.of(context)!.completed.whenComplete(() {
        if (open.mounted) open.state--;
      });
      return AppointmentDetailSheet(
        appointment: appointment,
        range: range,
        clock: clock,
        onLateError: onLateError,
      );
    },
  );
}

/// Reads the live appointment from the range provider so a status change
/// re-renders the sheet in place.
class AppointmentDetailSheet extends ConsumerStatefulWidget {
  /// As the list showed it; used while [range] itself is not loaded.
  final Appointment appointment;
  final DateRange range;
  final DateTime? clock;
  final bool Function(String text)? onLateError;

  const AppointmentDetailSheet({
    super.key,
    required this.appointment,
    required this.range,
    this.clock,
    this.onLateError,
  });

  @override
  ConsumerState<AppointmentDetailSheet> createState() =>
      _AppointmentDetailSheetState();
}

class _AppointmentDetailSheetState extends ConsumerState<AppointmentDetailSheet>
    with WidgetsBindingObserver {
  /// Rebuilds the open sheet at the start time of the appointment.
  Timer? _startTimer;
  DateTime? _timerFor;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void dispose() {
    _startTimer?.cancel();
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    // The timer may not have run in the background.
    if (state == AppLifecycleState.resumed) setState(() => _timerFor = null);
  }

  void _armStartTimer(Appointment? a, DateTime now) {
    final at = a != null &&
            a.status == AppointmentStatus.scheduled &&
            !a.hasStarted(now)
        ? a.startsAt
        : null;
    if (at == _timerFor && at != null) return;
    _startTimer?.cancel();
    _timerFor = at;
    // Forgotten when it fires: a timer may run a fraction early.
    _startTimer = at == null
        ? null
        : Timer(at.difference(now), () => setState(() => _timerFor = null));
  }

  bool _busy = false;
  bool _showCancelHint = false;

  /// Why the last action failed; shown in the sheet, a SnackBar is drawn
  /// under it.
  String? _error;

  /// The scrolling part goes on below its edge.
  bool _below = false;

  Appointment? _current(List<Appointment>? list) {
    if (list == null) return widget.appointment;
    for (final a in list) {
      if (a.id == widget.appointment.id) return a;
    }
    return null;
  }

  /// Returns true when the server has saved the change. The answer may come
  /// after the card was closed (TECH-175 items 6 and 7).
  Future<bool> _change(AppointmentStatus status) async {
    if (_busy) return false;
    setState(() {
      _busy = true;
      _error = null;
    });
    final l10n = AppLocalizations.of(context);
    final messenger = ScaffoldMessenger.of(context);
    // `ref` ends with the card.
    final container = ProviderScope.containerOf(context, listen: false);
    final store = container.read(sessionStoreProvider);
    final session = store.session;
    final onLateError = widget.onLateError;
    final id = widget.appointment.id;
    final range = appointmentsProvider(widget.range);
    // The screen below may drop the day meanwhile. Not longer than the session.
    final hold = container.listen(range, (_, __) {});
    final over = container.listen(sessionOverProvider, (_, over) {
      if (over) hold.close();
    });
    final ApiError? e;
    final bool saved;
    try {
      e = await container.read(range.notifier).changeStatus(id, status);
      if (!messenger.mounted || session != store.session) return false;
      // Read again after the error: the answer was lost, or another phone did it.
      final list = container.read(range);
      saved = e == null ||
          !list.hasError &&
              (list.valueOrNull ?? const [])
                  .any((a) => a.id == id && a.status == status);
      if (saved && e != null) invalidateAppointmentData(container.invalidate);
    } finally {
      hold.close();
      over.close();
    }
    if (mounted && ModalRoute.of(context)?.isActive != false) {
      _settle(saved ? null : e, l10n, messenger);
    } else if (!saved) {
      final text = apiErrorText(l10n, e.messageKey);
      if (!(onLateError?.call(text) ?? false)) showMessage(messenger, text);
    }
    return saved;
  }

  void _settle(
      ApiError? e, AppLocalizations l10n, ScaffoldMessengerState messenger) {
    final text = e == null ? null : apiErrorText(l10n, e.messageKey);
    setState(() {
      _busy = false;
      _error = text;
    });
    // The reload dropped the appointment: the sheet closes, so the page shows it.
    if (text != null &&
        _current(ref.read(appointmentsProvider(widget.range)).valueOrNull) ==
            null) {
      showMessage(messenger, text);
    }
  }

  /// The price sheet is open: two taps in one frame open one.
  bool _pricing = false;

  /// «Tamamlandı» asks for the price first; a completed appointment's price row
  /// corrects it (FB-13a, D-212, D-213).
  Future<void> _openPrice(Appointment a, {required bool complete}) async {
    if (_busy || _pricing) return;
    _pricing = true;
    setState(() => _error = null);
    final l10n = AppLocalizations.of(context);
    final messenger = ScaffoldMessenger.of(context);
    final conflict = await showPriceSheet(context,
        appointment: a, range: widget.range, complete: complete);
    _pricing = false;
    if (!mounted || conflict == null) return;
    setState(() => _busy = true);
    // Changed on another device: reload, then say why.
    invalidateAppointmentData(ref.invalidate);
    try {
      await ref.read(appointmentsProvider(widget.range).future);
    } catch (_) {
      // The error below is shown anyway.
    }
    if (mounted) _settle(conflict, l10n, messenger);
  }

  Future<void> _confirmCancel(Appointment a) async {
    if (_busy) return; // another action tapped in the same frame
    final l10n = AppLocalizations.of(context);
    final past = !a.endsAt.isAfter(widget.clock ?? clock.now());
    final confirmed = await showDialog<bool>(
      context: context,
      barrierLabel: AppLocalizations.of(context).close,
      builder: (_) => ConfirmDialog(
        title: l10n.appt_cancel_confirm,
        body: past ? l10n.appt_cancel_body_past : l10n.appt_cancel_body,
        confirm: l10n.appt_cancel,
      ),
    );
    if (confirmed != true) return;
    final ok = await _change(AppointmentStatus.cancelled);
    if (ok && mounted && a.isOnline) setState(() => _showCancelHint = true);
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final labels = CalendarLabels(l10n);
    final now = widget.clock ?? clock.now();

    final list = ref.watch(appointmentsProvider(widget.range)).valueOrNull;
    final a = _current(list);
    _armStartTimer(a, now);
    // If the appointment vanished (e.g. reload after a conflict), close. Not
    // while a form is on top: maybePop would close that one instead.
    if (a == null) {
      if (ModalRoute.isCurrentOf(context) != false) {
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (mounted) Navigator.of(context).maybePop();
        });
      }
      return const SizedBox.shrink();
    }

    // Here, not in [showAppointmentDetail]: a card opened from an old cache
    // learns only from the live list that the booking is new.
    if (a.unseen && !ref.watch(seenBookingsProvider).contains(a.id)) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) ref.read(seenBookingsProvider.notifier).mark(a);
      });
    }

    final visual = AppointmentStatusVisual.of(context, a.status, l10n);

    return SafeArea(
      top: false,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(20, 12, 20, 0),
        child: Column(mainAxisSize: MainAxisSize.min, children: [
        // Outside the scroll view: a drag here closes the card at any length.
        Container(
          width: 36,
          height: 4,
          decoration: BoxDecoration(
            color: context.buttonBorder,
            borderRadius: BorderRadius.circular(2),
          ),
        ),
        const SizedBox(height: 16),
        _Head(appointment: a),
        const SizedBox(height: 12),
        Flexible(
        child: _EdgeFades(
          onBelow: (below) => setState(() => _below = below),
          child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              if (a.clientPhone != null && a.clientPhone!.isNotEmpty) ...[
                ContactActions(
                  appointment: a,
                  layout: ContactActionsLayout.row,
                  onResult: (ok) {
                    if (mounted) {
                      setState(() => _error = ok ? null : l10n.error_generic);
                    }
                  },
                ),
                const SizedBox(height: 12),
              ],
              _Pills(visual: visual, isOnline: a.isOnline),
              if (a.bookedName != null && a.bookedName!.isNotEmpty) ...[
                const SizedBox(height: 8),
                Text(
                  l10n.appt_online_name(a.bookedName!),
                  style: AppTextStyles.bodySm()
                      .copyWith(color: context.textSecondary),
                ),
              ],
              const SizedBox(height: 12),
              _Row(label: l10n.appt_row_service, value: a.serviceName),
              _Row(label: l10n.appt_row_date, value: labels.dayMonth(a.day)),
              _Row(label: l10n.appt_row_time, value: a.timeLabel),
              _Row(
                label: l10n.appt_row_duration,
                value: formatDuration(l10n, a.durationMinutes),
              ),
              if (a.status == AppointmentStatus.completed)
                _EditRow(
                  label: l10n.appt_row_price,
                  value: formatMoney(a.priceAmount),
                  action: l10n.appt_change_price,
                  onTap:
                      _busy ? null : () => _openPrice(a, complete: false),
                )
              else
                _Row(
                    label: l10n.appt_row_price,
                    value: formatMoney(a.priceAmount)),
              if (a.notes != null && a.notes!.isNotEmpty)
                _NoteRow(label: l10n.appt_row_note, text: a.notes!),
              // Without a client there is nobody to tell.
              if (_showCancelHint && a.isOnline && a.clientName != null) ...[
                const SizedBox(height: 16),
                _CancelOnlineHint(phone: a.clientPhone),
              ],
              if (a.status == AppointmentStatus.scheduled &&
                  !a.hasStarted(now)) ...[
                const SizedBox(height: AppSpace.s4),
                const _NotStartedHint(),
                const SizedBox(height: AppSpace.s3),
              ] else
                const SizedBox(height: 20),
              FadeSwap(
                of: a.status,
                child: _Actions(
                  appointment: a,
                  now: now,
                  busy: _busy,
                  onComplete: () => _openPrice(a, complete: true),
                  onNoShow: () => _change(AppointmentStatus.noShow),
                  onBackToScheduled: () => _change(AppointmentStatus.scheduled),
                  onCancel: () => _confirmCancel(a),
                ),
              ),
            ],
          ),
        )),
        ),
        // Outside the scroll view: visible at any scroll position.
        if (_error != null) FieldError(_error!),
        // The bottom margin. The chevron is for the eye only: the fade alone
        // does not show when it falls on a gap between rows.
        SizedBox(
          height: AppSpace.s5,
          child: _below
              ? IgnorePointer(
                  child: Icon(LucideIcons.chevronDown,
                      size: AppSize.iconMd, color: context.textSecondary),
                )
              : null,
        ),
        ]),
      ),
    );
  }
}

/// Fades [child] out at an edge beyond which it scrolls on (TECH-134).
class _EdgeFades extends StatefulWidget {
  final Widget child;

  /// There is more below, or not any more.
  final ValueChanged<bool> onBelow;
  const _EdgeFades({required this.child, required this.onBelow});

  @override
  State<_EdgeFades> createState() => _EdgeFadesState();
}

class _EdgeFadesState extends State<_EdgeFades> {
  bool _above = false;
  bool _below = false;

  bool _update(ScrollMetrics m) {
    // Less than a pixel is rounding, not content.
    final above = m.extentBefore >= 1, below = m.extentAfter >= 1;
    if (below != _below) widget.onBelow(below);
    if (above != _above || below != _below) {
      setState(() {
        _above = above;
        _below = below;
      });
    }
    return false;
  }

  Widget _fade({required bool top}) {
    final color = context.tokens.bgSurface;
    return Positioned(
      key: ValueKey(top ? 'fade_top' : 'fade_bottom'),
      left: 0,
      right: 0,
      top: top ? 0 : null,
      bottom: top ? null : 0,
      height: AppSpace.s6,
      child: IgnorePointer(
        child: DecoratedBox(
          decoration: BoxDecoration(
            gradient: LinearGradient(
              begin: top ? Alignment.bottomCenter : Alignment.topCenter,
              end: top ? Alignment.topCenter : Alignment.bottomCenter,
              colors: [color.withAlpha(0), color],
            ),
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    // The first one comes with the first layout and when the content changes.
    return NotificationListener<ScrollMetricsNotification>(
      onNotification: (n) => _update(n.metrics),
      child: NotificationListener<ScrollUpdateNotification>(
        onNotification: (n) => _update(n.metrics),
        child: Stack(children: [
          widget.child,
          if (_above) _fade(top: true),
          if (_below) _fade(top: false),
        ]),
      ),
    );
  }
}

class _Head extends StatelessWidget {
  final Appointment appointment;
  const _Head({required this.appointment});

  @override
  Widget build(BuildContext context) {
    final name = appointment.clientName;
    final hasPhone =
        appointment.clientPhone != null && appointment.clientPhone!.isNotEmpty;
    return Row(
      children: [
        Container(
          width: 48,
          height: 48,
          alignment: Alignment.center,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            color: context.tokens.bgSurfaceRaised,
            border: Border.all(color: context.surfaceBorder),
          ),
          child: ExcludeSemantics(
            excluding: name == null, // «?» says nothing
            child: Text(
              appointment.initials,
              style: AppTextStyles.statValue()
                  .copyWith(color: context.tokens.textPrimary),
            ),
          ),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                name ?? AppLocalizations.of(context).client_deleted,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: AppTextStyles.titleSm().copyWith(
                    color: name == null
                        ? context.textSecondary
                        : context.textPrimary),
              ),
              if (hasPhone)
                Text(
                  formatClientPhone(appointment.clientPhone!),
                  style: AppTextStyles.bodySm()
                      .copyWith(color: context.textSecondary),
                ),
            ],
          ),
        ),
      ],
    );
  }
}

class _Pills extends StatelessWidget {
  final AppointmentStatusVisual visual;
  final bool isOnline;
  const _Pills({required this.visual, required this.isOnline});

  @override
  Widget build(BuildContext context) {
    return Wrap(
      spacing: 6,
      runSpacing: 6,
      children: [
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
          decoration: BoxDecoration(
            color: visual.bg,
            borderRadius: BorderRadius.circular(999),
          ),
          child: Text(
            visual.label,
            style: AppTextStyles.pillBadge().copyWith(color: visual.color),
          ),
        ),
        if (isOnline) const OnlineBadge(),
      ],
    );
  }
}

class _Row extends StatelessWidget {
  final String label;
  final String value;

  /// After the value, e.g. the pencil of an editable row.
  final Widget? trailing;
  const _Row({required this.label, required this.value, this.trailing});

  @override
  Widget build(BuildContext context) {
    return Container(
      constraints: const BoxConstraints(minHeight: 44),
      decoration: BoxDecoration(
        border: Border(bottom: BorderSide(color: context.surfaceBorder)),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          Text(
            label,
            style: AppTextStyles.bodyMd().copyWith(color: context.textSecondary),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Text(
              value,
              textAlign: TextAlign.right,
              style:
                  AppTextStyles.labelLg().copyWith(color: context.textPrimary),
            ),
          ),
          if (trailing != null) ...[
            const SizedBox(width: AppSpace.s2),
            trailing!,
          ],
        ],
      ),
    );
  }
}

/// «Şərh»: a note may be long, so the text is under the label.
class _NoteRow extends StatelessWidget {
  final String label;
  final String text;
  const _NoteRow({required this.label, required this.text});

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(vertical: AppSpace.s3),
      decoration: BoxDecoration(
        border: Border(bottom: BorderSide(color: context.surfaceBorder)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            label,
            style: AppTextStyles.bodyMd().copyWith(color: context.textSecondary),
          ),
          const SizedBox(height: AppSpace.s1),
          Text(
            text,
            style: AppTextStyles.bodyMd().copyWith(color: context.textPrimary),
          ),
        ],
      ),
    );
  }
}

/// A [_Row] that is one button as a whole, with a pencil. null [onTap]: busy.
class _EditRow extends StatelessWidget {
  final String label;
  final String value;
  final String action;
  final VoidCallback? onTap;
  const _EditRow({
    required this.label,
    required this.value,
    required this.action,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      enabled: onTap != null,
      excludeSemantics: true,
      label: '$label: $value. $action',
      onTap: onTap,
      child: InkWell(
        onTap: onTap,
        child: _Row(
          label: label,
          value: value,
          trailing: Opacity(
            opacity: onTap == null ? 0.6 : 1,
            child: Icon(LucideIcons.pencil,
                size: AppSize.iconSm, color: context.tokens.textAccent),
          ),
        ),
      ),
    );
  }
}

/// Why «Tamamlandı» and «Gəlmədi» are not here yet (AUD-08).
class _NotStartedHint extends StatelessWidget {
  const _NotStartedHint();

  @override
  Widget build(BuildContext context) {
    final color = context.textSecondary;
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Icon(LucideIcons.clock, size: AppSize.iconSm, applyTextScaling: true, color: color),
        const SizedBox(width: AppSpace.s2),
        Expanded(
          child: Text(
            AppLocalizations.of(context).appt_not_started_hint,
            style: AppTextStyles.bodySm().copyWith(color: color),
          ),
        ),
      ],
    );
  }
}

class _CancelOnlineHint extends StatelessWidget {
  final String? phone;
  const _CancelOnlineHint({required this.phone});

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: context.statusWarning.withValues(alpha: 0.15),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: context.statusWarning),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(LucideIcons.info, size: 20, color: context.statusWarning),
          const SizedBox(width: 8),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  l10n.appt_cancel_online_hint,
                  style: AppTextStyles.bodySm()
                      .copyWith(color: context.textPrimary),
                ),
                if (phone != null && phone!.isNotEmpty) ...[
                  const SizedBox(height: 8),
                  // Text, not a button (D-102): the buttons are in the contact row.
                  Text(
                    l10n.appt_call,
                    style: AppTextStyles.labelSmStrong()
                        .copyWith(color: context.textPrimary),
                  ),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _Actions extends StatelessWidget {
  final Appointment appointment;
  final DateTime now;
  final bool busy;
  final VoidCallback onComplete;
  final VoidCallback onNoShow;
  final VoidCallback onBackToScheduled;
  final VoidCallback onCancel;

  const _Actions({
    required this.appointment,
    required this.now,
    required this.busy,
    required this.onComplete,
    required this.onNoShow,
    required this.onBackToScheduled,
    required this.onCancel,
  });

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);

    switch (appointment.status) {
      case AppointmentStatus.scheduled:
        final started = appointment.hasStarted(now);
        return Column(
          children: [
            if (started) ...[
              _Pair(
                _Btn.fill(
                  icon: LucideIcons.check,
                  label: l10n.appt_complete,
                  bg: AppColors.statusFillSuccess,
                  onTap: busy ? null : onComplete,
                ),
                _Btn.secondary(
                  label: l10n.appt_no_show,
                  onTap: busy ? null : onNoShow,
                ),
              ),
              const SizedBox(height: 8),
            ],
            _Pair(
              _Btn.secondary(
                icon: LucideIcons.pencil,
                label: l10n.appt_edit,
                // UI-26: edit only while scheduled (rule 3).
                onTap: busy
                    ? null
                    : () => showAppointmentForm(context, appointment: appointment),
              ),
              _Btn.outline(
                label: l10n.appt_cancel,
                color: context.statusError,
                onTap: busy ? null : onCancel,
              ),
            ),
          ],
        );
      case AppointmentStatus.completed:
        return _Pair(
          _Btn.secondary(
            label: l10n.appt_back_to_scheduled,
            onTap: busy ? null : onBackToScheduled,
          ),
          _Btn.secondary(
            label: l10n.appt_no_show,
            onTap: busy ? null : onNoShow,
          ),
        );
      case AppointmentStatus.noShow:
        return _Pair(
          _Btn.secondary(
            label: l10n.appt_back_to_scheduled,
            onTap: busy ? null : onBackToScheduled,
          ),
          _Btn.secondary(
            label: l10n.appt_complete,
            onTap: busy ? null : onComplete,
          ),
        );
      case AppointmentStatus.cancelled:
        return const SizedBox.shrink();
    }
  }
}

/// Two buttons in halves; if either label does not fit its half on one line,
/// one under the other at full width.
class _Pair extends StatelessWidget {
  final _Btn first;
  final _Btn second;
  const _Pair(this.first, this.second);

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, box) {
        final half = (box.maxWidth - AppSpace.s2) / 2;
        if (first.width(context) <= half && second.width(context) <= half) {
          return Row(children: [
            Expanded(child: first),
            const SizedBox(width: AppSpace.s2),
            Expanded(child: second),
          ]);
        }
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [first, const SizedBox(height: AppSpace.s2), second],
        );
      },
    );
  }
}

enum _BtnKind { fill, secondary, outline }

class _Btn extends StatelessWidget {
  final _BtnKind kind;
  final String label;
  final IconData? icon;
  final Color? bg;
  final Color? color;
  final VoidCallback? onTap;

  const _Btn._({
    required this.kind,
    required this.label,
    this.icon,
    this.bg,
    this.color,
    this.onTap,
  });

  factory _Btn.fill({
    required String label,
    required Color bg,
    IconData? icon,
    VoidCallback? onTap,
  }) =>
      _Btn._(kind: _BtnKind.fill, label: label, icon: icon, bg: bg, onTap: onTap);

  factory _Btn.secondary({
    required String label,
    IconData? icon,
    VoidCallback? onTap,
  }) =>
      _Btn._(kind: _BtnKind.secondary, label: label, icon: icon, onTap: onTap);

  factory _Btn.outline({
    required String label,
    required Color color,
    VoidCallback? onTap,
  }) =>
      _Btn._(kind: _BtnKind.outline, label: label, color: color, onTap: onTap);

  /// Width of the button with its label on one line: text, icon, padding and
  /// the 1 px border on both sides.
  double width(BuildContext context) {
    var style =
        DefaultTextStyle.of(context).style.merge(AppTextStyles.buttonLabel());
    if (MediaQuery.boldTextOf(context)) {
      style = style.copyWith(fontWeight: FontWeight.bold);
    }
    final painter = TextPainter(
      text: TextSpan(text: label, style: style),
      textDirection: Directionality.of(context),
      textScaler: MediaQuery.textScalerOf(context),
    )..layout();
    final text = painter.width;
    painter.dispose();
    return text + (icon == null ? 0 : 16 + 6) + 2 * AppSpace.s2 + 2;
  }

  @override
  Widget build(BuildContext context) {
    final Color fg;
    final Color background;
    final BoxBorder? border;
    switch (kind) {
      case _BtnKind.fill:
        fg = AppColors.white;
        background = bg!;
        border = null;
      case _BtnKind.secondary:
        fg = context.textPrimary;
        background = context.buttonBg;
        border = context.isDark ? null : Border.all(color: context.surfaceBorder);
      case _BtnKind.outline:
        fg = color!;
        background = Colors.transparent;
        border = Border.all(color: context.surfaceBorder);
    }

    return Opacity(
      opacity: onTap == null ? 0.6 : 1,
      child: OneTap(
        onTap: onTap,
        builder: (onTap) => GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: onTap,
          child: Container(
            constraints: const BoxConstraints(minHeight: 44),
            alignment: Alignment.center,
            decoration: BoxDecoration(
              color: background,
              borderRadius: BorderRadius.circular(12),
              border: border,
            ),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 8),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.center,
                mainAxisSize: MainAxisSize.min,
                children: [
                  if (icon != null) ...[
                    Icon(icon, size: 16, color: fg),
                    const SizedBox(width: 6),
                  ],
                  Flexible(
                    child: Text(
                      label,
                      textAlign: TextAlign.center,
                      style: AppTextStyles.buttonLabel().copyWith(color: fg),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
