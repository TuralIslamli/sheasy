import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:sheasy/core/navigation/main_shell.dart';
import 'package:sheasy/core/theme/text_styles.dart';
import 'package:sheasy/core/theme/tokens.dart';
import 'package:sheasy/features/clients/domain/clients_providers.dart';
import 'package:sheasy/features/clients/presentation/client_detail_screen.dart';
import 'package:sheasy/features/clients/presentation/widgets/client_list_item.dart';
import 'package:sheasy/l10n/app_localizations.dart';

/// Index of this screen in [MainShell.tabs]: reloaded each time it opens.
const clientsTabIndex = 2;

/// M9 «Müştərilər» tab: search, infinite list (20 per page).
class ClientsScreen extends ConsumerStatefulWidget {
  const ClientsScreen({super.key});

  @override
  ConsumerState<ClientsScreen> createState() => _ClientsScreenState();
}

class _ClientsScreenState extends ConsumerState<ClientsScreen> {
  final _search = TextEditingController();
  final _scroll = ScrollController();
  Timer? _debounce;

  @override
  void initState() {
    super.initState();
    _scroll.addListener(() {
      if (_scroll.hasClients && _scroll.position.extentAfter < 400) {
        ref.read(clientsListProvider.notifier).loadMore();
      }
    });
  }

  @override
  void dispose() {
    _debounce?.cancel();
    _search.dispose();
    _scroll.dispose();
    super.dispose();
  }

  void _onChanged(String text) {
    setState(() {});
    _debounce?.cancel();
    _debounce = Timer(const Duration(milliseconds: 300), () {
      ref.read(clientsQueryProvider.notifier).state = text.trim();
    });
  }

  void _clear() {
    _search.clear();
    _onChanged('');
  }

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    final t = context.tokens;
    final list = ref.watch(clientsListProvider);
    final query = ref.watch(clientsQueryProvider);

    // AC: the first page loads whenever the tab opens.
    ref.listen<int>(mainTabIndexProvider, (prev, next) {
      if (next == clientsTabIndex && prev != clientsTabIndex) {
        ref.invalidate(clientsListProvider);
      }
    });

    final data = list.valueOrNull;
    final noClientsAtAll = data != null && data.items.isEmpty && query.isEmpty;
    final bottom = MediaQuery.of(context).padding.bottom;

