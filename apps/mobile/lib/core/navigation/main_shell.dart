export 'package:sheasy/core/navigation/main_tab.dart';

import 'dart:async';
import 'dart:math';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:sheasy/core/api/api_models.dart';
import 'package:sheasy/core/navigation/main_tab.dart';
import 'package:sheasy/core/navigation/sheasy_fab.dart';
import 'package:sheasy/core/providers/api_providers.dart';
import 'package:sheasy/core/providers/locale_provider.dart';
import 'package:sheasy/core/theme/colors.dart';
import 'package:sheasy/core/theme/text_styles.dart';
import 'package:sheasy/core/theme/tokens.dart';
import 'package:sheasy/features/calendar/domain/appointments_providers.dart';
import 'package:sheasy/features/calendar/presentation/calendar_screen.dart';
import 'package:sheasy/features/clients/presentation/clients_screen.dart';
import 'package:sheasy/features/home/presentation/home_screen.dart';
import 'package:sheasy/features/onboarding/presentation/onboarding_flow.dart';
import 'package:sheasy/features/settings/presentation/settings_screen.dart';
import 'package:sheasy/l10n/app_localizations.dart';


class MainShell extends ConsumerStatefulWidget {
  const MainShell({super.key});

  static const tabs = <Widget>[
    HomeScreen(),
    CalendarScreen(),
    ClientsScreen(),
    SettingsScreen(),
  ];

  @override
  ConsumerState<MainShell> createState() => _MainShellState();
}

/// Opened without `/v1/me` (no answer at the start or after sign-in), it asks
/// again until the profile is in; while offline it checks for the server, and
/// the screens reload what failed ([onBackOnline]) (TECH-60).
class _MainShellState extends ConsumerState<MainShell>
    with WidgetsBindingObserver {
  static const _retryEvery = Duration(seconds: 10);
  late final Timer _retry;

  /// Runs only while the app is on screen (TECH-88).
  Timer? _minute;

  /// `/v1/me` said that onboarding is not finished; it opens once nothing is
  /// open above the shell (D-181).
  bool _onboardingDue = false;

  /// Keeps «+» on the top edge of the bar, wherever the bar is.
  final _barLink = LayerLink();

  @override
  void initState() {
    super.initState();
    _retry = Timer.periodic(_retryEvery, (_) {
      final app = WidgetsBinding.instance.lifecycleState;
      if (app == null || app == AppLifecycleState.resumed) _tick();
    });
    WidgetsBinding.instance.addObserver(this);
    didChangeAppLifecycleState(
        WidgetsBinding.instance.lifecycleState ?? AppLifecycleState.resumed);
  }

  /// The screens reload at once on resume; the minute starts over.
  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    _minute?.cancel();
    if (state != AppLifecycleState.resumed) return;
    _minute = Timer.periodic(const Duration(seconds: 60), (_) {
      final onAppointments = ref.read(mainTabIndexProvider) <= 1; // Home, Calendar
      if (onAppointments &&
          ModalRoute.isCurrentOf(context) != false &&
          !ref.read(offlineProvider)) {
        ref.read(appointmentsTickProvider.notifier).state++;
      }
    });
  }

  @override
  void dispose() {
    _retry.cancel();
    _minute?.cancel();
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  /// The check is on its way: one at a time (TECH-111).
  bool _checking = false;

  void _tick() {
    if (_checking) return;
    final missing = ref.read(currentMeProvider) == null;
    if (missing ? ref.read(meProvider).isLoading : !ref.read(offlineProvider)) {
      return;
    }
    // Back online reloads the profile with the screens, after the same pause.
    final offline = ref.read(offlineProvider);
    _checking = true;
    // Not through [meProvider]: a failed check must neither put it in error nor
    // blink the error on a screen that waits for the profile.
    ref.read(apiClientProvider).get<Object>('/v1/me').then((_) {
      if (mounted && !offline) _reloadMe();
    }).whenComplete(() => _checking = false).ignore();
  }

  /// The profile is missing, or a language chosen offline may not have reached
  /// the server: the load sends it (TECH-178).
  void _reloadMe() {
    final due = ref.read(currentMeProvider)?.locale !=
        ref.read(localeProvider).languageCode;
    if (due && !ref.read(meProvider).isLoading) {
      ref.invalidate(meProvider);
    }
  }

  /// What the start would have done with this answer, had it come in time.
  void _onMe(MeResponse? me) {
    if (me == null) return;
    _onboardingDue = me.profile.onboardingCompletedAt == null;
    _openOnboarding();
  }

  void _openOnboarding() {
    if (!mounted || !_onboardingDue || ModalRoute.isCurrentOf(context) == false) {
      return;
    }
    _onboardingDue = false;
    Navigator.of(context).pushAndRemoveUntil(
      MaterialPageRoute<void>(builder: (_) => const OnboardingFlow()),
      (_) => false,
    );
  }

  @override
  Widget build(BuildContext context) {
    ref.listen(currentMeProvider, (_, me) => _onMe(me));
    onBackOnline(ref, _reloadMe);
    // Rebuilds when the last route above closes; checked again after the frame,
    // the closing one may have opened another.
    if (ModalRoute.isCurrentOf(context) != false && _onboardingDue) {
      WidgetsBinding.instance.addPostFrameCallback((_) => _openOnboarding());
    }
    final index = ref.watch(mainTabIndexProvider);

    // «+» sticks out of the bar and must take taps there too: a parent passes
    // no taps to a child outside its bounds, so it lies over the Scaffold.
    return Stack(
      children: [
        Scaffold(
          backgroundColor: context.screenBg,
          body: SafeArea(
            bottom: false,
            child: IndexedStack(
              index: index,
              children: MainShell.tabs,
            ),
          ),
          extendBody: true,
          bottomNavigationBar: CompositedTransformTarget(
            link: _barLink,
            child: const _BottomNavBar(),
          ),
        ),
        CompositedTransformFollower(
          link: _barLink,
          targetAnchor: Alignment.topCenter,
          followerAnchor: Alignment.topCenter,
          offset: const Offset(0, AppSize.borderWidth + AppFab.top),
          child: const SheasyFab(),
        ),
      ],
    );
  }
}

