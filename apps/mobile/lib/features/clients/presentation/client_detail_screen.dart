import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:sheasy/core/api/api_error.dart';
import 'package:sheasy/core/api/api_models.dart' as api;
import 'package:sheasy/core/providers/api_providers.dart';
import 'package:sheasy/core/theme/text_styles.dart';
import 'package:sheasy/core/theme/tokens.dart';
import 'package:sheasy/core/time/baku_time.dart';
import 'package:sheasy/core/widgets/confirm_dialog.dart';
import 'package:sheasy/core/widgets/state_message.dart';
import 'package:sheasy/features/calendar/domain/appointment.dart';
import 'package:sheasy/features/calendar/domain/appointments_providers.dart';
import 'package:sheasy/features/calendar/presentation/widgets/appointment_detail_sheet.dart';
import 'package:sheasy/features/calendar/presentation/widgets/appointment_status.dart';
import 'package:sheasy/features/calendar/presentation/widgets/calendar_labels.dart';
import 'package:sheasy/features/clients/domain/client_format.dart';
import 'package:sheasy/features/clients/domain/clients_providers.dart';
import 'package:sheasy/features/clients/presentation/client_edit_sheet.dart';
import 'package:sheasy/features/clients/presentation/widgets/client_avatar.dart';
import 'package:sheasy/features/services/domain/service_format.dart';
import 'package:sheasy/l10n/app_localizations.dart';

/// Failed and not already loading again (a tab may have asked first).
bool _failed(AsyncValue<Object?> v) => v.hasError && !v.isLoading;

/// M10 client card: contact, three stats, notes, appointment history.
class ClientDetailScreen extends ConsumerWidget {
  const ClientDetailScreen({super.key, required this.clientId});

  final String clientId;

  Future<void> _delete(BuildContext context, WidgetRef ref) async {
    final deleted = await showDialog<bool>(
      context: context,
      barrierLabel: AppLocalizations.of(context).close,
      builder: (_) => _DeleteDialog(clientId: clientId),
    );
    if (deleted != true || !context.mounted) return;
    if (ref.exists(clientsListProvider)) {
      ref.read(clientsListProvider.notifier).remove(clientId);
    }
    // Not invalidateAppointmentData: this card is on screen while it closes and
    // would ask for the deleted client again.
    ref
      ..invalidate(clientsListProvider)
      ..invalidate(appointmentsProvider)
      ..invalidate(cachedDaysProvider);
    Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l = AppLocalizations.of(context);
    final t = context.tokens;
    final client = ref.watch(clientProvider(clientId));
    onBackOnline(ref, () {
      final card = clientProvider(clientId);
      if (ref.exists(card) && _failed(ref.read(card))) ref.invalidate(card);
      final visits = clientHistoryProvider(clientId);
      if (ref.exists(visits) && _failed(ref.read(visits))) ref.invalidate(visits);
    });

    return Scaffold(
      backgroundColor: t.bgScreen,
      body: SafeArea(
        child: Column(children: [
          SizedBox(
            height: 56,
            child: Row(children: [
              const SizedBox(width: AppSpace.s2),
              IconButton(
                tooltip: l.a11y_back,
                icon: Icon(LucideIcons.chevronLeft, color: t.textPrimary),
                onPressed: () => Navigator.of(context).maybePop(),
              ),
              const Spacer(),
              if (client.hasValue)
                IconButton(
                  tooltip: l.edit,
                  icon: Icon(LucideIcons.pencil, color: t.textPrimary),
                  onPressed: () => showClientEditSheet(context, client.requireValue),
                ),
              const SizedBox(width: AppSpace.s2),
            ]),
          ),
          Expanded(
            child: client.when(
              skipLoadingOnRefresh: !client.hasError,
              loading: () => Center(
                  child: Semantics(
                      label: l.a11y_loading, child: const CircularProgressIndicator())),
              error: (e, _) => Center(
                child: Column(mainAxisSize: MainAxisSize.min, children: [
                  Text(e is ApiError ? apiErrorText(l, e.messageKey) : l.error_generic,
                      style: AppTextStyles.titleSm().copyWith(color: t.textPrimary)),
                  TextButton(
                      onPressed: () => ref.invalidate(clientProvider(clientId)),
                      child: Text(l.retry)),
                ]),
              ),
              data: (c) => _Body(client: c, onDelete: () => _delete(context, ref)),
            ),
          ),
        ]),
      ),
    );
  }
}

