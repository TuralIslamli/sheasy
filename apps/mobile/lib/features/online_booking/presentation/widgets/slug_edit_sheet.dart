import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:sheasy/core/api/api_error.dart';
import 'package:sheasy/core/providers/api_providers.dart';
import 'package:sheasy/core/theme/text_styles.dart';
import 'package:sheasy/core/theme/tokens.dart';
import 'package:sheasy/core/time/baku_time.dart';
import 'package:sheasy/core/widgets/labeled_text_field.dart';
import 'package:sheasy/core/widgets/primary_button.dart';
import 'package:sheasy/core/widgets/sheet_constraints.dart';
import 'package:sheasy/core/widgets/unsaved_dialog.dart';
import 'package:sheasy/features/clients/domain/client_format.dart';
import 'package:sheasy/features/online_booking/domain/online_booking_providers.dart';
import 'package:sheasy/features/online_booking/domain/slug_input.dart';
import 'package:sheasy/l10n/app_localizations.dart';

/// Bottom sheet for editing the master's public slug.
/// Spec business-rule 2: lower-case a–z 0–9 -, length 3–30.
Future<bool> showSlugEditSheet(
    BuildContext context,
    {required String currentSlug, String publicUrl = ''}) async {
  final result = await showModalBottomSheet<bool>(
    context: context,
    barrierLabel: AppLocalizations.of(context).close,
    isScrollControlled: true,
    useSafeArea: true,
    constraints: sheetConstraints(context),
    backgroundColor: Colors.transparent,
    // A drag closes a sheet past PopScope; ✕, the barrier and Back ask first.
    enableDrag: false,
    builder: (_) =>
        _SlugEditSheet(currentSlug: currentSlug, publicUrl: publicUrl),
  );
  return result ?? false;
}

class _SlugEditSheet extends ConsumerStatefulWidget {
  const _SlugEditSheet({required this.currentSlug, required this.publicUrl});

  final String currentSlug;
  final String publicUrl;

  @override
  ConsumerState<_SlugEditSheet> createState() => _SlugEditSheetState();
}

class _SlugEditSheetState extends ConsumerState<_SlugEditSheet> {
  late final TextEditingController _ctrl;

  /// The domains whose pasted links are cut to the last part.
  late final _hosts = [
    publicLinkHost,
    if (Uri.tryParse(widget.publicUrl)?.authority case final host?
        when host.isNotEmpty)
      host,
  ];

  @override
  void initState() {
    super.initState();
    _ctrl = TextEditingController(text: widget.currentSlug);
  }

  /// The current link is not checked: empty resets the state and any pending
  /// check (TECH-135 item 11).
  void _check(String value) => ref
      .read(slugAvailabilityProvider.notifier)
      .onValueChanged(value == widget.currentSlug ? '' : value);

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    final l10n = AppLocalizations.of(context);
    final slugState = ref.watch(slugAvailabilityProvider);
    final notifier = ref.read(slugAvailabilityProvider.notifier);

    onBackOnline(ref, () {
      // Only a failed check: `idle` with an error.
      final s = ref.read(slugAvailabilityProvider);
      if (s.status == SlugCheckStatus.idle && s.saveError != null) {
        _check(_ctrl.text);
      }
    });

    final canSave = slugState.status == SlugCheckStatus.available &&
        !slugState.saving;

