/**
 * Grouping and naming for import findings.
 *
 * Lives apart from the import screen so it can be tested directly. The first
 * real import proved why it needs to be: grouping on the issue code alone
 * produced a row reading "A field is missing — ERROR — 354 times" over a sample
 * line about MEMORY VERSE, which is a warning. One code, `missing_field`,
 * covers both a missing MESSAGE (the database refuses to publish without one)
 * and an absent WISDOM SHOT (the reader app just omits the section). Collapsing
 * those into one row made the count meaningless, took the severity from the
 * worst member and the example from an arbitrary one.
 */

import type { IssueSeverity } from './types';

export interface Finding {
  code: string;
  severity: IssueSeverity;
  detail: string;
  field?: string | null;
}

export interface FindingGroup {
  /** Identifies the group exactly, so "mark all checked" clears only these. */
  key: string;
  code: string;
  field: string | null;
  severity: IssueSeverity;
  count: number;
  /** The first member's wording, shown as an example of the group. */
  sample: string;
}

/** Groups by code, severity AND field — all three, or the row lies. */
export function groupFindings(findings: Finding[]): FindingGroup[] {
  const map = new Map<string, FindingGroup>();

  for (const finding of findings) {
    const field = finding.field ?? null;
    const key = `${finding.code}|${finding.severity}|${field ?? ''}`;
    const held = map.get(key);
    if (held) {
      held.count += 1;
    } else {
      map.set(key, {
        key,
        code: finding.code,
        field,
        severity: finding.severity,
        count: 1,
        sample: finding.detail,
      });
    }
  }

  // Errors first, since those are what block an import, then by how many.
  return [...map.values()].sort((a, b) => {
    if (a.severity !== b.severity) return a.severity === 'error' ? -1 : 1;
    if (b.count !== a.count) return b.count - a.count;
    return a.key.localeCompare(b.key);
  });
}

const CODE_LABEL: Record<string, string> = {
  unparseable_date: 'The date heading could not be read',
  weekday_mismatch: 'The weekday does not match the date',
  month_count_wrong: 'A month has the wrong number of days',
  duplicate_date: 'Two entries claim the same day',
  missing_field: 'A field is missing',
  field_order_swapped: 'TEXT appears before TOPIC',
  year_absent: 'The heading omitted the year',
  suspect_scripture_ref: 'A scripture reference looks wrong',
  date_outside_year: 'The date is not in this year',
  missing_days: 'Some days of the year have no entry',
  weekday_unrecognised: 'The weekday is misspelled, so it could not be checked',
};

/** The document's own name for a column, so a finding reads like the file. */
const FIELD_TITLE: Record<string, string> = {
  topic: 'TOPIC',
  scripture_ref: 'TEXT',
  memory_verse: 'MEMORY VERSE',
  memory_verse_ref: 'The memory verse reference',
  message: 'MESSAGE',
  prayer: 'PRAYER',
  wisdom_shot: 'WISDOM SHOT',
  entry_date: 'The date',
};

export function humanCode(code: string): string {
  return CODE_LABEL[code] ?? code.replace(/_/g, ' ');
}

/**
 * Names a group precisely.
 *
 * `missing_field` is the one that needs the field in its title, and the wording
 * follows the severity: a required field is "missing" (something is wrong),
 * while an optional one is "absent" (something is simply not there). Those read
 * differently on purpose — an editor scanning the list should be able to tell
 * which rows demand work without reading the badges.
 */
export function groupTitle(group: FindingGroup): string {
  if (group.code === 'missing_field' && group.field) {
    const name = FIELD_TITLE[group.field] ?? group.field;
    return group.severity === 'error' ? `${name} is missing` : `${name} is absent`;
  }
  if (group.code === 'suspect_scripture_ref' && group.field) {
    const name = FIELD_TITLE[group.field] ?? group.field;
    return `${name} looks wrong`;
  }
  return humanCode(group.code);
}