/// Asks, deletes and shows why it could not; pops true when the client is gone.
class _DeleteDialog extends ConsumerStatefulWidget {
  const _DeleteDialog({required this.clientId});

  final String clientId;

  @override
  ConsumerState<_DeleteDialog> createState() => _DeleteDialogState();
}

class _DeleteDialogState extends ConsumerState<_DeleteDialog> {
  bool _busy = false;
  String? _error;

  Future<void> _run() async {
    if (_busy) return; // two taps in one frame
    final l = AppLocalizations.of(context);
    setState(() {
      _busy = true;
      _error = null;
    });
    final appointments = ref.read(appointmentsRepositoryProvider);
    try {
      await ref.read(clientsRepositoryProvider).delete(widget.clientId);
      await appointments.clearCache();
      if (mounted) Navigator.of(context).pop(true);
    } catch (e) {
      if (!mounted) return;
      if (e is ApiError && e.code == 'CLIENT_HAS_APPOINTMENTS') {
        // The card under the dialog shows «Növbəti qeyd».
        ref
          ..invalidate(clientProvider(widget.clientId))
          ..invalidate(clientHistoryProvider(widget.clientId));
      }
      setState(() {
        _busy = false;
        _error = switch (e) {
          ApiError(isOffline: true) => l.err_network,
          ApiError() => apiErrorText(l, e.messageKey),
          _ => l.error_generic,
        };
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    return ConfirmDialog(
      title: l.client_delete_confirm,
      body: l.client_delete_body,
      confirm: l.delete,
      busy: _busy,
      error: _error,
      onConfirm: _run,
    );
  }
}

class _Body extends ConsumerWidget {
  const _Body({required this.client, required this.onDelete});

  final api.Client client;
  final VoidCallback onDelete;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l = AppLocalizations.of(context);
    final t = context.tokens;
    final c = client;
    final phone = c.phoneNumber;
    final next = c.nextAppointmentAt;
    final history = ref.watch(clientHistoryProvider(c.id));

    Widget tile(String caption, String value) => Expanded(
          child: Container(
            padding: const EdgeInsets.all(AppSpace.s3),
            decoration: BoxDecoration(
              color: t.bgSurface,
              borderRadius: BorderRadius.circular(AppRadius.lg),
              border: Border.all(color: t.borderDefault),
            ),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(caption,
                  style: AppTextStyles.labelSm().copyWith(color: t.textSecondary)),
              const SizedBox(height: AppSpace.s1),
              Text(value, style: AppTextStyles.labelLg().copyWith(color: t.textPrimary)),
            ]),
          ),
        );

    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(
          AppSpace.screenX, 0, AppSpace.screenX, AppSpace.s6),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Center(
          child: Column(children: [
            ClientAvatar(name: c.name, large: true),
            const SizedBox(height: AppSpace.s3),
            Text(c.name,
                textAlign: TextAlign.center,
                style: AppTextStyles.titleXl().copyWith(color: t.textPrimary)),
            Text(phone == null ? l.client_no_phone : formatClientPhone(phone),
                style: AppTextStyles.bodyMd().copyWith(color: t.textSecondary)),
            const SizedBox(height: AppSpace.s3),
            phone != null
                ? FilledButton.icon(
                    style: FilledButton.styleFrom(
                      minimumSize: const Size(0, AppSize.touchTargetMin),
                      backgroundColor: t.accentFill,
                      foregroundColor: t.textOnAccent,
                      shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(AppRadius.md)),
                    ),
                    onPressed: () async {
                      final messenger = ScaffoldMessenger.of(context);
                      var opened = false;
                      try {
                        opened = await ref.read(telLauncherProvider)(
                            Uri(scheme: 'tel', path: phone));
                      } catch (_) {}
                      if (!opened) {
                        messenger.showSnackBar(
                            SnackBar(content: Text(l.error_generic)));
                      }
                    },
                    icon: const Icon(LucideIcons.phone, size: AppSize.iconMd),
                    label: Text(l.client_call, style: AppTextStyles.buttonTitle()),
                  )
                : FilledButton.icon(
                    style: FilledButton.styleFrom(
                      minimumSize: const Size(0, AppSize.touchTargetMin),
                      backgroundColor: t.bgSurfaceRaised,
                      foregroundColor: t.textPrimary,
                      shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(AppRadius.md)),
                    ),
                    onPressed: () => showClientEditSheet(context, c),
                    icon: const Icon(LucideIcons.plus, size: AppSize.iconMd),
                    label: Text(l.client_add_phone, style: AppTextStyles.buttonTitle()),
                  ),
          ]),
        ),
        const SizedBox(height: AppSpace.s5),
        IntrinsicHeight(
          child: Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          tile(l.client_stat_visits, '${c.visitsCount}'),
          const SizedBox(width: AppSpace.s2),
          tile(l.client_total, formatMoney(c.totalSpentAmount)),
          const SizedBox(width: AppSpace.s2),
          tile(
              l.client_next,
              next == null
                  ? '—'
                  : '${CalendarLabels(l).dayMonth(toBaku(next))}, ${formatBakuTime(next)}'),
          ]),
        ),
        const SizedBox(height: AppSpace.s5),
        Row(children: [
          Expanded(
            child: Text(l.client_notes,
                style: AppTextStyles.labelLg().copyWith(color: t.textPrimary)),
          ),
          TextButton(
            style: TextButton.styleFrom(
                minimumSize: const Size(0, AppSize.touchTargetMin),
                foregroundColor: t.textAccent),
            onPressed: () => showClientEditSheet(context, c),
            child: Text(l.edit, style: AppTextStyles.labelLg()),
          ),
        ]),
        Container(
          width: double.infinity,
          padding: const EdgeInsets.all(AppSpace.s4),
          decoration: BoxDecoration(
            color: t.bgSurface,
            borderRadius: BorderRadius.circular(AppRadius.lg),
            border: Border.all(color: t.borderDefault),
          ),
          // Plain text only: no Markdown / HTML (Leyla, CLIENT-01 review).
          child: Text(
            (c.notes ?? '').isEmpty ? l.client_notes_empty : c.notes!,
            style: AppTextStyles.bodyMd().copyWith(
                color: (c.notes ?? '').isEmpty ? t.textSecondary : t.textPrimary),
          ),
        ),
        history.when(
          skipLoadingOnRefresh: !history.hasError,
          // No room on the first load (TECH-84); a retry shows that it runs.
          loading: () => !history.hasError
              ? const SizedBox.shrink()
              : Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  const SizedBox(height: AppSpace.s5),
                  Text(l.client_history,
                      style: AppTextStyles.labelLg().copyWith(color: t.textPrimary)),
                  const SizedBox(height: AppSpace.s3),
                  Center(
                      child: Semantics(
                          label: l.a11y_loading,
                          child: const CircularProgressIndicator())),
                ]),
          error: (e, _) => Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            const SizedBox(height: AppSpace.s5),
            Text(l.client_history,
                style: AppTextStyles.labelLg().copyWith(color: t.textPrimary)),
            const SizedBox(height: AppSpace.s3),
            StateMessage(
              icon: LucideIcons.wifiOff,
              error: true,
              title: e is! ApiError
                  ? l.error_generic
                  : e.isOffline
                      ? l.err_network
                      : apiErrorText(l, e.messageKey),
              action: SecondaryButton(
                  label: l.retry,
                  icon: LucideIcons.refreshCw,
                  onPressed: () => ref.invalidate(clientHistoryProvider(c.id))),
            ),
          ]),
          data: (items) => items.isEmpty
              ? const SizedBox.shrink()
              : Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  const SizedBox(height: AppSpace.s5),
                  Text(l.client_history,
                      style: AppTextStyles.labelLg().copyWith(color: t.textPrimary)),
                  const SizedBox(height: AppSpace.s3),
                  Container(
                    clipBehavior: Clip.antiAlias,
                    decoration: BoxDecoration(
                      color: t.bgSurface,
                      borderRadius: BorderRadius.circular(AppRadius.lg),
                      border: Border.all(color: t.borderDefault),
                    ),
                    child: Column(children: [
                      for (var i = 0; i < items.length; i++)
                        _HistoryRow(
                            appointment: items[i],
                            clientId: c.id,
                            last: i == items.length - 1),
                    ]),
                  ),
                ]),
        ),
        const SizedBox(height: AppSpace.s5),
        TextButton.icon(
          style: TextButton.styleFrom(
            foregroundColor: t.statusError,
            minimumSize: const Size(0, AppSize.touchTargetMin),
            padding: EdgeInsets.zero,
          ),
          onPressed: onDelete,
          icon: const Icon(LucideIcons.trash2, size: AppSize.iconMd),
          label: Text(l.client_delete, style: AppTextStyles.buttonTitle()),
        ),
      ]),
    );
  }
}

