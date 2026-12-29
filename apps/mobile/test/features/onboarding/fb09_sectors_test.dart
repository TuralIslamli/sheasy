// FB-09 QA (Idrak): 13 sectors = OpenAPI `Sector` 0.6.0 in the same order;
// every code has its own label in AZ / RU / EN (no silent fallback to «Digər»).
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sheasy/features/onboarding/presentation/sector_step.dart';
import 'package:sheasy/l10n/app_localizations.dart';

void main() {
  test('sectorCodes equal the OpenAPI Sector enum, same order', () {
    expect(sectorCodes, [
      'manicure', 'hair_cut', 'hair_color', 'eyelash', 'cosmetology', //
      'massage', 'makeup', 'barber', 'tattoo', 'fitness', 'yoga', 'pilates',
      'other',
    ]);
  });

  const expected = {
    'az': ['Fitnes', 'Yoqa', 'Pilates'],
    'ru': ['Фитнес', 'Йога', 'Пилатес'],
    'en': ['Fitness', 'Yoga', 'Pilates'],
  };
  for (final e in expected.entries) {
    test('${e.key}: new sector labels, all 13 labels distinct', () {
      final l = lookupAppLocalizations(Locale(e.key));
      expect([for (final c in ['fitness', 'yoga', 'pilates']) sectorLabel(l, c)], e.value);
      expect({for (final c in sectorCodes) sectorLabel(l, c)}, hasLength(13));
    });
  }
}
