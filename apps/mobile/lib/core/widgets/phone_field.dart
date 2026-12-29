import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:sheasy/core/theme/text_styles.dart';
import 'package:sheasy/core/theme/tokens.dart';
import 'package:sheasy/core/widgets/info_line.dart';
import 'package:sheasy/core/widgets/text_context_menu.dart';
import 'package:sheasy/features/onboarding/domain/profile_format.dart';
import 'package:sheasy/l10n/app_localizations.dart';

/// Text, focus and state of a [PhoneField].
class PhoneController extends TextEditingController {
  PhoneController([String? e164]) {
    text = formatPhoneDigits(phoneDigits(e164 ?? ''));
  }

  final focus = FocusNode();

  /// The last paste, contact or search text was no Azerbaijani number:
  /// `err_phone_not_az`. An edit or a server error takes it off.
  bool refused = false;

  /// The stored digits. They are not sent unchanged, so an odd saved number
  /// is not «unfinished».
  String saved = '';

  /// The field was left or the main button pressed: an unfinished number is an
  /// error until the master comes back to the field or edits it.
  bool _asked = false;

  /// The focus on its way here is moved by the button.
  bool _moved = false;

  String get digits => phoneDigits(text);
  bool get incomplete =>
      digits.isNotEmpty && digits != saved && !isPhoneComplete(digits);

  /// The main button was pressed; [first]: this number is what stops it, and
  /// the focus is about to move here. That is not the master coming back.
  void ask({bool first = false}) {
    _asked = true;
    _moved = first && !focus.hasFocus;
    if (first || incomplete) refused = false;
  }

  /// A new number from outside, `null` if it was not Azerbaijani.
  void fill(String? digits) {
    text = formatPhoneDigits(digits ?? '');
    refused = digits == null;
    _asked = false;
  }

  void _onFocus() {
    _asked = !focus.hasFocus || _moved;
    _moved = false;
  }

  @override
  void dispose() {
    focus.dispose();
    super.dispose();
  }
}

/// The phone field of the app (TECH-107): «+994», a divider and the number, or
/// «+994» on its own line when the number would not fit; one line below.
class PhoneField extends StatefulWidget {
  const PhoneField({
    super.key,
    required this.label,
    required this.controller,
    required this.onChanged,
    this.onRefused,
    this.readOnly = false,
    this.error,
    this.help,
    this.showComplete = false,
    this.autofillHints,
  });

  final String label;
  final PhoneController controller;
  final VoidCallback onChanged;

  /// [PhoneController.refused] was set by a paste; [onChanged] is not called.
  final VoidCallback? onRefused;
  final bool readOnly;

  /// From the server, or «taken».
  final String? error;

  /// The line of an empty field and of a complete number.
  final String? help;

  /// «✓» at a complete number.
  final bool showComplete;
  final Iterable<String>? autofillHints;

  @override
  State<PhoneField> createState() => _PhoneFieldState();
}

class _PhoneFieldState extends State<PhoneField> {
  PhoneController get _c => widget.controller;

  /// One for the life of the field: it remembers what was typed by hand.
  late final _formatter = AzPhoneInputFormatter(onInsert: ({required refused}) {
    setState(() => _c.refused = refused);
    widget.onRefused?.call();
  });

  @override
  void initState() {
    super.initState();
    _c.focus.addListener(_onFocus);
    PaintingBinding.instance.systemFonts.addListener(_onFonts);
  }

  @override
  void dispose() {
    _c.focus.removeListener(_onFocus);
    PaintingBinding.instance.systemFonts.removeListener(_onFonts);
    super.dispose();
  }

  void _onFocus() => setState(_c._onFocus);

  /// The font has loaded: measure again.
  void _onFonts() => setState(() {});

  static const _gap = AppSpace.s3;
  static const _icon = 48.0;

  /// Material's gap next to a prefix or suffix icon.
  static const _iconGap = 4.0;

  /// The cursor after the last digit, and kerning.
  static const _caret = 4.0;

  @override
  Widget build(BuildContext context) =>
      LayoutBuilder(builder: (context, box) => _build(context, box.maxWidth));

