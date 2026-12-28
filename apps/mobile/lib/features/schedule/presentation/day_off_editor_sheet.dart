import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:sheasy/core/api/api_error.dart';
import 'package:sheasy/core/theme/colors.dart';
import 'package:sheasy/core/theme/text_styles.dart';
import 'package:sheasy/core/theme/tokens.dart';
import 'package:sheasy/core/widgets/labeled_text_field.dart';
import 'package:sheasy/core/widgets/message.dart';
import 'package:sheasy/core/widgets/primary_button.dart';
import 'package:sheasy/core/widgets/segment_label.dart';
import 'package:sheasy/core/widgets/sheet_constraints.dart';
import 'package:sheasy/core/widgets/unsaved_dialog.dart';
import 'package:sheasy/features/calendar/presentation/widgets/calendar_labels.dart';
import 'package:sheasy/features/schedule/domain/days_off_models.dart';
import 'package:sheasy/features/schedule/domain/days_off_providers.dart';
import 'package:sheasy/features/schedule/domain/special_days.dart';
import 'package:sheasy/features/schedule/presentation/date_range_picker.dart';
import 'package:sheasy/features/schedule/presentation/days_off_text.dart';
import 'package:sheasy/features/schedule/presentation/special_day_editor.dart';
import 'package:sheasy/l10n/app_localizations.dart';

/// Dates whose appointments may now fall outside the schedule, after a create
/// or a date change (UI-31 rule 4).
typedef DayOffConflictRange = ({DateTime from, DateTime to});

/// First date of the saved day off, and the range to check for conflicts (null
/// after a label-only change).
typedef SavedDayOff = ({DateTime start, DayOffConflictRange? check});

/// Add ([existing] null) or edit a day off. Null: dismissed or deleted.
Future<SavedDayOff?> showDayOffEditorSheet(
  BuildContext context, {
  DayOff? existing,
}) =>
    showModalBottomSheet<SavedDayOff>(
      context: context,
      barrierLabel: AppLocalizations.of(context).close,
      isScrollControlled: true,
      useSafeArea: true,
      constraints: sheetConstraints(context),
      backgroundColor: context.tokens.bgSurface,
      // A drag closes a sheet past PopScope; ✕, the barrier and Back ask first.
      enableDrag: false,
      shape: const RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(top: Radius.circular(24))),
      builder: (_) => DayOffEditorSheet(existing: existing),
    );

class DayOffEditorSheet extends ConsumerStatefulWidget {
  const DayOffEditorSheet({super.key, this.existing});

  final DayOff? existing;

  @override
  ConsumerState<DayOffEditorSheet> createState() => _DayOffEditorSheetState();
}

class _DayOffEditorSheetState extends ConsumerState<DayOffEditorSheet> {
  late final DateTime _today = ref.read(bakuTodayProvider);
  late final _label = TextEditingController(text: widget.existing?.label ?? '');
  late DateTime _start = widget.existing?.start ?? _today;
  late DateTime _end = widget.existing?.end ?? _today;

  /// Edit always uses the range picker (a single day can be stretched).
  late bool _rangeMode = widget.existing != null;

  /// Range mode: the next tap sets the end date.
  bool _awaitingEnd = false;
  bool _busy = false;
  ApiError? _failure;

  bool get _editing => widget.existing != null;

  /// An ongoing range keeps its past start; only end and label change.
  late final bool _startLocked = widget.existing?.isOngoing(_today) ?? false;

  String? get _labelValue {
    final v = _label.text.trim();
    return v.isEmpty ? null : v;
  }

  DayOffError? get _localError =>
      validateDayOff(_today, _start, _end, startLocked: _startLocked);

  /// Differs from what the sheet opened with (D-156).
  bool get _dirty {
    final old = widget.existing;
    return daysBetween(old?.start ?? _today, _start) != 0 ||
        daysBetween(old?.end ?? _today, _end) != 0 ||
        (_labelValue ?? '') != (old?.label ?? '').trim();
  }

  @override
  void dispose() {
    _label.dispose();
    super.dispose();
  }

