import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:sheasy/core/theme/text_styles.dart';
import 'package:sheasy/core/theme/tokens.dart';
import 'package:sheasy/core/widgets/sheet_constraints.dart';
import 'package:sheasy/core/widgets/unsaved_dialog.dart';
import 'package:sheasy/features/schedule/domain/working_hours_models.dart';
import 'package:sheasy/features/schedule/presentation/sheet_helpers.dart';
import 'package:sheasy/l10n/app_localizations.dart';

/// Shows the break editor sheet.
/// Returns the resulting [WorkBreak] on save, null if dismissed.
Future<WorkBreak?> showBreakEditorSheet(
  BuildContext context, {
  WorkBreak? initial,
  required TimeOfDayMinutes dayStart,
  required TimeOfDayMinutes dayEnd,
}) =>
    showModalBottomSheet<WorkBreak>(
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
      builder: (_) => BreakEditorSheet(
        initial: initial,
        dayStart: dayStart,
        dayEnd: dayEnd,
      ),
    );

class BreakEditorSheet extends StatefulWidget {
  const BreakEditorSheet({
    super.key,
    this.initial,
    required this.dayStart,
    required this.dayEnd,
  });

  final WorkBreak? initial;
  final TimeOfDayMinutes dayStart;
  final TimeOfDayMinutes dayEnd;

  @override
  State<BreakEditorSheet> createState() => _BreakEditorSheetState();
}

class _BreakEditorSheetState extends State<BreakEditorSheet> {
  late TimeOfDayMinutes _start;
  late TimeOfDayMinutes _end;
  _Picker? _open;

  /// Times shown when the sheet opened (D-156).
  late final int _openedStart;
  late final int _openedEnd;

  bool get _dirty => _start.value != _openedStart || _end.value != _openedEnd;

  @override
  void initState() {
    super.initState();
    if (widget.initial != null) {
      _start = widget.initial!.start;
      _end = widget.initial!.end;
    } else {
      final mid = TimeOfDayMinutes.fromMinutes(
          (widget.dayStart.value + widget.dayEnd.value) ~/ 2);
      _start = mid;
      _end = TimeOfDayMinutes.fromMinutes(mid.value + 60);
    }
    _openedStart = _start.value;
    _openedEnd = _end.value;
  }

  bool get _orderValid => _start < _end;

  bool get _outsideDay =>
      _start <= widget.dayStart || _end >= widget.dayEnd;

  bool get _canSave => _orderValid && !_outsideDay;

  String? get _errorText {
    final l = AppLocalizations.of(context);
    if (!_orderValid) return l.err_hours_order;
    if (_outsideDay) return l.wh_break_outside;
    return null;
  }

  void _save() =>
      Navigator.of(context).pop(WorkBreak(start: _start, end: _end));

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    final t = context.tokens;

    return PopScope(
      canPop: !_dirty,
      onPopInvokedWithResult: (didPop, _) async {
        if (didPop) return;
        if (await confirmUnsaved(context) && context.mounted) {
          Navigator.of(context).pop();
        }
      },
      child: Padding(
      padding:
          EdgeInsets.only(bottom: MediaQuery.of(context).viewInsets.bottom),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          SheetHeader(title: l.wh_break, t: t),
          Flexible(
            child: SingleChildScrollView(
              padding: const EdgeInsets.fromLTRB(
                  AppSpace.screenX, AppSpace.s2, AppSpace.screenX, AppSpace.s5),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  _TimePairField(
                    startCaption: l.wh_start,
                    endCaption: l.wh_end,
                    start: _start,
                    end: _end,
                    openPicker: _open,
                    errorText: _errorText,
                    onToggle: (p) =>
                        setState(() => _open = _open == p ? null : p),
                    t: t,
                  ),
                  if (_open != null) ...[
                    const SizedBox(height: AppSpace.s2),
                    TimeWheelPicker(
                      key: ValueKey(_open),
                      minutes: _open == _Picker.start
                          ? _start.value
                          : _end.value,
                      onChanged: (m) => setState(() {
                        final v = TimeOfDayMinutes(m);
                        if (_open == _Picker.start) {
                          _start = v;
                        } else {
                          _end = v;
                        }
                      }),
                    ),
                  ],
                ],
              ),
            ),
          ),
          SheetFooter(
            label: l.save,
            enabled: _canSave,
            busy: false,
            onTap: _save,
            t: t,
          ),
        ],
      ),
      ),
    );
  }
}

enum _Picker { start, end }

class _TimePairField extends StatelessWidget {
  const _TimePairField({
    required this.startCaption,
    required this.endCaption,
    required this.start,
    required this.end,
    required this.openPicker,
    required this.errorText,
    required this.onToggle,
    required this.t,
  });

  final String startCaption;
  final String endCaption;
  final TimeOfDayMinutes start;
  final TimeOfDayMinutes end;
  final _Picker? openPicker;
  final String? errorText;
  final void Function(_Picker) onToggle;
  final AppTokens t;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(children: [
          _TimeCell(
            caption: startCaption,
            value: start.toHHmm(),
            active: openPicker == _Picker.start,
            hasError: false,
            onTap: () => onToggle(_Picker.start),
            t: t,
          ),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: AppSpace.s2),
            child: Text('–',
                style: AppTextStyles.bodyMd()
                    .copyWith(color: t.textSecondary)),
          ),
          _TimeCell(
            caption: endCaption,
            value: end.toHHmm(),
            active: openPicker == _Picker.end,
            hasError: errorText != null,
            onTap: () => onToggle(_Picker.end),
            t: t,
          ),
        ]),
        if (errorText != null)
          Padding(
            padding: const EdgeInsets.only(top: AppSpace.s1_5),
            child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Icon(LucideIcons.circleAlert,
                  size: AppSize.iconSm,
                  applyTextScaling: true,
                  color: t.statusError),
              const SizedBox(width: AppSpace.s1_5),
              Expanded(
                child: Text(errorText!,
                    style: AppTextStyles.labelSm()
                        .copyWith(color: t.statusError)),
              ),
            ]),
          ),
      ],
    );
  }
}

class _TimeCell extends StatelessWidget {
  const _TimeCell({
    required this.caption,
    required this.value,
    required this.active,
    required this.hasError,
    required this.onTap,
    required this.t,
  });

  final String caption;
  final String value;
  final bool active;
  final bool hasError;
  final VoidCallback onTap;
  final AppTokens t;

  @override
  Widget build(BuildContext context) {
    final border = active
        ? t.borderFocus
        : hasError
            ? t.statusError
            : t.borderStrong;
    return Expanded(
      child: Semantics(
        button: true,
        enabled: true,
        label: '$caption $value',
        excludeSemantics: true,
        onTap: onTap,
        child: InkWell(
          borderRadius: BorderRadius.circular(AppRadius.lg),
          onTap: onTap,
          child: Container(
            constraints:
                const BoxConstraints(minHeight: AppSize.buttonHeight),
            padding: const EdgeInsets.symmetric(
                horizontal: AppSpace.s4, vertical: AppSpace.s2),
            decoration: BoxDecoration(
              color: t.bgSurface,
              borderRadius: BorderRadius.circular(AppRadius.lg),
              border: Border.all(color: border),
              boxShadow: (active || hasError)
                  ? [BoxShadow(color: border, spreadRadius: 1)]
                  : null,
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(caption,
                    style: AppTextStyles.labelSm()
                        .copyWith(color: t.textSecondary)),
                Text(value,
                    style: AppTextStyles.titleSm()
                        .copyWith(color: t.textPrimary)),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
