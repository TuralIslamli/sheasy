// Date helpers for the slots window. All dates are Asia/Baku local calendar
// dates expressed as YYYY-MM-DD strings; we never convert through the device tz.

/** Today's local date in Asia/Baku as YYYY-MM-DD. */
export function todayInBaku(now: Date = new Date()): string {
  // en-CA gives YYYY-MM-DD; timeZone forces Baku regardless of device.
  return new Intl.DateTimeFormat('en-CA', {
    timeZone: 'Asia/Baku',
    year: 'numeric',
    month: '2-digit',
    day: '2-digit',
  }).format(now);
}

/** Add n days to a YYYY-MM-DD date, returning YYYY-MM-DD. */
export function addDays(date: string, n: number): string {
  const [y, m, d] = date.split('-').map(Number);
  const dt = new Date(Date.UTC(y, m - 1, d + n));
  return dt.toISOString().slice(0, 10);
}

/** Inclusive day difference (b - a) in whole days. */
export function daysBetween(a: string, b: string): number {
  const [ay, am, ad] = a.split('-').map(Number);
  const [by, bm, bd] = b.split('-').map(Number);
  const au = Date.UTC(ay, am - 1, ad);
  const bu = Date.UTC(by, bm - 1, bd);
  return Math.round((bu - au) / 86400000);
}

/** True when the device timezone is not Asia/Baku. */
export function deviceNotInBaku(): boolean {
  try {
    return Intl.DateTimeFormat().resolvedOptions().timeZone !== 'Asia/Baku';
  } catch {
    return false;
  }
}