class _BottomNavBar extends ConsumerWidget {
  const _BottomNavBar();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final selected = ref.watch(mainTabIndexProvider);
    final l10n = AppLocalizations.of(context);

    // Under the label: the system's bottom inset, at least 10 (TECH-121).
    // Not padding: that one is 0 while the keyboard is open.
    final below = max(10.0, MediaQuery.viewPaddingOf(context).bottom);

    return Container(
      height: 62 + below,
      // The tabs take 10 of it; the rest is a strip that takes the taps.
      padding: EdgeInsets.only(bottom: below - 10),
      decoration: BoxDecoration(
        color: context.surface,
        border: Border(top: BorderSide(color: context.surfaceBorder)),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.end,
        children: [
          _NavItem(
            key: const ValueKey('nav_tab_home'),
            icon: LucideIcons.house,
            label: l10n.nav_home,
            active: selected == 0,
            onTap: () =>
                ref.read(mainTabIndexProvider.notifier).state = 0,
          ),
          _NavItem(
            key: const ValueKey('nav_tab_calendar'),
            icon: LucideIcons.calendar,
            label: l10n.nav_calendar,
            active: selected == 1,
            onTap: () =>
                ref.read(mainTabIndexProvider.notifier).state = 1,
          ),
          const SizedBox(width: 80),
          _NavItem(
            key: const ValueKey('nav_tab_clients'),
            icon: LucideIcons.users,
            label: l10n.nav_clients,
            active: selected == 2,
            onTap: () =>
                ref.read(mainTabIndexProvider.notifier).state = 2,
          ),
          _NavItem(
            key: const ValueKey('nav_tab_settings'),
            icon: LucideIcons.settings,
            label: l10n.nav_settings,
            active: selected == 3,
            onTap: () =>
                ref.read(mainTabIndexProvider.notifier).state = 3,
          ),
        ],
      ),
    );
  }
}

class _NavItem extends StatelessWidget {
  final IconData icon;
  final String label;
  final bool active;
  final VoidCallback onTap;

  const _NavItem({
    super.key,
    required this.icon,
    required this.label,
    required this.active,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final color = active ? context.accentBlue : context.textSecondary;
    // As the iOS tab bar: the label grows only up to ×1.3 (D-215).
    final scaler =
        MediaQuery.textScalerOf(context).clamp(maxScaleFactor: 1.3);
    return Expanded(
      child: Semantics(
        button: true,
        selected: active,
        label: label,
        excludeSemantics: true,
        onTap: onTap,
        child: InkResponse(
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.only(bottom: 10),
            child: Column(
              mainAxisAlignment: MainAxisAlignment.end,
              children: [
                Icon(icon, size: 22, color: color),
                const SizedBox(height: 2),
                if (active)
                  FittedBox(
                    fit: BoxFit.scaleDown,
                    child: Text(
                      label,
                      textScaler: scaler,
                      style: AppTextStyles.navLabel().copyWith(color: color),
                    ),
                  )
                else
                  SizedBox(height: scaler.scale(13)),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
