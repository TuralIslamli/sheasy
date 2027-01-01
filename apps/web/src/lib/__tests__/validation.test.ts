import {
  hasContactInName,
  isValidName,
  validateBookingForm,
  isBookingFormValid,
} from '../validation';

describe('isValidName', () => {
  it('accepts normal names including Azerbaijani letters', () => {
    expect(isValidName('Leyla')).toBe(true);
    expect(isValidName('Günel Əliyeva')).toBe(true);
    expect(isValidName("O'Brien")).toBe(true);
  });

  it('rejects single characters', () => {
    expect(isValidName('A')).toBe(false);
  });

  it('accepts any visible characters (Tural 22.12)', () => {
    expect(isValidName('Kamran 2')).toBe(true);
    expect(isValidName('Leyla (salon)')).toBe(true);
    expect(isValidName('Nərmin 🌸')).toBe(true);
  });

  it('counts length in code points (emoji = 1)', () => {
    expect(isValidName('a'.repeat(59) + '🌸')).toBe(true); // 60 code points
    expect(isValidName('a'.repeat(60) + '🌸')).toBe(false); // 61
    expect(isValidName('🌸🌸')).toBe(true);
  });

  it('checks length after trim', () => {
    expect(isValidName('  A  ')).toBe(false);
    expect(isValidName('  Al  ')).toBe(true);
  });

  it('rejects too long', () => {
    expect(isValidName('a'.repeat(61))).toBe(false);
  });
});

describe('hasContactInName (PO 22.12, D-140)', () => {
  it.each([
    'Leyla https://salon.az',
    'Leyla WWW.salon.az',
    'HTTP://salon.az',
    'wWw.salon',
    'Leyla+994501234567',
    'leyla@salon',
    'Leyla ＠salon', // full-width, NFKC like the server
    'ｗｗｗ．salon',
    'Leyla 0501234567',
    'Aysel 0501234567',
    'Leyla 1234567',
    'Leyla １２３４５６７', // full-width digits
    // D-140: 7+ digits with only spaces or dashes between them
    'Leyla 050 123 45 67',
    'Leyla 050-123-45-67',
    '(050) 123-45-67',
    'Leyla 050\u00A0123\u2013 45 67', // no-break space, en dash
  ])('finds a link, @ or phone number in %s', (name) => {
    expect(hasContactInName(name)).toBe(true);
  });

  it.each([
    'Leyla',
    'Ley\u200Bla',
    'Leyla 123456',
    'Leyla １２３４５６',
    // D-140: dots, brackets, colons and letters break the digit run
    'Leyla 15.30-16.00',
    'Aysel 12 34 56',
    'Kamran (3-cü mərtəbə) 2',
    '12:30 Leyla 45 67',
    'www salon',
    'Leyla (salon) 2',
    'Nərmin 🌸',
    '🌸💅👩‍👧',
  ])('finds nothing in %s', (name) => {
    expect(hasContactInName(name)).toBe(false);
  });
});

describe('validateBookingForm', () => {
  it('requires the name', () => {
    expect(
      validateBookingForm({ name: '  ', national: '501234567', consent: true }),
    ).toEqual({ name: 'err_name_required' });
    expect(
      validateBookingForm({ name: 'Ali', national: '501234567', consent: true }),
    ).toEqual({});
  });

  it('flags invalid name, phone and missing consent together', () => {
    const errors = validateBookingForm({
      name: 'A',
      national: '12345678',
      consent: false,
    });
    expect(errors.name).toBe('err_name');
    expect(errors.phone).toBe('err_phone');
    expect(errors.consent).toBe('err_consent');
  });

  it('isBookingFormValid is false until name, phone + consent are valid', () => {
    expect(
      isBookingFormValid({ name: 'Ali', national: '501234567', consent: false }),
    ).toBe(false);
    expect(
      isBookingFormValid({ name: '', national: '501234567', consent: true }),
    ).toBe(false);
    expect(
      isBookingFormValid({ name: 'Ali', national: '501234567', consent: true }),
    ).toBe(true);
  });
});
