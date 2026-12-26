/**
 * Every database call the app makes, in one place.
 *
 * Nothing here does authorisation. The policies in migrations 0003 and 0005
 * decide what a given session may read or write, and these functions simply
 * surface whatever the database says — including its refusals, which are
 * written for people to read. A check repeated in the client would only be a
 * second opinion that can drift from the real one.
 */

import { supabase } from './supabase';
import { claimDate } from './staging';
import type {
  Devotional,
  DevotionalEdit,
  DevotionalYear,
  ImportBatch,
  ImportIssue,
  IssueSeverity,
  PromoteResult,
  StagedEntry,
  YearSummary,
} from './types';
import type { ParsedEntry, ParsedIssue } from './parse/parseDevotionals';

function unwrap<T>(result: { data: T | null; error: unknown }): T {
  if (result.error) throw result.error;
  if (result.data === null) throw new Error('The database returned nothing.');
  return result.data;
}

// --------------------------------------------------------------------- years

/** The year switcher's source: one row per edition, newest first. */
export async function fetchYearSummaries(): Promise<YearSummary[]> {
  return unwrap(
    await supabase.from('devotional_year_summary').select('*').order('year', { ascending: false }),
  );
}

export async function fetchYear(year: number): Promise<DevotionalYear | null> {
  const { data, error } = await supabase
    .from('devotional_year')
    .select('*')
    .eq('year', year)
    .maybeSingle();
  if (error) throw error;
  return data;
}

export async function createYear(input: {
  year: number;
  title: string;
  annual_theme?: string | null;
}): Promise<DevotionalYear> {
  return unwrap(
    await supabase
      .from('devotional_year')
      .insert({
        year: input.year,
        title: input.title,
        annual_theme: input.annual_theme ?? null,
      })
      .select()
      .single(),
  );
}

export async function updateYear(
  year: number,
  patch: Partial<Pick<DevotionalYear, 'title' | 'annual_theme' | 'watchword' | 'foreword' | 'foreword_author'>>,
): Promise<DevotionalYear> {
  return unwrap(
    await supabase.from('devotional_year').update(patch).eq('year', year).select().single(),
  );
}

/**
 * Publishes a whole year. The function refuses while any entry is incomplete,
 * and that refusal is the point — it is the last gate before readers see this.
 * Returns how many entries went live.
 */
export async function publishYear(year: number): Promise<number> {
  const { data, error } = await supabase.rpc('publish_year', { p_year: year });
  if (error) throw error;
  return (data as number) ?? 0;
}

// ---------------------------------------------------------------- devotionals

export async function fetchEntries(year: number): Promise<Devotional[]> {
  return unwrap(
    await supabase
      .from('devotional')
      .select('*')
      .eq('year', year)
      .order('entry_date', { ascending: true }),
  );
}

export async function updateEntry(id: string, patch: Partial<DevotionalEdit>): Promise<Devotional> {
  return unwrap(await supabase.from('devotional').update(patch).eq('id', id).select().single());
}

export async function createEntry(input: {
  year: number;
  entry_date: string;
  topic: string;
  scripture_ref: string;
  message: string;
}): Promise<Devotional> {
  return unwrap(await supabase.from('devotional').insert(input).select().single());
}

// -------------------------------------------------------------------- imports

export async function fetchBatches(year?: number): Promise<ImportBatch[]> {
  let query = supabase.from('import_batch').select('*').order('uploaded_at', { ascending: false });
  if (year !== undefined) query = query.eq('year', year);
  return unwrap(await query);
}

export async function fetchBatch(id: string): Promise<ImportBatch | null> {
  const { data, error } = await supabase.from('import_batch').select('*').eq('id', id).maybeSingle();
  if (error) throw error;
  return data;
}

export async function fetchStaged(batchId: string): Promise<StagedEntry[]> {
  return unwrap(
    await supabase
      .from('devotional_staging')
      .select('*')
      .eq('batch_id', batchId)
      .order('source_order', { ascending: true }),
  );
}

export async function fetchIssues(batchId: string): Promise<ImportIssue[]> {
  return unwrap(
    await supabase
      .from('import_issue')
      .select('*')
      .eq('batch_id', batchId)
      .order('severity', { ascending: true })
      .order('code', { ascending: true }),
  );
}

export async function updateStaged(
  id: string,
  patch: Partial<Omit<StagedEntry, 'id' | 'batch_id' | 'source_order'>>,
): Promise<StagedEntry> {
  return unwrap(
    await supabase.from('devotional_staging').update(patch).eq('id', id).select().single(),
  );
}

/**
 * Marks an issue cleared. `resolved_at` is set here because the table has a
 * CHECK that a resolved issue must carry a timestamp — the constraint exists so
 * a row can never claim to be resolved without saying when.
 */
export async function resolveIssue(id: string, resolved: boolean): Promise<void> {
  const userId = (await supabase.auth.getUser()).data.user?.id ?? null;
  const { error } = await supabase
    .from('import_issue')
    .update(
      resolved
        ? { resolved: true, resolved_at: new Date().toISOString(), resolved_by: userId }
        : { resolved: false, resolved_at: null, resolved_by: null },
    )
    .eq('id', id);
  if (error) throw error;
}

