import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:permission_handler/permission_handler.dart';
import 'package:share_plus/share_plus.dart';
import 'package:sheasy/core/api/api_error.dart';
import 'package:sheasy/core/providers/api_providers.dart';
import 'package:sheasy/core/theme/text_styles.dart';
import 'package:sheasy/core/theme/tokens.dart';
import 'package:sheasy/core/widgets/message.dart';
import 'package:sheasy/features/clients/domain/client_format.dart';
import 'package:sheasy/features/online_booking/domain/online_booking_providers.dart';
import 'package:sheasy/features/online_booking/presentation/widgets/buffer_picker.dart';
import 'package:sheasy/features/online_booking/presentation/widgets/readiness_checklist.dart';
import 'package:sheasy/features/online_booking/presentation/widgets/share_link_card.dart';
import 'package:sheasy/features/online_booking/presentation/widgets/slug_edit_sheet.dart';
import 'package:sheasy/features/profile/presentation/profile_edit_screen.dart';
import 'package:sheasy/features/schedule/presentation/schedule_screen.dart';
import 'package:sheasy/features/services/domain/services_providers.dart';
import 'package:sheasy/features/services/presentation/services_screen.dart';
import 'package:sheasy/l10n/app_localizations.dart';

/// Entry point: Settings → «Online qeyd» (UI-28).
class OnlineBookingScreen extends ConsumerStatefulWidget {
  const OnlineBookingScreen({super.key});

  @override
  ConsumerState<OnlineBookingScreen> createState() =>
      _OnlineBookingScreenState();
}

class _OnlineBookingScreenState extends ConsumerState<OnlineBookingScreen> {
  @override
  void initState() {
    super.initState();
    // The profile outlives the screen: the last load may have failed after it
    // was left (TECH-130). A provider cannot change during a build.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _reloadFailed();
    });
  }

  void _reloadFailed() {
    final s = ref.read(profileNotifierProvider);
    if (s.errorCode != null && !s.isLoading) {
      ref.read(profileNotifierProvider.notifier).refresh();
    }
  }

  @override
  Widget build(BuildContext context) {
    final state = ref.watch(profileNotifierProvider);
    onBackOnline(ref, _reloadFailed);

    return Scaffold(
      backgroundColor: context.tokens.bgScreen,
      appBar: AppBar(
        backgroundColor: context.tokens.bgScreen,
        elevation: 0,
        title: Text(
          AppLocalizations.of(context).ob_title,
          style: AppTextStyles.titleSm()
              .copyWith(color: context.tokens.textPrimary),
        ),
        leading: BackButton(color: context.tokens.textPrimary),
      ),
      body: state.isLoading && state.me == null
          ? const _Skeleton()
          : state.me == null
              ? _ErrorState(
                  errorCode: state.errorCode,
                  // Two taps in one frame: one request.
                  onRetry: () {
                    if (ref.read(profileNotifierProvider).isLoading) return;
                    ref.read(profileNotifierProvider.notifier).refresh();
                  },
                )
              : _SlowRequest(
                  busy: ref.read(profileNotifierProvider.notifier).busy,
                  builder: (slow) => _Body(state: state, slow: slow),
                ),
    );
  }
}

/// Tells [builder] once [busy] has lasted 300 ms: a fast answer changes
/// nothing on the screen.
class _SlowRequest extends StatefulWidget {
  const _SlowRequest({required this.busy, required this.builder});

  final bool busy;
  final Widget Function(bool slow) builder;

  @override
  State<_SlowRequest> createState() => _SlowRequestState();
}

class _SlowRequestState extends State<_SlowRequest> {
  Timer? _timer;
  bool _slow = false;

  @override
  void initState() {
    super.initState();
    _update();
  }

  @override
  void didUpdateWidget(_SlowRequest old) {
    super.didUpdateWidget(old);
    if (old.busy != widget.busy) _update();
  }

  void _update() {
    _timer?.cancel();
    _slow = false;
    if (widget.busy) {
      _timer = Timer(const Duration(milliseconds: 300),
          () => setState(() => _slow = true));
    }
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => widget.builder(_slow);
}

// ---------------------------------------------------------------------------
// Body
// ---------------------------------------------------------------------------

class _Body extends ConsumerWidget {
  const _Body({required this.state, required this.slow});

  final ProfileState state;

  /// A profile request has been running for a while (TECH-102 rule 8).
  final bool slow;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final me = state.me!;
    final l10n = AppLocalizations.of(context);
    final notifier = ref.read(profileNotifierProvider.notifier);
    final profile = me.profile;
    // TECH-102: the switch is its own thing, not a step (`ready` mixes them).
    final missing = [
      for (final key in me.bookingReadiness.missing)
        if (key != 'booking_disabled') key
    ];
    final enabled = profile.bookingEnabled;
    Widget fade(Widget child) => AnimatedOpacity(
          opacity: slow ? 0.5 : 1,
          duration: const Duration(milliseconds: 150),
          child: child,
        );
    final switchRow = fade(_SwitchRow(
      label: l10n.ob_booking_enabled,
      caption: missing.isEmpty
          ? (enabled ? null : l10n.ob_booking_off_sub)
          : (enabled
              ? l10n.ob_booking_wait_sub
              : l10n.ob_booking_off_missing_sub),
      value: enabled,
      onChanged:
          slow ? null : (v) => _save(context, ref, bookingEnabled: v),
    ));

