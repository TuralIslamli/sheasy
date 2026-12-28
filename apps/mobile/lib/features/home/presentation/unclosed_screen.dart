import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:sheasy/core/theme/text_styles.dart';
import 'package:sheasy/core/theme/tokens.dart';
import 'package:sheasy/core/widgets/state_message.dart';
import 'package:sheasy/core/widgets/whole_words.dart';
import 'package:sheasy/features/calendar/domain/appointments_providers.dart';
import 'package:sheasy/features/home/presentation/widgets/unclosed_block.dart';
import 'package:sheasy/l10n/app_localizations.dart';

/// «Hamısı»: every unclosed appointment (FB-13b rule 15). Closes itself after
/// the last one.
class UnclosedScreen extends ConsumerWidget {
  const UnclosedScreen({super.key, required this.range, required this.now});

  /// Home moves it at midnight.
  final ValueListenable<DateRange> range;
  final DateTime Function() now;

  @override
  Widget build(BuildContext context, WidgetRef ref) => ValueListenableBuilder(
      valueListenable: range, builder: (_, range, __) => _build(context, ref, range));

  Widget _build(BuildContext context, WidgetRef ref, DateRange range) {
    final l = AppLocalizations.of(context);
    final t = context.tokens;
    final now = this.now();
    final async = ref.watch(appointmentsProvider(range));
    final items = unclosedOf(async.valueOrNull ?? const [], now);
    Future<void> refresh() =>
        ref.read(appointmentsProvider(range).notifier).refresh();
    // Checked again when a sheet above closes, as the shell does.
    if (ModalRoute.isCurrentOf(context) != false &&
        async.hasValue &&
        items.isEmpty) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (context.mounted && ModalRoute.of(context)!.isCurrent) {
          Navigator.of(context).pop();
        }
      });
    }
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
                child: WholeWords(l.home_unclosed_title(items.length),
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
                  if (items.isNotEmpty)
                    UnclosedCard(items: items, range: range, now: now),
                ],
              ),
            ),
          ),
        ]),
      ),
    );
  }
}
