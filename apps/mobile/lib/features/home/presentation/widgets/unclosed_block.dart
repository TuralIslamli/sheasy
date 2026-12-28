import 'package:clock/clock.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:sheasy/core/api/api_error.dart';
import 'package:sheasy/core/theme/text_styles.dart';
import 'package:sheasy/core/theme/tokens.dart';
import 'package:sheasy/core/time/baku_time.dart';
import 'package:sheasy/core/widgets/confirm_dialog.dart';
import 'package:sheasy/core/widgets/one_tap.dart';
import 'package:sheasy/core/widgets/sheet_constraints.dart';
import 'package:sheasy/core/widgets/whole_words.dart';
import 'package:sheasy/features/calendar/domain/appointment.dart';
import 'package:sheasy/features/calendar/domain/appointments_providers.dart';
import 'package:sheasy/features/calendar/presentation/widgets/appointment_detail_sheet.dart';
import 'package:sheasy/features/calendar/presentation/widgets/calendar_labels.dart';
import 'package:sheasy/features/calendar/presentation/widgets/price_sheet.dart';
import 'package:sheasy/features/home/domain/unclosed_actions.dart';
import 'package:sheasy/features/services/domain/service_format.dart';
import 'package:sheasy/l10n/app_localizations.dart';

/// «Bağlanmamış qeydlər» on Home (FB-13b, variant A «List»): the newest three
/// and «Hamısı (n)».
class UnclosedBlock extends StatelessWidget {
  const UnclosedBlock({
    super.key,
    required this.items,
    required this.range,
    required this.now,
    required this.onAll,
  });

  static const maxRows = 3;

  final List<Appointment> items;
  final DateRange range;
  final DateTime now;

  /// Completes when «Hamısı» is closed.
  final Future<void> Function() onAll;

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    final t = context.tokens;
    return UnclosedCard(
      items: items.take(maxRows).toList(),
      range: range,
      now: now,
      header: Padding(
        padding: const EdgeInsets.symmetric(
            horizontal: AppSpace.s4, vertical: AppSpace.s3),
        child: Row(children: [
          Container(
            width: 36,
            height: 36,
            decoration: BoxDecoration(
              color: t.statusWarningSubtle,
              borderRadius: BorderRadius.circular(AppRadius.md),
            ),
            child: Icon(LucideIcons.clock,
                size: AppSize.iconMd, color: t.statusWarning),
          ),
          const SizedBox(width: AppSpace.s3),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Semantics(
                  header: true,
                  child: WholeWords(l.home_unclosed_title(items.length),
                      style: AppTextStyles.titleSm()
                          .copyWith(color: t.textPrimary)),
                ),
                Text(l.home_unclosed_hint,
                    style: AppTextStyles.caption()
                        .copyWith(color: t.textSecondary)),
              ],
            ),
          ),
        ]),
      ),
      footer: items.length <= maxRows
          ? null
          : OneTap(
              onTap: onAll,
              builder: (onTap) => TextButton(
                style: TextButton.styleFrom(
                  minimumSize: const Size.fromHeight(AppSize.touchTargetMin),
                  foregroundColor: t.textAccent,
                  shape: const RoundedRectangleBorder(),
                ),
                onPressed: onTap,
                child: Text(l.home_unclosed_all(items.length),
                    style: AppTextStyles.labelLg()),
              ),
            ),
    );
  }
}

/// The rows in one card, with lines between them.
class UnclosedCard extends StatelessWidget {
  const UnclosedCard({
    super.key,
    required this.items,
    required this.range,
    required this.now,
    this.header,
    this.footer,
  });

  final List<Appointment> items;
  final DateRange range;
  final DateTime now;
  final Widget? header;
  final Widget? footer;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    final parts = [
      if (header != null) header!,
      for (final a in items)
        _UnclosedRow(key: ValueKey(a.id), appointment: a, range: range, now: now),
      if (footer != null) footer!,
    ];
    return Material(
      color: t.bgSurface,
      clipBehavior: Clip.antiAlias,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(AppRadius.lg),
        side: BorderSide(color: t.borderDefault),
      ),
      child: Padding(
        padding: const EdgeInsets.all(AppSize.borderWidth),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            for (final (i, part) in parts.indexed) ...[
              if (i > 0)
                Divider(
                    height: AppSize.borderWidth,
                    thickness: AppSize.borderWidth,
                    color: t.borderDefault),
              part,
            ],
          ],
        ),
      ),
    );
  }
}