class _HistoryRow extends ConsumerWidget {
  const _HistoryRow(
      {required this.appointment, required this.clientId, required this.last});

  final Appointment appointment;
  final String clientId;
  final bool last;

  /// UI-27 rule 3. The detail sheet reads its appointment from a calendar
  /// range provider, so the appointment's own day is loaded first.
  Future<void> _open(BuildContext context, WidgetRef ref) async {
    final l = AppLocalizations.of(context);
    final messenger = ScaffoldMessenger.of(context);
    final a = appointment;
    final range = DateRange(a.day, a.day);
    // The range is autoDispose: hold it from the load until the sheet closes
    // (unmounting this row closes the hold too).
    final hold = ref.listenManual(appointmentsProvider(range), (_, __) {});
    try {
      await ref.read(appointmentsProvider(range).future);
    } catch (e) {
      hold.close();
      messenger.showSnackBar(SnackBar(
          content: Text(e is ApiError ? apiErrorText(l, e.messageKey) : l.error_generic)));
      return;
    }
    if (!context.mounted) return;
    await showAppointmentDetail(context, appointment: a, range: range);
    hold.close();
    // A status change there moves the visits and total spent.
    ref.invalidate(clientHistoryProvider(clientId));
    ref.invalidate(clientProvider(clientId));
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l = AppLocalizations.of(context);
    final t = context.tokens;
    final a = appointment;
    final visual = AppointmentStatusVisual.of(context, a.status, l);
    final when =
        '${CalendarLabels(l).dayMonth(a.startBaku)}, ${formatBakuTime(a.startsAt)}';
    final what = '${a.serviceName} · ${formatMoney(a.priceAmount)}';
    return Semantics(
      button: true,
      excludeSemantics: true,
      label: '$when, $what, ${visual.label}',
      onTap: () => _open(context, ref),
      child: InkWell(
        onTap: () => _open(context, ref),
        child: Container(
          constraints: const BoxConstraints(minHeight: 56),
          padding: const EdgeInsets.symmetric(
              horizontal: AppSpace.s4, vertical: AppSpace.s3),
          decoration: BoxDecoration(
            border: last ? null : Border(bottom: BorderSide(color: t.borderDefault)),
          ),
          child: Row(children: [
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(when,
                    style: AppTextStyles.labelLg().copyWith(color: t.textPrimary)),
                Text(what,
                    style: AppTextStyles.bodySm().copyWith(color: t.textSecondary)),
              ]),
            ),
            const SizedBox(width: AppSpace.s3),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: AppSpace.s2, vertical: 2),
              decoration: BoxDecoration(
                color: visual.bg,
                borderRadius: BorderRadius.circular(999),
              ),
              child: Text(visual.label,
                  style: AppTextStyles.pillBadge().copyWith(color: visual.color)),
            ),
          ]),
        ),
      ),
    );
  }
}
