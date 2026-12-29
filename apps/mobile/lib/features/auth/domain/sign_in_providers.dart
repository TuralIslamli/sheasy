import 'package:clock/clock.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:sheasy/core/providers/plan_provider.dart';
import 'package:sheasy/features/schedule/domain/working_hours_providers.dart';
import 'package:sheasy/core/api/api_models.dart';
import 'package:sheasy/core/providers/api_providers.dart';
import 'package:sheasy/core/providers/locale_provider.dart';
import 'package:sheasy/core/navigation/main_tab.dart';
import 'package:sheasy/features/auth/data/auth_repository.dart';
import 'package:sheasy/features/calendar/domain/appointments_providers.dart';
import 'package:sheasy/features/clients/domain/clients_providers.dart';
import 'package:sheasy/features/legal/legal_versions.dart';
import 'package:sheasy/features/online_booking/domain/online_booking_providers.dart';

final authRepositoryProvider =
    Provider<AuthRepository>((ref) => AuthRepository(ref.watch(apiClientProvider)));

/// `GET /v1/public/legal` state of the Sign-in screen (UI-21 rule 1).
class LegalState {
  const LegalState({this.versions, this.loading = false, this.mismatch = false});

  final LegalVersions? versions;
  final bool loading;

  /// The last sign-in got `LEGAL_VERSION_MISMATCH`: show `err_legal_version`.
  final bool mismatch;

  bool get failed => !loading && versions == null;

  /// Server versions differ from the bundled texts or the last sign-in got
  /// `LEGAL_VERSION_MISMATCH`: show `err_legal_version` (FB-02 rules 11–12).
  bool get outdated =>
      mismatch ||
      (versions != null &&
          (versions!.termsVersion != kTermsVersion ||
              versions!.privacyPolicyVersion != kPrivacyPolicyVersion));
}

final legalProvider =
    StateNotifierProvider<LegalNotifier, LegalState>((ref) => LegalNotifier(ref));

class LegalNotifier extends StateNotifier<LegalState> {
  LegalNotifier(this._ref) : super(const LegalState(loading: true)) {
    load();
  }

  final Ref _ref;

  Future<void> load() async {
    state = const LegalState(loading: true);
    try {
      final v = await _ref.read(authRepositoryProvider).legalVersions();
      if (mounted) state = LegalState(versions: v);
    } catch (_) {
      if (mounted) state = const LegalState();
    }
  }

  /// No retry with `details` versions: the app sends only bundled ones.
  void mismatch() => state = LegalState(versions: state.versions, mismatch: true);

  void clearMismatch() {
    if (state.mismatch) state = LegalState(versions: state.versions);
  }
}

/// The email-code challenge in progress. Kept across screens so that after
/// `LEGAL_VERSION_MISMATCH` the master returns to the same challenge.
class PendingChallenge {
  const PendingChallenge({
    required this.email,
    required this.challengeId,
    required this.expiresAt,
    required this.resendAt,
  });

  factory PendingChallenge.from(String email, OtpChallengeResponse r) {
    final now = clock.now();
    return PendingChallenge(
      email: email,
      challengeId: r.challengeId,
      expiresAt: now.add(Duration(seconds: r.expiresInSeconds)),
      resendAt: now.add(Duration(seconds: r.resendAvailableInSeconds)),
    );
  }

  final String email;
  final String challengeId;
  final DateTime expiresAt;
  final DateTime resendAt;

  bool get isExpired => !clock.now().isBefore(expiresAt);
}

final pendingChallengeProvider = StateProvider<PendingChallenge?>((ref) => null);

/// An email change ended without a clear answer, so the last email may be the
/// old address: the sign-in does not pre-fill it (D-193). In memory only; off
/// after a sign-in, a finished email change and an account deletion.
final emailChangeUncertainProvider = StateProvider<bool>((ref) => false);

/// Rule 6 after `AuthSessionResponse` (device registration → UI-29, D-89):
/// tokens and the email to secure storage, then `GET /v1/me`.
/// Returns true when onboarding (UI-22) must open.
final completeSignInProvider = Provider((ref) =>
    (String email, AuthSessionResponse session) async {
      final store = ref.read(sessionStoreProvider);
      // The previous account's answer received just before logout can still be
      // written to the disk cache after the logout wipe (Leyla, PR #201).
      // Before the tokens: if the wipe fails, nobody is signed in on top of it.
      await ref.read(secureCacheProvider).wipe();
      await store.startSession(session.tokens);
      await store.saveLastEmail(email);
      ref.read(sessionProvider.notifier).signedIn();
      ref.read(pendingChallengeProvider.notifier).state = null;
      ref.read(emailChangeUncertainProvider.notifier).state = false;
      // Reset what a previous account on this phone left in memory. Riverpod
      // keeps a provider's last value through `invalidate` until the reload
      // succeeds, so this list alone does not hide it from the next account:
      // appointments, clients and days off are autoDispose and leave with the
      // signed-in screens; /v1/me and the working week follow the epoch.
      ref.read(accountEpochProvider.notifier).state++;
      ref
        ..invalidate(meProvider)
        ..invalidate(appointmentsProvider)
        ..invalidate(calendarFocusDayProvider)
        ..invalidate(calendarFilterProvider)
        ..invalidate(clientsListProvider)
        ..invalidate(clientsQueryProvider)
        ..invalidate(profileNotifierProvider)
        ..invalidate(mainTabIndexProvider)
        ..invalidate(workingHoursProvider)
        ..invalidate(isProProvider);
      if (session.isNewUser) return true;
      try {
        final me = await ref.read(meProvider.future).timeout(meLimit);
        await ref.read(localeProvider.notifier).adoptAccountLocale(me.locale);
        return me.profile.onboardingCompletedAt == null;
      } catch (_) {
        return false; // signed in; MainShell keeps asking for /me
      }
    });
