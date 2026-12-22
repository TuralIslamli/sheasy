import { useId, type ReactNode } from 'react';
import { useTranslations } from 'next-intl';
import { MapPin } from 'lucide-react';

interface Props {
  /** null or missing (closed, not set, older server) → nothing is rendered. */
  address?: string | null;
}

/** FB-11, step 1: a full-width row under the master block. */
export function MasterAddress({ address }: Props) {
  const id = useId();
  if (!address) return null;
  // data-nosnippet: a search result must not quote an address the master may close later.
  return (
    <div data-nosnippet="" className="mt-3 flex items-start gap-2">
      <MapPin className="h-5 w-5 shrink-0 text-secondary" aria-hidden="true" />
      <div className="min-w-0 flex-1">
        <p id={id} className="text-sm [overflow-wrap:anywhere]">
          <bdi>{address}</bdi>
        </p>
        <MapLink
          address={address}
          describedBy={id}
          className="text-sm font-medium text-accent underline underline-offset-2"
        />
      </div>
    </div>
  );
}

/** FB-11, confirmation: a card before the master's phone. */
export function AddressCard({ address }: Props) {
  const t = useTranslations('confirmation');
  const id = useId();
  if (!address) return null;
  return (
    <div className="mt-3 rounded-lg border border-border-default bg-surface p-4 shadow-card">
      <span className="block text-xs text-secondary">{t('booking_address')}</span>
      <p id={id} className="mt-1 text-sm font-semibold [overflow-wrap:anywhere]">
        <bdi>{address}</bdi>
      </p>
      <MapLink
        address={address}
        describedBy={id}
        className="press mt-3 gap-2 rounded-md bg-surface-raised px-4 font-semibold text-primary"
        icon={<MapPin className="h-5 w-5" aria-hidden="true" />}
      />
    </div>
  );
}

function MapLink({
  address,
  describedBy,
  className,
  icon,
}: {
  address: string;
  describedBy: string;
  className: string;
  icon?: ReactNode;
}) {
  const t = useTranslations('confirmation');
  return (
    <a
      href={`https://www.google.com/maps/search/?api=1&query=${encodeURIComponent(address)}`}
      target="_blank"
      rel="noopener noreferrer"
      aria-describedby={describedBy}
      className={`inline-flex min-h-touch items-center ${className}`}
    >
      {icon}
      {t('booking_map')}
    </a>
  );
}
