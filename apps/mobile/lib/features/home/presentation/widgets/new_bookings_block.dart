import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:sheasy/core/theme/text_styles.dart';
import 'package:sheasy/core/theme/tokens.dart';
import 'package:sheasy/core/time/baku_time.dart';
import 'package:sheasy/core/widgets/one_tap.dart';
import 'package:sheasy/features/calendar/domain/appointment.dart';
import 'package:sheasy/features/calendar/domain/appointments_providers.dart';
import 'package:sheasy/features/calendar/presentation/widgets/appointment_detail_sheet.dart';
import 'package:sheasy/features/calendar/presentation/widgets/calendar_labels.dart';
import 'package:sheasy/l10n/app_localizations.dart';

/// The day of [a] and its time: «Sabah» and «14:30», «27 dekabr» and
/// «Ba, 12:00». [inside] a sentence «sabah» is in lower case.
({String day, String time, String line}) newBookingWhen(
    AppLocalizations l, Appointment a, DateTime now,
    {bool inside = false}) {
  final day = a.day;
  final today = bakuToday(now);
  final time = formatBakuTime(a.startsAt);
  final word = day == today
      ? l.date_today
      : day == DateTime(today.year, today.month, today.day + 1)
          ? l.date_tomorrow
          : null;
  if (word != null) {
    final text = inside ? word.toLowerCase() : word;
    // No-break spaces: the time never stands alone on a line.
    return (day: text, time: time, line: '$text,\u00a0$time');
  }
  final labels = CalendarLabels(l);
  final date = labels.dayMonth(day);
  final weekday = '${labels.weekdaysShort[day.weekday - 1]},\u00a0$time';
  return (day: date, time: weekday, line: '$date, $weekday');
}

/// With the range of its own day: after the mark the booking is no longer in
/// the list of new ones, and the card would close itself (BOOK-04 rule 13).
Future<void> openNewBooking(BuildContext context, Appointment a) =>
    showAppointmentDetail(context,
        appointment: a, range: DateRange(a.day, a.day));

/// The limit of `day_hours_row.dart`.
bool _largeText(BuildContext context) =>
    MediaQuery.textScalerOf(context).scale(1) > 1.2;

/// New online bookings on Home, in one card whatever their number (BOOK-04,
/// variant B). [items] are not empty, the nearest first.
class NewBookingsBlock extends StatelessWidget {
  const NewBookingsBlock({
    super.key,
    required this.items,
    required this.now,
    required this.onTap,
    required this.onReaderFocus,
  });

  final List<Appointment> items;
  final DateTime now;

  /// Completes when what it has opened is closed.
  final Future<void> Function() onTap;

  /// The screen reader came to the block or left it.
  final ValueChanged<bool> onReaderFocus;

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    final t = context.tokens;
    final a = items.first;
    final many = items.length > 1;
    final title = l.home_new_online_title('${items.length}');
    final when = newBookingWhen(l, a, now, inside: many).line;
    final next = many ? l.home_new_online_next(when) : when;
    final client = a.clientName ?? l.client_deleted;
    return NewBookingsCard(
      child: _Tappable(
        // «Yeni online qeydlər · 3» is read as «Yeni online qeydlər, 3».
        label: '${title.replaceFirst('\u00a0·', ',')}. $next, $client, ${a.serviceName}',
        onTap: onTap,
        onReaderFocus: onReaderFocus,
        child: Row(children: [
          Container(
            width: 36,
            height: 36,
            decoration: BoxDecoration(
              color: t.bgAccentSubtle,
              borderRadius: BorderRadius.circular(AppRadius.md),
            ),
            child: Icon(LucideIcons.globe,
                size: AppSize.iconMd, color: t.textAccent),
          ),
          const SizedBox(width: AppSpace.s3),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                _WholeWords(title,
                    style: AppTextStyles.titleSm()
                        .copyWith(color: t.textPrimary)),
                _WholeWords(next,
                    style: AppTextStyles.labelSmStrong()
                        .copyWith(color: t.textAccent)),
                Text('$client\u00a0· ${a.serviceName}', // no line starts with «·»
                    maxLines: _largeText(context) ? 2 : 1,
                    overflow: TextOverflow.ellipsis,
                    style: AppTextStyles.bodySm()
                        .copyWith(color: t.textSecondary)),
              ],
            ),
          ),
          const SizedBox(width: AppSpace.s2),
          const _Chevron(),
        ]),
      ),
    );
  }
}

/// Wraps between words only. When a part held by no-break spaces is wider than
/// the line (EN, 320, 200 %), the text gets smaller, or «12» would become «1»
/// and «2» (M-AC47).
class _WholeWords extends StatelessWidget {
  const _WholeWords(this.text, {required this.style});

