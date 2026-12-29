import 'dart:async';

import 'package:clock/clock.dart';
import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:sheasy/core/api/api_error.dart';
import 'package:sheasy/core/api/api_models.dart';
import 'package:sheasy/core/providers/api_providers.dart';
import 'package:sheasy/core/storage/session_store.dart';
import 'package:sheasy/features/online_booking/data/online_booking_repository.dart';

/// Shared profile provider used by UI-22 (onboarding) and UI-28.
/// UI-22 defines its own provider; here we re-expose the same session-backed
/// data, resolved from [sessionProvider].
///
/// For UI-28 we add booking-specific mutation methods on [ProfileNotifier].
/// Note: [meProvider] fetches `GET /v1/me` on first use.
final onlineBookingRepositoryProvider =
    Provider<OnlineBookingRepository>((ref) {
  return OnlineBookingRepository(ref.watch(apiClientProvider));
});

// ---------------------------------------------------------------------------
// Profile notifier (booking settings mutations)
// ---------------------------------------------------------------------------

/// Thin state wrapper around the most recent [MeResponse].
/// Loading → data → data (after PATCH) or error.
class ProfileState {
  const ProfileState({this.me, this.isLoading = false, this.errorCode});

  final MeResponse? me;
  final bool isLoading;
  final String? errorCode;

  ProfileState copyWith({
    MeResponse? me,
    bool? isLoading,
    String? errorCode,
    bool clearError = false,
  }) {
    return ProfileState(
      me: me ?? this.me,
      isLoading: isLoading ?? this.isLoading,
      errorCode: clearError ? null : (errorCode ?? this.errorCode),
    );
  }
}

class ProfileNotifier extends StateNotifier<ProfileState> {
  ProfileNotifier(this._repo, this._dio, this._store,
      {required this.onSettingsSaved})
      : super(const ProfileState()) {
    _load();
  }

  final OnlineBookingRepository _repo;

  /// The switch changes the readiness that Home shows from [meProvider].
  final void Function() onSettingsSaved;

  /// Raw Dio client needed to call GET /v1/me (reuses [apiClientProvider]).
  final Dio _dio;
  final SessionStore _store;

  Future<void> _load() async {
    state = state.copyWith(isLoading: true, clearError: true);
    try {
      final me = await apiCall(() async {
        final r = await _dio.get<Map<String, dynamic>>('/v1/me');
        return MeResponse.fromJson(r.data!);
      });
      if (!mounted) return; // invalidated meanwhile (e.g. a new sign-in)
      state = state.copyWith(isLoading: false, me: me);
    } on ApiError catch (e) {
      if (mounted) state = state.copyWith(isLoading: false, errorCode: e.code);
    }
  }

  Future<void> refresh() => _load();

  /// `isLoading` alone is not enough: a re-read that answers first clears it.
  bool _savingSettings = false;

  /// A change of the booking settings is not taken now.
  bool get busy => _savingSettings || state.isLoading;

  /// Throws on any failure so that the screen can say it was not saved, but not
  /// after a sign-out: that account is gone from the phone (TECH-130). One
  /// change at a time: the switch and the chips ignore taps meanwhile, and
  /// during a re-read, whose older answer would put them back.
  Future<void> updateBookingSettings({
    bool? bookingEnabled,
    int? bufferMinutes,
  }) async {
    if (busy) return;
    _savingSettings = true;
    final session = _store.session;
    state = state.copyWith(isLoading: true, clearError: true);
    try {
      final me = await _repo.updateBookingSettings(
          bookingEnabled: bookingEnabled, bufferMinutes: bufferMinutes);
      if (!mounted) return;
      state = state.copyWith(isLoading: false, me: me);
      onSettingsSaved();
    } catch (_) {
      if (!mounted) return; // another account has signed in
      if (session != _store.session) {
        state = state.copyWith(isLoading: false);
        return;
      }
      // The answer may be lost after the save: ask what the server holds.
      unawaited(_reloadAfterFailure());
      rethrow;
    } finally {
      _savingSettings = false;
    }
  }

  Future<void> _reloadAfterFailure() async {
    await _load();
    if (mounted && state.errorCode == null) onSettingsSaved();
  }

  /// Saves name and/or contact phone. Throws [ApiError] so the editing screen
  /// can map field errors (e.g. VALIDATION_ERROR) to the inputs. An answer that
  /// comes after the session is over is dropped, whatever it is (TECH-154).
  Future<void> updateProfile({
    String? displayName,
    String? contactPhone,
    String? address,
    String? addressVisibility,
    List<String>? sectors,
  }) async {
    final session = _store.session;
    bool isOver() => !mounted || session != _store.session;
    state = state.copyWith(isLoading: true, clearError: true);
    try {
      final me = await _repo.updateProfile(
          displayName: displayName,
          contactPhone: contactPhone,
          address: address,
          addressVisibility: addressVisibility,
          sectors: sectors);
      if (isOver()) return;
      state = state.copyWith(isLoading: false, me: me);
    } on ApiError catch (e) {
      if (isOver()) return;
      state = state.copyWith(isLoading: false, errorCode: e.code);
      rethrow;
    }
  }
}

