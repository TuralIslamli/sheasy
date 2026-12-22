import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:sheasy/core/api/api_error.dart';
import 'package:sheasy/core/providers/api_providers.dart';
import 'package:sheasy/core/providers/locale_provider.dart';
import 'package:sheasy/core/providers/theme_provider.dart';
import 'package:sheasy/core/theme/text_styles.dart';
import 'package:sheasy/core/theme/tokens.dart';
import 'package:sheasy/features/legal/domain/legal_document.dart';
import 'package:sheasy/features/legal/presentation/legal_document_screen.dart';
import 'package:sheasy/features/onboarding/presentation/sector_step.dart';
import 'package:sheasy/features/online_booking/presentation/online_booking_screen.dart';
import 'package:sheasy/features/profile/presentation/profile_edit_screen.dart';
import 'package:sheasy/features/schedule/presentation/schedule_screen.dart';
import 'package:sheasy/features/services/presentation/services_screen.dart';
import 'package:sheasy/features/settings/domain/account_providers.dart';
import 'package:sheasy/features/settings/presentation/account_email_screen.dart';
import 'package:sheasy/features/settings/presentation/delete_account_screen.dart';
import 'package:sheasy/features/settings/presentation/session_exit.dart';
import 'package:sheasy/l10n/app_localizations.dart';

/// Language names are shown in their own language everywhere.
const _languages = [
  ('az', 'Azərbaycanca'),
  ('ru', 'Русский'),
  ('en', 'English'),
];

/// Fifth tab «Ayarlar» (UI-30): profile card, Biznes, Tətbiq, Hüquqi, Hesab.
class SettingsScreen extends ConsumerWidget {
  const SettingsScreen({super.key});

  void _open(BuildContext context, Widget screen) => Navigator.of(context)
      .push(MaterialPageRoute<void>(builder: (_) => screen));

