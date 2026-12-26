/**
 * Date handling for the management app.
 *
 * `devotional.entry_date` is a Postgres `date` — a calendar day with no time
 * and no zone — and PostgREST hands it over as 'YYYY-MM-DD'. Everything here
 * therefore works on that string and on UTC components. Going through a local
 * `Date` would shift the day for anyone west of UTC, which is exactly the class
 * of bug that put devotionals on the wrong day in the first place.
 */

export const WEEKDAYS = [
  'SUNDAY',
  'MONDAY',
  'TUESDAY',
  'WEDNESDAY',
  'THURSDAY',
  'FRIDAY',
  'SATURDAY',
] as const;

export const MONTH_NAMES = [
  'January',
  'February',
  'March',
  'April',
  'May',
  'June',
  'July',
  'August',
  'September',
  'October',
  'November',
  'December',
] as const;

/**
 * Month-name lookup, including the misspellings the source documents actually
 * contain. FEBERUARY is in the 2027 edition; the rest are the near-misses worth
 * tolerating. A tolerated misspelling still parses, so the entry lands on the
 * right day instead of being thrown away — the reviewer sees the raw heading
 * either way.
 */
const MONTH_LOOKUP: Record<string, number> = {
  JAN: 1, JANUARY: 1, JANUARAY: 1,
  FEB: 2, FEBRUARY: 2, FEBERUARY: 2, FEBUARY: 2, FEBRAURY: 2,
  MAR: 3, MARCH: 3,
  APR: 4, APRIL: 4,
  MAY: 5,
  JUN: 6, JUNE: 6,
  JUL: 7, JULY: 7,
  AUG: 8, AUGUST: 8, AUGEST: 8,
  SEP: 9, SEPT: 9, SEPTEMBER: 9, SEPTEMEBER: 9,
  OCT: 10, OCTOBER: 10,
  NOV: 11, NOVEMBER: 11, NOVEMEBER: 11,
  DEC: 12, DECEMBER: 12, DECEMEBER: 12,
};

export function monthFromName(name: string): number | null {
  return MONTH_LOOKUP[name.trim().toUpperCase().replace(/[^A-Z]/g, '')] ?? null;
}

export function isLeapYear(year: number): boolean {
  return (year % 4 === 0 && year % 100 !== 0) || year % 400 === 0;
}

export function daysInMonth(year: number, month: number): number {
  if (month === 2) return isLeapYear(year) ? 29 : 28;
  return [4, 6, 9, 11].includes(month) ? 30 : 31;
}

/** 'YYYY-MM-DD' from calendar components, with no zone involved. */
export function toIsoDate(year: number, month: number, day: number): string {
  const mm = String(month).padStart(2, '0');
  const dd = String(day).padStart(2, '0');
  return `${year}-${mm}-${dd}`;
}

export interface DateParts {
  year: number;
  month: number;
  day: number;
}

export function splitIsoDate(iso: string): DateParts | null {
  const m = /^(\d{4})-(\d{2})-(\d{2})$/.exec(iso);
  if (!m) return null;
  const year = Number(m[1]);
  const month = Number(m[2]);
  const day = Number(m[3]);
  if (month < 1 || month > 12) return null;
  if (day < 1 || day > daysInMonth(year, month)) return null;
  return { year, month, day };
}

/** Whether these components name a day that exists. 2027-02-29 does not. */
export function isRealDate(year: number, month: number, day: number): boolean {
  if (month < 1 || month > 12) return false;
  return day >= 1 && day <= daysInMonth(year, month);
}

/** The weekday a date actually falls on, as the document would spell it. */
export function weekdayOf(iso: string): string | null {
  const parts = splitIsoDate(iso);
  if (!parts) return null;
  const index = new Date(Date.UTC(parts.year, parts.month - 1, parts.day)).getUTCDay();
  return WEEKDAYS[index] ?? null;
}

export function dayOfYear(iso: string): number | null {
  const parts = splitIsoDate(iso);
  if (!parts) return null;
  const start = Date.UTC(parts.year, 0, 1);
  const here = Date.UTC(parts.year, parts.month - 1, parts.day);
  return Math.round((here - start) / 86_400_000) + 1;
}

export function ordinal(n: number): string {
  const rest = n % 100;
  // 11th, 12th and 13th break the pattern the last digit would suggest.
  if (rest >= 11 && rest <= 13) return `${n}th`;
  switch (n % 10) {
    case 1:
      return `${n}st`;
    case 2:
      return `${n}nd`;
    case 3:
      return `${n}rd`;
    default:
      return `${n}th`;
  }
}

/** 'Friday, 1st January 2027'. The form the reader app uses. */
export function formatLong(iso: string): string {
  const parts = splitIsoDate(iso);
  if (!parts) return iso;
  const weekday = weekdayOf(iso);
  const pretty = weekday ? weekday[0] + weekday.slice(1).toLowerCase() : '';
  const month = MONTH_NAMES[parts.month - 1];
  return `${pretty}, ${ordinal(parts.day)} ${month} ${parts.year}`;
}

/** 'Friday, 1st January' — matches Flutter's Devotional.mediumFormattedDate. */
export function formatMedium(iso: string): string {
  const parts = splitIsoDate(iso);
  if (!parts) return iso;
  const weekday = weekdayOf(iso);
  const pretty = weekday ? weekday[0] + weekday.slice(1).toLowerCase() : '';
  const month = MONTH_NAMES[parts.month - 1];
  return `${pretty}, ${ordinal(parts.day)} ${month}`;
}

export function daysInYear(year: number): number {
  return isLeapYear(year) ? 366 : 365;
}

/** '1 Jan' — for dense lists where the year is already established. */
export function formatShort(iso: string): string {
  const parts = splitIsoDate(iso);
  if (!parts) return iso;
  return `${parts.day} ${(MONTH_NAMES[parts.month - 1] ?? '').slice(0, 3)}`;
}

export function formatTimestamp(value: string | null): string {
  if (!value) return '—';
  const d = new Date(value);
  if (Number.isNaN(d.getTime())) return value;
  return d.toLocaleString(undefined, {
    year: 'numeric',
    month: 'short',
    day: 'numeric',
    hour: '2-digit',
    minute: '2-digit',
  });
}

/** Every calendar day in a year, as ISO strings. Used to find the gaps. */
export function allDatesInYear(year: number): string[] {
  const out: string[] = [];
  for (let month = 1; month <= 12; month++) {
    for (let day = 1; day <= daysInMonth(year, month); day++) {
      out.push(toIsoDate(year, month, day));
    }
  }
  return out;
}