enum _More { price, noShow, open, cancel }

class _UnclosedRow extends ConsumerWidget {
  const _UnclosedRow({
    super.key,
    required this.appointment,
    required this.range,
    required this.now,
  });

  final Appointment appointment;
  final DateRange range;
  final DateTime now;

  /// «Bu gün, 10:00», «Dünən, 18:00», «20 dekabr, 17:00».
  String _when(AppLocalizations l) {
    final day = appointment.day;
    final today = bakuToday(now);
    final date = day == today
        ? l.date_today
        : day == DateTime(today.year, today.month, today.day - 1)
            ? l.date_yesterday
            : CalendarLabels(l).dayMonth(day);
    return '$date, ${formatBakuTime(appointment.startsAt)}';
  }

  Future<void> _close(WidgetRef ref, AppointmentStatus status, {String? price}) =>
      ref
          .read(unclosedActionsProvider.notifier)
          .close(range, appointment, (status: status, price: price));

  /// The sheet reads the whole day; until it has loaded it shows this one.
  Future<void> _open(BuildContext context) => showAppointmentDetail(context,
      appointment: appointment,
      range: DateRange(appointment.day, appointment.day));

  Future<void> _more(BuildContext context, WidgetRef ref) async {
    final l = AppLocalizations.of(context);
    final a = appointment;
    // The row may be gone by the time a sheet closes.
    final actions = ref.read(unclosedActionsProvider.notifier);
    final picked = await showModalBottomSheet<_More>(
      context: context,
      barrierLabel: AppLocalizations.of(context).close,
      isScrollControlled: true,
      useSafeArea: true,
      constraints: sheetConstraints(context),
      backgroundColor: context.tokens.bgSurface,
      shape: const RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(top: Radius.circular(24))),
      builder: (_) => _MoreSheet(
        title: '${a.clientName ?? l.client_deleted} · ${a.serviceName}',
        subtitle: '${_when(l)} · ${formatMoney(a.priceAmount)}',
      ),
    );
    if (picked == null || !context.mounted) return;
    switch (picked) {
      case _More.price:
        final conflict = await showPriceSheet(context,
            appointment: a,
            range: range,
            complete: true,
            onSaved: (price) => actions.closedInSheet(a, price));
        if (conflict != null) actions.changedElsewhere(a, conflict);
      case _More.noShow:
        await _close(ref, AppointmentStatus.noShow);
      case _More.open:
        await _open(context);
      case _More.cancel:
        final past = !a.endsAt.isAfter(clock.now());
        final confirmed = await showDialog<bool>(
          context: context,
          barrierLabel: AppLocalizations.of(context).close,
          builder: (_) => ConfirmDialog(
            title: l.appt_cancel_confirm,
            body: past ? l.appt_cancel_body_past : l.appt_cancel_body,
            confirm: l.appt_cancel,
          ),
        );
        if (confirmed == true && context.mounted) {
          await _close(ref, AppointmentStatus.cancelled);
        }
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l = AppLocalizations.of(context);
    final t = context.tokens;
    final a = appointment;
    final state = ref.watch(unclosedActionsProvider);
    final failure = state.failed[a.id];
    final name = a.clientName ?? l.client_deleted;
    // `textSecondary` is too pale on the error background.
    final soft = failure == null ? t.textSecondary : t.textPrimary;

    // Not disabled while locked: the look stays, the press does nothing.
    Future<void> guard(Future<void> Function() f) async {
      if (!ref.read(unclosedActionsProvider).locked) await f();
    }

    final text = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(name,
            style: AppTextStyles.titleSm().copyWith(
                color: a.clientName == null ? soft : t.textPrimary)),
        Text('${a.serviceName} · ${formatMoney(a.priceAmount)}',
            style: AppTextStyles.bodySm().copyWith(color: soft)),
        if (failure == null)
          Text(_when(l), style: AppTextStyles.labelSm().copyWith(color: soft))
        else
          Semantics(
            liveRegion: true,
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Icon(LucideIcons.triangleAlert,
                    size: AppSize.iconSm,
                    applyTextScaling: true,
                    color: t.statusError),
                const SizedBox(width: AppSpace.s1),
                Expanded(
                  child: Text(
                      apiErrorCause(l, failure.error, l.save_failed),
                      style: AppTextStyles.labelSm()
                          .copyWith(color: t.statusError)),
                ),
              ],
            ),
          ),
      ],
    );

    final label = failure == null ? l.appt_complete : l.home_unclosed_retry;
    final button = OneTap(
      onTap: () => guard(() => failure == null
          ? _close(ref, AppointmentStatus.completed, price: a.priceAmount)
          : _close(ref, failure.request.status,
              // The price the row shows now, not the first attempt's (D-230).
              price: failure.request.price == null ? null : a.priceAmount)),
      builder: (onTap) => _CloseButton(
        label: label,
        semanticsLabel: '$label: $name, ${a.serviceName}',
        icon: failure == null ? null : LucideIcons.refreshCw,
        busy: state.busyId == a.id,
        onPressed: onTap!,
      ),
    );
    final more = OneTap(
      onTap: () => guard(() => _more(context, ref)),
      builder: (onTap) => IconButton(
        constraints: const BoxConstraints.tightFor(
            width: AppSize.touchTargetMin, height: AppSize.touchTargetMin),
        style: const ButtonStyle(
            tapTargetSize: MaterialTapTargetSize.shrinkWrap),
        tooltip: l.home_unclosed_more_a11y(name),
        icon: Icon(LucideIcons.ellipsisVertical,
            size: AppSize.iconMd, color: t.textPrimary),
        onPressed: onTap,
      ),
    );

    return Material(
      color: failure == null ? Colors.transparent : t.statusErrorSubtle,
      child: OneTap(
        onTap: () => guard(() => _open(context)),
        builder: (onTap) => InkWell(
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(
                AppSpace.s4, AppSpace.s3, AppSpace.s2, AppSpace.s3),
            child: LayoutBuilder(builder: (context, box) {
              final left = box.maxWidth -
                  AppSpace.s2 -
                  _CloseButton.width(context, label, icon: failure != null) -
                  AppSize.touchTargetMin;
              if (left >= box.maxWidth / 2) {
                return Row(children: [
                  Expanded(child: text),
                  const SizedBox(width: AppSpace.s2),
                  button,
                  more,
                ]);
              }
              return Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Padding(
                      padding: const EdgeInsets.only(right: AppSpace.s2),
                      child: text),
                  const SizedBox(height: AppSpace.s2),
                  Row(children: [Expanded(child: button), more]),
                ],
              );
            }),
          ),
        ),
      ),
    );
  }
}

