import 'dart:async';

import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:sheasy/core/theme/text_styles.dart';
import 'package:sheasy/core/theme/tokens.dart';
import 'package:sheasy/core/widgets/one_tap.dart';
import 'package:sheasy/l10n/app_localizations.dart';

/// Grab bar at the top of a bottom sheet.
class SheetGrabBar extends StatelessWidget {
  const SheetGrabBar({super.key, required this.t});

  final AppTokens t;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(top: AppSpace.s2),
      child: Center(
        child: Container(
          width: 36,
          height: 5,
          decoration: BoxDecoration(
            color: t.borderStrong,
            borderRadius: BorderRadius.circular(99),
          ),
        ),
      ),
    );
  }
}

/// Sheet title row with a close button.
class SheetHeader extends StatelessWidget {
  const SheetHeader({super.key, required this.title, required this.t});

  final String title;
  final AppTokens t;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(
          AppSpace.screenX, AppSpace.s2, AppSpace.s3, 0),
      child: Row(children: [
        Expanded(
          child: Text(title,
              style: AppTextStyles.titleLg().copyWith(color: t.textPrimary)),
        ),
        IconButton(
          tooltip: AppLocalizations.of(context).close,
          // Through the sheet's PopScope, like the barrier and Back.
          onPressed: () => Navigator.of(context).maybePop(),
          icon: Icon(Icons.close, size: AppSize.iconMd, color: t.textSecondary),
        ),
      ]),
    );
  }
}

/// Sheet footer with a primary Save/action button.
class SheetFooter extends StatelessWidget {
  const SheetFooter({
    super.key,
    required this.label,
    required this.enabled,
    required this.busy,
    required this.onTap,
    required this.t,
  });

  final String label;
  final bool enabled;
  final bool busy;
  final FutureOr<void> Function() onTap;
  final AppTokens t;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: EdgeInsets.fromLTRB(
          AppSpace.screenX,
          AppSpace.s3,
          AppSpace.screenX,
          AppSpace.s3 + MediaQuery.of(context).padding.bottom),
      decoration: BoxDecoration(
        color: t.bgSurface,
        border: Border(top: BorderSide(color: t.borderDefault)),
      ),
      child: SizedBox(
        width: double.infinity,
        height: AppSize.buttonHeight,
        child: OneTap(
          onTap: onTap,
          builder: (tap) => FilledButton(
            style: FilledButton.styleFrom(
              backgroundColor: enabled ? t.accentFill : t.bgSurfaceRaised,
              foregroundColor: enabled ? t.textOnAccent : t.textTertiary,
              shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(AppRadius.lg)),
            ),
            onPressed: enabled && !busy ? tap : null,
            child: busy
                ? SizedBox.square(
                    dimension: 22,
                    child: CircularProgressIndicator(
                      strokeWidth: 2.5,
                      color: t.textOnAccent,
                    ),
                  )
                : Text(label, style: AppTextStyles.buttonTitle()),
          ),
        ),
      ),
    );
  }
}

/// 15-minute wheel picker.
class TimeWheelPicker extends StatefulWidget {
  const TimeWheelPicker({
    super.key,
    required this.minutes,
    required this.onChanged,
  });

  final int minutes;
  final ValueChanged<int> onChanged;

  @override
  State<TimeWheelPicker> createState() => _TimeWheelPickerState();
}

class _TimeWheelPickerState extends State<TimeWheelPicker> {
  static const _steps = [0, 15, 30, 45];
  late final _hoursCtrl =
      FixedExtentScrollController(initialItem: widget.minutes ~/ 60);
  late final _minsCtrl = FixedExtentScrollController(
      initialItem: _steps.indexOf(widget.minutes % 60).clamp(0, 3));

  @override
  void dispose() {
    _hoursCtrl.dispose();
    _minsCtrl.dispose();
    super.dispose();
  }

  void _emit() => widget.onChanged(
      _hoursCtrl.selectedItem * 60 + _steps[_minsCtrl.selectedItem.clamp(0, 3)]);

  @override
  Widget build(BuildContext context) {
    final style =
        AppTextStyles.titleSm().copyWith(color: context.tokens.textPrimary);
    return Semantics(
      label: AppLocalizations.of(context).a11y_time_picker,
      child: SizedBox(
        height: 160,
        child: Row(children: [
          Expanded(
            child: CupertinoPicker(
              scrollController: _hoursCtrl,
              itemExtent: 36,
              onSelectedItemChanged: (_) => _emit(),
              children: [
                for (var h = 0; h < 24; h++)
                  Center(
                      child:
                          Text(h.toString().padLeft(2, '0'), style: style)),
              ],
            ),
          ),
          Expanded(
            child: CupertinoPicker(
              scrollController: _minsCtrl,
              itemExtent: 36,
              onSelectedItemChanged: (_) => _emit(),
              children: [
                for (final m in _steps)
                  Center(
                      child:
                          Text(m.toString().padLeft(2, '0'), style: style)),
              ],
            ),
          ),
        ]),
      ),
    );
  }
}

/// Weekday chip (FB-04): pill, min 44 x 44; [error] = break does not fit.
class DayChip extends StatelessWidget {
  const DayChip({
    super.key,
    required this.label,
    required this.semanticLabel,
    required this.selected,
    required this.onTap,
    this.error = false,
  });

  final String label;
  final String semanticLabel;
  final bool selected;
  final bool error;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    final bg = error
        ? t.statusErrorSubtle
        : selected
            ? t.accentFill
            : t.bgSurfaceRaised;
    final fg = error
        ? t.statusError
        : selected
            ? t.textOnAccent
            : t.textPrimary;
    final border = error
        ? t.statusError
        : selected
            ? t.accentFill
            : t.borderStrong;
    return Semantics(
      button: true,
      // Not `toggled`: that is a switch, and the state must be «selected».
      enabled: onTap != null,
      selected: selected,
      label: error ? '$semanticLabel, ${AppLocalizations.of(context).wh_chip_not_fit}' : semanticLabel,
      excludeSemantics: true,
      onTap: onTap,
      child: Material(
        color: bg,
        shape: StadiumBorder(side: BorderSide(color: border)),
        child: InkWell(
          customBorder: const StadiumBorder(),
          onTap: onTap,
          child: ConstrainedBox(
            constraints: const BoxConstraints(
                minWidth: AppSize.touchTargetMin,
                minHeight: AppSize.touchTargetMin),
            child: Center(
              widthFactor: 1,
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: AppSpace.s3),
                child: Text(label,
                    style: AppTextStyles.labelLg().copyWith(color: fg)),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