  final String text;
  final TextStyle style;

  @override
  Widget build(BuildContext context) => LayoutBuilder(builder: (context, box) {
        final scaler = MediaQuery.textScalerOf(context);
        final size = style.fontSize!;
        var drawn = DefaultTextStyle.of(context).style.merge(style);
        if (MediaQuery.boldTextOf(context)) {
          drawn = drawn.copyWith(fontWeight: FontWeight.bold);
        }
        final painter = TextPainter(
            text: TextSpan(text: text, style: drawn),
            textDirection: Directionality.of(context),
            textScaler: scaler)
          ..layout();
        final part = painter.minIntrinsicWidth;
        painter.dispose();
        return Text(text,
            style: style,
            textScaler: part <= box.maxWidth
                ? scaler
                // 1 less: the width is not quite in proportion to the size.
                : TextScaler.linear(
                    scaler.scale(size) / size * (box.maxWidth - 1) / part));
      });
}

/// A booking on the screen with all new ones.
class NewBookingRow extends StatelessWidget {
  const NewBookingRow(
      {super.key,
      required this.appointment,
      required this.now,
      required this.line,
      required this.onTap,
      required this.onReaderFocus});

  final Appointment appointment;
  final DateTime now;

  /// Above the row: it is not the first one.
  final bool line;
  final Future<void> Function() onTap;

  /// The screen reader came to the row or left it.
  final ValueChanged<bool> onReaderFocus;

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    final t = context.tokens;
    final a = appointment;
    final large = _largeText(context);
    final when = newBookingWhen(l, a, now);
    final client = a.clientName ?? l.client_deleted;
    final day = AppTextStyles.labelLg().copyWith(color: t.textAccent);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (line)
          Divider(
              height: AppSize.borderWidth,
              thickness: AppSize.borderWidth,
              color: t.borderDefault),
        _Tappable(
          label: '$client, ${a.serviceName}, '
              '${newBookingWhen(l, a, now, inside: true).line}',
          onTap: onTap,
          onReaderFocus: onReaderFocus,
          child: Row(children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(client,
                      maxLines: large ? 2 : 1,
                      overflow: TextOverflow.ellipsis,
                      style: AppTextStyles.titleSm()
                          .copyWith(color: t.textPrimary)),
                  Text(a.serviceName,
                      maxLines: large ? 2 : 1,
                      overflow: TextOverflow.ellipsis,
                      style: AppTextStyles.bodySm()
                          .copyWith(color: t.textSecondary)),
                  if (large) _WholeWords(when.line, style: day),
                ],
              ),
            ),
            const SizedBox(width: AppSpace.s3),
            if (!large) ...[
              Column(crossAxisAlignment: CrossAxisAlignment.end, children: [
                Text(when.day, style: day),
                Text(when.time,
                    style: AppTextStyles.labelSm()
                        .copyWith(color: t.textSecondary)),
              ]),
              const SizedBox(width: AppSpace.s2),
            ],
            const _Chevron(),
          ]),
        ),
      ],
    );
  }
}

/// The surface of `UnclosedCard`.
class NewBookingsCard extends StatelessWidget {
  const NewBookingsCard({super.key, required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    return Material(
      color: t.bgSurface,
      clipBehavior: Clip.antiAlias,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(AppRadius.lg),
        side: BorderSide(color: t.borderDefault),
      ),
      child: Padding(
          padding: const EdgeInsets.all(AppSize.borderWidth), child: child),
    );
  }
}

class _Tappable extends StatelessWidget {
  const _Tappable(
      {required this.label,
      required this.onTap,
      required this.onReaderFocus,
      required this.child});

  final String label;
  final Future<void> Function() onTap;
  final ValueChanged<bool> onReaderFocus;
  final Widget child;

  @override
  Widget build(BuildContext context) => OneTap(
        onTap: onTap,
        builder: (onTap) => Semantics(
          // Its own node also as the only row: `focusReader` needs it.
          container: true,
          button: true,
          // The no-break space is for the eye only.
          label: label.replaceAll('\u00a0', ' '),
          excludeSemantics: true,
          onTap: onTap,
          onDidGainAccessibilityFocus: () => onReaderFocus(true),
          onDidLoseAccessibilityFocus: () => onReaderFocus(false),
          child: InkWell(
            onTap: onTap,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(
                  AppSpace.s4, AppSpace.s3, AppSpace.s3, AppSpace.s3),
              child: child,
            ),
          ),
        ),
      );
}

class _Chevron extends StatelessWidget {
  const _Chevron();

  @override
  Widget build(BuildContext context) => Icon(LucideIcons.chevronRight,
      size: AppSize.iconMd, color: context.tokens.textSecondary);
}
