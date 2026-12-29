import 'dart:ui' show lerpDouble;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:sheasy/core/navigation/main_tab.dart';
import 'package:sheasy/core/providers/plan_provider.dart';
import 'package:sheasy/core/theme/tokens.dart';
import 'package:sheasy/core/time/baku_time.dart';
import 'package:sheasy/features/appointment_form/presentation/appointment_form_sheet.dart';
import 'package:sheasy/features/calendar/domain/appointments_providers.dart';
import 'package:sheasy/features/calendar/presentation/widgets/calendar_labels.dart';
import 'package:sheasy/l10n/app_localizations.dart';

/// The central «+» button «Linza» (FB-16), specs/screens/C-bottom-bar-fab.md.
class SheasyFab extends ConsumerStatefulWidget {
  const SheasyFab({super.key});

  @override
  ConsumerState<SheasyFab> createState() => _SheasyFabState();
}

class _SheasyFabState extends ConsumerState<SheasyFab>
    with SingleTickerProviderStateMixin {
  /// 0 at rest, 1 pressed.
  late final _press = AnimationController(vsync: this)
    // A quick tap: the way back starts once the way down is over.
    ..addStatusListener((s) {
      if (s == AnimationStatus.completed && !_held) _up();
    });
  bool _held = false;

  bool get _still => MediaQuery.disableAnimationsOf(context);
  Duration get _time => _still ? Duration.zero : AppFab.press;

  void _down() {
    _held = true;
    _press.animateTo(1, duration: _time, curve: Curves.easeOut);
  }

  void _up() => _press.animateBack(0, duration: _time, curve: Curves.easeOut);

  void _release() {
    _held = false;
    if (_press.isCompleted) _up();
  }

  @override
  void dispose() {
    _press.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final isPro = ref.watch(isProProvider);

    void open() => openAddAppointmentSheet(
          context,
          // The Calendar tab: its selected day (D-215).
          day: ref.read(mainTabIndexProvider) == 1
              ? ref.read(calendarFocusDayProvider)
              : null,
        );

    // On the Calendar the screen reader also hears the day «+» would book.
    final l10n = AppLocalizations.of(context);
    var label = l10n.appt_new;
    if (ref.watch(mainTabIndexProvider) == 1) {
      final day = ref.watch(calendarFocusDayProvider) ?? bakuToday();
      label = '$label, ${CalendarLabels(l10n).dayMonth(day)}';
    }

    return Semantics(
      button: true,
      label: label,
      excludeSemantics: true,
      onTap: open,
      // The tap itself allows 18 px of slip, also past the edge.
      child: Listener(
        onPointerMove: (e) {
          if (_held && !(Offset.zero & context.size!).contains(e.localPosition)) {
            _release();
          }
        },
        child: GestureDetector(
          onTapDown: (_) => _down(),
          onTapUp: (_) {
            if (!_held) return;
            _release();
            open();
          },
          onTapCancel: _release,
          behavior: HitTestBehavior.opaque,
          child: SizedBox.square(
            dimension: AppFab.box,
            child: AnimatedBuilder(
              animation: _press,
              builder: (context, _) => _Linza(
                press: _press.value,
                still: _still,
                isPro: isPro,
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// [press] 0..1; [still]: only the colours follow it.
class _Linza extends StatelessWidget {
  const _Linza({required this.press, required this.still, required this.isPro});

  final double press;
  final bool still;
  final bool isPro;

  @override
  Widget build(BuildContext context) {
    final ring = context.fabRing;
    final lens = isPro ? AppFabLens.pro : AppFabLens.free;
    final shift = still ? 0.0 : press;
    final scale = 1 - (1 - AppFab.pressScale) * shift;
    Color faded(Color c, double by) => c.withValues(alpha: c.a * by);

    return Stack(
      children: [
        _circle(
          ring.inset,
          LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: [ring.top, ring.bottom],
          ),
          shadow: BoxShadow.lerpList(ring.shadowRest, ring.shadowPressed, press),
        ),
        _circle(AppFab.grooveInset, null, color: ring.groove),
        _circle(
          AppFab.lensInset,
          RadialGradient(
            center: Alignment(0, lerpDouble(-0.3, 0.4, press)!),
            radius: 0.7,
            stops: const [0, 0.5, 1],
            colors: [
              for (var i = 0; i < 3; i++)
                Color.lerp(lens.rest[i], lens.pressed[i], press)!,
            ],
          ),
          scale: scale,
        ),
        _circle(
          AppFab.lensInset,
          RadialGradient(
            center: const Alignment(0, 1.08),
            radius: 0.4,
            colors: [
              faded(lens.reflection, 1 - press),
              faded(lens.reflection, 0),
            ],
          ),
        ),
        Positioned(
          left: 15,
          top: 7 + shift,
          width: 30,
          height: 13,
          child: DecoratedBox(
            decoration: ShapeDecoration(
              shape: const OvalBorder(),
              gradient: LinearGradient(
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
                colors: [
                  faded(AppFab.glossTop, 1 - 0.75 * press),
                  faded(AppFab.glossBottom, 1 - 0.75 * press),
                ],
              ),
            ),
          ),
        ),
        Center(
          child: Transform.scale(
            scale: scale,
            child: Icon(
              isPro ? LucideIcons.mic : LucideIcons.plus,
              size: 26,
              color: lens.icon,
              shadows: [
                Shadow(
                  color: lens.iconShadow,
                  offset: const Offset(0, 1),
                  blurRadius: 1,
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }

  Widget _circle(double inset, Gradient? gradient,
          {Color? color, List<BoxShadow>? shadow, double scale = 1}) =>
      Positioned.fill(
        child: Padding(
          padding: EdgeInsets.all(inset),
          child: Transform.scale(
            scale: scale,
            child: DecoratedBox(
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: color,
                gradient: gradient,
                boxShadow: shadow,
              ),
            ),
          ),
        ),
      );
}

/// SHEASY tap → manual appointment form (UI-26). Long press stays the Free
/// stub (unchanged). [day] preselects the date (the Calendar tab).
void openAddAppointmentSheet(BuildContext context, {DateTime? day}) =>
    showAppointmentForm(context, day: day);
