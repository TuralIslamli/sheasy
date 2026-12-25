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
