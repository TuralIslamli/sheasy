import { createEvent, fireEvent, render, screen } from '@testing-library/react';
import { NextIntlClientProvider } from 'next-intl';
import userEvent from '@testing-library/user-event';
import { renderWithIntl } from '@/test-utils/render';
import { BookingForm } from '../BookingForm';
import type { PublicService, PublicSlot } from '@/lib/types';
import az from '../../../../messages/az.json';
import ru from '../../../../messages/ru.json';
import en from '../../../../messages/en.json';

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
      expect(screen.getByRole('alert')).toHaveTextContent(az.form.err_phone_not_az);
    });

    describe('a refused insertion is explained (TECH-142)', () => {
      const foreign = '+7 916 123 45 67';
      const refuse = async (text = foreign) => {
        await userEvent.click(phone());
        await userEvent.paste(text);
      };
      // Text put in at the cursor by the keyboard or autofill, without a paste event.
      const insert = (text: string) => {
        const { value, selectionStart: from } = phone();
        const next = value.slice(0, from!) + text + value.slice(from!);
        fireEvent(
          phone(),
          createEvent.input(phone(), {
            target: { value: next, selectionStart: from! + text.length, selectionEnd: from! + text.length },
            data: text,
            inputType: 'insertText',
          }),
        );
      };

      it.each([
        ['az', az, '501234567'],
        ['ru', ru, '50'],
        ['en', en, ''],
      ] as const)('in %s, whatever the field holds', async (locale, messages, national) => {
        render(
          <NextIntlClientProvider locale={locale} messages={messages}>
            <BookingForm
              service={service}
              slot={slot}
              date="2026-12-01"
              captchaRequired={false}
              submitting={false}
              banner={null}
              captchaResetToken={0}
              draft={{ ...full, national }}
              onChangeTime={() => {}}
              onSubmit={() => {}}
            />
          </NextIntlClientProvider>,
        );
        const input = screen.getByLabelText<HTMLInputElement>(messages.form.phone);
        const before = input.value;
        await userEvent.click(input);
        input.setSelectionRange(0, 1);
        await userEvent.paste(foreign);
        expect(input.value).toBe(before);
        expect([input.selectionStart, input.selectionEnd]).toEqual([0, before ? 1 : 0]);
        expect(screen.getAllByRole('alert')).toHaveLength(1);
        expect(screen.getByRole('alert')).toHaveTextContent(messages.form.err_phone_not_az);
        expect(screen.queryByText(messages.form.err_phone)).not.toBeInTheDocument();
      });

      describe.each(['501234567', '50', ''])('the field holds «%s»', (national) => {
        it.each([foreign, '+49 30 12345', '0049 30 12345', '5599988771', 'Leyla'])(
          '%s, with and without a paste event',
          async (text) => {
            const { unmount } = setup({ draft: { ...full, national } });
            await userEvent.click(phone());
            const before = marked();
            await userEvent.paste(text);
            expect(marked()).toBe(before);
            expect(screen.getByRole('alert')).toHaveTextContent(az.form.err_phone_not_az);
            unmount();

            setup({ draft: { ...full, national } });
            await userEvent.click(phone());
            insert(text);
            expect(marked()).toBe(before);
            expect(screen.getByRole('alert')).toHaveTextContent(az.form.err_phone_not_az);
          },
        );
      });

      it('autofill of a foreign number, an event without data', () => {
        setup({ draft: full });
        fireEvent.change(phone(), { target: { value: '+49 30 12345' } });
        expect(phone().value).toBe('50 123-45-67');
        expect(screen.getByRole('alert')).toHaveTextContent(az.form.err_phone_not_az);
      });

      it('does not block: the number of the field is sent', async () => {
        const { onSubmit } = setup({ draft: full });
        await refuse();
        expect(screen.getByRole('alert')).toHaveTextContent(az.form.err_phone_not_az);
        expect(phone()).toHaveAttribute('aria-invalid', 'false');
        const cta = screen.getByRole('button', { name: 'Qeydiyyatı təsdiqlə' });
        expect(cta).toBeEnabled();
        await userEvent.click(cta);
        expect(onSubmit.mock.calls[0][0]).toMatchObject({ national: '501234567' });
      });

      it('stays on blur and on a repeated refusal, goes with a change of the number', async () => {
        setup({ draft: { ...full, national: '50' } });
        await refuse();
        await userEvent.tab();
        expect(screen.getByRole('alert')).toHaveTextContent(az.form.err_phone_not_az);
        await refuse('Leyla');
        expect(screen.getByRole('alert')).toHaveTextContent(az.form.err_phone_not_az);
        await userEvent.keyboard('{Backspace}');
        expect(phone().value).toBe('5');
        expect(screen.queryByText(az.form.err_phone_not_az)).not.toBeInTheDocument();

        await refuse();
        expect(screen.getByText(az.form.err_phone_not_az)).toBeInTheDocument();
        await refuse('+994 55 999 88 77');
        expect(phone().value).toBe('55 999-88-77');
        expect(screen.queryByRole('alert')).not.toBeInTheDocument();
      });

      it('a typed tenth digit or letter is dropped without a word', async () => {
        setup({ draft: full });
        await userEvent.type(phone(), '8x');
        expect(phone().value).toBe('50 123-45-67');
        expect(screen.queryByRole('alert')).not.toBeInTheDocument();
      });

      it('a refusal keeps the error of the server: the number is the same', async () => {
        setup({ draft: full, serverFieldErrors: { phone: 'err_phone' } });
        await refuse();
        expect(screen.getByRole('alert')).toHaveTextContent(az.form.err_phone);
        expect(screen.getByRole('button', { name: 'Qeydiyyatı təsdiqlə' })).toBeDisabled();
      });

      it('the same number put in again keeps the error of the server, another one clears it', async () => {
        setup({ draft: full, serverFieldErrors: { phone: 'err_phone' } });
        const cta = screen.getByRole('button', { name: 'Qeydiyyatı təsdiqlə' });
        await refuse('+994 50 123 45 67');
        expect(phone().value).toBe('50 123-45-67');
        expect(screen.getByRole('alert')).toHaveTextContent(az.form.err_phone);
        expect(cta).toBeDisabled();
        // Autofill: an event without data.
        fireEvent.change(phone(), { target: { value: '+994501234567' } });
        expect(screen.getByRole('alert')).toHaveTextContent(az.form.err_phone);
        expect(cta).toBeDisabled();

        await refuse('+994 55 999 88 77');
        expect(phone().value).toBe('55 999-88-77');
        expect(screen.queryByRole('alert')).not.toBeInTheDocument();
        expect(cta).toBeEnabled();
      });

      it('the refused text is written nowhere', async () => {
        const logs = (['log', 'info', 'warn', 'error', 'debug'] as const).map((m) =>
          jest.spyOn(console, m).mockImplementation(() => {}),
        );
        setup({ draft: full });
        await refuse('Leyla 916');
        const written = JSON.stringify([
          { ...sessionStorage },
          { ...localStorage },
          document.cookie,
          window.location.href,
          logs.map((l) => l.mock.calls),
        ]);
        logs.forEach((l) => l.mockRestore());
        expect(screen.getByRole('alert')).toHaveTextContent(az.form.err_phone_not_az);
        expect(written).not.toMatch(/Leyla|916/);
      });
    });
  });

  it.each(['+994 50 123\u201345\u201367', '+994 50 123\u201445\u201467', '050 123\u221245\u221267'])(
    'a pasted number with dashes replaces the field: %s (TECH-160)',
    async (text) => {
      setup({ draft: { name: 'Leyla', national: '559998877', consent: true } });
      const phone = screen.getByLabelText<HTMLInputElement>('Telefon nömrəsi');
      await userEvent.click(phone);
      await userEvent.paste(text);
      expect(phone.value).toBe('50 123-45-67');
      expect(screen.queryByRole('alert')).not.toBeInTheDocument();
    },
  );

  // The window: the header ends at 100, the bar starts at 400.
  describe('the answer to a submit is scrolled into view (TECH-160)', () => {
    let message: [top: number, bottom: number];
    const scrollBy = jest.fn();
    beforeEach(() => {
      scrollBy.mockClear();
      window.scrollBy = scrollBy;
      jest.spyOn(Element.prototype, 'getBoundingClientRect').mockImplementation(function (this: Element) {
        const [top, bottom] =
          this.tagName === 'HEADER' ? [0, 100] : this.matches('[role=alert]') ? message : [400, 600];
        return { top, bottom } as DOMRect;
      });
    });
    afterEach(() => jest.restoreAllMocks());

    type FormProps = Partial<React.ComponentProps<typeof BookingForm>>;
    const open = () => {
      const ui = (props: FormProps) => (
        <NextIntlClientProvider locale="az" messages={az}>
          <header />
          <BookingForm
            service={service}
            slot={slot}
            date="2026-12-01"
            captchaRequired={false}
            submitting={false}
            banner={null}
            captchaResetToken={0}
            draft={{ name: 'Leyla', national: '501234567', consent: true }}
            onChangeTime={() => {}}
            onSubmit={() => {}}
            {...props}
          />
        </NextIntlClientProvider>
      );
      const { rerender } = render(ui({}));
      return async (answer: FormProps) => {
        await userEvent.click(screen.getByRole('button', { name: /təsdiqlə|cəhd et/ }));
        rerender(ui({ submitting: true, serverFieldErrors: {} }));
        rerender(ui(answer));
      };
    };

    it.each([
      ['under the bar', [450, 500], 124],
      ['under the header', [40, 80], -60],
      ['taller than the gap: from its first line', [450, 900], 350],
    ] as const)('%s', async (_name, rect, by) => {
      message = [...rect];
      const submit = open();
      await submit({ banner: 'network' });
      expect(scrollBy.mock.calls).toEqual([[0, by]]);
      await submit({ banner: 'network' });
      expect(scrollBy).toHaveBeenCalledTimes(2);
    });

    it('does not move a message in full view, nor a form without an error', async () => {
      message = [100, 400];
      const submit = open();
      await submit({});
      await submit({ banner: 'network' });
      expect(scrollBy).not.toHaveBeenCalled();
    });

    it('a number refused by the server: once, not again while the name is edited', async () => {
      message = [-50, -30];
      const submit = open();
      await submit({ serverFieldErrors: { phone: 'err_phone' } });
      expect(scrollBy.mock.calls).toEqual([[0, -150]]);
      await userEvent.type(screen.getByLabelText('Adınız'), 'a');
      expect(scrollBy).toHaveBeenCalledTimes(1);
    });

    it('goes to the banner, not to an older explanation under the phone', async () => {
      message = [450, 500];
      const submit = open();
      await userEvent.click(screen.getByLabelText('Telefon nömrəsi'));
      await userEvent.paste('+7 916 123 45 67');
      jest.mocked(Element.prototype.getBoundingClientRect).mockImplementation(function (this: Element) {
        const [top, bottom] =
          this.tagName === 'HEADER' ? [0, 100] : this.textContent === az.errors.error_generic ? [450, 500] : [400, 600];
        return { top, bottom } as DOMRect;
      });
      await submit({ banner: 'network' });
      expect(scrollBy.mock.calls).toEqual([[0, 124]]);
    });
  });

  it('the space key toggles the focused consent once (TECH-142)', async () => {
    setup();
    screen.getByRole('checkbox').focus();
    await userEvent.keyboard(' ');
    expect(screen.getByRole('checkbox')).toHaveAttribute('aria-checked', 'true');
  });

  it('a press on the consent moves no focus until the click, then the error shows (TECH-142)', async () => {
    setup();
    const user = userEvent.setup(); // keeps the button pressed between the calls
    await user.click(screen.getByLabelText('Adınız'));
    const consent = screen.getByRole('checkbox');
    await user.pointer({ keys: '[MouseLeft>]', target: consent });
    expect(screen.queryByRole('alert')).not.toBeInTheDocument();
    await user.pointer({ keys: '[/MouseLeft]', target: consent });
    expect(consent).toHaveAttribute('aria-checked', 'true');
    expect(consent).toHaveFocus();
    expect(screen.getByRole('alert')).toHaveTextContent('Adınızı yazın');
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
    expect(screen.getByText('45 dəq').parentElement).toHaveClass('text-primary');
  });
});