  void _onTap(DateTime d) => setState(() {
        _failure = null;
        if (_startLocked) {
          _end = d;
        } else if (!_rangeMode) {
          _start = _end = d;
        } else if (_awaitingEnd && !d.isBefore(_start)) {
          _end = d;
          _awaitingEnd = false;
        } else {
          _start = _end = d;
          _awaitingEnd = true;
        }
      });

  void _setMode(bool range) => setState(() {
        _failure = null;
        _rangeMode = range;
        // The first tap in range mode always picks a new start.
        _awaitingEnd = false;
        if (!range) _end = _start;
      });

  void _snack(String text) => showMessage(ScaffoldMessenger.of(context), text);

  /// `404 NOT_FOUND`: the range is gone (ended or removed elsewhere), so the
  /// list is refreshed and the sheet closes (UI-31 rule 3).
  bool _handleGone(ApiError e) {
    if (e.code != 'NOT_FOUND') return false;
    reloadDateExceptions(ref);
    _snack(AppLocalizations.of(context).error_generic);
    Navigator.of(context).pop();
    return true;
  }

  Future<void> _save() async {
    if (_busy || _localError != null) return; // two taps in one frame
    final repo = ref.read(daysOffRepositoryProvider);
    final old = widget.existing;
    final changes = <String, Object?>{
      if (old != null && !_startLocked && _start != old.start)
        'startDate': formatYmd(_start),
      if (old != null && _end != old.end) 'endDate': formatYmd(_end),
      if (old != null && _labelValue != old.label) 'label': _labelValue,
    };
    if (old != null && changes.isEmpty) {
      Navigator.of(context).pop();
      return;
    }
    setState(() {
      _busy = true;
      _failure = null;
    });
    try {
      if (old == null) {
        await repo.create(_start, _end, _labelValue);
      } else {
        await repo.update(old.id, changes);
      }
      reloadDateExceptions(ref);
      if (!mounted) return;
      _snack(AppLocalizations.of(context).saved);
      final datesChanged = old == null ||
          changes.containsKey('startDate') ||
          changes.containsKey('endDate');
      Navigator.of(context).pop((
        start: _start,
        check: datesChanged
            ? (from: _start.isBefore(_today) ? _today : _start, to: _end)
            : null,
      ));
    } catch (e) {
      final error = e is ApiError ? e : const ApiError(ApiError.unknown);
      if (!mounted || _handleGone(error)) return;
      // It may be saved with an unreadable or lost answer: show it, so that
      // the master does not add the same day again.
      if (error.isUnreadable || error.isOffline) reloadDateExceptions(ref);
      setState(() {
        _busy = false;
        _failure = error;
      });
    }
  }

  Future<void> _delete() async {
    if (_busy) return; // «Saxla» tapped in the same frame
    final day = widget.existing!;
    final done = await deleteDateException(context, ref, day.start, day);
    if (!done || !mounted) return;
    Navigator.of(context).pop();
  }

  String _dayOffErrorText(AppLocalizations l, DayOffError e) => switch (e) {
        DayOffError.past => l.err_day_off_past,
        DayOffError.endBeforeStart => l.err_hours_order,
        DayOffError.tooLong ||
        DayOffError.beyondHorizon =>
          l.err_day_off_too_long,
      };

  /// Local validation first; else the last server answer.
  String? _errorText(AppLocalizations l) {
    final local = _localError;
    if (local != null) return _dayOffErrorText(l, local);
    final f = _failure;
    if (f == null) return null;
    if (f.isOffline) return l.err_network;
    if (f.code == 'DAY_OFF_INVALID') {
      final reason = dayOffErrorFromReason(f.details?['reason']);
      return reason == null ? l.error_generic : _dayOffErrorText(l, reason);
    }
    return apiErrorText(l, f.messageKey);
  }

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    final t = context.tokens;
    final error = _errorText(l);
    final days = daysBetween(_start, _end) + 1;
    final labels = CalendarLabels(l);
    final maxDate = addDays(_today, 365);
    // FB-10 rule 33: the server deletes them with the save.
    final special = [
      for (final s in ref.watch(specialDaysProvider).valueOrNull ??
          const <SpecialDay>[])
        if (!s.date.isBefore(_start) && !s.date.isAfter(_end))
          labels.dayMonth(s.date),
    ];

