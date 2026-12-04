import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:sheasy/core/api/api_models.dart';
import 'package:sheasy/core/theme/text_styles.dart';
import 'package:sheasy/core/theme/tokens.dart';
import 'package:sheasy/features/onboarding/presentation/widgets/onboarding_shell.dart'
    show PrimaryButton;
import 'package:sheasy/features/services/domain/services_providers.dart';
import 'package:sheasy/features/services/presentation/service_edit_sheet.dart';
import 'package:sheasy/features/services/presentation/widgets/service_tile.dart';
import 'package:sheasy/l10n/app_localizations.dart';

/// M11a Settings → «Xidmətlər» (UI-23). No limit on the number (D-45).
class ServicesScreen extends ConsumerWidget {
  const ServicesScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l = AppLocalizations.of(context);
    final t = context.tokens;
    final services = ref.watch(servicesProvider);

    return Scaffold(
      backgroundColor: t.bgScreen,
      body: SafeArea(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            SizedBox(
              height: 56,
              child: Row(children: [
                const SizedBox(width: AppSpace.s2),
                IconButton(
                  tooltip: l.a11y_back,
                  icon: Icon(LucideIcons.chevronLeft, color: t.textPrimary),
                  onPressed: () => Navigator.of(context).maybePop(),
                ),
                Expanded(
                  child: Text(l.services_title,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: AppTextStyles.titleLg().copyWith(color: t.textPrimary)),
                ),
              ]),
            ),
            Expanded(
              child: SingleChildScrollView(
                padding: const EdgeInsets.fromLTRB(
                    AppSpace.screenX, AppSpace.s2, AppSpace.screenX, AppSpace.s6),
                child: services.when(
                  loading: () => const _Skeleton(),
                  error: (_, __) => _InfoCard(
                    error: true,
                    icon: LucideIcons.wifiOff,
                    title: l.error_generic,
                    actionLabel: l.retry,
                    actionIcon: LucideIcons.refreshCw,
                    onAction: () => ref.invalidate(servicesProvider),
                  ),
                  data: (items) => items.isEmpty
                      ? _InfoCard(
                          icon: LucideIcons.scissors,
                          title: l.services_empty,
                          hint: l.services_empty_hint,
                          actionLabel: l.service_first,
                          actionIcon: LucideIcons.plus,
                          primary: true,
                          onAction: () => showServiceEditSheet(context),
                        )
                      : _List(items: items),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _List extends StatelessWidget {
  const _List({required this.items});

  final List<Service> items;

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    final t = context.tokens;
    return Column(children: [
      Container(
        clipBehavior: Clip.antiAlias,
        decoration: BoxDecoration(
          color: t.bgSurface,
          borderRadius: BorderRadius.circular(AppRadius.lg),
          border: Border.all(color: t.borderDefault),
        ),
        child: Column(children: [
          for (var i = 0; i < items.length; i++)
            ServiceTile(
              service: items[i],
              last: i == items.length - 1,
              onTap: () => showServiceEditSheet(context, service: items[i]),
            ),
        ]),
      ),
      const SizedBox(height: AppSpace.s4),
      SizedBox(
        width: double.infinity,
        child: _ActionButton(
          label: l.service_add,
          icon: LucideIcons.plus,
          onPressed: () => showServiceEditSheet(context),
        ),
      ),
    ]);
  }
}

/// Card with a round icon, title, optional hint and one button: the empty
/// state and the error state (`error` → red icon, secondary «retry» button).
class _InfoCard extends StatelessWidget {
  const _InfoCard({
    required this.icon,
    required this.title,
    required this.actionLabel,
    required this.actionIcon,
    required this.onAction,
    this.hint,
    this.error = false,
    this.primary = false,
  });

  final IconData icon;
  final String title;
  final String? hint;
  final String actionLabel;
  final IconData actionIcon;
  final VoidCallback onAction;
  final bool error;
  final bool primary;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(horizontal: AppSpace.s6, vertical: 32),
      decoration: BoxDecoration(
        color: t.bgSurface,
        borderRadius: BorderRadius.circular(AppRadius.lg),
        border: Border.all(color: t.borderDefault),
      ),
      child: Column(children: [
        Container(
          width: 64,
          height: 64,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            color: error ? t.statusErrorSubtle : t.bgSurfaceRaised,
          ),
          child: Icon(icon, size: 28, color: error ? t.statusError : t.textSecondary),
        ),
        const SizedBox(height: AppSpace.s4),
        Text(title,
            textAlign: TextAlign.center,
            style: AppTextStyles.titleSm().copyWith(color: t.textPrimary)),
        if (hint != null) ...[
          const SizedBox(height: AppSpace.s2),
          Text(hint!,
              textAlign: TextAlign.center,
              style: AppTextStyles.bodySm().copyWith(color: t.textSecondary)),
        ],
        const SizedBox(height: AppSpace.s5),
        primary
            ? PrimaryButton(label: actionLabel, busy: false, onPressed: onAction)
            : _ActionButton(label: actionLabel, icon: actionIcon, onPressed: onAction),
      ]),
    );
  }
}

/// Secondary button (raised surface) with a leading icon.
class _ActionButton extends StatelessWidget {
  const _ActionButton({required this.label, required this.icon, required this.onPressed});

  final String label;
  final IconData icon;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    return FilledButton.icon(
      style: FilledButton.styleFrom(
        minimumSize: const Size.fromHeight(AppSize.buttonHeight),
        backgroundColor: t.bgSurfaceRaised,
        foregroundColor: t.textPrimary,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(AppRadius.lg)),
      ),
      onPressed: onPressed,
      icon: Icon(icon, size: AppSize.iconMd),
      label: Text(label, style: AppTextStyles.buttonTitle()),
    );
  }
}

/// 4 grey bars in a card (no pulse: nothing to turn off for reduced motion).
class _Skeleton extends StatelessWidget {
  const _Skeleton();

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    return Semantics(
      label: AppLocalizations.of(context).a11y_loading,
      child: Container(
        padding: const EdgeInsets.all(AppSpace.s4),
        decoration: BoxDecoration(
          color: t.bgSurface,
          borderRadius: BorderRadius.circular(AppRadius.lg),
          border: Border.all(color: t.borderDefault),
        ),
        child: Column(children: [
          for (var i = 0; i < 4; i++)
            Container(
              height: 20,
              margin: const EdgeInsets.symmetric(vertical: AppSpace.s3),
              decoration: BoxDecoration(
                color: t.bgSurfaceRaised,
                borderRadius: BorderRadius.circular(8),
              ),
            ),
        ]),
      ),
    );
  }
}