  Future<void> _pickLanguage(BuildContext context, WidgetRef ref) async {
    final picked = await showModalBottomSheet<String>(
      context: context,
      backgroundColor: context.tokens.bgSurface,
      shape: const RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(top: Radius.circular(24))),
      builder: (_) => SafeArea(
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          const SizedBox(height: AppSpace.s2),
          for (final (code, name) in _languages)
            ListTile(
              minTileHeight: 56,
              title: Text(name),
              trailing: ref.read(localeProvider).languageCode == code
                  ? const Icon(LucideIcons.check)
                  : null,
              onTap: () => Navigator.of(context).pop(code),
            ),
        ]),
      ),
    );
    if (picked == null) return;
    // Rule 1: the UI changes at once; the server copy (push and email
    // language) is best effort.
    ref.read(localeProvider.notifier).setLocale(Locale(picked));
    try {
      await ref.read(accountRepositoryProvider).setLocale(picked);
    } on ApiError catch (_) {}
  }

  Future<void> _logout(BuildContext context, {bool all = false}) async {
    final done = await showDialog<bool>(
        context: context, builder: (_) => _LogoutDialog(all: all));
    // The dialog has already wiped the session.
    if (done == true && context.mounted) {
      openSignIn(context,
          message: all ? AppLocalizations.of(context).logout_all_done : null);
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l = AppLocalizations.of(context);
    final t = context.tokens;
    final me = ref.watch(currentMeProvider);
    final locale = ref.watch(localeProvider).languageCode;
    final dark = ref.watch(isDarkModeProvider);
    final profile = me?.profile;

    return ColoredBox(
      color: t.bgScreen,
      child: ListView(
      padding: EdgeInsets.fromLTRB(AppSpace.s4, AppSpace.s6, AppSpace.s4,
          88 + MediaQuery.of(context).padding.bottom),
      children: [
        Padding(
          padding: const EdgeInsets.only(bottom: AppSpace.s4),
          child: Text(l.nav_settings,
              style: AppTextStyles.titleXl().copyWith(color: t.textPrimary)),
        ),
        if (me != null)
          _Row(
            icon: LucideIcons.pencil,
            label: profile!.displayName ?? me.email,
            sub: [
              for (final c in profile.sectors) sectorLabel(l, c),
              if (profile.contactPhone != null) profile.contactPhone!,
            ].join(' · '),
            onTap: () => _open(context, const ProfileEditScreen()),
          ),
        _Group(l.settings_business),
        _Row(
            icon: LucideIcons.scissors,
            label: l.services_title,
            onTap: () => _open(context, const ServicesScreen())),
        _Row(
            icon: LucideIcons.clock,
            label: l.schedule_title,
            onTap: () => _open(context, const ScheduleScreen())),
        _Row(
            icon: LucideIcons.link,
            label: l.ob_title,
            onTap: () => _open(context, const OnlineBookingScreen())),
        _Group(l.settings_app),
        _Row(
            icon: LucideIcons.globe,
            label: l.settings_language,
            value: _languages.firstWhere((x) => x.$1 == locale).$2,
            onTap: () => _pickLanguage(context, ref)),
        _Row(
            icon: dark ? LucideIcons.moon : LucideIcons.sun,
            label: l.settings_theme,
            value: dark ? l.settings_theme_dark : l.settings_theme_light,
            onTap: () => ref.read(isDarkModeProvider.notifier).toggle()),
        _Group(l.settings_legal),
        _Row(
            icon: LucideIcons.info,
            label: l.legal_terms,
            onTap: () => LegalDocumentScreen.open(context, LegalDoc.terms)),
        _Row(
            icon: LucideIcons.lock,
            label: l.legal_privacy,
            onTap: () => LegalDocumentScreen.open(context, LegalDoc.privacy)),
        _Group(l.settings_account),
        _Row(
            icon: LucideIcons.mail,
            label: l.settings_email,
            value: me?.email,
            onTap: () => _open(context, const AccountEmailScreen())),
        _Row(
            icon: LucideIcons.logOut,
            label: l.settings_logout,
            onTap: () => _logout(context)),
        _Row(
            icon: LucideIcons.monitorSmartphone,
            label: l.logout_all,
            onTap: () => _logout(context, all: true)),
        _Row(
            icon: LucideIcons.trash2,
            label: l.delete_account,
            color: t.statusError,
            onTap: () => _open(context, const DeleteAccountScreen())),
      ],
      ),
    );
  }
}

class _Group extends StatelessWidget {
  const _Group(this.text);

  final String text;

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.fromLTRB(
            AppSpace.s1, AppSpace.s5, AppSpace.s1, AppSpace.s2),
        child: Text(upperFor(context, text),
            style: AppTextStyles.labelSm()
                .copyWith(color: context.tokens.textSecondary)),
      );
}

class _Row extends StatelessWidget {
  const _Row({
    required this.icon,
    required this.label,
    required this.onTap,
    this.sub,
    this.value,
    this.color,
  });

  final IconData icon;
  final String label;
  final String? sub;
  final String? value;
  final Color? color;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    return Padding(
      padding: const EdgeInsets.only(bottom: AppSpace.s2),
      child: Material(
        color: t.bgSurface,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(AppRadius.lg),
          side: BorderSide(color: t.borderDefault),
        ),
        child: InkWell(
          borderRadius: BorderRadius.circular(AppRadius.lg),
          onTap: onTap,
          child: ConstrainedBox(
            constraints: const BoxConstraints(minHeight: 56),
            child: Padding(
              padding: const EdgeInsets.symmetric(
                  horizontal: AppSpace.s4, vertical: AppSpace.s2),
              child: Row(children: [
                Icon(icon, size: AppSize.iconMd, color: color ?? t.textSecondary),
                const SizedBox(width: AppSpace.s3),
                Expanded(
                  child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(label,
                            style: AppTextStyles.labelLg()
                                .copyWith(color: color ?? t.textPrimary)),
                        if (sub != null && sub!.isNotEmpty)
                          Text(sub!,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: AppTextStyles.labelSm()
                                  .copyWith(color: t.textSecondary)),
                      ]),
                ),
                if (value != null)
                  Expanded(
                    child: Text(value!,
                        textAlign: TextAlign.end,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: AppTextStyles.bodySm()
                            .copyWith(color: t.textSecondary)),
                  ),
                const SizedBox(width: AppSpace.s2),
                Icon(LucideIcons.chevronRight,
                    size: AppSize.iconMd, color: t.textSecondary),
              ]),
            ),
          ),
        ),
      ),
    );
  }
}

