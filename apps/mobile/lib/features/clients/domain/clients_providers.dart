export 'package:sheasy/core/providers/launcher_provider.dart';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:sheasy/core/api/api_models.dart' as api;
import 'package:sheasy/core/providers/api_providers.dart';
import 'package:sheasy/features/calendar/domain/appointment.dart';
import 'package:sheasy/features/clients/data/clients_repository.dart';

final clientsRepositoryProvider = Provider<ClientsRepository>(
    (ref) => ClientsRepository(ref.watch(apiClientProvider)));

/// The search text after the 300 ms debounce, trimmed; empty = no search.
final clientsQueryProvider = StateProvider<String>((ref) => '');

class ClientsList {
  const ClientsList(this.items, this.totalItems, {this.loadingMore = false});

  final List<api.Client> items;
  final int totalItems;
  final bool loadingMore;

  bool get hasMore => items.length < totalItems;
}

/// Pages of 20, `lastActivityAt` desc (server order). A new query reloads
/// from page 0 and the previous list stays on screen until it arrives.
/// autoDispose, like the appointments: the list goes with the signed-in
/// screens, so the next account never sees it while its own list loads.
final clientsListProvider = AsyncNotifierProvider.autoDispose<ClientsListNotifier,
    ClientsList>(ClientsListNotifier.new);

class ClientsListNotifier extends AutoDisposeAsyncNotifier<ClientsList> {
  int _next = 1;

  @override
  Future<ClientsList> build() async {
    final q = ref.watch(clientsQueryProvider);
    _next = 1;
    final page = await ref
        .read(clientsRepositoryProvider)
        .list(query: q.isEmpty ? null : q);
    return ClientsList(page.items, page.totalItems);
  }

  /// A deleted client leaves at once, not when the reload arrives.
  void remove(String id) {
    final cur = state.valueOrNull;
    if (cur == null) return;
    final left = [for (final c in cur.items) if (c.id != id) c];
    state = AsyncData(ClientsList(
        left, cur.totalItems - (cur.items.length - left.length)));
  }

  Future<void> loadMore() async {
    final cur = state.valueOrNull;
    if (cur == null || cur.loadingMore || !cur.hasMore) return;
    state = AsyncData(ClientsList(cur.items, cur.totalItems, loadingMore: true));
    final q = ref.read(clientsQueryProvider);
    try {
      final page = await ref
          .read(clientsRepositoryProvider)
          .list(query: q.isEmpty ? null : q, page: _next);
      if (ref.read(clientsQueryProvider) != q) return; // a new search replaced the list
      _next++;
      state = AsyncData(ClientsList([...cur.items, ...page.items], page.totalItems));
    } catch (_) {
      // A failed page keeps the list; scrolling again retries.
      state = AsyncData(ClientsList(cur.items, cur.totalItems));
    }
  }
}

final clientProvider = FutureProvider.autoDispose.family<api.Client, String>(
    (ref, id) => ref.watch(clientsRepositoryProvider).get(id));

final clientHistoryProvider = FutureProvider.autoDispose
    .family<List<Appointment>, String>(
        (ref, id) => ref.watch(clientsRepositoryProvider).history(id));

