import { createEvent, fireEvent, screen } from '@testing-library/react';
import userEvent from '@testing-library/user-event';
import { renderWithIntl } from '@/test-utils/render';
import { BookingForm } from '../BookingForm';
import type { PublicService, PublicSlot } from '@/lib/types';

const service: PublicService = {
  id: 's1',
  name: 'Manikür',
  durationMinutes: 45,
  priceAmount: '30.00',
  currency: 'AZN',
};
const slot: PublicSlot = { startsAt: '2026-12-01T08:00:00Z', localTime: '12:00' };

function setup(
  props: Partial<React.ComponentProps<typeof BookingForm>> = {},
) {
  const onSubmit = jest.fn();
  const { unmount } = renderWithIntl(
    <BookingForm
      service={service}
      slot={slot}
      date="2026-12-01"
      captchaRequired={false}
      submitting={false}
      banner={null}
      captchaResetToken={0}
      onChangeTime={() => {}}
      onSubmit={onSubmit}
      {...props}
    />,
  );
  return { onSubmit, unmount };
}

describe('BookingForm', () => {
  it('keeps CTA disabled while invalid and does not submit', async () => {
    const { onSubmit } = setup();
    const cta = screen.getByRole('button', { name: 'Qeydiyyatı təsdiqlə' });
    expect(cta).toBeDisabled();

    // Invalid phone + no consent → still disabled.
    await userEvent.type(screen.getByLabelText('Telefon nömrəsi'), '12345');
    expect(cta).toBeDisabled();
    expect(onSubmit).not.toHaveBeenCalled();
  });

  it('keeps CTA disabled without a name and shows the error on blur', async () => {
    const { onSubmit } = setup();
    const nameInput = screen.getByLabelText('Adınız');
    expect(nameInput).toBeRequired();
    await userEvent.click(nameInput);
    await userEvent.type(screen.getByLabelText('Telefon nömrəsi'), '501234567');
    await userEvent.click(screen.getByRole('checkbox'));

    expect(screen.getByRole('alert')).toHaveTextContent('Adınızı yazın');
    // FB-08: the hint under the disabled CTA names the missing name as well.
    expect(screen.getAllByText('Adınızı yazın')).toHaveLength(2);
    expect(nameInput).toHaveAttribute('aria-invalid', 'true');
    expect(
      screen.getByRole('button', { name: 'Qeydiyyatı təsdiqlə' }),
    ).toBeDisabled();
    expect(onSubmit).not.toHaveBeenCalled();
  });

  it('accepts a name with digits and emoji', async () => {
    setup();
    await userEvent.type(screen.getByLabelText('Adınız'), 'Nərmin 2 🌸');
    await userEvent.type(screen.getByLabelText('Telefon nömrəsi'), '501234567');
    await userEvent.click(screen.getByRole('checkbox'));
    expect(
      screen.getByRole('button', { name: 'Qeydiyyatı təsdiqlə' }),
    ).toBeEnabled();
  });

  it('enables CTA and submits when name, phone + consent are valid', async () => {
    const { onSubmit } = setup();
    await userEvent.type(screen.getByLabelText('Adınız'), 'Leyla');
    await userEvent.type(
      screen.getByLabelText('Telefon nömrəsi'),
      '501234567',
    );
    await userEvent.click(screen.getByRole('checkbox'));

    const cta = screen.getByRole('button', { name: 'Qeydiyyatı təsdiqlə' });
    expect(cta).toBeEnabled();
    await userEvent.click(cta);

    expect(onSubmit).toHaveBeenCalledTimes(1);
    expect(onSubmit.mock.calls[0][0]).toMatchObject({
      national: '501234567',
      consent: true,
    });
  });

  it('normalizes a typed +994 number to the national part', async () => {
    setup();
    const input = screen.getByLabelText('Telefon nömrəsi') as HTMLInputElement;
    await userEvent.type(input, '+994500000001');
    expect(input.value).toBe('50 000-00-01');
  });

  it.each(['00994501234567', '+994501234567', '00994 50 123 45 67'])(
    'a pasted or typed %s gives the national part',
    async (value) => {
      setup();
      const input = screen.getByLabelText('Telefon nömrəsi') as HTMLInputElement;
      await userEvent.click(input);
      await userEvent.paste(value);
      expect(input.value).toBe('50 123-45-67');
      await userEvent.clear(input);
      await userEvent.type(input, value);
      expect(input.value).toBe('50 123-45-67');
    },
  );

  describe('the cursor stays at the edit (TECH-136)', () => {
    const phone = () => screen.getByLabelText('Telefon nömrəsi') as HTMLInputElement;
    const marked = () => {
      const { value, selectionStart: at } = phone();
      return `${value.slice(0, at!)}|${value.slice(at!)}`;
    };
    const at = (n: number) => ({ initialSelectionStart: n, initialSelectionEnd: n });
    const full = { name: 'Aysel', national: '501234567', consent: true };

    it('Backspace, then the right digit', async () => {
      setup({ draft: full });
      await userEvent.type(phone(), '{Backspace}', at(4));
      expect(marked()).toBe('50| 234-56-7');
      await userEvent.keyboard('9');
      expect(marked()).toBe('50 9|23-45-67');
    });

    it('Delete, also in front of a separator', async () => {
      setup({ draft: full });
      await userEvent.type(phone(), '{Delete}', at(3));
      expect(marked()).toBe('50 |234-56-7');
      await userEvent.keyboard('9');
      expect(marked()).toBe('50 9|23-45-67');
      await userEvent.type(phone(), '{Delete}', at(2));
      expect(marked()).toBe('50 |923-45-67');
      await userEvent.keyboard('{Delete}');
      expect(marked()).toBe('50 |234-56-7');
    });

    it('a full number takes no more digits', async () => {
      setup({ draft: full });
      await userEvent.type(phone(), '8', at(4));
      expect(marked()).toBe('50 1|23-45-67');
      await userEvent.paste('567');
      expect(marked()).toBe('50 1|23-45-67');
    });

    describe.each([
      ['+994 55 999 88 77'],
      ['0559998877'],
      ['994559998877'],
      ['(055) 999-88-77'],
      ['559998877'],
      ['055.999.88.77'],
      ['\u202A+994 55 999 88 77\u202C'], // iOS wraps numbers in direction marks
    ])('a complete number %s replaces the whole field', (text) => {
      it.each([
        ['at the end', 12, 12],
        ['in the middle', 4, 4],
        ['at the start', 0, 0],
        ['over a selected part', 3, 6],
      ])('%s', async (_l, from, to) => {
        setup({ draft: full });
        await userEvent.click(phone());
        phone().setSelectionRange(from, to);
        await userEvent.paste(text);
        expect(marked()).toBe('55 999-88-77|');
      });
    });

    it('a complete number put in by the keyboard, without a paste event', () => {
      setup({ draft: full });
      const typed = createEvent.input(phone(), {
        target: { value: '50 123-45-67+994559998877' },
        data: '+994559998877',
        inputType: 'insertText',
      });
      fireEvent(phone(), typed);
      expect(marked()).toBe('55 999-88-77|');
    });

    it.each(['5599988776', '+7 916 123 45 67', '055 999 88 77, 050 111 22 33'])(
      '%s is not a number: a full field stays',
      async (text) => {
        setup({ draft: full });
        await userEvent.click(phone());
        phone().setSelectionRange(4, 4);
        await userEvent.paste(text);
        expect(marked()).toBe('50 1|23-45-67');
      },
    );

    it('a number pasted over the old one replaces it', async () => {
      setup({ draft: full });
      await userEvent.type(phone(), '{Backspace}', { initialSelectionStart: 0, initialSelectionEnd: 12 });
      await userEvent.paste('055 999 88 77');
      expect(marked()).toBe('55 999-88-77|');
    });

    it('a pasted number that does not fit is refused with the error', async () => {
      setup({ draft: { ...full, national: '50' } });
      await userEvent.click(phone());
      await userEvent.paste('+7 916 123 45 67');
      expect(marked()).toBe('50|');
      expect(screen.getByText('Mobil nömrəni düzgün daxil edin')).toBeInTheDocument();
    });
  });

  it('opens the policy in a new tab, so the filled form stays (TECH-136)', () => {
    setup();
    const link = screen.getByRole('link', { name: 'Məxfilik siyasəti' });
    expect(link).toHaveAttribute('target', '_blank');
    expect(link).toHaveAttribute('rel', 'noopener noreferrer');
  });

  it('masks the phone as the user types', async () => {
    setup();
    const input = screen.getByLabelText('Telefon nömrəsi') as HTMLInputElement;
    await userEvent.type(input, '501234567');
    expect(input.value).toBe('50 123-45-67');
  });

  it('shows the generic limit banner', () => {
    setup({ banner: 'limit' });
    expect(
      screen.getByText('İndi online yazılmaq alınmadı. Ustaya özünüz bildiyiniz yolla yazın'),
    ).toBeInTheDocument();
  });

  it('shows the network banner with a retry label on the CTA', () => {
    setup({ banner: 'network' });
    expect(
      screen.getByText('Xəta baş verdi. Yenidən cəhd edin'),
    ).toBeInTheDocument();
    expect(
      screen.getByRole('button', { name: 'Yenidən cəhd et' }),
    ).toBeInTheDocument();
  });

  it('consent checkbox is not pre-ticked', () => {
    setup();
    expect(screen.getByRole('checkbox')).toHaveAttribute(
      'aria-checked',
      'false',
    );
  });

  it('disabled CTA says what is missing', async () => {
    setup();
    // The first missing thing in field order (D-176).
    expect(screen.getByText('Adınızı yazın')).toBeInTheDocument();

    await userEvent.type(screen.getByLabelText('Adınız'), 'Aysel');
    expect(
      screen.getByText('Telefon nömrəsini yazın və razılığı qeyd edin'),
    ).toBeInTheDocument();

    await userEvent.type(screen.getByLabelText('Telefon nömrəsi'), '501234567');
    expect(screen.getByText('Razılığı qeyd edin')).toBeInTheDocument();

    await userEvent.click(screen.getByRole('checkbox'));
    expect(screen.queryByText('Razılığı qeyd edin')).not.toBeInTheDocument();
  });

  it('hint: a wrong name, then only the phone missing', () => {
    const draft = { name: 'A', national: '501234567', consent: true };
    const { unmount } = setup({ draft });
    expect(screen.getByText('Adınızı düzgün daxil edin')).toBeInTheDocument();
    unmount();
    setup({ draft: { ...draft, name: 'Aysel', national: '' } });
    expect(screen.getByText('Telefon nömrəsini yazın')).toBeInTheDocument();
  });

  it.each([
    { submitting: true },
    { banner: 'limit' },
    { banner: 'unavailable' },
    { banner: 'maybe_booked' },
    { banner: 'rejected' },
  ] as const)('no hint with %p', (props) => {
    setup(props);
    expect(screen.queryByText('Adınızı yazın')).not.toBeInTheDocument();
  });

  it('summary line uses text-primary (AA on surfaceRaised)', () => {
    setup();
    expect(screen.getByText(/12:00 · 45 dəq/)).toHaveClass('text-primary');
  });
});
