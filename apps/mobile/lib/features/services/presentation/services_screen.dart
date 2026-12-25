import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:sheasy/core/api/api_error.dart';
import 'package:sheasy/core/api/api_models.dart';
import 'package:sheasy/core/providers/api_providers.dart';
import 'package:sheasy/core/theme/text_styles.dart';
import 'package:sheasy/core/theme/tokens.dart';
import 'package:sheasy/core/widgets/primary_button.dart';
import 'package:sheasy/core/widgets/state_message.dart';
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
    onBackOnline(ref, () {
      if (ref.read(servicesProvider).hasError) ref.invalidate(servicesProvider);
    });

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
                  skipLoadingOnRefresh: !services.hasError,
                  loading: () => const _Skeleton(),
                  error: (e, _) => StateMessage(
                    error: true,
                    icon: LucideIcons.wifiOff,
                    title: e is! ApiError
                        ? l.error_generic
                        : e.isOffline
                            ? l.err_network
                            : apiErrorText(l, e.messageKey),
                    action: SecondaryButton(
                      label: l.retry,
                      icon: LucideIcons.refreshCw,
                      onPressed: () => ref.invalidate(servicesProvider),
                    ),
                  ),
                  data: (items) => items.isEmpty
                      ? StateMessage(
                          icon: LucideIcons.scissors,
                          title: l.services_empty,
                          hint: l.services_empty_hint,
                          action: PrimaryButton(
                            label: l.service_first,
                            busy: false,
                            onPressed: () => showServiceEditSheet(context),
                          ),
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
        child: SecondaryButton(
          label: l.service_add,
          icon: LucideIcons.plus,
          onPressed: () => showServiceEditSheet(context),
        ),
      ),
    ]);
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
