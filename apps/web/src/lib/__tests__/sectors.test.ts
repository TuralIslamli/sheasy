import { readFileSync } from 'fs';
import { join } from 'path';
import az from '../../../messages/az.json';
import ru from '../../../messages/ru.json';
import en from '../../../messages/en.json';

// FB-09: every OpenAPI `Sector` code has a label in az/ru/en, same order, nothing extra.
const openapi = readFileSync(join(__dirname, '../../../../../specs/api.openapi.yaml'), 'utf8');
const apiSectors = /\n {4}Sector:\n {6}type: string\n {6}enum: \[([^\]]+)\]/
  .exec(openapi)![1]
  .split(',')
  .map((s) => s.trim());

describe('sector labels', () => {
  it('OpenAPI Sector has the 13 codes of FB-09', () => {
    expect(apiSectors).toHaveLength(13);
    expect(apiSectors.slice(-4)).toEqual(['fitness', 'yoga', 'pilates', 'other']);
  });

  it.each([
    ['az', az],
    ['ru', ru],
    ['en', en],
  ])('%s messages list exactly the OpenAPI sectors', (_, m) => {
    expect(Object.keys(m.sectors)).toEqual(apiSectors);
  });

  it('labels of the new sectors match the decision', () => {
    expect([az, ru, en].map((m) => [m.sectors.fitness, m.sectors.yoga, m.sectors.pilates])).toEqual([
      ['Fitnes', 'Yoqa', 'Pilates'],
      ['Фитнес', 'Йога', 'Пилатес'],
      ['Fitness', 'Yoga', 'Pilates'],
    ]);
  });
});
