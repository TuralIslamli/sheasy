import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:sheasy/core/api/api_error.dart';
import 'package:sheasy/core/theme/text_styles.dart';
import 'package:sheasy/core/theme/tokens.dart';
import 'package:sheasy/core/widgets/labeled_text_field.dart';
import 'package:sheasy/core/widgets/primary_button.dart';
import 'package:sheasy/core/widgets/unsaved_dialog.dart';
import 'package:sheasy/features/calendar/presentation/widgets/calendar_labels.dart';
import 'package:sheasy/features/schedule/domain/days_off_models.dart';
import 'package:sheasy/features/schedule/domain/days_off_providers.dart';
import 'package:sheasy/features/schedule/presentation/date_range_picker.dart';
import 'package:sheasy/features/schedule/presentation/days_off_text.dart';
import 'package:sheasy/l10n/app_localizations.dart';

/// Dates whose appointments may now fall outside the schedule: the sheet
/// returns them after a create or a date change (UI-31 rule 4).
typedef DayOffConflictRange = ({DateTime from, DateTime to});

/// Add ([existing] null) or edit a day off. Returns the range to check for
/// conflicts, or null (dismissed, deleted, label-only change).
Future<DayOffConflictRange?> showDayOffEditorSheet(
  BuildContext context, {
  DayOff? existing,
}) =>
    showModalBottomSheet<DayOffConflictRange>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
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

  void _snack(String text) => ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(text),
          behavior: SnackBarBehavior.floating,
          margin: const EdgeInsets.fromLTRB(AppSpace.s4, 0, AppSpace.s4, 112),
        ),
      );

  /// `404 NOT_FOUND`: the range is gone (ended or removed elsewhere), so the
  /// list is refreshed and the sheet closes (UI-31 rule 3).
  bool _handleGone(ApiError e) {
    if (e.code != 'NOT_FOUND') return false;
    ref.invalidate(daysOffProvider);
    _snack(AppLocalizations.of(context).error_generic);
    Navigator.of(context).pop();
    return true;
  }

  Future<void> _save() async {
    if (_localError != null) return;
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
      ref.invalidate(daysOffProvider);
      if (!mounted) return;
      _snack(AppLocalizations.of(context).saved);
      final datesChanged = old == null ||
          changes.containsKey('startDate') ||
          changes.containsKey('endDate');
      Navigator.of(context).pop(datesChanged
          ? (from: _start.isBefore(_today) ? _today : _start, to: _end)
          : null);
    } catch (e) {
      final error = e is ApiError ? e : const ApiError(ApiError.unknown);
      if (!mounted || _handleGone(error)) return;
      // It may be saved with an unreadable answer: show it, so that the
      // master does not add the same day again.
      if (e is! ApiError) ref.invalidate(daysOffProvider);
      setState(() {
        _busy = false;
        _failure = error;
      });
    }
  }

  Future<void> _delete() async {
    final l = AppLocalizations.of(context);
    final text = dayOffRangeText(
        CalendarLabels(l), widget.existing!.start, widget.existing!.end);
    final ok = await showDialog<bool>(
      context: context,
      builder: (_) => _DeleteDialog(dates: text),
    );
    if (ok != true || !mounted) return;
    setState(() {
      _busy = true;
      _failure = null;
    });
    try {
      await ref.read(daysOffRepositoryProvider).delete(widget.existing!.id);
      ref.invalidate(daysOffProvider);
      if (mounted) Navigator.of(context).pop();
    } catch (e) {
      final error = e is ApiError ? e : const ApiError(ApiError.unknown);
      if (!mounted || _handleGone(error)) return;
      if (e is! ApiError) ref.invalidate(daysOffProvider); // may be deleted
      setState(() {
        _busy = false;
        _failure = error;
      });
    }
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
          child: SizedBox(
            height: 52,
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
              if (_startLocked) ...[
                const SizedBox(height: AppSpace.s2),
                Row(children: [
                  Icon(LucideIcons.lock, size: AppSize.iconSm, color: t.textSecondary),
                  const SizedBox(width: AppSpace.s1_5),
                  Expanded(
                    child: Text(l.days_off_start_locked,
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

/// Two-segment control «Gün / Tarix aralığı» (44 pt).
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
            child: Container(
              height: AppSize.touchTargetMin - 8,
              alignment: Alignment.center,
              decoration: BoxDecoration(
                color: selected ? t.bgSurface : null,
                borderRadius: BorderRadius.circular(AppRadius.md - 2),
                border: selected ? Border.all(color: t.borderDefault) : null,
              ),
              child: Text(label,
                  style: AppTextStyles.labelLg().copyWith(
                      color: selected ? t.textPrimary : t.textSecondary)),
            ),
          ),
        ),
      );
    }

    return Container(
      height: AppSize.touchTargetMin,
      padding: const EdgeInsets.all(4),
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
            child: Row(children: [
              Icon(LucideIcons.circleAlert,
                  size: AppSize.iconSm, color: t.statusError),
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

/// «İstirahət günü silinsin?» + what changes for the clients.
class _DeleteDialog extends StatelessWidget {
  const _DeleteDialog({required this.dates});

  final String dates;

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    final t = context.tokens;
    return Dialog(
      backgroundColor: t.bgSurface,
      insetPadding: const EdgeInsets.symmetric(horizontal: AppSpace.s6),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(20),
        side: BorderSide(color: t.borderDefault),
      ),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(
            AppSpace.s5, AppSpace.s6, AppSpace.s5, AppSpace.s4),
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          Text(l.days_off_delete_confirm,
              textAlign: TextAlign.center,
              style: AppTextStyles.titleSm().copyWith(color: t.textPrimary)),
          const SizedBox(height: AppSpace.s2),
          Text(l.days_off_delete_body(dates),
              textAlign: TextAlign.center,
              style: AppTextStyles.bodySm().copyWith(color: t.textSecondary)),
          const SizedBox(height: AppSpace.s5),
          SizedBox(
            width: double.infinity,
            child: FilledButton(
              style: FilledButton.styleFrom(
                minimumSize: const Size.fromHeight(AppSize.buttonHeight),
                backgroundColor: AppStatusFill.error,
                foregroundColor: AppStatusFill.onFill,
                shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(AppRadius.lg)),
              ),
              onPressed: () => Navigator.of(context).pop(true),
              child: Text(l.days_off_delete, style: AppTextStyles.buttonTitle()),
            ),
          ),
          const SizedBox(height: AppSpace.s2),
          SizedBox(
            width: double.infinity,
            child: FilledButton(
              style: FilledButton.styleFrom(
                minimumSize: const Size.fromHeight(AppSize.buttonHeight),
                backgroundColor: t.bgSurfaceRaised,
                foregroundColor: t.textPrimary,
                shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(AppRadius.lg)),
              ),
              onPressed: () => Navigator.of(context).pop(false),
              child: Text(l.back, style: AppTextStyles.buttonTitle()),
            ),
          ),
        ]),
      ),
    );
  }
}