    return PopScope(
      canPop:
          _ctrl.text.trim() == widget.currentSlug && !slugState.saving,
      onPopInvokedWithResult: (didPop, _) async {
        if (didPop || ref.read(slugAvailabilityProvider).saving) return;
        if (await confirmUnsaved(context) && context.mounted) {
          Navigator.of(context).pop();
        }
      },
      child: Padding(
      padding:
          EdgeInsets.only(bottom: MediaQuery.of(context).viewInsets.bottom),
      child: Container(
        decoration: BoxDecoration(
          color: t.bgSurface,
          borderRadius: const BorderRadius.vertical(top: Radius.circular(24)),
        ),
        padding: const EdgeInsets.only(bottom: 32),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // The header of the other form sheets: ✕ is 12 from the edge.
            Padding(
              padding: const EdgeInsets.only(
                  left: AppSpace.s5, right: AppSpace.s3, top: AppSpace.s2),
              child: ConstrainedBox(
                // Grows with large text.
                constraints: const BoxConstraints(minHeight: 52),
                child: Row(children: [
                  Expanded(
                    child: Text(
                      l10n.ob_slug_edit_title,
                      style: AppTextStyles.titleLg().copyWith(color: t.textPrimary),
                    ),
                  ),
                  IconButton(
                    tooltip: l10n.close,
                    icon: Icon(LucideIcons.x, color: t.textPrimary),
                    onPressed: slugState.saving
                        ? null
                        : () => Navigator.of(context).maybePop(),
                  ),
                ]),
              ),
            ),
            // Scrolls: with the keyboard up it is taller than a small screen.
            Flexible(
              child: SingleChildScrollView(
              padding: const EdgeInsets.symmetric(horizontal: AppSpace.s5),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const SizedBox(height: AppSpace.s4),
                  LabeledTextField(
                    controller: _ctrl,
                    label: '$publicLinkHost/',
                    hint: l10n.ob_slug_hint,
                    inputFormatters: [SlugInputFormatter(_hosts)],
                    // At the limit the status line below says the same in red.
                    help: slugState.status == SlugCheckStatus.limitReached
                        ? null
                        : l10n.err_slug_limit,
                    onChanged: (v) {
                      _check(v);
                      setState(() {}); // `canPop` follows the text
                    },
                    readOnly: slugState.saving,
                    suffix: _statusIcon(t, slugState.status),
                  ),
                  const SizedBox(height: AppSpace.s1),
                  _StatusLine(
                      status: slugState.status,
                      limitUntil: slugState.limitUntil,
                      l10n: l10n,
                      t: t),
                  if (slugState.status == SlugCheckStatus.available) ...[
                    const SizedBox(height: AppSpace.s1),
                    Text(
                      l10n.ob_slug_old_works,
                      style: AppTextStyles.bodySm()
                          .copyWith(color: t.textSecondary),
                    ),
                  ],
                  if (slugState.saveError != null) ...[
                    const SizedBox(height: AppSpace.s2),
                    Text(
                      apiErrorText(
                          l10n, apiErrorMessageKey(slugState.saveError!)),
                      style: AppTextStyles.bodySm()
                          .copyWith(color: t.statusError),
                    ),
                  ],
                  const SizedBox(height: AppSpace.s5),
                  PrimaryButton(
                    label: l10n.save,
                    onPressed: canSave
                        ? () async {
                            final saved = await notifier.save(_ctrl.text);
                            if (saved && context.mounted) {
                              Navigator.of(context).pop(true);
                            }
                          }
                        : null,
                    busy: slugState.saving,
                  ),
                ],
              ),
              ),
            ),
          ],
        ),
      ),
      ),
    );
  }

  Widget? _statusIcon(AppTokens t, SlugCheckStatus status) {
    return switch (status) {
      SlugCheckStatus.loading => SizedBox(
          width: 16,
          height: 16,
          child: CircularProgressIndicator(
            strokeWidth: 2,
            color: t.textSecondary,
          ),
        ),
      SlugCheckStatus.available => Icon(
          LucideIcons.circleCheck,
          size: AppSize.iconMd,
          color: t.statusSuccess,
        ),
      SlugCheckStatus.invalid ||
      SlugCheckStatus.reserved ||
      SlugCheckStatus.taken =>
        Icon(
          LucideIcons.circleX,
          size: AppSize.iconMd,
          color: t.statusError,
        ),
      _ => null,
    };
  }
}

class _StatusLine extends StatelessWidget {
  const _StatusLine({
    required this.status,
    required this.limitUntil,
    required this.l10n,
    required this.t,
  });

  final SlugCheckStatus status;
  final DateTime? limitUntil;
  final AppLocalizations l10n;
  final AppTokens t;

  @override
  Widget build(BuildContext context) {
    final (text, color) = switch (status) {
      SlugCheckStatus.invalid => (l10n.slug_invalid, t.statusError),
      SlugCheckStatus.reserved => (l10n.slug_reserved, t.statusError),
      SlugCheckStatus.taken => (l10n.slug_taken, t.statusError),
      SlugCheckStatus.limitReached => (
          switch (limitUntil) {
            null => l10n.err_slug_limit,
            final until => l10n.err_slug_limit_until(
                '${clientDate(l10n, until)}, ${formatBakuTime(until)}'),
          },
          t.statusError
        ),
      _ => ('', t.textSecondary),
    };
    if (text.isEmpty) return const SizedBox.shrink();
    return Text(
      text,
      style: AppTextStyles.bodySm().copyWith(color: color),
    );
  }
}