    return PopScope(
      canPop: !_dirty && !_busy,
      onPopInvokedWithResult: (didPop, _) async {
        if (didPop || _busy) return;
        if (await confirmUnsaved(context) && context.mounted) {
          Navigator.of(context).pop();
        }
      },
      child: Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.of(context).viewInsets.bottom),
      child: Column(mainAxisSize: MainAxisSize.min, children: [
        const SizedBox(height: AppSpace.s2),
        Padding(
          padding: const EdgeInsets.only(left: AppSpace.s5, right: AppSpace.s3),
          child: ConstrainedBox(
            // Grows with large text.
            constraints: const BoxConstraints(minHeight: 52),
            child: Row(children: [
              Expanded(
                child: Text(_editing ? l.edit : l.days_off_add,
                    style: AppTextStyles.titleLg().copyWith(color: t.textPrimary)),
              ),
              IconButton(
                tooltip: l.close,
                icon: Icon(LucideIcons.x, color: t.textPrimary),
                onPressed: _busy ? null : () => Navigator.of(context).maybePop(),
              ),
            ]),
          ),
        ),
        Flexible(
          child: SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(
                AppSpace.s5, AppSpace.s2, AppSpace.s5, AppSpace.s5),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              if (!_editing) ...[
                _Segmented(
                  rangeMode: _rangeMode,
                  onChanged: _busy ? null : _setMode,
                ),
                const SizedBox(height: AppSpace.s4),
              ],
              _SummaryCard(
                title: days > 1 || _rangeMode
                    ? l.days_off_selected
                    : l.days_off_selected_day,
                text: dayOffRangeText(labels, _start, _end),
                daysText: days > 1 ? l.days_off_days(days) : null,
                error: error,
              ),
              const SizedBox(height: AppSpace.s3),
              DateRangePicker(
                today: _today,
                start: _start,
                end: _end,
                minDate: _today,
                maxDate: maxDate,
                onTap: _busy ? null : _onTap,
              ),
              for (final (icon, text) in [
                if (_startLocked) (LucideIcons.lock, l.days_off_start_locked),
                if (special.isNotEmpty)
                  (
                    LucideIcons.info,
                    l.special_removed_by_day_off(
                        unbrokenDates(special.join(', ')))
                  ),
              ]) ...[
                const SizedBox(height: AppSpace.s2),
                Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Icon(icon, size: AppSize.iconSm, applyTextScaling: true, color: t.textSecondary),
                  const SizedBox(width: AppSpace.s1_5),
                  Expanded(
                    child: Text(text,
                        style: AppTextStyles.labelSm()
                            .copyWith(color: t.textSecondary)),
                  ),
                ]),
              ],
              const SizedBox(height: AppSpace.s4),
              LabeledTextField(
                label: l.days_off_label,
                controller: _label,
                readOnly: _busy,
                help: l.days_off_label_hint,
                maxLength: 60,
                maxLengthInCodePoints: true,
                textCapitalization: TextCapitalization.sentences,
                onChanged: (_) => setState(() => _failure = null),
              ),
              if (_editing) ...[
                const SizedBox(height: AppSpace.s2),
                TextButton.icon(
                  style: TextButton.styleFrom(
                    foregroundColor: t.statusError,
                    minimumSize: const Size(0, AppSize.touchTargetMin),
                  ),
                  onPressed: _busy ? null : _delete,
                  icon: const Icon(LucideIcons.trash2, size: AppSize.iconMd),
                  label: Text(l.days_off_delete, style: AppTextStyles.labelLg()),
                ),
              ],
            ]),
          ),
        ),
        Container(
          decoration:
              BoxDecoration(border: Border(top: BorderSide(color: t.borderDefault))),
          padding: const EdgeInsets.fromLTRB(
              AppSpace.s5, AppSpace.s3, AppSpace.s5, AppSpace.s5),
          child: PrimaryButton(
            label: l.save,
            busy: _busy,
            onPressed: _localError == null ? _save : null,
          ),
        ),
      ]),
      ),
    );
  }
}

