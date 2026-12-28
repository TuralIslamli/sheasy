import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:sheasy/core/theme/text_styles.dart';
import 'package:sheasy/core/theme/tokens.dart';
import 'package:sheasy/core/widgets/reveal.dart';
import 'package:sheasy/core/widgets/state_message.dart';
import 'package:sheasy/features/calendar/domain/appointment.dart';
import 'package:sheasy/features/calendar/domain/appointments_providers.dart';
import 'package:sheasy/features/calendar/domain/new_bookings.dart';
import 'package:sheasy/features/home/presentation/widgets/new_bookings_block.dart';
import 'package:sheasy/l10n/app_localizations.dart';

/// Every new online booking (BOOK-04 rules 17–19). Closes itself after the
/// last one, as `UnclosedScreen` does.
class NewBookingsScreen extends ConsumerStatefulWidget {
  const NewBookingsScreen({super.key, required this.range, required this.now});

  /// Home moves it at midnight.
  final ValueListenable<DateRange> range;
  final DateTime Function() now;

  @override
  ConsumerState<NewBookingsScreen> createState() => _NewBookingsScreenState();
}

class _NewBookingsScreenState extends ConsumerState<NewBookingsScreen> {
  /// What is on the screen, with the rows that are going or gone.
  List<Appointment> _rows = const [];
  List<Appointment> _items = const [];

  @override
  Widget build(BuildContext context) => ValueListenableBuilder(
      valueListenable: widget.range,
      builder: (context, range, _) => _build(context, range));

  Widget _build(BuildContext context, DateRange range) {
    final l = AppLocalizations.of(context);
    final t = context.tokens;
    final now = widget.now();
    final async = ref.watch(appointmentsProvider(range));
    final fresh = newBookingsOf(async.valueOrNull ?? const [], now,
        ref.watch(seenBookingsProvider));
    // Under the card the rows wait, so the master sees which one goes.
    if (ModalRoute.isCurrentOf(context) != false) {
      final ids = {for (final a in fresh) a.id};
      _rows = [
        ...fresh,
        // The last one goes with the screen, without a motion of its own.
        if (fresh.isNotEmpty) ..._rows.where((a) => !ids.contains(a.id)),
      ];
      mergeSort(_rows, compare: (a, b) => a.startsAt.compareTo(b.startsAt));
      _items = fresh;
      if (async.hasValue && fresh.isEmpty) {
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (context.mounted && ModalRoute.of(context)!.isCurrent) {
            Navigator.of(context).pop();
          }
        });
      }
    }
    final shown = {for (final a in _items) a.id};
    Future<void> refresh() =>
        ref.read(appointmentsProvider(range).notifier).refresh();
    return Scaffold(
      backgroundColor: t.bgScreen,
      body: SafeArea(
        bottom: false,
        child: Column(children: [
          ConstrainedBox(
            constraints: const BoxConstraints(minHeight: 56),
            child: Row(children: [
              const SizedBox(width: AppSpace.s2),
              IconButton(
                tooltip: l.a11y_back,
                icon: Icon(LucideIcons.chevronLeft, color: t.textPrimary),
                onPressed: () => Navigator.of(context).maybePop(),
              ),
              Expanded(
                child: Text(
                    // Never «· 0» while the screen closes.
                    l.home_new_online_title(
                        '${_items.isEmpty ? 1 : _items.length}'),
                    style:
                        AppTextStyles.titleLg().copyWith(color: t.textPrimary)),
              ),
              const SizedBox(width: AppSpace.screenX),
            ]),
          ),
          Expanded(
            child: RefreshIndicator(
              onRefresh: refresh,
              child: ListView(
                physics: const AlwaysScrollableScrollPhysics(),
                padding: EdgeInsets.fromLTRB(
                    AppSpace.screenX,
                    AppSpace.s2,
                    AppSpace.screenX,
                    AppSpace.s6 + MediaQuery.paddingOf(context).bottom),
                children: [
                  if (async.hasError) ...[
                    StaleNotice(onRetry: refresh),
                    const SizedBox(height: AppSpace.s4),
                  ],
                  if (_rows.isNotEmpty)
                    NewBookingsCard(
                      child: Column(children: [
                        for (final a in _rows)
                          Reveal(
                            key: ValueKey(a.id),
                            child: shown.contains(a.id)
                                ? NewBookingRow(
                                    appointment: a,
                                    now: now,
                                    line: a.id != _items.first.id)
                                : null,
                          ),
                      ]),
                    ),
                ],
              ),
            ),
          ),
        ]),
      ),
    );
  }
}