final profileNotifierProvider =
    StateNotifierProvider.autoDispose<ProfileNotifier, ProfileState>((ref) {
  keepForSession(ref);
  return ProfileNotifier(
    ref.watch(onlineBookingRepositoryProvider),
    ref.watch(apiClientProvider),
    ref.watch(sessionStoreProvider),
    onSettingsSaved: () => ref.invalidate(meProvider),
  );
});

/// Call after saving what `bookingReadiness` depends on (services, working
/// hours): Home reads it from [meProvider], «Online qeyd» from its own state.
void reloadReadiness(WidgetRef ref) {
  ref.invalidate(meProvider);
  if (ref.exists(profileNotifierProvider)) {
    ref.read(profileNotifierProvider.notifier).refresh();
  }
}

// ---------------------------------------------------------------------------
// Slug availability notifier
// ---------------------------------------------------------------------------

enum SlugCheckStatus { idle, loading, available, invalid, reserved, taken, limitReached }

class SlugAvailabilityState {
  const SlugAvailabilityState({
    this.status = SlugCheckStatus.idle,
    this.saving = false,
    this.saveError,
    this.limitUntil,
  });

  final SlugCheckStatus status;
  final bool saving;
  final String? saveError;

  /// With [SlugCheckStatus.limitReached]: when the link can be changed again;
  /// null → the server did not say.
  final DateTime? limitUntil;

  SlugAvailabilityState copyWith({
    SlugCheckStatus? status,
    bool? saving,
    String? saveError,
    bool clearSaveError = false,
    DateTime? limitUntil,
  }) =>
      SlugAvailabilityState(
        status: status ?? this.status,
        saving: saving ?? this.saving,
        saveError: clearSaveError ? null : (saveError ?? this.saveError),
        limitUntil: limitUntil ?? this.limitUntil,
      );
}

/// The server rule (`SlugService.FORMAT`, OpenAPI `ChangeSlugRequest`).
final _slugFormat = RegExp(r'^[a-z0-9](?:[a-z0-9]|-(?!-)){1,28}[a-z0-9]$');

class SlugAvailabilityNotifier extends StateNotifier<SlugAvailabilityState> {
  SlugAvailabilityNotifier(this._repo) : super(const SlugAvailabilityState());

  final OnlineBookingRepository _repo;
  Timer? _debounce;

  /// The text the status is about; a late answer about another one is dropped.
  String _value = '';

  /// Triggers debounced availability check (400 ms, spec §business-rules 2).
  void onValueChanged(String value) {
    _debounce?.cancel();
    _value = value;
    // Every change is refused until then: nothing to check (TECH-175 item 5).
    if (state.status == SlugCheckStatus.limitReached &&
        (state.limitUntil?.isAfter(clock.now()) ?? true)) {
      return;
    }
    if (value.isEmpty) {
      state = const SlugAvailabilityState();
      return;
    }
    if (!_slugFormat.hasMatch(value)) {
      state = state.copyWith(status: SlugCheckStatus.invalid, clearSaveError: true);
      return;
    }
    state = state.copyWith(status: SlugCheckStatus.loading, clearSaveError: true);
    _debounce = Timer(const Duration(milliseconds: 400), () => _check(value));
  }

  Future<void> _check(String value) async {
    try {
      final result = await _repo.checkSlugAvailability(value);
      if (!mounted || value != _value) return;
      if (result.available) {
        state = state.copyWith(status: SlugCheckStatus.available);
      } else {
        final s = switch (result.reason) {
          'invalid' => SlugCheckStatus.invalid,
          'reserved' => SlugCheckStatus.reserved,
          'taken' => SlugCheckStatus.taken,
          _ => throw const FormatException('unknown slug reason'),
        };
        state = state.copyWith(status: s);
      }
    } catch (e) {
      if (!mounted || value != _value) return;
      // Shown under the field; the next edit clears it and checks again.
      state = state.copyWith(
          status: SlugCheckStatus.idle,
          saveError: e is ApiError ? e.code : ApiError.unknown);
    }
  }

  Future<bool> save(String slug) async {
    state = state.copyWith(saving: true, clearSaveError: true);
    try {
      await _repo.updateSlug(slug);
      if (!mounted) return false;
      state = state.copyWith(saving: false);
      return true;
    } on ApiError catch (e) {
      if (!mounted) return false;
      if (e.code == 'SLUG_CHANGE_LIMIT') {
        final wait = e.retryAfter;
        state = state.copyWith(
            saving: false,
            status: SlugCheckStatus.limitReached,
            // Up to the minute that is shown: earlier the server still refuses.
            limitUntil: wait == null
                ? null
                : DateTime.fromMillisecondsSinceEpoch(
                    (clock.now().add(wait).millisecondsSinceEpoch / 60000)
                            .ceil() *
                        60000));
      } else {
        state = state.copyWith(saving: false, saveError: e.code);
      }
      return false;
    } catch (_) {
      if (mounted) {
        state = state.copyWith(saving: false, saveError: ApiError.unknown);
      }
      return false;
    }
  }

  void reset() {
    _debounce?.cancel();
    state = const SlugAvailabilityState();
  }

  @override
  void dispose() {
    _debounce?.cancel();
    super.dispose();
  }
}

final slugAvailabilityProvider =
    StateNotifierProvider.autoDispose<SlugAvailabilityNotifier, SlugAvailabilityState>(
  (ref) => SlugAvailabilityNotifier(ref.watch(onlineBookingRepositoryProvider)),
);
