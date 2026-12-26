/**
 * Pure helpers for preparing a parse for the holding area.
 *
 * Separate from `queries.ts` so they can be tested without constructing a
 * Supabase client, which needs environment variables a test run should not
 * depend on.
 */

/**
 * Returns the date when this batch has not used it yet, and null when it has.
 *
 * `devotional_staging` holds one row per date per batch, so two entries
 * claiming the same day would fail the insert and lose the whole save — over a
 * fault the review step exists to handle. The 2027 edition has exactly that:
 * two entries headed 1 February.
 *
 * The later one is staged WITHOUT a date instead. Its heading is kept, the
 * duplicate_date finding already explains why, and `promote_import_batch()`
 * refuses while any staged row has no date — so a person has to decide whether
 * it belongs on another day or should be removed. Dropping it silently, or
 * letting the save fail, would both be worse than asking.
 */
export function claimDate(date: string | null, taken: Set<string>): string | null {
  if (date === null) return null;
  if (taken.has(date)) return null;
  taken.add(date);
  return date;
}