  Widget _build(BuildContext context, double width) {
    final l = AppLocalizations.of(context);
    final t = context.tokens;
    final style = AppTextStyles.bodyMd().copyWith(color: t.textPrimary);
    final scaler = MediaQuery.textScalerOf(context);

    double measure(String text, TextScaler scaler) {
      final p = TextPainter(
        text: TextSpan(text: text, style: style),
        textDirection: TextDirection.ltr,
        textScaler: scaler,
      )..layout();
      final w = p.width;
      p.dispose();
      return w;
    }

    double widest(TextScaler scaler) => [
          for (var d = 1; d <= 9; d++)
            measure(formatPhoneDigits('$d' * 9), scaler)
        ].reduce((a, b) => a > b ? a : b);

    final right = widget.showComplete ? _iconGap + _icon : AppSpace.s4;
    final number = widest(scaler) + _caret;
    final inline = AppSpace.s4 +
            measure('+994', scaler) +
            _gap +
            1 +
            _gap +
            _iconGap +
            number +
            right <=
        width;
    // Even alone the number does not fit: only as small as it needs.
    final free = width - AppSpace.s4 - right;
    final fieldScaler = inline || number <= free
        ? scaler
        : TextScaler.linear(((free - _caret) /
                (number - _caret) *
                scaler.scale(style.fontSize!) /
                style.fontSize!)
            .clamp(1, double.infinity));

    final error = _c.refused
        ? l.err_phone_not_az
        : widget.error ??
            (_c._asked && _c.incomplete ? l.err_phone_incomplete : null);
    final from994 = startsWithCountryCode(_c.digits);
    final note = error != null
        ? null
        : from994
            ? l.phone_starts_994_hint
            : _c.incomplete
                ? l.phone_format_hint
                : widget.help;
    final complete =
        widget.showComplete && error == null && isPhoneComplete(_c.digits);

    OutlineInputBorder border(Color c, double w) => OutlineInputBorder(
          borderRadius: BorderRadius.circular(AppRadius.lg),
          borderSide: BorderSide(color: c, width: w),
          gapPadding: 0,
        );
    final idle = error != null
        ? t.statusError
        : complete
            ? t.statusSuccess
            : t.borderStrong;
    final code = ExcludeSemantics(child: Text('+994', style: style));

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(upperFor(context, widget.label),
            style: AppTextStyles.labelSm().copyWith(color: t.textSecondary)),
        const SizedBox(height: AppSpace.s2),
        if (!inline)
          Padding(
            padding: const EdgeInsets.only(left: AppSpace.s4, bottom: AppSpace.s1),
            child: code,
          ),
        MergeSemantics(
          key: const ValueKey('phone'), // the same field above or in line
          child: Semantics(
            label: '${widget.label}, +994',
            hint: note,
            child: MediaQuery(
              data: MediaQuery.of(context).copyWith(textScaler: fieldScaler),
              child: TextField(
                controller: _c,
                focusNode: _c.focus,
                readOnly: widget.readOnly,
                keyboardType: TextInputType.phone,
                contextMenuBuilder: flutterTextContextMenu,
                autofillHints: widget.autofillHints,
                textInputAction: TextInputAction.done,
                inputFormatters: [_formatter],
                onChanged: (_) {
                  setState(() => _c.refused = _c._asked = false);
                  widget.onChanged();
                },
                style: style,
                decoration: InputDecoration(
                  hintText: '50 123-45-67',
                  hintStyle: style.copyWith(color: t.textSecondary),
                  filled: true,
                  fillColor: t.bgSurface,
                  constraints:
                      const BoxConstraints(minHeight: AppSize.buttonHeight),
                  contentPadding: const EdgeInsets.symmetric(
                      horizontal: AppSpace.s4, vertical: 18),
                  prefixIcon: !inline
                      ? null
                      : Padding(
                          padding: const EdgeInsets.only(
                              left: AppSpace.s4, right: _gap),
                          child: Row(mainAxisSize: MainAxisSize.min, children: [
                            code,
                            const SizedBox(width: _gap),
                            Container(width: 1, height: 24, color: t.borderStrong),
                          ]),
                        ),
                  prefixIconConstraints: const BoxConstraints(minHeight: 24),
                  suffixIcon: complete
                      ? Icon(LucideIcons.check,
                          size: AppSize.iconMd, color: t.statusSuccess)
                      : null,
                  enabledBorder:
                      border(idle, error != null || complete ? 2 : 1),
                  focusedBorder:
                      border(error != null ? t.statusError : t.borderFocus, 2),
                ),
              ),
            ),
          ),
        ),
        // [InfoLine] has its own s1 above.
        SizedBox(height: error == null && from994 ? AppSpace.s1 : AppSpace.s2),
        if (error != null)
          Semantics(
            liveRegion: true,
            child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Icon(LucideIcons.circleAlert,
                  size: AppSize.iconSm,
                  applyTextScaling: true,
                  color: t.statusError),
              const SizedBox(width: AppSpace.s1),
              Expanded(
                child: Text(error,
                    style: AppTextStyles.labelSm().copyWith(color: t.statusError)),
              ),
            ]),
          )
        else if (note != null)
          // Read with the field.
          ExcludeSemantics(
            child: from994
                ? InfoLine(note)
                : Text(note,
                    style:
                        AppTextStyles.labelSm().copyWith(color: t.textSecondary)),
          ),
      ],
    );
  }
}
