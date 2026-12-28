import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:sheasy/core/api/api_error.dart';
import 'package:sheasy/core/navigation/main_tab.dart';
import 'package:sheasy/core/providers/api_providers.dart';
import 'package:sheasy/core/theme/text_styles.dart';
import 'package:sheasy/core/theme/tokens.dart';
import 'package:sheasy/core/widgets/state_message.dart';
import 'package:sheasy/features/appointment_form/presentation/client_picker.dart'
    show loadError;
import 'package:sheasy/features/clients/domain/client_format.dart';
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

class _ClientsScreenState extends ConsumerState<ClientsScreen>
    with WidgetsBindingObserver {
  final _search = TextEditingController();
  final _scroll = ScrollController();
  Timer? _debounce;

  @override
  void initState() {
    super.initState();
    _scroll.addListener(_loadMoreAtEnd);
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    // Another tab is reloaded when it opens.
    if (state != AppLifecycleState.resumed ||
        ref.read(mainTabIndexProvider) != clientsTabIndex) {
      return;
    }
    final now = ref.read(clientsListProvider);
    if (!_isStale(now)) {
      ref.read(clientsListProvider.notifier).refreshQuietly();
    } else if (!now.isLoading) {
      ref.invalidate(clientsListProvider);
    }
  }

  /// The reload failed, but what is on the screen answers the current search:
  /// it stays, with a notice (D-300).
  bool _isStale(AsyncValue<ClientsList> v) =>
      v.hasError &&
      !ref.read(clientsListProvider.notifier).isLost &&
      v.valueOrNull?.query == ref.read(clientsQueryProvider);

  void _loadMoreAtEnd() {
    if (_scroll.hasClients && _scroll.position.extentAfter < 400) {
      ref.read(clientsListProvider.notifier).loadMore();
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _debounce?.cancel();
    _search.dispose();
    _scroll.dispose();
    super.dispose();
  }

  void _onChanged(String text) {
    setState(() {});
    _debounce?.cancel();
    _debounce = Timer(const Duration(milliseconds: 300), () {
      ref.read(clientsQueryProvider.notifier).state =
          cutSearchQuery(text.trim());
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
    onBackOnline(ref, () {
      final now = ref.read(clientsListProvider);
      if (now.hasError) {
        // The answer of the reload itself brought the network back.
        if (!now.isLoading) ref.invalidate(clientsListProvider);
      } else if (now.valueOrNull?.moreError != null) {
        ref.read(clientsListProvider.notifier).loadMore(retry: true);
      }
    });

    // TECH-113: a change of the list or of the screen size brings no scroll
    // event, so look after every build. Not on a hidden tab (IndexedStack).
    if (Visibility.of(context)) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _loadMoreAtEnd();
      });
    }

    // AC: the first page loads whenever the tab opens.
    ref.listen<int>(mainTabIndexProvider, (prev, next) {
      if (next == clientsTabIndex && prev != clientsTabIndex) {
        ref.invalidate(clientsListProvider);
      }
    });

    final stale = _isStale(list);
    final lost = ref.read(clientsListProvider.notifier).isLost;
    final data = lost ? null : list.valueOrNull;
    // Not by the text alone: until the answer the screen shows the one before
    // (TECH-150).
    final noClientsAtAll = data != null &&
        data.items.isEmpty &&
        data.query.isEmpty &&
        query.isEmpty;
    final bottom = MediaQuery.of(context).padding.bottom;

    return Container(
      color: t.bgScreen,
      child: RefreshIndicator(
        // As when the tab opens; a failure is shown with the list.
        onRefresh: () => ref
            .refresh(clientsListProvider.future)
            .then((_) {}, onError: (_) {}),
        child: CustomScrollView(
          controller: _scroll,
          // A short list is pulled too.
          physics: const AlwaysScrollableScrollPhysics(),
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
                child: Column(children: [
                  if (stale) ...[
                    StaleNotice(
                        onRetry: list.isLoading
                            ? null
                            : () => ref.invalidate(clientsListProvider)),
                    const SizedBox(height: AppSpace.s4),
                  ],
                  list.when(
                    skipLoadingOnReload: !lost,
                    skipLoadingOnRefresh: !list.hasError || stale,
                    // A new search: the rows before it stay until the answer.
                    skipError: stale || list.isReloading,
                    loading: () => const _Skeleton(rows: 5),
                    error: (e, _) => StateMessage(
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
                          onPressed: () => ref.invalidate(clientsListProvider)),
                    ),
                    data: (d) {
                      // A page that was on the way when a reload began is dropped.
                      final reloads = list.isLoading || list.hasError;
                      final loadingMore = d.loadingMore && !reloads;
                      if (d.items.isEmpty) {
                        return d.query.isEmpty
                            ? StateMessage(
                                icon: LucideIcons.users,
                                title: l.clients_empty_title,
                                hint: l.clients_empty)
                            : StateMessage(icon: LucideIcons.search, title: l.search_empty);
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
                                last: i == d.items.length - 1 && !loadingMore,
                                onTap: () => Navigator.of(context).push(
                                    MaterialPageRoute<void>(
                                        builder: (_) =>
                                            ClientDetailScreen(clientId: d.items[i].id))),
                              ),
                            if (loadingMore) const _SkeletonRow(last: true),
                          ]),
                        ),
                        // A reload of the list starts the pages anew.
                        if (d.moreError != null && !reloads)
                          loadError(
                              context,
                              d.moreError!,
                              l.clients_more_failed,
                              () => ref
                                  .read(clientsListProvider.notifier)
                                  .loadMore(retry: true)),
                        // The list must not just stop: the notice may be out of
                        // sight, and no page is asked for until a good reload.
                        if (stale && d.hasMore)
                          loadError(
                              context,
                              list.error!,
                              l.clients_more_failed,
                              list.isLoading
                                  ? null
                                  : () => ref.invalidate(clientsListProvider)),
                      ]);
                    },
                  ),
                ]),
              ),
            ),
          ],
        ),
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
        // Whole with large text; one line again with the first letter.
        hintMaxLines: 3,
        maintainHintSize: false,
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