/// «Tamamlandı» / «Təkrar», 44 high. Busy keeps the size and the colour.
class _CloseButton extends StatelessWidget {
  const _CloseButton({
    required this.label,
    required this.semanticsLabel,
    required this.icon,
    required this.busy,
    required this.onPressed,
  });

  final String label;
  final String semanticsLabel;
  final IconData? icon;
  final bool busy;
  final VoidCallback onPressed;

  /// With the label on one line.
  static double width(BuildContext context, String label, {required bool icon}) {
    var style =
        DefaultTextStyle.of(context).style.merge(AppTextStyles.labelLg());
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
    return text +
        2 * AppSpace.s3 +
        (icon ? AppSize.iconSm + AppSpace.s1_5 : 0);
  }

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    return FilledButton(
      style: FilledButton.styleFrom(
        minimumSize: const Size(0, AppSize.touchTargetMin),
        padding: const EdgeInsets.symmetric(horizontal: AppSpace.s3),
        tapTargetSize: MaterialTapTargetSize.shrinkWrap,
        visualDensity: VisualDensity.standard,
        backgroundColor: t.accentFill,
        foregroundColor: t.textOnAccent,
        shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(AppRadius.md)),
      ),
      onPressed: onPressed,
      child: Stack(alignment: Alignment.center, children: [
        Opacity(
          opacity: busy ? 0 : 1,
          alwaysIncludeSemantics: true,
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (icon != null) ...[
                Icon(icon, size: AppSize.iconSm),
                const SizedBox(width: AppSpace.s1_5),
              ],
              Flexible(
                child: Text(label,
                    semanticsLabel: semanticsLabel,
                    textAlign: TextAlign.center,
                    style: AppTextStyles.labelLg()),
              ),
            ],
          ),
        ),
        if (busy)
          SizedBox.square(
            dimension: AppSize.iconMd,
            child: CircularProgressIndicator(
                strokeWidth: 2.5, color: t.textOnAccent),
          ),
      ]),
    );
  }
}

