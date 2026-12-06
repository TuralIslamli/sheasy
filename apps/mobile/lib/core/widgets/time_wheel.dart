import 'package:flutter/cupertino.dart';
import 'package:sheasy/core/theme/text_styles.dart';
import 'package:sheasy/core/theme/tokens.dart';

/// Hour + minute wheel, 00:00 – 23:(60 − [step]). Working hours use 15,
/// manual appointments 5 (release-1 §6.10 rule 4).
class TimeWheel extends StatefulWidget {
  const TimeWheel({
    super.key,
    required this.minutes,
    required this.onChanged,
    this.step = 15,
  });

  /// Minutes from midnight.
  final int minutes;
  final int step;
  final ValueChanged<int> onChanged;

  @override
  State<TimeWheel> createState() => _TimeWheelState();
}

class _TimeWheelState extends State<TimeWheel> {
  late final _steps = [for (var m = 0; m < 60; m += widget.step) m];
  late final _hours = FixedExtentScrollController(initialItem: widget.minutes ~/ 60);
  late final _mins = FixedExtentScrollController(
      initialItem: ((widget.minutes % 60) ~/ widget.step).clamp(0, _steps.length - 1));

  @override
  void dispose() {
    _hours.dispose();
    _mins.dispose();
    super.dispose();
  }

  void _emit() => widget.onChanged(_hours.selectedItem * 60 +
      _steps[_mins.selectedItem.clamp(0, _steps.length - 1)]);

  @override
  Widget build(BuildContext context) {
    final style = AppTextStyles.titleSm().copyWith(color: context.tokens.textPrimary);
    Widget picker(FixedExtentScrollController c, List<String> items) => Expanded(
          child: CupertinoPicker(
            scrollController: c,
            itemExtent: 36,
            onSelectedItemChanged: (_) => _emit(),
            children: [for (final i in items) Center(child: Text(i, style: style))],
          ),
        );
    return SizedBox(
      height: 160,
      child: Row(children: [
        picker(_hours, [for (var h = 0; h < 24; h++) h.toString().padLeft(2, '0')]),
        picker(_mins, [for (final m in _steps) m.toString().padLeft(2, '0')]),
      ]),
    );
  }
}
