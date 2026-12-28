import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:sheasy/core/api/api_error.dart';
import 'package:sheasy/core/theme/text_styles.dart';
import 'package:sheasy/core/theme/tokens.dart';
import 'package:sheasy/core/time/baku_time.dart';
import 'package:sheasy/core/widgets/primary_button.dart';
import 'package:sheasy/core/widgets/sheet_constraints.dart';
import 'package:sheasy/core/widgets/unsaved_dialog.dart';
import 'package:sheasy/features/calendar/domain/appointment.dart';
import 'package:sheasy/features/calendar/domain/appointments_providers.dart';
import 'package:sheasy/features/calendar/presentation/widgets/calendar_labels.dart';
import 'package:sheasy/features/services/domain/service_format.dart';
import 'package:sheasy/features/services/presentation/widgets/money_field.dart';
import 'package:sheasy/l10n/app_localizations.dart';

/// The price sheet (FB-13a): [complete] closes the appointment with the final
/// price, otherwise it corrects the price of a completed one. Returns the error
/// when the server answered 409: the caller reloads and shows it. [onSaved]
/// gets the price the server took.
Future<ApiError?> showPriceSheet(
  BuildContext context, {
  required Appointment appointment,
  required DateRange range,
  required bool complete,
  ValueChanged<String>? onSaved,
}) =>
    showModalBottomSheet<ApiError>(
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
      builder: (_) => PriceSheet(
          appointment: appointment,
          range: range,
          complete: complete,
          onSaved: onSaved),
    );

class PriceSheet extends ConsumerStatefulWidget {
  const PriceSheet({
    super.key,
    required this.appointment,
    required this.range,
    required this.complete,
    this.onSaved,
  });

  final Appointment appointment;
  final DateRange range;
  final bool complete;
  final ValueChanged<String>? onSaved;

  @override
  ConsumerState<PriceSheet> createState() => _PriceSheetState();
}

class _PriceSheetState extends ConsumerState<PriceSheet> {
  late final _price = TextEditingController(
      text: moneyToInput(widget.appointment.priceAmount));
  bool _busy = false;
  bool _rejected = false;
  ApiError? _failure;

  @override
  void dispose() {
    _price.dispose();
    super.dispose();
  }

  Future<void> _save(String price) async {
    if (_busy) return;
    // With the keyboard up the error line does not fit a small screen.
    FocusScope.of(context).unfocus();
    setState(() {
      _busy = true;
      _failure = null;
    });
    try {
      await ref.read(appointmentsProvider(widget.range).notifier).savePrice(
            widget.appointment.id,
            complete: widget.complete,
            // Always the amount on the button: the saved price may differ
            // from the one this phone knows (lost answer, second phone).
            priceAmount: price,
          );
      widget.onSaved?.call(price);
      if (mounted) Navigator.of(context).pop();
    } catch (error) {
      if (!mounted) return;
      final e = error is ApiError ? error : const ApiError(ApiError.unknown);
      if (e.status == 409) {
        Navigator.of(context).pop(e);
        return;
      }
      setState(() {
        _busy = false;
        _rejected = e.fieldErrors.containsKey('priceAmount');
        _failure = _rejected ? null : e;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    final t = context.tokens;
    final a = widget.appointment;
    final empty = _price.text.trim().isEmpty;
    final price = parseMoneyInput(_price.text);
    final canSave =
        price != null && (widget.complete || price != a.priceAmount);

    final dirty = price != a.priceAmount;

    return PopScope(
      canPop: !dirty && !_busy,
      onPopInvokedWithResult: (didPop, _) async {
        if (didPop || _busy) return;
        if (await confirmUnsaved(context) && context.mounted) {
          Navigator.of(context).pop();
        }
      },
      child: Padding(
        padding:
            EdgeInsets.only(bottom: MediaQuery.of(context).viewInsets.bottom),
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          Padding(
            padding: const EdgeInsets.only(
                left: AppSpace.s5, right: AppSpace.s3, top: AppSpace.s2),
            child: ConstrainedBox(
              constraints: const BoxConstraints(minHeight: 52),
              child: Row(children: [
                Expanded(
                  child: Text(
                      widget.complete
                          ? l.appt_complete_sheet_title
                          : l.appt_change_price,
                      style: AppTextStyles.titleLg()
                          .copyWith(color: t.textPrimary)),
                ),
                IconButton(
                  tooltip: l.close,
                  icon: Icon(LucideIcons.x, color: t.textPrimary),
                  onPressed:
                      _busy ? null : () => Navigator.of(context).maybePop(),
                ),
              ]),
            ),
          ),
          Flexible(
            child: SingleChildScrollView(
              padding: const EdgeInsets.fromLTRB(
                  AppSpace.s5, AppSpace.s2, AppSpace.s5, AppSpace.s5),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    '${a.clientName ?? l.client_deleted} · ${a.serviceName} · '
                    '${CalendarLabels(l).dayMonth(a.day)}, '
                    '${formatBakuTime(a.startsAt)}',
                    style: AppTextStyles.bodySm()
                        .copyWith(color: t.textSecondary),
                  ),
                  const SizedBox(height: AppSpace.s4),
                  MoneyField(
                    controller: _price,
                    readOnly: _busy,
                    help: l.appt_price_hint,
                    invalid: _rejected || (!empty && price == null),
                    error: empty ? l.err_price_required : null,
                    onChanged: (_) => setState(() {
                      _rejected = false;
                      _failure = null;
                    }),
                  ),
                ],
              ),
            ),
          ),
          Container(
            decoration: BoxDecoration(
                border: Border(top: BorderSide(color: t.borderDefault))),
            padding: const EdgeInsets.fromLTRB(
                AppSpace.s5, AppSpace.s3, AppSpace.s5, AppSpace.s5),
            child: Column(mainAxisSize: MainAxisSize.min, children: [
              if (_failure != null)
                Padding(
                  padding: const EdgeInsets.only(bottom: AppSpace.s3),
                  child: Semantics(
                    liveRegion: true,
                    child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      Icon(LucideIcons.circleAlert,
                          size: AppSize.iconSm,
                          applyTextScaling: true,
                          color: t.statusError),
                      const SizedBox(width: AppSpace.s1),
                      Expanded(
                        child: Text(
                            _failure!.isOffline
                                ? l.err_network
                                : apiErrorText(l, _failure!.messageKey),
                            style: AppTextStyles.labelSm()
                                .copyWith(color: t.statusError)),
                      ),
                    ]),
                  ),
                ),
              PrimaryButton(
                label: !widget.complete
                    ? l.save
                    : price == null
                        ? l.appt_complete_cta
                        : l.appt_complete_cta_amount(formatMoney(price)),
                busy: _busy,
                onPressed: canSave ? () => _save(price) : null,
              ),
            ]),
          ),
        ]),
      ),
    );
  }
}
