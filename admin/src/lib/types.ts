/**
 * Hand-written mirror of the Postgres schema in `supabase/migrations/`.
 *
 * Deliberately not generated: a generated file would have to be regenerated in
 * lockstep with every migration, and the drift is silent when it isn't. These
 * are small enough to keep honest by hand, and the names match the columns
 * exactly so a mismatch is a compile error rather than an undefined at runtime.
 */

export type PublicationStatus = 'draft' | 'in_review' | 'published' | 'archived';
export type AppRole = 'admin' | 'editor' | 'viewer';
export type ImportStatus = 'parsing' | 'in_review' | 'applied' | 'discarded' | 'failed';
export type IssueSeverity = 'error' | 'warning';

/**
 * Issue kinds the parser emits. The first eight are the list documented in
 * migration 0002; the last two were added here afterwards. `import_issue.code`
 * is free text on purpose, so a new kind needs no migration — but it does need
 * to appear in this union, which is what keeps the two in step.
 */
export type IssueCode =
  | 'unparseable_date'
  | 'weekday_mismatch'
  | 'month_count_wrong'
  | 'duplicate_date'
  | 'missing_field'
  | 'field_order_swapped'
  | 'year_absent'
  | 'suspect_scripture_ref'
  | 'date_outside_year'
  | 'missing_days'
  | 'weekday_unrecognised';

export interface AppUser {
  user_id: string;
  full_name: string | null;
  role: AppRole;
  created_at: string;
}

export interface DevotionalYear {
  year: number;
  title: string;
  annual_theme: string | null;
  watchword: string | null;
  foreword: string | null;
  foreword_author: string | null;
  status: PublicationStatus;
  published_at: string | null;
  created_at: string;
  updated_at: string;
}

/** The `devotional_year_summary` view: one row per year, with counts. */
export interface YearSummary {
  year: number;
  title: string;
  annual_theme: string | null;
  status: PublicationStatus;
  published_at: string | null;
  entry_count: number;
  published_count: number;
  in_review_count: number;
  draft_count: number;
  days_in_year: number;
  first_entry: string | null;
  last_entry: string | null;
}

export interface Devotional {
  id: string;
  year: number;
  entry_date: string;
  day_of_year: number;
  topic: string;
  scripture_ref: string;
  memory_verse: string | null;
  memory_verse_ref: string | null;
  message: string;
  prayer: string | null;
  wisdom_shot: string | null;
  status: PublicationStatus;
  created_at: string;
  updated_at: string;
}

/** The subset an editor may send back. Generated and audit columns are absent. */
export type DevotionalEdit = Pick<
  Devotional,
  | 'topic'
  | 'scripture_ref'
  | 'memory_verse'
  | 'memory_verse_ref'
  | 'message'
  | 'prayer'
  | 'wisdom_shot'
  | 'status'
>;

export interface ImportBatch {
  id: string;
  year: number;
  source_filename: string;
  source_bytes: number | null;
  uploaded_by: string | null;
  uploaded_at: string;
  status: ImportStatus;
  parsed_count: number;
  error_count: number;
  warning_count: number;
  applied_at: string | null;
  notes: string | null;
}

export interface StagedEntry {
  id: string;
  batch_id: string;
  source_order: number;
  raw_date_line: string | null;
  entry_date: string | null;
  topic: string | null;
  scripture_ref: string | null;
  memory_verse: string | null;
  memory_verse_ref: string | null;
  message: string | null;
  prayer: string | null;
  wisdom_shot: string | null;
  reviewed: boolean;
}

export interface ImportIssue {
  id: string;
  batch_id: string;
  staging_id: string | null;
  severity: IssueSeverity;
  code: string;
  field: string | null;
  detail: string;
  resolved: boolean;
  resolved_by: string | null;
  resolved_at: string | null;
}

/** What `promote_import_batch()` returns. */
export interface PromoteResult {
  inserted: number;
  updated: number;
}

export const STATUS_LABEL: Record<PublicationStatus, string> = {
  draft: 'Draft',
  in_review: 'In review',
  published: 'Published',
  archived: 'Archived',
};

/**
 * Days in a year, computed rather than looked up, so the leap rule lives in one
 * place. 1 Jan to 31 Dec inclusive.
 */
export function daysInYear(year: number): number {
  const isLeap = (year % 4 === 0 && year % 100 !== 0) || year % 400 === 0;
  return isLeap ? 366 : 365;
}
