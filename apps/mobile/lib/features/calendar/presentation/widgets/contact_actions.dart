import 'package:clock/clock.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:sheasy/core/providers/api_providers.dart';
import 'package:sheasy/core/providers/launcher_provider.dart';
import 'package:sheasy/core/theme/text_styles.dart';
import 'package:sheasy/core/theme/tokens.dart';
import 'package:sheasy/core/widgets/message.dart';
import 'package:sheasy/features/calendar/domain/appointment.dart';
import 'package:sheasy/features/calendar/domain/contact_links.dart';
import 'package:sheasy/features/calendar/domain/new_bookings.dart';
import 'package:sheasy/l10n/app_localizations.dart';
import 'package:url_launcher/url_launcher.dart';

/// Where the buttons live: round icon buttons on a card, or a half-width
/// labelled pair in the detail sheet (UI-32, D-60).
enum ContactActionsLayout { icons, row }

/// «Zəng et» (`tel:`) and «Mesaj» (WhatsApp, reminder text for `scheduled`).
/// Renders nothing when the client has no phone (rule 1).
class ContactActions extends ConsumerWidget {
  final Appointment appointment;
  final ContactActionsLayout layout;

  /// Set by a bottom sheet: it shows the failure itself, because the SnackBar
  /// is drawn under it (ACC-D1).
  final ValueChanged<bool>? onResult;

  const ContactActions({
    super.key,
    required this.appointment,
    this.layout = ContactActionsLayout.icons,
    this.onResult,
  });

  Future<void> _run(BuildContext context, Future<bool> Function() open) async {
    final messenger = ScaffoldMessenger.of(context);
    final failed = AppLocalizations.of(context).error_generic;
    var ok = false;
    try {
      ok = await open();
    } catch (_) {}
    if (onResult != null) return onResult!(ok);
    if (!ok) showMessage(messenger, failed);
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final phone = appointment.clientPhone;
    final name = appointment.clientName;
    if (phone == null || phone.isEmpty || name == null) {
      return const SizedBox.shrink();
    }
    final l = AppLocalizations.of(context);
    final locale = Localizations.localeOf(context).languageCode;
    // Watched so the name is loaded by tap time; select: a card rebuilds only
    // when the name changes, not on every /me reload.
    final master = ref.watch(
        currentMeProvider.select((me) => me?.profile.displayName));

    // The press counts, whether or not the other app opens (BOOK-04 rule 2).
    void seen() => ref.read(seenBookingsProvider.notifier).mark(appointment);
    void call() => _run(context, () {
          seen();
          return ref.read(telLauncherProvider)(Uri(scheme: 'tel', path: phone));
        });
    void message() => _run(context, () {
          seen();
          // At tap time: once started, a reminder is out of date (TECH-135).
          final text = appointment.status != AppointmentStatus.scheduled
              ? null
              : appointment.hasStarted(clock.now())
                  ? ReminderText.greeting(locale, name)
                  : ReminderText.build(
                      locale: locale,
                      clientName: name,
                      serviceName: appointment.serviceName,
                      startsAt: appointment.startsAt,
                      masterName: master,
                    );
          return ref.read(externalLauncherProvider)(
              WhatsAppLink.build(phone, text), LaunchMode.externalApplication);
        });

    final items = [
      (
        key: const ValueKey('contact_call'),
        label: l.appt_call,
        icon: LucideIcons.phone,
        onTap: call
      ),
      (
        key: const ValueKey('contact_message'),
        label: l.appt_message,
        icon: LucideIcons.messageCircle,
        onTap: message
      ),
    ];
    return layout == ContactActionsLayout.icons
        ? Row(mainAxisSize: MainAxisSize.min, children: [
            for (final (i, it) in items.indexed) ...[
              if (i > 0) const SizedBox(width: AppSpace.s2),
              _IconAction(
                  key: it.key,
                  label: it.label,
                  client: name,
                  icon: it.icon,
                  onTap: it.onTap),
            ],
          ])
        : Row(children: [
            for (final (i, it) in items.indexed) ...[
              if (i > 0) const SizedBox(width: AppSpace.s2),
              Expanded(
                child: _RowAction(
                    key: it.key,
                    label: it.label,
                    client: name,
                    icon: it.icon,
                    onTap: it.onTap),
              ),
            ],
          ]);
  }
}

class _IconAction extends StatelessWidget {
  final String label;
  final String client;
  final IconData icon;
  final VoidCallback onTap;

  const _IconAction({
    super.key,
    required this.label,
    required this.client,
    required this.icon,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    return Tooltip(
      message: label,
      child: Semantics(
        button: true,
        label: '$label: $client',
        excludeSemantics: true,
        child: IconButton(
          onPressed: onTap,
          icon: Icon(icon, size: AppSize.iconMd),
          style: IconButton.styleFrom(
            fixedSize: const Size.square(AppSize.touchTargetMin),
            minimumSize: const Size.square(AppSize.touchTargetMin),
            padding: EdgeInsets.zero,
            tapTargetSize: MaterialTapTargetSize.shrinkWrap,
            backgroundColor: t.bgSurfaceRaised,
            foregroundColor: t.textAccent,
            overlayColor: t.textAccent,
          ),
        ),
      ),
    );
  }
}

class _RowAction extends StatelessWidget {
  final String label;
  final String client;
  final IconData icon;
  final VoidCallback onTap;

  const _RowAction({
    super.key,
    required this.label,
    required this.client,
    required this.icon,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    return Semantics(
      button: true,
      label: '$label: $client',
      excludeSemantics: true,
      child: TextButton.icon(
        onPressed: onTap,
        icon: Icon(icon, size: AppSize.iconMd),
        label: Text(label, style: AppTextStyles.labelLg()),
        style: TextButton.styleFrom(
          minimumSize: const Size.fromHeight(AppSize.touchTargetMin),
          backgroundColor: t.bgSurfaceRaised,
          foregroundColor: t.textPrimary,
          shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(AppRadius.md)),
        ),
      ),
    );
  }
}
