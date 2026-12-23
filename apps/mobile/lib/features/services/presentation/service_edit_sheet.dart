import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:sheasy/core/api/api_error.dart';
import 'package:sheasy/core/api/api_models.dart';
import 'package:sheasy/core/theme/text_styles.dart';
import 'package:sheasy/core/theme/tokens.dart';
import 'package:sheasy/core/widgets/primary_button.dart';
import 'package:sheasy/core/widgets/unsaved_dialog.dart';
import 'package:sheasy/features/online_booking/domain/online_booking_providers.dart';
import 'package:sheasy/features/services/domain/service_format.dart';
import 'package:sheasy/features/services/domain/services_providers.dart';
import 'package:sheasy/features/services/presentation/widgets/duration_picker.dart';
import 'package:sheasy/core/widgets/labeled_text_field.dart';
import 'package:sheasy/features/services/presentation/widgets/money_field.dart';
import 'package:sheasy/l10n/app_localizations.dart';

const _quickDurations = [30, 45, 60, 90, 120];

/// New service when [service] is null, otherwise edit/delete it.
Future<void> showServiceEditSheet(BuildContext context, {Service? service}) =>
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      backgroundColor: context.tokens.bgSurface,
      // A drag closes a sheet past PopScope; ✕, the barrier and Back ask first.
      enableDrag: false,
      shape: const RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(top: Radius.circular(24))),
      builder: (_) => ServiceEditSheet(service: service),
    );

class ServiceEditSheet extends ConsumerStatefulWidget {
  const ServiceEditSheet({super.key, this.service});

  final Service? service;

  @override
  ConsumerState<ServiceEditSheet> createState() => _ServiceEditSheetState();
}

class _ServiceEditSheetState extends ConsumerState<ServiceEditSheet> {
  late final _name = TextEditingController(text: widget.service?.name ?? '');
  late final _price = TextEditingController(
      text: widget.service == null ? '' : moneyToInput(widget.service!.priceAmount));
  late int _duration = widget.service?.durationMinutes ?? 60;
  late bool _visible = widget.service?.publicVisible ?? true;
  late bool _other = !_quickDurations.contains(_duration);
  bool _busy = false;
  bool _nameTaken = false;
  ApiError? _failure;
  Map<String, String> _fieldErrors = const {};

  @override
  void dispose() {
    _name.dispose();
    _price.dispose();
    super.dispose();
  }

  String get _nameText => _name.text.trim();
  String? get _priceApi => parseMoneyInput(_price.text);
  bool get _priceInvalid => _price.text.trim().isNotEmpty && _priceApi == null;
  // «Saxla» is off without a price: say so once the name is in (audit №15).
  bool get _priceMissing => _price.text.trim().isEmpty && _nameText.isNotEmpty;
  bool get _canSave =>
      _nameText.isNotEmpty && _priceApi != null && !_nameTaken;

  /// Something typed or picked that «Saxla» has not sent.
  bool get _dirty => switch (widget.service) {
        null => _nameText.isNotEmpty ||
            _price.text.trim().isNotEmpty ||
            _duration != 60 ||
            !_visible,
        final s => _nameText != s.name ||
            _priceApi != s.priceAmount ||
            _duration != s.durationMinutes ||
            _visible != s.publicVisible,
      };

  Future<void> _run(Future<void> Function() action) async {
    setState(() {
      _busy = true;
      _failure = null;
    });
    try {
      await action();
      ref.invalidate(servicesProvider);
      reloadReadiness(ref);
      if (mounted) Navigator.of(context).pop();
    } catch (error) {
      if (!mounted) return;
      // The form cannot be left while saving: any failure must unlock it.
      final e = error is ApiError ? error : const ApiError(ApiError.unknown);
      setState(() {
        _busy = false;
        _fieldErrors = e.fieldErrors;
        if (e.code == 'SERVICE_NAME_EXISTS') {
          _nameTaken = true;
        } else {
          // Errors the fields show need no line under the form.
          final atFields = _fieldErrors.isNotEmpty &&
              _fieldErrors.keys.every({'name', 'priceAmount'}.contains);
          _failure = atFields ? null : e;
        }
      });
    }
  }

  Future<void> _save() {
    final repo = ref.read(servicesRepositoryProvider);
    final s = widget.service;
    if (s == null) {
      return _run(() => repo.create({
            'name': _nameText,
            'durationMinutes': _duration,
            'priceAmount': _priceApi!,
            'publicVisible': _visible,
          }));
    }
    final changes = <String, Object>{
      if (_nameText != s.name) 'name': _nameText,
      if (_duration != s.durationMinutes) 'durationMinutes': _duration,
      if (_priceApi != s.priceAmount) 'priceAmount': _priceApi!,
      if (_visible != s.publicVisible) 'publicVisible': _visible,
    };
    if (changes.isEmpty) {
      Navigator.of(context).pop();
      return Future.value();
    }
    return _run(() => repo.update(s.id, changes));
  }