/// How long «Çıxış» waits for the server before it leaves without it.
const _logoutLimit = Duration(seconds: 4);

/// «Çıxış» and «Bütün cihazlardan çıx» ([all]): confirm, wait with a spinner,
/// wipe the local session. Pops true when the session is wiped.
class _LogoutDialog extends ConsumerStatefulWidget {
  const _LogoutDialog({required this.all});

  final bool all;

  @override
  ConsumerState<_LogoutDialog> createState() => _LogoutDialogState();
}

class _LogoutDialogState extends ConsumerState<_LogoutDialog> {
  bool _busy = false;
  String? _error;

  Future<void> _run() async {
    final l = AppLocalizations.of(context);
    setState(() {
      _busy = true;
      _error = null;
    });
    final session = ref.read(sessionProvider.notifier);
    final store = ref.read(sessionStoreProvider);
    final account = ref.read(accountRepositoryProvider);
    try {
      if (widget.all) {
        // On failure nothing is wiped: the other phones are still signed in
        // (UI-30 rule 3c).
        await account.logoutAll();
      } else {
        // Works offline: the server revoke is best effort, the wipe is not.
        final refresh = await store.refreshToken();
        if (refresh != null) {
          try {
            await account
                .logout(refresh, await store.deviceId())
                .timeout(_logoutLimit);
          } on ApiError catch (_) {
          } on TimeoutException catch (_) {}
        }
      }
      await session.signOutLocally();
      if (mounted) Navigator.of(context).pop(true);
    } catch (e) {
      // Not an ApiError: the phone could not wipe; the button tries again.
      if (!mounted) return;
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
    return _DialogShell(
      title: widget.all ? l.logout_all_confirm : l.logout_confirm,
      body: widget.all ? l.logout_all_body : l.logout_body,
      confirm: widget.all ? l.logout_all : l.settings_logout,
      busy: _busy,
      error: _error,
      onConfirm: _run,
    );
  }
}

class _DialogShell extends StatelessWidget {
  const _DialogShell({
    required this.title,
    required this.body,
    required this.confirm,
    required this.busy,
    required this.onConfirm,
    this.error,
  });

  final String title;
  final String body;
  final String confirm;
  final bool busy;
  final String? error;
  final VoidCallback onConfirm;

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    final t = context.tokens;
    // Closing it while it works would wipe the session with no way to Sign-in.
    return PopScope(
      canPop: !busy,
      child: _dialog(context, l, t),
    );
  }

  Widget _dialog(BuildContext context, AppLocalizations l, AppTokens t) {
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
          Text(title,
              textAlign: TextAlign.center,
              style: AppTextStyles.titleSm().copyWith(color: t.textPrimary)),
          const SizedBox(height: AppSpace.s2),
          Text(body,
              textAlign: TextAlign.center,
              style: AppTextStyles.bodySm().copyWith(color: t.textSecondary)),
          if (error != null) ...[
            const SizedBox(height: AppSpace.s3),
            Semantics(
              liveRegion: true,
              child: Text(error!,
                  textAlign: TextAlign.center,
                  style: AppTextStyles.labelSm().copyWith(color: t.statusError)),
            ),
          ],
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
              onPressed: busy ? null : onConfirm,
              child: busy
                  ? const SizedBox.square(
                      dimension: 22,
                      child: CircularProgressIndicator(strokeWidth: 2.5))
                  : Text(confirm, style: AppTextStyles.buttonTitle()),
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
              onPressed: busy ? null : () => Navigator.of(context).pop(false),
              child: Text(l.back, style: AppTextStyles.buttonTitle()),
            ),
          ),
        ]),
      ),
    );
  }
}
