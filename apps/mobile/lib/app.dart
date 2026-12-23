import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:sheasy/core/navigation/main_shell.dart';
import 'package:sheasy/core/navigation/offline_banner.dart';
import 'package:sheasy/core/navigation/opening_window.dart';
import 'package:sheasy/core/providers/api_providers.dart';
import 'package:sheasy/core/providers/locale_provider.dart';
import 'package:sheasy/core/providers/theme_provider.dart';
import 'package:sheasy/core/theme/app_theme.dart';
import 'package:sheasy/features/auth/presentation/sign_in_screen.dart';
import 'package:sheasy/features/onboarding/presentation/onboarding_flow.dart';
import 'package:sheasy/features/splash/splash_screen.dart';
import 'package:sheasy/l10n/app_localizations.dart';

final _navigatorKey = GlobalKey<NavigatorState>();
final _openingWindow = OpeningWindow();
final _messengerKey = GlobalKey<ScaffoldMessengerState>();

class SheasyApp extends ConsumerWidget {
  const SheasyApp({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final locale = ref.watch(localeProvider);
    final themeMode = ref.watch(themeModeProvider);

    // UI-20: a real session expiry → Sign-in with `session_expired`.
    ref.listen(sessionProvider, (_, status) {
      if (status != SessionStatus.expired) return;
      _navigatorKey.currentState?.pushAndRemoveUntil(
        MaterialPageRoute<void>(builder: (_) => const SignInScreen()),
        (_) => false,
      );
      _messengerKey.currentState
        ?..clearSnackBars() // «Geri al» of the account that is leaving
        ..showSnackBar(SnackBar(
          content: Text(lookupAppLocalizations(locale).session_expired),
        ));
    });

    return MaterialApp(
      title: 'Sheasy',
      debugShowCheckedModeBanner: false,
      navigatorKey: _navigatorKey,
      scaffoldMessengerKey: _messengerKey,
      navigatorObservers: [_openingWindow],
      builder: (context, child) =>
          OfflineBanner(child: _openingWindow.guard(child!)),
      locale: locale,
      theme: AppTheme.light,
      darkTheme: AppTheme.dark,
      themeMode: themeMode,
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      supportedLocales: AppLocalizations.supportedLocales,
      home: const _Root(),
    );
  }
}

/// Splash, then Home with a stored session or Sign-in without one. A cold
/// start without tokens shows no `session_expired` (Idrak, UI-20).
class _Root extends ConsumerStatefulWidget {
  const _Root();

  @override
  ConsumerState<_Root> createState() => _RootState();
}

class _RootState extends ConsumerState<_Root> {
  Widget? _start;
  bool _splashDone = false;

  @override
  void initState() {
    super.initState();
    _decide().then((start) {
      if (mounted) setState(() => _start = start);
    });
  }

  /// With a session: Home, or Sector when onboarding was not finished
  /// (UI-22 rule 4). No answer in time → Home; [MainShell] keeps asking for
  /// `/me` and opens onboarding when the answer says so (TECH-60).
  Future<Widget> _decide() async {
    try {
      if (await ref.read(sessionStoreProvider).refreshToken() == null) {
        return const SignInScreen();
      }
    } catch (_) {
      return const SignInScreen(); // unreadable tokens cannot sign anyone in
    }
    try {
      final me = await ref.read(meProvider.future).timeout(meLimit);
      await ref.read(localeProvider.notifier).adoptAccountLocale(me.locale);
      if (me.profile.onboardingCompletedAt == null) return const OnboardingFlow();
    } catch (_) {}
    return const MainShell();
  }

  @override
  Widget build(BuildContext context) {
    final start = _start;
    if (_splashDone && start != null) return start;
    // The splash stays until the start screen is known: never a blank screen.
    return SplashScreen(onComplete: () => setState(() => _splashDone = true));
  }
}
