import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:sheasy/core/theme/text_styles.dart';
import 'package:sheasy/core/theme/tokens.dart';
import 'package:sheasy/features/services/domain/service_format.dart';
import 'package:sheasy/l10n/app_localizations.dart';

/// Wheel of 15–480 minutes, step 5 (UI-23 rule 1).
class DurationPicker extends StatefulWidget {
  const DurationPicker({super.key, required this.value, required this.onChanged});

  static const min = 15, max = 480, step = 5;
  static final values = [for (var m = min; m <= max; m += step) m];

  final int value;
  final ValueChanged<int> onChanged;

  @override
  State<DurationPicker> createState() => _DurationPickerState();
}

class _DurationPickerState extends State<DurationPicker> {
  late final _controller = FixedExtentScrollController(
      initialItem: _indexOf(widget.value));

  static int _indexOf(int minutes) {
    final i = DurationPicker.values.indexOf(minutes);
    return i < 0 ? 0 : i;
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    final t = context.tokens;
    return SizedBox(
      height: 160,
      child: CupertinoPicker(
        scrollController: _controller,
        itemExtent: 40,
        backgroundColor: t.bgSurface,
        onSelectedItemChanged: (i) => widget.onChanged(DurationPicker.values[i]),
        children: [
          for (final m in DurationPicker.values)
            Center(
              child: Text(formatDuration(l, m),
                  style: AppTextStyles.titleSm().copyWith(color: t.textPrimary)),
            ),
        ],
      ),
    );
  }
}