/**
 * Clears one group of findings at once.
 *
 * Narrowed by severity and field as well as code, because a code alone spans
 * both: `missing_field` covers a missing MESSAGE, which blocks publication, and
 * an absent WISDOM SHOT, which does not. Clearing by code would have swept the
 * blocking ones away with the harmless ones, silently — exactly the kind of
 * quiet over-reach this whole review step exists to avoid.
 */
export async function resolveIssuesByCode(
  batchId: string,
  code: string,
  severity?: IssueSeverity,
  field?: string | null,
): Promise<void> {
  const userId = (await supabase.auth.getUser()).data.user?.id ?? null;

  let query = supabase
    .from('import_issue')
    .update({ resolved: true, resolved_at: new Date().toISOString(), resolved_by: userId })
    .eq('batch_id', batchId)
    .eq('code', code)
    .eq('resolved', false);

  if (severity !== undefined) query = query.eq('severity', severity);
  // `field` is nullable, and `.eq(column, null)` does not match NULL in SQL.
  if (field !== undefined) query = field === null ? query.is('field', null) : query.eq('field', field);

  const { error } = await query;
  if (error) throw error;
}

/**
 * Removes a staged row.
 *
 * Needed because some findings cannot be fixed by editing: a genuinely surplus
 * entry — the second of two claiming one day — has nowhere to go. Nothing live
 * is touched; this only drops a row from the holding area before it is applied.
 */
export async function deleteStaged(id: string): Promise<void> {
  const { error } = await supabase.from('devotional_staging').delete().eq('id', id);
  if (error) throw error;
}

export async function discardBatch(id: string): Promise<void> {
  const { error } = await supabase
    .from('import_batch')
    .update({ status: 'discarded' })
    .eq('id', id);
  if (error) throw error;
}

/** Applies a reviewed batch to live content, as `in_review` rows. */
export async function promoteBatch(id: string): Promise<PromoteResult> {
  const { data, error } = await supabase.rpc('promote_import_batch', { p_batch_id: id });
  if (error) throw error;
  // The function returns a one-row table, which PostgREST gives as an array.
  const row = Array.isArray(data) ? data[0] : data;
  return { inserted: row?.inserted ?? 0, updated: row?.updated ?? 0 };
}

const CHUNK = 200;

async function insertChunked<T extends object>(table: string, rows: T[]): Promise<void> {
  for (let at = 0; at < rows.length; at += CHUNK) {
    const { error } = await supabase.from(table).insert(rows.slice(at, at + CHUNK));
    if (error) throw error;
  }
}

export interface SaveImportInput {
  year: number;
  filename: string;
  bytes: number;
  entries: ParsedEntry[];
  issues: ParsedIssue[];
  /** A note from the extractor, e.g. that a .doc needed the fallback reader. */
  note?: string | undefined;
}

/**
 * Writes a parse into staging.
 *
 * Deliberately not one transaction: PostgREST has no multi-statement
 * transaction, so a failure part-way leaves a batch in `parsing`. That is
 * survivable and visible — the batch shows as unfinished and can be discarded —
 * whereas the alternative (an edge function wrapping it) buys atomicity for a
 * step a human is about to review anyway.
 */
export async function saveImport(input: SaveImportInput): Promise<string> {
  const userId = (await supabase.auth.getUser()).data.user?.id ?? null;

  const batch = unwrap(
    await supabase
      .from('import_batch')
      .insert({
        year: input.year,
        source_filename: input.filename,
        source_bytes: input.bytes,
        uploaded_by: userId,
        status: 'parsing',
        notes: input.note ?? null,
      })
      .select('id')
      .single(),
  ) as { id: string };

  // See `claimDate`: a second entry claiming a day already taken is staged
  // without a date, rather than failing the whole insert.
  const taken = new Set<string>();

  const staged = input.entries.map((entry) => ({
    batch_id: batch.id,
    source_order: entry.sourceOrder,
    raw_date_line: entry.rawDateLine,
    entry_date: claimDate(entry.entryDate, taken),
    topic: entry.topic,
    scripture_ref: entry.scriptureRef,
    memory_verse: entry.memoryVerse,
    memory_verse_ref: entry.memoryVerseRef,
    message: entry.message,
    prayer: entry.prayer,
    wisdom_shot: entry.wisdomShot,
  }));

  // Inserted in chunks, then read back, so each issue can point at the staging
  // row it belongs to by source_order.
  await insertChunked('devotional_staging', staged);

  const rows = unwrap(
    await supabase
      .from('devotional_staging')
      .select('id, source_order')
      .eq('batch_id', batch.id),
  ) as { id: string; source_order: number }[];

  const idBySourceOrder = new Map(rows.map((r) => [r.source_order, r.id]));

  const issues = input.issues.map((issue) => ({
    batch_id: batch.id,
    staging_id:
      issue.entryIndex === null
        ? null
        : idBySourceOrder.get((input.entries[issue.entryIndex]?.sourceOrder ?? -1)) ?? null,
    severity: issue.severity,
    code: issue.code,
    field: issue.field,
    detail: issue.detail,
  }));

  await insertChunked('import_issue', issues);

  const { error } = await supabase
    .from('import_batch')
    .update({
      status: 'in_review',
      parsed_count: input.entries.length,
      error_count: issues.filter((i) => i.severity === 'error').length,
      warning_count: issues.filter((i) => i.severity === 'warning').length,
    })
    .eq('id', batch.id);
  if (error) throw error;

  return batch.id;
}