  Future<void> _confirmDelete() async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (_) => const _DeleteDialog(),
    );
    if (ok == true && mounted) {
      await _run(() => ref.read(servicesRepositoryProvider).delete(widget.service!.id));
    }
  }

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    final t = context.tokens;
    final editing = widget.service != null;
    return PopScope(
      canPop: !_dirty && !_busy,
      onPopInvokedWithResult: (didPop, _) async {
        if (didPop || _busy) return;
        if (await confirmUnsaved(context) && context.mounted) Navigator.of(context).pop();
      },
      child: Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.of(context).viewInsets.bottom),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Padding(
            padding: const EdgeInsets.only(left: AppSpace.s5, right: AppSpace.s3, top: AppSpace.s2),
            child: SizedBox(
              height: 52,
              child: Row(children: [
                Expanded(
                  child: Text(editing ? l.service_edit_title : l.service_new,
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
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  LabeledTextField(
                    label: l.service_name,
                    controller: _name,
                    hint: l.service_name_hint,
                    readOnly: _busy,
                    textCapitalization: TextCapitalization.sentences,
                    // UI-23 rule 1: name 1–60, as the API.
                    inputFormatters: [LengthLimitingTextInputFormatter(60)],
                    error: _nameTaken
                        ? l.err_service_exists
                        : _fieldErrors.containsKey('name')
                            ? l.err_name_chars
                            : null,
                    onChanged: (_) => setState(() {
                      _nameTaken = false;
                      _fieldErrors = const {};
                    }),
                  ),
                  const SizedBox(height: AppSpace.s5),
                  Text(upperFor(context, l.service_duration),
                      style: AppTextStyles.labelSm().copyWith(color: t.textSecondary)),
                  const SizedBox(height: AppSpace.s2),
                  Wrap(spacing: AppSpace.s2, runSpacing: AppSpace.s2, children: [
                    for (final m in _quickDurations)
                      _Chip(
                        label: formatDuration(l, m),
                        selected: !_other && _duration == m,
                        onTap: _busy
                            ? null
                            : () => setState(() {
                                  _other = false;
                                  _duration = m;
                                }),
                      ),
                    _Chip(
                      label: l.duration_other,
                      selected: _other,
                      onTap: _busy ? null : () => setState(() => _other = true),
                    ),
                  ]),
                  if (_other)
                    DurationPicker(
                      value: _duration,
                      onChanged: (m) => setState(() => _duration = m),
                    ),
                  const SizedBox(height: AppSpace.s5),
                  MoneyField(
                    controller: _price,
                    readOnly: _busy,
                    invalid: _priceInvalid || _fieldErrors.containsKey('priceAmount'),
                    error: _priceMissing ? l.err_price_required : null,
                    onChanged: (_) => setState(() => _fieldErrors = const {}),
                  ),
                  const SizedBox(height: AppSpace.s4),
                  SwitchListTile(
                    contentPadding: EdgeInsets.zero,
                    value: _visible,
                    onChanged: _busy ? null : (v) => setState(() => _visible = v),
                    activeTrackColor: t.accentFill,
                    title: Text(l.service_visible,
                        style: AppTextStyles.labelLg().copyWith(color: t.textPrimary)),
                    subtitle: Text(l.service_visible_sub,
                        style: AppTextStyles.labelSm().copyWith(color: t.textSecondary)),
                  ),
                  if (editing) ...[
                    const SizedBox(height: AppSpace.s2),
                    TextButton.icon(
                      style: TextButton.styleFrom(
                        foregroundColor: t.statusError,
                        minimumSize: const Size(0, AppSize.touchTargetMin),
                        padding: EdgeInsets.zero,
                      ),
                      onPressed: _busy ? null : _confirmDelete,
                      icon: const Icon(LucideIcons.trash2, size: AppSize.iconMd),
                      label: Text(l.delete, style: AppTextStyles.buttonTitle()),
                    ),
                  ],
                ],
              ),
            ),
          ),
          Container(
            decoration: BoxDecoration(border: Border(top: BorderSide(color: t.borderDefault))),
            padding: const EdgeInsets.fromLTRB(
                AppSpace.s5, AppSpace.s3, AppSpace.s5, AppSpace.s5),
            child: Column(mainAxisSize: MainAxisSize.min, children: [
              if (_failure != null)
                Padding(
                  padding: const EdgeInsets.only(bottom: AppSpace.s3),
                  child: Semantics(
                    liveRegion: true,
                    child: Row(children: [
                      Icon(LucideIcons.circleAlert,
                          size: AppSize.iconSm, color: t.statusError),
                      const SizedBox(width: AppSpace.s1),
                      Expanded(
                        child: Text(
                            _failure!.isOffline
                                ? l.err_network
                                : apiErrorText(l, _failure!.messageKey),
                            style: AppTextStyles.labelSm().copyWith(color: t.statusError)),
                      ),
                    ]),
                  ),
                ),
              PrimaryButton(
                label: l.save,
                busy: _busy,
                onPressed: _canSave ? _save : null,
              ),
            ]),
          ),
        ],
      ),
    ));
  }
}

class _Chip extends StatelessWidget {
  const _Chip({required this.label, required this.selected, required this.onTap});

  final String label;
  final bool selected;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    return Semantics(
      button: true,
      selected: selected,
      excludeSemantics: true,
      label: label,
      onTap: onTap,
      child: InkWell(
        borderRadius: BorderRadius.circular(999),
        onTap: onTap,
        child: Container(
          constraints: const BoxConstraints(minHeight: AppSize.touchTargetMin),
          padding: const EdgeInsets.symmetric(horizontal: AppSpace.s4),
          alignment: Alignment.center,
          decoration: BoxDecoration(
            color: selected ? t.accentFill : t.bgSurfaceRaised,
            borderRadius: BorderRadius.circular(999),
            border: Border.all(color: selected ? t.accentFill : t.borderStrong),
          ),
          child: Text(label,
              style: AppTextStyles.labelLg()
                  .copyWith(color: selected ? t.textOnAccent : t.textPrimary)),
        ),
      ),
    );
  }
}

/// `service_delete_confirm` with «Sil» (destructive) and «Geri».
class _DeleteDialog extends StatelessWidget {
  const _DeleteDialog();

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
          Text(l.service_delete_confirm,
              style: AppTextStyles.titleSm().copyWith(color: t.textPrimary)),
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
              child: Text(l.delete, style: AppTextStyles.buttonTitle()),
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