/// Two-segment control «Gün / Tarix aralığı» (at least 44 pt high).
class _Segmented extends StatelessWidget {
  const _Segmented({required this.rangeMode, required this.onChanged});

  final bool rangeMode;
  final ValueChanged<bool>? onChanged;

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    final t = context.tokens;
    Widget seg(String label, bool range) {
      final selected = rangeMode == range;
      final change = onChanged;
      final tap = change == null ? null : () => change(range);
      return Expanded(
        child: Semantics(
          button: true,
          enabled: tap != null,
          selected: selected,
          excludeSemantics: true,
          label: label,
          onTap: tap,
          child: GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTap: tap,
            // The track's padding is a part of the touch zone (TECH-151).
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: AppSpace.s1),
              child: Container(
                constraints:
                    const BoxConstraints(minHeight: AppSize.touchTargetMin - 8),
                alignment: Alignment.center,
                padding: const EdgeInsets.symmetric(
                    horizontal: AppSpace.s1, vertical: AppSpace.s1 / 2),
                decoration: BoxDecoration(
                  color: selected ? t.accentFill : null,
                  borderRadius: BorderRadius.circular(AppRadius.md - 2),
                  // The unseen border keeps both segments the same size.
                  border: Border.all(
                      color: selected ? t.accentFill : Colors.transparent),
                ),
                child: SegmentLabel(label,
                    labels: [l.days_off_mode_day, l.days_off_mode_range],
                    style: AppTextStyles.labelLg().copyWith(
                        color: selected
                            ? t.textOnAccent
                            : context.isDark
                                ? t.textSecondary
                                : t.textPrimary)),
              ),
            ),
          ),
        ),
      );
    }

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: AppSpace.s1),
      decoration: BoxDecoration(
        color: t.bgSurfaceRaised,
        borderRadius: BorderRadius.circular(AppRadius.md),
      ),
      child: Row(children: [
        seg(l.days_off_mode_day, false),
        seg(l.days_off_mode_range, true),
      ]),
    );
  }
}

class _SummaryCard extends StatelessWidget {
  const _SummaryCard({
    required this.title,
    required this.text,
    required this.daysText,
    required this.error,
  });

  final String title;
  final String text;
  final String? daysText;
  final String? error;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(AppSpace.s4),
      decoration: BoxDecoration(
        color: t.bgSurfaceRaised,
        borderRadius: BorderRadius.circular(AppRadius.lg),
        border: Border.all(color: error == null ? t.borderDefault : t.statusError),
      ),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text(title,
            style: AppTextStyles.labelSm().copyWith(color: t.textPrimary)),
        const SizedBox(height: AppSpace.s1),
        Row(children: [
          Expanded(
            child: Text(text,
                style: AppTextStyles.titleSm().copyWith(color: t.textPrimary)),
          ),
          if (daysText != null)
            Container(
              padding: const EdgeInsets.symmetric(
                  horizontal: AppSpace.s2, vertical: 2),
              decoration: BoxDecoration(
                color: t.bgAccentSubtle,
                borderRadius: BorderRadius.circular(999),
              ),
              child: Text(daysText!,
                  style: AppTextStyles.labelSm().copyWith(color: t.textAccent)),
            ),
        ]),
        if (error != null) ...[
          const SizedBox(height: AppSpace.s2),
          Semantics(
            liveRegion: true,
            child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Icon(LucideIcons.circleAlert,
                  size: AppSize.iconSm,
                  applyTextScaling: true,
                  color: t.statusError),
              const SizedBox(width: AppSpace.s1),
              Expanded(
                child: Text(error!,
                    style: AppTextStyles.labelSm().copyWith(color: t.statusError)),
              ),
            ]),
          ),
        ],
      ]),
    );
  }
}
