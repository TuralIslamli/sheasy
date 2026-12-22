import { screen } from '@testing-library/react';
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
  renderWithIntl(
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
  return { onSubmit };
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

  it('enables CTA and submits when phone + consent are valid', async () => {
    const { onSubmit } = setup();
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

  it('masks the phone as the user types', async () => {
    setup();
    const input = screen.getByLabelText('Telefon nömrəsi') as HTMLInputElement;
    await userEvent.type(input, '501234567');
    expect(input.value).toBe('50 123-45-67');
  });

  it('shows the generic limit banner', () => {
    setup({ banner: 'limit' });
    expect(
      screen.getByText('Qeyd limiti keçilib. Əlavə qeyd üçün ustaya özünüz bildiyiniz yolla yazın'),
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
    expect(
      screen.getByText('Telefon nömrəsini yazın və razılığı qeyd edin'),
    ).toBeInTheDocument();

    await userEvent.type(screen.getByLabelText('Telefon nömrəsi'), '501234567');
    expect(screen.getByText('Razılığı qeyd edin')).toBeInTheDocument();

    await userEvent.click(screen.getByRole('checkbox'));
    expect(screen.queryByText('Razılığı qeyd edin')).not.toBeInTheDocument();
  });

  it('summary line uses text-primary (AA on surfaceRaised)', () => {
    setup();
    expect(screen.getByText(/12:00 · 45 dəq/)).toHaveClass('text-primary');
  });
});