    return RefreshIndicator(
      onRefresh: () => notifier.refresh(),
      child: ListView(
        padding: const EdgeInsets.fromLTRB(20, 8, 20, 112),
        children: [
          // Push notifications warning
          if (!_pushEnabled()) ...[
            _PushWarningBanner(onOpenSettings: () => openAppSettings()),
            const SizedBox(height: AppSpace.s5),
          ],

          if (missing.isEmpty) ...[
            // --- NO STEPS LEFT ---
            ShareLinkCard(
              publicUrl: profile.publicUrl,
              onCopy: () => _copyLink(context, profile.publicUrl, l10n),
              onShare: () => _shareLink(context, profile.publicUrl, l10n),
              onEdit: () async {
                final changed = await showSlugEditSheet(
                  context,
                  currentSlug: profile.slug,
                );
                if (changed) {
                  await notifier.refresh();
                }
              },
            ),
            const SizedBox(height: AppSpace.s3),

            // Phone shown to client
            _InfoRow(
              label: l10n.ob_phone_shown,
              value: profile.contactPhone != null
                  ? formatClientPhone(profile.contactPhone!)
                  : '—',
              onTap: () =>
                  _navigateToProfileEdit(context, ref, focusPhone: true),
            ),
            const SizedBox(height: AppSpace.s5),

            // Booking enabled switch
            switchRow,
            const SizedBox(height: AppSpace.s5),

            // Buffer picker
            fade(BufferPicker(
              value: profile.bufferMinutes,
              enabled: !slow,
              onChanged: (v) => _save(context, ref, bufferMinutes: v),
            )),
            const SizedBox(height: AppSpace.s5),

            // Working hours shortcut
            _NavRow(
              label: l10n.ob_schedule_row,
              onTap: () => _navigateToSchedule(context),
            ),
          ] else ...[
            // --- STEPS LEFT ---
            ReadinessChecklist(
              // Only asked for when «services» is missing; unknown = false.
              servicesHidden: missing.contains('services') &&
                      (ref.watch(servicesProvider).valueOrNull ?? const [])
                          .any((s) => s.isActive),
              missing: missing,
              onItem: (key) => _handleChecklistItem(context, ref, key),
            ),
            const SizedBox(height: AppSpace.s5),
            switchRow,
          ],
        ],
      ),
    );
  }

  Future<void> _save(BuildContext context, WidgetRef ref,
      {bool? bookingEnabled, int? bufferMinutes}) async {
    final l = AppLocalizations.of(context);
    final messenger = ScaffoldMessenger.of(context);
    try {
      await ref.read(profileNotifierProvider.notifier).updateBookingSettings(
          bookingEnabled: bookingEnabled, bufferMinutes: bufferMinutes);
    } catch (e) {
      showMessage(messenger,
          e is ApiError ? apiErrorText(l, e.messageKey) : l.error_generic);
    }
  }

  // TODO(UI-29): replace with real permission check (permission_handler).
  // Returns true so the warning banner stays hidden until UI-29 lands.
  bool _pushEnabled() => true;

  void _copyLink(
      BuildContext context, String url, AppLocalizations l10n) async {
    await Clipboard.setData(ClipboardData(text: url));
    if (context.mounted) {
      showMessage(ScaffoldMessenger.of(context), l10n.ob_copied,
          duration: const Duration(seconds: 2));
    }
  }

  void _shareLink(BuildContext context, String url, AppLocalizations l10n) {
    // Opens the native share sheet with the localized text + publicUrl.
    Share.share(l10n.ob_share_text(url));
  }

  Future<void> _navigateToProfileEdit(BuildContext context, WidgetRef ref,
      {bool focusPhone = false}) async {
    await Navigator.of(context).push(
      MaterialPageRoute<void>(
          builder: (_) => ProfileEditScreen(focusPhone: focusPhone)),
    );
    // Re-read readiness after editing so the checklist / ready state updates.
    await ref.read(profileNotifierProvider.notifier).refresh();
  }

  void _navigateToSchedule(BuildContext context) {
    Navigator.of(context).push(
        MaterialPageRoute<void>(builder: (_) => const ScheduleScreen()));
  }

