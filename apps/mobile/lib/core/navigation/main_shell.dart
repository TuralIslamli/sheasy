import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:sheasy/core/navigation/bir_click_fab.dart';
import 'package:sheasy/core/theme/colors.dart';
import 'package:sheasy/core/theme/text_styles.dart';
import 'package:sheasy/features/calendar/presentation/calendar_screen.dart';
import 'package:sheasy/features/home/presentation/home_screen.dart';
import 'package:sheasy/features/settings/presentation/settings_screen.dart';
import 'package:sheasy/l10n/app_localizations.dart';

final mainTabIndexProvider = StateProvider<int>((_) => 0);

class MainShell extends ConsumerWidget {
  const MainShell({super.key});

  static const tabs = <Widget>[
    HomeScreen(),
    CalendarScreen(),
    _PlaceholderScreen(labelKey: _Label.finance),
    SettingsScreen(),
  ];

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final index = ref.watch(mainTabIndexProvider);

    return Scaffold(
      backgroundColor: context.screenBg,
      body: SafeArea(
        bottom: false,
        child: IndexedStack(
          index: index,
          children: tabs,
        ),
      ),
      extendBody: true,
      bottomNavigationBar: const _BottomNavBar(),
    );
  }
}

enum _Label { home, calendar, finance, settings }

class _PlaceholderScreen extends StatelessWidget {
  final _Label labelKey;
  const _PlaceholderScreen({required this.labelKey});

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final label = switch (labelKey) {
      _Label.home => l10n.nav_home,
      _Label.calendar => l10n.nav_calendar,
      _Label.finance => l10n.nav_finance,
      _Label.settings => l10n.nav_settings,
    };
    return Container(
      color: context.screenBg,
      alignment: Alignment.center,
      child: Text(
        label,
        style: AppTextStyles.sectionLabel().copyWith(color: context.textSecondary),
      ),
    );
  }
}

class _BottomNavBar extends ConsumerWidget {
  const _BottomNavBar();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final selected = ref.watch(mainTabIndexProvider);
    final l10n = AppLocalizations.of(context);

    return Container(
      height: 72,
      decoration: BoxDecoration(
        color: context.surface,
        border: Border(top: BorderSide(color: context.surfaceBorder)),
      ),
      child: Stack(
        clipBehavior: Clip.none,
        children: [
          Row(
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
                key: const ValueKey('nav_tab_finance'),
                icon: LucideIcons.fileText,
                label: l10n.nav_finance,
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
          const Positioned(
            top: -16,
            left: 0,
            right: 0,
            child: Center(child: BirClickFab()),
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
    return Expanded(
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
                Text(
                  label,
                  style: AppTextStyles.navLabel().copyWith(color: color),
                )
              else
                const SizedBox(height: 13),
            ],
          ),
        ),
      ),
    );
  }
}