/// «⋯»: the actions that are not one tap. Pops the picked one.
class _MoreSheet extends StatelessWidget {
  const _MoreSheet({required this.title, required this.subtitle});

  final String title;
  final String subtitle;

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    final t = context.tokens;

    Widget action(_More value, IconData icon, String label,
        {bool opens = false, Color? color}) {
      final fg = color ?? t.textPrimary;
      return OneTap(
        // Twice would close the screen under the sheet too.
        onTap: () => Navigator.of(context).pop(value),
        builder: (onTap) => ListTile(
          minTileHeight: 56,
          contentPadding: const EdgeInsets.symmetric(horizontal: AppSpace.s5),
          horizontalTitleGap: AppSpace.s3,
          minLeadingWidth: 0,
          leading: Icon(icon, size: AppSize.iconMd, color: fg),
          title: Text(label,
              style: AppTextStyles.labelLg().copyWith(color: fg)),
          trailing: opens
              ? Icon(LucideIcons.chevronRight,
                  size: AppSize.iconMd, color: t.textSecondary)
              : null,
          onTap: onTap,
        ),
      );
    }

    final line = Divider(
        height: AppSize.borderWidth,
        thickness: AppSize.borderWidth,
        indent: AppSpace.s5,
        endIndent: AppSpace.s5,
        color: t.borderDefault);
    return SafeArea(
      child: SingleChildScrollView(
        padding: const EdgeInsets.symmetric(vertical: AppSpace.s2),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Center(
              child: Container(
                width: 36,
                height: 4,
                decoration: BoxDecoration(
                    color: t.borderStrong,
                    borderRadius: BorderRadius.circular(AppRadius.full)),
              ),
            ),
            Padding(
              padding:
                  const EdgeInsets.only(left: AppSpace.s5, right: AppSpace.s3),
              child: ConstrainedBox(
                constraints: const BoxConstraints(minHeight: 52),
                child: Row(children: [
                  Expanded(
                    child: Text(title,
                        style: AppTextStyles.titleLg()
                            .copyWith(color: t.textPrimary)),
                  ),
                  OneTap(
                    onTap: () => Navigator.of(context).pop(),
                    builder: (onTap) => IconButton(
                      tooltip: l.close,
                      icon: Icon(LucideIcons.x, color: t.textPrimary),
                      onPressed: onTap,
                    ),
                  ),
                ]),
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(
                  AppSpace.s5, AppSpace.s1, AppSpace.s5, AppSpace.s2),
              child: Text(subtitle,
                  style:
                      AppTextStyles.bodySm().copyWith(color: t.textSecondary)),
            ),
            action(_More.price, LucideIcons.wallet, l.appt_complete_with_price,
                opens: true),
            line,
            action(_More.noShow, LucideIcons.x, l.appt_no_show),
            line,
            action(_More.open, LucideIcons.file, l.home_unclosed_open,
                opens: true),
            line,
            action(_More.cancel, LucideIcons.trash2, l.appt_cancel,
                color: t.statusError),
          ],
        ),
      ),
    );
  }
}
