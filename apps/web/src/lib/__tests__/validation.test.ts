import {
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

  it('rejects digits', () => {
    expect(isValidName('Ivan123')).toBe(false);
  });

  it('rejects too long', () => {
    expect(isValidName('a'.repeat(61))).toBe(false);
  });
});

describe('validateBookingForm', () => {
  it('passes when name is empty (optional) but phone + consent valid', () => {
    const errors = validateBookingForm({
      name: '',
      national: '501234567',
      consent: true,
    });
    expect(errors).toEqual({});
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

  it('isBookingFormValid is false until phone + consent are valid', () => {
    expect(
      isBookingFormValid({ name: '', national: '501234567', consent: false }),
    ).toBe(false);
    expect(
      isBookingFormValid({ name: '', national: '501234567', consent: true }),
    ).toBe(true);
  });
});
