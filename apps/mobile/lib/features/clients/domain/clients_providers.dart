export 'package:sheasy/core/providers/launcher_provider.dart';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:sheasy/core/api/api_models.dart' as api;
import 'package:sheasy/core/providers/api_providers.dart';
import 'package:sheasy/features/calendar/domain/appointment.dart';
import 'package:sheasy/features/clients/data/clients_repository.dart';

final clientsRepositoryProvider = Provider<ClientsRepository>(
    (ref) => ClientsRepository(ref.watch(apiClientProvider)));

/// The search text after the 300 ms debounce, trimmed; empty = no search.
/// autoDispose: it leaves with the signed-in screens (TECH-154).
final clientsQueryProvider = StateProvider.autoDispose<String>((ref) => '');

class ClientsList {
  const ClientsList(this.items, this.totalItems, this.query,
      {this.loadingMore = false, this.moreError});

  final List<api.Client> items;
  final int totalItems;

  /// The search text it answers. After a failed search it is not the current one.
  final String query;
  final bool loadingMore;

  /// Why the next page did not load; only «retry» asks for it again.
  final Object? moreError;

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

  /// Changes when the list is reloaded or a client leaves it.
  int _list = 0;

  bool _quiet = false;

  /// The error screen was shown and nothing was answered since. Riverpod keeps
  /// the last value next to an error: these rows must not come back (TECH-155).
  bool get isLost => _isLost;
  bool _isLost = false;

  @override
  Future<ClientsList> build() async {
    final q = ref.watch(clientsQueryProvider);
    _next = 1;
    final list = ++_list;
    // Read before the wait: the list may be disposed by the answer.
    final sameSearch = state.valueOrNull?.query == q;
    try {
      final page = await ref
          .read(clientsRepositoryProvider)
          .list(query: q.isEmpty ? null : q);
      if (list == _list) _isLost = false;
      return ClientsList(
          page.items, page.items.isEmpty ? 0 : page.totalItems, q);
    } catch (_) {
      // A failed reload of the same search keeps its rows (D-300).
      if (list == _list && !sameSearch) _isLost = true;
      rethrow;
    }
  }

  /// A deleted client leaves at once, not when the reload arrives.
  void remove(String id) {
    final cur = state.valueOrNull;
    if (cur == null || _isLost) return;
    _list++;
    final left = [for (final c in cur.items) if (c.id != id) c];
    state = AsyncData(ClientsList(
        left, cur.totalItems - (cur.items.length - left.length), cur.query));
  }

  /// The first page again, unseen (TECH-143): no skeleton, no error. Not when
  /// further pages are loaded: they would leave from under the master.
  Future<void> refreshQuietly() async {
    final cur = state.valueOrNull;
    if (_quiet || cur == null || state.isLoading || state.hasError) return;
    if (_next > 1 || cur.loadingMore) return;
    final q = ref.read(clientsQueryProvider);
    final list = _list;
    bool isOld() => list != _list || ref.read(clientsQueryProvider) != q;
    _quiet = true;
    try {
      final page = await ref
          .read(clientsRepositoryProvider)
          .list(query: q.isEmpty ? null : q);
      // A next page asked for meanwhile wins.
      if (isOld() || _next > 1 || (state.valueOrNull?.loadingMore ?? true)) {
        return;
      }
      state = AsyncData(ClientsList(
          page.items, page.items.isEmpty ? 0 : page.totalItems, q));
    } catch (_) {
      // The list stays; the next return or pull asks again.
    } finally {
      _quiet = false;
    }
  }

  Future<void> loadMore({bool retry = false}) async {
    final cur = state.valueOrNull;
    if (cur == null || cur.loadingMore || !cur.hasMore) return;
    // Scrolling does not repeat a failed page. While the list reloads, or
    // after that failed, the server pages may have shifted.
    if (cur.moreError != null && !retry) return;
    if (state.isLoading || state.hasError) return;
    state = AsyncData(
        ClientsList(cur.items, cur.totalItems, cur.query, loadingMore: true));
    final q = ref.read(clientsQueryProvider);
    final list = _list;
    // A late answer or error of a page of another list is dropped.
    bool isOld() => list != _list || ref.read(clientsQueryProvider) != q;
    try {
      final page = await ref
          .read(clientsRepositoryProvider)
          .list(query: q.isEmpty ? null : q, page: _next);
      if (isOld()) return;
      _next++;
      final items = [...cur.items, ...page.items];
      // An empty page ends the paging, whatever `totalItems` says.
      state = AsyncData(ClientsList(
          items, page.items.isEmpty ? items.length : page.totalItems, q));
    } catch (e) {
      if (isOld()) return;
      state = AsyncData(
          ClientsList(cur.items, cur.totalItems, cur.query, moreError: e));
    }
  }
}

final clientProvider = FutureProvider.autoDispose.family<api.Client, String>(
    (ref, id) => ref.watch(clientsRepositoryProvider).get(id));

final clientHistoryProvider = FutureProvider.autoDispose
    .family<List<Appointment>, String>(
        (ref, id) => ref.watch(clientsRepositoryProvider).history(id));