    return Container(
      color: t.bgScreen,
      child: CustomScrollView(
        controller: _scroll,
        slivers: [
          SliverPadding(
            padding: const EdgeInsets.fromLTRB(
                AppSpace.screenX, AppSpace.s4, AppSpace.screenX, 0),
            sliver: SliverToBoxAdapter(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(l.clients_title,
                    style: AppTextStyles.titleXl().copyWith(color: t.textPrimary)),
                if (!noClientsAtAll) ...[
                  const SizedBox(height: AppSpace.s4),
                  _SearchField(
                      controller: _search, onChanged: _onChanged, onClear: _clear),
                ],
                const SizedBox(height: AppSpace.s3),
              ]),
            ),
          ),
          SliverPadding(
            padding: EdgeInsets.fromLTRB(
                AppSpace.screenX, 0, AppSpace.screenX, 88 + bottom),
            sliver: SliverToBoxAdapter(
              child: list.when(
                skipLoadingOnReload: true,
                loading: () => const _Skeleton(rows: 5),
                error: (_, __) => _Message(
                  icon: LucideIcons.wifiOff,
                  error: true,
                  title: l.error_generic,
                  action: _RetryButton(
                      label: l.retry,
                      onPressed: () => ref.invalidate(clientsListProvider)),
                ),
                data: (d) {
                  if (d.items.isEmpty) {
                    return query.isEmpty
                        ? _Message(
                            icon: LucideIcons.users,
                            title: l.clients_empty_title,
                            hint: l.clients_empty)
                        : _Message(icon: LucideIcons.search, title: l.search_empty);
                  }
                  return Column(children: [
                    Container(
                      clipBehavior: Clip.antiAlias,
                      decoration: BoxDecoration(
                        color: t.bgSurface,
                        borderRadius: BorderRadius.circular(AppRadius.lg),
                        border: Border.all(color: t.borderDefault),
                      ),
                      child: Column(children: [
                        for (var i = 0; i < d.items.length; i++)
                          ClientListItem(
                            client: d.items[i],
                            last: i == d.items.length - 1 && !d.loadingMore,
                            onTap: () => Navigator.of(context).push(
                                MaterialPageRoute<void>(
                                    builder: (_) =>
                                        ClientDetailScreen(clientId: d.items[i].id))),
                          ),
                        if (d.loadingMore) const _SkeletonRow(last: true),
                      ]),
                    ),
                  ]);
                },
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _SearchField extends StatelessWidget {
  const _SearchField(
      {required this.controller, required this.onChanged, required this.onClear});

  final TextEditingController controller;
  final ValueChanged<String> onChanged;
  final VoidCallback onClear;

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    final t = context.tokens;
    OutlineInputBorder border(Color c, double w) => OutlineInputBorder(
          borderRadius: BorderRadius.circular(AppRadius.lg),
          borderSide: BorderSide(color: c, width: w),
        );
    return TextField(
      controller: controller,
      onChanged: onChanged,
      maxLength: 60,
      buildCounter: (_, {required currentLength, required isFocused, maxLength}) => null,
      textInputAction: TextInputAction.search,
      style: AppTextStyles.bodyMd().copyWith(color: t.textPrimary),
      decoration: InputDecoration(
        hintText: l.clients_search,
        hintStyle: AppTextStyles.bodyMd().copyWith(color: t.textSecondary),
        filled: true,
        fillColor: t.bgSurface,
        constraints: const BoxConstraints(minHeight: AppSize.buttonHeight),
        prefixIcon: Icon(LucideIcons.search, size: AppSize.iconMd, color: t.textSecondary),
        suffixIcon: controller.text.isEmpty
            ? null
            : IconButton(
                tooltip: l.clear,
                icon: Icon(LucideIcons.x, size: AppSize.iconMd, color: t.textSecondary),
                onPressed: onClear,
              ),
        enabledBorder: border(t.borderStrong, 1),
        focusedBorder: border(t.borderFocus, 2),
      ),
    );
  }
}

class _Skeleton extends StatelessWidget {
  const _Skeleton({required this.rows});

  final int rows;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    return Semantics(
      label: AppLocalizations.of(context).a11y_loading,
      child: Container(
        clipBehavior: Clip.antiAlias,
        decoration: BoxDecoration(
          color: t.bgSurface,
          borderRadius: BorderRadius.circular(AppRadius.lg),
          border: Border.all(color: t.borderDefault),
        ),
        child: Column(children: [
          for (var i = 0; i < rows; i++) _SkeletonRow(last: i == rows - 1),
        ]),
      ),
    );
  }
}

/// Avatar circle + two bars (no pulse, nothing to switch off for reduced motion).
class _SkeletonRow extends StatelessWidget {
  const _SkeletonRow({required this.last});

  final bool last;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    Widget bar(double w, double h) => Container(
          width: w,
          height: h,
          decoration: BoxDecoration(
              color: t.bgSurfaceRaised, borderRadius: BorderRadius.circular(8)),
        );
    return Container(
      padding: const EdgeInsets.all(AppSpace.s4),
      decoration: BoxDecoration(
        border: last ? null : Border(bottom: BorderSide(color: t.borderDefault)),
      ),
      child: Row(children: [
        Container(
            width: 48,
            height: 48,
            decoration: BoxDecoration(shape: BoxShape.circle, color: t.bgSurfaceRaised)),
        const SizedBox(width: AppSpace.s3),
        Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          bar(160, 16),
          const SizedBox(height: AppSpace.s2),
          bar(100, 12),
        ]),
      ]),
    );
  }
}

/// Empty / no-results / error card.
class _Message extends StatelessWidget {
  const _Message(
      {required this.icon, required this.title, this.hint, this.action, this.error = false});

  final IconData icon;
  final String title;
  final String? hint;
  final Widget? action;
  final bool error;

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
              color: error ? t.statusErrorSubtle : t.bgSurfaceRaised),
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
        if (action != null) ...[const SizedBox(height: AppSpace.s5), action!],
      ]),
    );
  }
}

class _RetryButton extends StatelessWidget {
  const _RetryButton({required this.label, required this.onPressed});

  final String label;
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
      icon: const Icon(LucideIcons.refreshCw, size: AppSize.iconMd),
      label: Text(label, style: AppTextStyles.buttonTitle()),
    );
  }
}
