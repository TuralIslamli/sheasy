import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sheasy/core/api/api_models.dart' show Client, ClientRef;
import 'package:sheasy/core/theme/app_theme.dart';
import 'package:sheasy/core/time/baku_time.dart';
import 'package:sheasy/features/appointment_form/presentation/client_picker.dart';
import 'package:sheasy/features/calendar/domain/appointment.dart';
import 'package:sheasy/features/calendar/presentation/widgets/appointment_card.dart';
import 'package:sheasy/features/clients/domain/client_format.dart';
import 'package:sheasy/features/clients/presentation/widgets/client_list_item.dart';
import 'package:sheasy/l10n/app_localizations.dart';

import '../../test_me.dart';

/// Leyla (AUD-05): client names may start with an emoji now; initials must
/// take a whole code point, or `Text` gets half a surrogate pair.
const names = ['🌸 Nərmin', '👩‍👧 Aysel'];

bool wellFormed(String s) {
  for (var i = 0; i < s.length; i++) {
    final u = s.codeUnitAt(i);
    if (u >= 0xD800 && u <= 0xDBFF) {
      if (i + 1 >= s.length) return false;
      final next = s.codeUnitAt(++i);
      if (next < 0xDC00 || next > 0xDFFF) return false;
    } else if (u >= 0xDC00 && u <= 0xDFFF) {
      return false;
    }
  }
  return true;
}

Appointment appointmentOf(String name) => Appointment(
      id: name,
      clientId: 'c',
      clientName: name,
      clientPhone: null,
      serviceId: null,
      serviceName: 'Manikür',
      durationMinutes: 60,
      priceAmount: '30.00',
      currency: 'AZN',
      startsAt: DateTime.utc(2026, 12, 2, 6),
      endsAt: DateTime.utc(2026, 12, 2, 7),
      status: AppointmentStatus.scheduled,
      source: AppointmentSource.manual,
      bookedName: null,
      notes: null,
    );

Client clientOf(String name) => Client(
      id: name,
      name: name,
      visitsCount: 0,
      totalSpentAmount: '0.00',
      currency: 'AZN',
      createdAt: DateTime.utc(2026, 11, 1),
      updatedAt: DateTime.utc(2026, 11, 1),
    );

void main() {
  setUpAll(initBakuTime);

  test('initials take the first code point of each word', () {
    expect(initialsOf('🌸 Nərmin'), '🌸N');
    expect(initialsOf('👩‍👧 Aysel'), '👩A');
    expect(appointmentOf('🌸 Nərmin').initials, '🌸N');
    for (final n in names) {
      expect(wellFormed(initialsOf(n)), isTrue, reason: n);
    }
  });

  testWidgets('appointment card, client list item and picker row render emoji '
      'names without exceptions', (tester) async {
    await tester.binding.setSurfaceSize(const Size(390, 1200));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await tester.pumpWidget(ProviderScope(
      overrides: [meOverride],
      child: MaterialApp(
        locale: const Locale('az'),
        theme: AppTheme.light,
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: Scaffold(
          body: SingleChildScrollView(
            child: Column(children: [
              for (final n in names) ...[
                AppointmentCard(appointment: appointmentOf(n), onTap: () {}),
                ClientListItem(client: clientOf(n), onTap: () {}),
                ClientPicker(
                  value: ExistingClient(ClientRef(id: n, name: n)),
                  onChanged: (_) {},
                ),
              ],
            ]),
          ),
        ),
      ),
    ));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    for (final n in names) {
      expect(find.text(n), findsNWidgets(3), reason: n);
    }
    expect(find.text('🌸N'), findsNWidgets(3));
    expect(find.text('👩A'), findsNWidgets(3));
  });
}
