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
  expect(m.confirmation.confirmed_sub).toContain('<bdi>{name}</bdi>');
});
