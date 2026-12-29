import az from '../../../messages/az.json';
import ru from '../../../messages/ru.json';
import en from '../../../messages/en.json';

// TECH-22 / TECH-43: new and changed texts exist in all three languages.
it.each([
  ['az', az],
  ['ru', ru],
  ['en', en],
])('%s has the «call the master» text and an isolated client name', (_l, m) => {
  expect(m.errors.maybe_booked).toEqual(expect.any(String));
  expect(m.errors.maybe_booked.length).toBeGreaterThan(0);
  expect(m.errors.service_unavailable.length).toBeGreaterThan(0);
  expect(m.errors.rejected.length).toBeGreaterThan(0);
  expect(m.confirmation.confirmed_sub).toContain('<bdi>{name}</bdi>');
});

// TECH-142: word for word the text of the app (TECH-75).
it.each([
  ['az', az, 'Azərbaycan nömrəsi lazımdır: +994 və 9 rəqəm'],
  ['ru', ru, 'Нужен номер Азербайджана: +994 и 9 цифр'],
  ['en', en, 'Azerbaijani number needed: +994 and 9 digits'],
])('%s text for a refused paste', (_l, m, text) => {
  expect(m.form.err_phone_not_az).toBe(text);
});

// D-129: the form-step banners show no master phone, so they must not ask to call.
it.each([
  ['az', az, /zəng/i],
  ['ru', ru, /звон/i],
  ['en', en, /call/i],
])('%s form banners do not promise a call', (_l, m, call) => {
  expect(m.errors.maybe_booked).not.toMatch(call);
  expect(m.errors.limit_generic).not.toMatch(call);
});

// TECH-136: the text also reaches a client who has never booked.
it.each([
  ['az', az, /limit|əlavə/i],
  ['ru', ru, /лимит|новой/i],
  ['en', en, /limit|more/i],
])('%s limit text does not speak of a limit or another booking', (_l, m, words) => {
  expect(m.errors.limit_generic).not.toMatch(words);
});

// TECH-142: the words are the same, only a soft hyphen (U+00AD) and <w> are added.
it.each([
  [az.confirmation.confirmed, '<w>Qeydiyya\u00ADtınız</w> təsdiqləndi'],
  [ru.confirmation.confirmed, 'Ваша запись <w>подтверж\u00ADдена</w>'],
  [ru.form.consent_link, 'Политика <w>конфиденци\u00ADальности</w>'],
  // TECH-160
  [ru.legal.privacy, 'Политика <w>конфиден\u00ADци\u00ADальности</w>'],
  [ru.legal.terms, 'Условия <w>исполь\u00ADзования</w>'],
])('a long word may split in one place: %s', (text, expected) => {
  expect(text).toBe(expected);
});

// TECH-167: the browser bundle has no ICU skeleton parser (next.config.mjs).
it.each([
  ['az', az],
  ['ru', ru],
  ['en', en],
])('%s has no ICU skeletons (`::`)', (_l, m) => {
  expect(JSON.stringify(m)).not.toContain('::');
});
