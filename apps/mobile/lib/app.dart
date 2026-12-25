import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:sheasy/core/navigation/main_shell.dart';
import 'package:sheasy/core/navigation/offline_banner.dart';
import 'package:sheasy/core/providers/api_providers.dart';
import 'package:sheasy/core/providers/locale_provider.dart';
import 'package:sheasy/core/providers/theme_provider.dart';
import 'package:sheasy/core/theme/app_theme.dart';
import 'package:sheasy/features/auth/presentation/sign_in_screen.dart';
import 'package:sheasy/features/onboarding/presentation/onboarding_flow.dart';
import 'package:sheasy/features/splash/splash_screen.dart';
import 'package:sheasy/l10n/app_localizations.dart';

final _navigatorKey = GlobalKey<NavigatorState>();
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
      _messengerKey.currentState?.showSnackBar(SnackBar(
        content: Text(lookupAppLocalizations(locale).session_expired),
      ));
    });

    return MaterialApp(
      title: 'Sheasy',
      debugShowCheckedModeBanner: false,
      navigatorKey: _navigatorKey,
      scaffoldMessengerKey: _messengerKey,
      builder: (context, child) => OfflineBanner(child: child!),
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
  late final Future<Widget> _start = _decide();
  bool _splashDone = false;

  /// With a session: Home, or Sector when onboarding was not finished
  /// (UI-22 rule 4). Offline → Home, which reloads `/me` itself.
  Future<Widget> _decide() async {
    if (await ref.read(sessionStoreProvider).refreshToken() == null) {
      return const SignInScreen();
    }
    try {
      final me = await ref.read(meProvider.future);
      await ref.read(localeProvider.notifier).adoptAccountLocale(me.locale);
      if (me.profile.onboardingCompletedAt == null) return const OnboardingFlow();
    } catch (_) {}
    return const MainShell();
  }

  @override
  Widget build(BuildContext context) {
    if (!_splashDone) {
      return SplashScreen(
        onComplete: () => setState(() => _splashDone = true),
      );
    }
    return FutureBuilder<Widget>(
      future: _start,
      builder: (_, snap) => snap.data ?? const SizedBox.shrink(),
    );
  }
}