  void _handleChecklistItem(
      BuildContext context, WidgetRef ref, String key) {
    switch (key) {
      case 'display_name':
        _navigateToProfileEdit(context, ref);
      case 'contact_phone':
        _navigateToProfileEdit(context, ref, focusPhone: true);
      case 'services':
        Navigator.of(context)
            .push(MaterialPageRoute<void>(
                builder: (_) => const ServicesScreen()))
            .then((_) =>
                ref.read(profileNotifierProvider.notifier).refresh());
      case 'working_hours':
        _navigateToSchedule(context);
    }
  }
}

// ---------------------------------------------------------------------------
// Sub-widgets
// ---------------------------------------------------------------------------

class _SwitchRow extends StatelessWidget {
  const _SwitchRow({
    required this.label,
    required this.value,
    required this.onChanged,
    this.caption,
  });

  final String label;
  final String? caption;
  final bool value;
  final ValueChanged<bool>? onChanged;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    final onChanged = this.onChanged;
    // One node for a screen reader; the whole row is the tap target.
    return MergeSemantics(
      child: InkWell(
        onTap: onChanged == null ? null : () => onChanged(!value),
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: 56),
          child: Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      label,
                      style: AppTextStyles.labelLg()
                          .copyWith(color: t.textPrimary),
                    ),
                    if (caption case final caption?) ...[
                      const SizedBox(height: AppSpace.s1),
                      Text(
                        caption,
                        style: AppTextStyles.labelSm()
                            .copyWith(color: t.textSecondary),
                      ),
                    ],
                  ],
                ),
              ),
              const SizedBox(width: AppSpace.s3),
              ExcludeFocus(
                child: Switch(value: value, onChanged: onChanged),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _InfoRow extends StatelessWidget {
  const _InfoRow({
    required this.label,
    required this.value,
    this.onTap,
  });

  final String label;
  final String value;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: AppSpace.s2),
        child: Row(
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    label,
                    style: AppTextStyles.bodySm()
                        .copyWith(color: t.textSecondary),
                  ),
                  Text(
                    value,
                    style: AppTextStyles.labelLg()
                        .copyWith(color: t.textPrimary),
                  ),
                ],
              ),
            ),
            if (onTap != null)
              Icon(LucideIcons.chevronRight,
                  size: AppSize.iconMd, color: t.textSecondary),
          ],
        ),
      ),
    );
  }
}

class _NavRow extends StatelessWidget {
  const _NavRow({required this.label, required this.onTap});

  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    return Material(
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
            padding: const EdgeInsets.symmetric(horizontal: AppSpace.s4),
            child: Row(
              children: [
                Expanded(
                  child: Text(
                    label,
                    style: AppTextStyles.labelLg()
                        .copyWith(color: t.textPrimary),
                  ),
                ),
                Icon(LucideIcons.chevronRight,
                    size: AppSize.iconMd, color: t.textSecondary),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _PushWarningBanner extends StatelessWidget {
  const _PushWarningBanner({required this.onOpenSettings});

  final VoidCallback onOpenSettings;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    final l10n = AppLocalizations.of(context);
    return Container(
      padding: const EdgeInsets.all(AppSpace.s3),
      decoration: BoxDecoration(
        color: t.statusWarningSubtle,
        borderRadius: BorderRadius.circular(AppRadius.md),
        border: Border.all(color: t.statusWarning.withValues(alpha: 0.4)),
      ),
      child: Row(
        children: [
          Icon(LucideIcons.bellOff, size: AppSize.iconMd, color: t.statusWarning),
          const SizedBox(width: AppSpace.s3),
          Expanded(
            child: Text(
              l10n.ob_push_disabled,
              style: AppTextStyles.bodySm().copyWith(color: t.textPrimary),
            ),
          ),
          const SizedBox(width: AppSpace.s2),
          GestureDetector(
            onTap: onOpenSettings,
            child: Text(
              l10n.ob_open_settings,
              style: AppTextStyles.labelSm().copyWith(color: t.textAccent),
            ),
          ),
        ],
      ),
    );
  }
}

// ---------------------------------------------------------------------------
// Loading / error states
// ---------------------------------------------------------------------------

class _Skeleton extends StatelessWidget {
  const _Skeleton();

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    Widget block(double h) => Container(
          height: h,
          margin: const EdgeInsets.only(bottom: 12),
          decoration: BoxDecoration(
            color: t.bgSurface,
            borderRadius: BorderRadius.circular(AppRadius.lg),
          ),
        );
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 8, 20, 0),
      child: Column(
          children: [block(80), block(56), block(96), block(56)]),
    );
  }
}

class _ErrorState extends StatelessWidget {
  const _ErrorState({this.errorCode, required this.onRetry});

  final String? errorCode;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    final l10n = AppLocalizations.of(context);
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(32),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              errorCode == ApiError.network
                  ? l10n.err_network
                  : l10n.cal_error_title,
              style: AppTextStyles.titleSm().copyWith(color: t.textPrimary),
            ),
            const SizedBox(height: 8),
            TextButton(
              onPressed: onRetry,
              child: Text(l10n.retry),
            ),
          ],
        ),
      ),
    );
  }
}
