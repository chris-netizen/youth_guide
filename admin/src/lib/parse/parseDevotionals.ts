/**
 * Turns the plain text of an annual edition into staged entries plus a list of
 * everything the parser could not vouch for.
 *
 * The design assumption is that the source document is wrong in places, because
 * the 2027 edition demonstrably is: February carries 29 entries in a non-leap
 * year while July carries 30, one month heading reads FEBERUARY, twenty
 * November entries put TEXT before TOPIC and omit the year, a memory verse
 * cites DAN. 34:9 for a verse in Deuteronomy, and field coverage is uneven
 * (365 TOPIC, 360 MEMORY VERSE, 359 MESSAGE). So the parser's job is not to
 * produce clean output. It is to produce output plus an honest account of what
 * is suspect, which a human then clears before anything reaches a reader.
 *
 * Anchoring is on the field labels, never on the date headings: only about 251
 * of the 365 headings match a strict weekday-and-ordinal pattern, while TOPIC:
 * appears exactly 365 times.
 */

import {
  daysInMonth,
  isRealDate,
  monthFromName,
  toIsoDate,
  weekdayOf,
  MONTH_NAMES,
  WEEKDAYS,
} from '../dates';
import { checkReference, splitMemoryVerse } from '../scripture';
import type { IssueCode, IssueSeverity } from '../types';

export interface ParsedEntry {
  /** 1-based position in the document. */
  sourceOrder: number;
  rawDateLine: string | null;
  /** 'YYYY-MM-DD', or null when the heading could not be read. */
  entryDate: string | null;
  topic: string | null;
  scriptureRef: string | null;
  memoryVerse: string | null;
  memoryVerseRef: string | null;
  message: string | null;
  prayer: string | null;
  wisdomShot: string | null;
  /** TEXT appeared before TOPIC, as it does in the November block. */
  fieldOrderSwapped: boolean;
}

export interface ParsedIssue {
  /** Index into `entries`, or null for a whole-document finding. */
  entryIndex: number | null;
  severity: IssueSeverity;
  code: IssueCode;
  field: string | null;
  detail: string;
}

export interface ParseResult {
  entries: ParsedEntry[];
  issues: ParsedIssue[];
  stats: {
    parsed: number;
    errors: number;
    warnings: number;
    dated: number;
    /**
     * Entries found per month, against how many days that month has. `found`
     * counts by the month the heading names, so an entry whose YEAR is a typo
     * still counts toward its month; `misfiled` says how many of them that is.
     */
    byMonth: { month: number; found: number; expected: number; misfiled: number }[];
    missingDates: string[];
  };
}

type Field =
  | 'topic'
  | 'scriptureRef'
  | 'memoryVerse'
  | 'message'
  | 'prayer'
  | 'wisdomShot';

/**
 * The editions are not consistent about what they call a field. Some entries
 * head the title `TOPIC`, others `THEME`; the reading is `TEXT` in most and
 * `PASSAGE` in others; the prayer is sometimes `PRAYERS`. Every one of these
 * cost a real entry its field until it was listed here — the 16 July 2027
 * entry had neither a topic nor a reading recorded, purely because it used the
 * other two words.
 */
const LABELS: { field: Field; word: RegExp; separatorRequired?: boolean }[] = [
  { field: 'topic', word: /^(?:TOPIC|THEME)\b/i },
  { field: 'scriptureRef', word: /^(?:TEXT|PASSAGE|BIBLE\s+(?:READING|PASSAGE)|READING)\b/i },
  { field: 'memoryVerse', word: /^MEMOR(?:Y|ISE|IZE)\s*VERSES?\b/i },
  // Two bare letters are far too easy to hit by accident, so `M. V` counts as a
  // label only when a colon follows it.
  { field: 'memoryVerse', word: /^M\.?\s*V\.?/i, separatorRequired: true },
  { field: 'message', word: /^(?:MESSAGE|MASSAGE)\b/i },
  { field: 'prayer', word: /^PRAYERS?\b/i },
  { field: 'wisdomShot', word: /^WISDOM\s*SHOT\b/i },
];

const SEPARATOR = /^\s*[:.–—-]\s*/;

/**
 * Puts every label at the start of its own line, so the line-based pass below
 * can rely on that. Needed because losing a paragraph mark during extraction
 * otherwise glues a heading and a label together.
 */
/**
 * Capitals only, deliberately.
 *
 * The labels in these documents are in capitals. Matching case-insensitively
 * also split ordinary prose — "Take the challenge of todays topic: never stop
 * learning" became a line beginning `topic:`, which read as a new entry and
 * tore a real devotional in half. A label at the start of its own line is still
 * matched in any case by `readLabel`; it is only this mid-line split, which
 * fires anywhere in a sentence, that has to be strict.
 */
const LABEL_BOUNDARY =
  /(?=\b(?:TOPIC|THEME|TEXT|PASSAGE|BIBLE\s+(?:READING|PASSAGE)|READING|MEMOR(?:Y|ISE|IZE)\s*VERSES?|M\.\s*V\.?|MESSAGE|MASSAGE|PRAYERS?|WISDOM\s*SHOT)\s*:)/g;

/**
 * Puts a date heading on its own line when a lost paragraph mark glued it to
 * the end of the previous entry.
 *
 * The labels already get this treatment; headings did not, which was an
 * inconsistency with a cost. A heading swallowed into the tail of the previous
 * entry's WISDOM SHOT is never seen, so that entry cannot be placed on a day
 * and its month comes up one short — which is what a hand count of the source
 * document found in July.
 *
 * Two guards, both chosen because the failures here are not symmetric.
 *
 * Missing a heading costs one entry, which then shows up as an error for a
 * person to place. Inventing one mid-message is far worse: the next entry
 * claims the closest preceding heading, so a spurious heading silently gives a
 * real devotional the wrong date — no error, no sign, just a reader opening the
 * wrong day. So both guards err towards missing one.
 *
 *   1. Capitals only, no `i` flag. These headings are in capitals; prose says
 *      "on Sunday 10th August the church met".
 *   2. It must follow sentence-ending punctuation. An all-capitals sentence
 *      ("THEY MET ON SUNDAY 10TH AUGUST") would otherwise satisfy guard 1.
 *
 * A heading glued on with no punctuation before it is therefore still missed —
 * accepted deliberately, because that entry is reported as unplaced with the
 * surrounding text attached, which is the safe way to be wrong.
 */
/**
 * Any word ending in DAY, rather than the seven correct spellings.
 *
 * The 2027 edition contains `THUSDAY 5TH AUGUST, 2027` and `MONRDAY 22ND
 * NOVEMBER`. Listing the seven spellings threw both of those days away
 * entirely — two devotionals lost to two stray letters. Accepting the shape and
 * checking the spelling afterwards keeps the date, which is the part that
 * matters, and reports the odd weekday as a warning instead.
 *
 * The month name still has to be a real month, so this cannot run away with an
 * ordinary line of prose.
 */
const WEEKDAY_WORD = '[A-Z]{2,10}DAY';

const HEADING_BOUNDARY = new RegExp(
  '(?<=[.!?:;"\')\\]]\\s{0,4})' +
    `(?=${WEEKDAY_WORD}\\s*,?\\s*\\d{1,2}\\s*(?:ST|ND|RD|TH)?\\s*(?:OF\\s+)?[A-Z]{3,12})`,
  'g',
);

/**
 * The text immediately before an entry whose heading could not be read.
 *
 * Without this an unplaced entry shows nothing at all in the review table, and
 * the only way to find it is to read the Word file. The tail of the line is
 * what matters, because a heading lost to a missing paragraph mark ends up at
 * the end of the line before.
 */
function contextBefore(lines: string[], startLine: number): string | null {
  for (let i = startLine - 1; i >= 0 && i >= startLine - 3; i--) {
    const text = lines[i];
    if (!text) continue;
    return text.length > 140 ? `…${text.slice(-140)}` : text;
  }
  return null;
}

/** An optional note after the date, as in 'FEBRUARY (Valentine Day)'. */
const TRAILING_NOTE = '(?:\\s*[(\\[][^)\\]]{0,40}[)\\]])?';

/** 'FRIDAY 1ST JANUARY, 2027', 'TUESDAY 9TH NOVEMBER', '18TH OCTOBER, 2027'. */
const DATE_DAY_FIRST = new RegExp(
  `^(?:(${WEEKDAY_WORD})\\s*[,.]?\\s*)?` +
    '(\\d{1,2})\\s*(?:ST|ND|RD|TH)?\\s*(?:OF\\s+)?' +
    '([A-Z]{3,12})\\.?\\s*[,.]?\\s*' +
    '(\\d{4})?' +
    TRAILING_NOTE +
    '\\.?$',
  'i',
);

/** 'JANUARY 1, 2027' and 'FRIDAY, JANUARY 1 2027'. */
const DATE_MONTH_FIRST = new RegExp(
  `^(?:(${WEEKDAY_WORD})\\s*[,.]?\\s*)?` +
    '([A-Z]{3,12})\\.?\\s*' +
    '(\\d{1,2})\\s*(?:ST|ND|RD|TH)?\\s*[,.]?\\s*' +
    '(\\d{4})?' +
    TRAILING_NOTE +
    '\\.?$',
  'i',
);

interface Heading {
  line: number;
  raw: string;
  weekday: string | null;
  day: number;
  month: number;
  year: number | null;
}

function readHeading(line: number, raw: string): Heading | null {
  const text = raw.trim();
  if (!text || text.length > 64) return null;

  for (const [pattern, order] of [
    [DATE_DAY_FIRST, 'day'] as const,
    [DATE_MONTH_FIRST, 'month'] as const,
  ]) {
    const m = pattern.exec(text);
    if (!m) continue;

    const dayText = order === 'day' ? m[2] : m[3];
    const monthText = order === 'day' ? m[3] : m[2];
    if (!dayText || !monthText) continue;

    const month = monthFromName(monthText);
    if (month === null) continue;

    const day = Number(dayText);
    if (day < 1 || day > 31) continue;

    return {
      line,
      raw: text,
      weekday: m[1] ? m[1].toUpperCase() : null,
      day,
      month,
      year: m[4] ? Number(m[4]) : null,
    };
  }
  return null;
}

interface Labelled {
  field: Field;
  line: number;
  /** Text on the label line after the label itself. */
  head: string;
}

/**
 * A label is the word followed by a separator, or the word alone on its line.
 *
 * Treating the bare word as a label wherever it appeared turned ordinary prose
 * into a field: "Prayer is the act of communicating your desires…" was read as
 * a PRAYER label, which closed the MESSAGE it was actually part of and left
 * that entry with no message at all. Demanding a colon would have been wrong in
 * the other direction, because most entries write MESSAGE alone on its own
 * line with the body beneath it.
 */
function readLabel(line: number, raw: string): Labelled | null {
  for (const { field, word, separatorRequired } of LABELS) {
    const m = word.exec(raw);
    if (!m) continue;

    const rest = raw.slice(m[0].length);

    const separator = SEPARATOR.exec(rest);
    if (separator) return { field, line, head: rest.slice(separator[0].length).trim() };

    if (separatorRequired) continue;
    if (rest.trim() === '') return { field, line, head: '' };

    // No separator and text follows, as in `WISDOM SHOT When God is happy…`.
    // Accepted only when the label itself is in capitals, which is how these
    // documents write labels and is not how prose writes a sentence. It is the
    // difference between `PRAYER God locate me…` and `Prayer is the act of
    // communicating your desires…`, the second of which is a message, not a
    // label, and used to end the message it was part of.
    if (m[0] === m[0].toUpperCase()) return { field, line, head: rest.trim() };
  }
  return null;
}

/** Without these three, a devotional cannot be published at all — the database
 *  CHECK constraint refuses it — so their absence is an error, not a note. */
const REQUIRED: Field[] = ['topic', 'scriptureRef', 'message'];

/** These the reader app simply omits, so their absence is worth saying once. */
const OPTIONAL: Field[] = ['memoryVerse', 'prayer', 'wisdomShot'];

const FIELD_LABEL: Record<Field, string> = {
  topic: 'TOPIC',
  scriptureRef: 'TEXT',
  memoryVerse: 'MEMORY VERSE',
  message: 'MESSAGE',
  prayer: 'PRAYER',
  wisdomShot: 'WISDOM SHOT',
};

const COLUMN_OF: Record<Field, string> = {
  topic: 'topic',
  scriptureRef: 'scripture_ref',
  memoryVerse: 'memory_verse',
  message: 'message',
  prayer: 'prayer',
  wisdomShot: 'wisdom_shot',
};

export function parseDevotionals(rawText: string, declaredYear: number): ParseResult {
  const lines = rawText
    .replace(LABEL_BOUNDARY, '\n')
    .replace(HEADING_BOUNDARY, '\n')
    .split('\n')
    .map((line) => line.trim());

  // Pass one: classify every line, keeping labels and headings in ONE ordered
  // stream. Their order relative to each other is what pass two needs.
  type Event = { kind: 'label'; label: Labelled } | { kind: 'heading'; heading: Heading };

  const events: Event[] = [];
  const isBoundary = new Array<boolean>(lines.length).fill(false);

  lines.forEach((line, index) => {
    if (!line) return;
    const label = readLabel(index, line);
    if (label) {
      events.push({ kind: 'label', label });
      isBoundary[index] = true;
      return;
    }
    const heading = readHeading(index, line);
    if (heading) {
      events.push({ kind: 'heading', heading });
      isBoundary[index] = true;
    }
  });

  // Pass two: cut the stream into entries.
  //
  // A date heading is the document's own separator between one day and the
  // next, so a heading ends the entry being built and owns the next one. Field
  // labels only start an entry when no heading did, which keeps the days whose
  // headings are unreadable and keeps the swapped November block together.
  //
  // A repeated field no longer starts a new entry. The 2027 edition holds 379
  // bare MESSAGE lines across 365 days — some entries carry the word twice —
  // and splitting on the second one invented five phantom entries with the real
  // entry's fields scattered across both halves. Repeats join the field they
  // belong to instead.
  interface Group {
    fields: Map<Field, Labelled[]>;
    order: Field[];
    heading: Heading | null;
  }

  const groups: Group[] = [];
  let current: Group | null = null;
  let pending: Heading | null = null;

  const startGroup = (heading: Heading | null): Group => {
    const group: Group = { fields: new Map(), order: [], heading };
    groups.push(group);
    return group;
  };

  for (const event of events) {
    if (event.kind === 'heading') {
      // A heading with nothing between it and the next one still names a day,
      // so it gets an entry of its own rather than being dropped. It will read
      // as an entry with no content, which is what the document says.
      if (pending) startGroup(pending);
      pending = event.heading;
      current = null;
      continue;
    }

    const { field } = event.label;

    if (current === null) {
      current = startGroup(pending);
      pending = null;
    } else if (
      // No heading separated these two, so fall back on the field order: a
      // second TOPIC means a second day, and so does a second TEXT once this
      // entry already holds a TOPIC.
      (field === 'topic' && current.fields.has('topic')) ||
      (field === 'scriptureRef' &&
        current.fields.has('scriptureRef') &&
        current.fields.has('topic'))
    ) {
      current = startGroup(null);
    }

    current.fields.set(field, [...(current.fields.get(field) ?? []), event.label]);
    current.order.push(field);
  }

  if (pending) startGroup(pending);

  // Pass three: read each field's value.
  const entries: ParsedEntry[] = [];
  const issues: ParsedIssue[] = [];

  const firstLineOf = (group: Group): number => {
    const occurrences = [...group.fields.values()].flat();
    return occurrences.length > 0
      ? Math.min(...occurrences.map((o) => o.line))
      : (group.heading?.line ?? 0);
  };
  const startLines = groups.map(firstLineOf);

  groups.forEach((group, index) => {
    const startLine = startLines[index] ?? 0;
    const endLine = startLines[index + 1] ?? lines.length;
    const claimed = group.heading;

    /** Lines a field took as continuation, so the message can claim the rest. */
    const consumed = new Set<number>();

    const value = (field: Field): string | null => {
      const found = group.fields.get(field);
      if (!found) return null;
      const parts: string[] = [];

      for (const occurrence of found) {
        if (occurrence.head) parts.push(occurrence.head);

        // Continuation lines belong to a field only when the label line itself
        // carried no text — `MESSAGE` alone with the body beneath it — or when
        // the field is the MESSAGE, the one field written as several
        // paragraphs. Letting a short field run on was how an entry with no
        // MESSAGE label swallowed its whole message into the memory verse.
        if (occurrence.head && field !== 'message') continue;

        for (let line = occurrence.line + 1; line < endLine; line++) {
          if (isBoundary[line]) break;
          const text = lines[line];
          if (text) {
            parts.push(text);
            consumed.add(line);
          }
        }
      }

      const joined = parts.join(' ').replace(/\s+/g, ' ').trim();
      return joined.length > 0 ? joined : null;
    };

    const memory = splitMemoryVerse(value('memoryVerse') ?? '');

    /**
     * Some entries have no MESSAGE label at all — the body simply follows the
     * memory verse as unlabelled paragraphs. Those paragraphs are the message,
     * and without this they were lost entirely.
     *
     * Only the lines before the PRAYER are taken, so a prayer running to a
     * second paragraph cannot be mistaken for the message.
     */
    const unlabelledMessage = (): string | null => {
      if (group.fields.has('message')) return null;

      const tail = Math.min(
        group.fields.get('prayer')?.[0]?.line ?? endLine,
        group.fields.get('wisdomShot')?.[0]?.line ?? endLine,
        endLine,
      );

      const parts: string[] = [];
      for (let line = startLine; line < tail; line++) {
        if (isBoundary[line] || consumed.has(line)) continue;
        const text = lines[line];
        if (text) parts.push(text);
      }

      const joined = parts.join(' ').replace(/\s+/g, ' ').trim();
      return joined.length > 0 ? joined : null;
    };

    const firstTwo = group.order.filter((f) => f === 'topic' || f === 'scriptureRef');
    const swapped = firstTwo[0] === 'scriptureRef';

    const entry: ParsedEntry = {
      sourceOrder: index + 1,
      rawDateLine: claimed?.raw ?? null,
      entryDate: null,
      topic: value('topic'),
      scriptureRef: value('scriptureRef'),
      memoryVerse: memory.text,
      memoryVerseRef: memory.reference,
      message: value('message') ?? unlabelledMessage(),
      prayer: value('prayer'),
      wisdomShot: value('wisdomShot'),
      fieldOrderSwapped: swapped,
    };

    // ---- the date
    if (!claimed) {
      // Show whatever was actually there. An unplaced entry with nothing beside
      // it can only be found by reading the source document; the text before it
      // is usually enough to spot it at a glance, and often contains the
      // heading itself in a shape this parser did not recognise.
      const context = contextBefore(lines, startLine);
      entry.rawDateLine = context;

      issues.push({
        entryIndex: index,
        severity: 'error',
        code: 'unparseable_date',
        field: 'entry_date',
        detail: context
          ? `No date heading was recognised before this entry, so it cannot be placed on a day. The text just before it reads: "${context}"`
          : 'No date heading was found before this entry, so it cannot be placed on a day.',
      });
    } else {
      const year = claimed.year ?? declaredYear;
      if (claimed.year === null) {
        issues.push({
          entryIndex: index,
          severity: 'warning',
          code: 'year_absent',
          field: 'entry_date',
          detail: `"${claimed.raw}" omits the year; ${declaredYear} was assumed.`,
        });
      }

      if (!isRealDate(year, claimed.month, claimed.day)) {
        issues.push({
          entryIndex: index,
          severity: 'error',
          code: 'unparseable_date',
          field: 'entry_date',
          detail: `"${claimed.raw}" is not a real date: ${
            MONTH_NAMES[claimed.month - 1]
          } ${year} has ${daysInMonth(year, claimed.month)} days.`,
        });
      } else {
        const iso = toIsoDate(year, claimed.month, claimed.day);
        entry.entryDate = iso;

        if (year !== declaredYear) {
          issues.push({
            entryIndex: index,
            severity: 'error',
            code: 'date_outside_year',
            field: 'entry_date',
            detail: `"${claimed.raw}" falls in ${year}, but this import is filed under ${declaredYear}.`,
          });
        }

        // The check that catches a mislabelled day. The document states the
        // weekday, so a date typed wrong almost always disagrees with it.
        const actual = weekdayOf(iso);
        const spelled =
          claimed.weekday !== null &&
          (WEEKDAYS as readonly string[]).includes(claimed.weekday);

        if (claimed.weekday && !spelled) {
          // THUSDAY, MONRDAY. The date is kept and only the cross-check is
          // given up: losing a devotional over a stray letter would be a far
          // worse outcome than not being able to confirm its weekday.
          issues.push({
            entryIndex: index,
            severity: 'warning',
            code: 'weekday_unrecognised',
            field: 'entry_date',
            detail: `"${claimed.weekday}" in "${claimed.raw}" is not a weekday, so the date could not be checked against it. ${iso} is a ${actual}.`,
          });
        } else if (spelled && actual && claimed.weekday !== actual) {
          issues.push({
            entryIndex: index,
            severity: 'error',
            code: 'weekday_mismatch',
            field: 'entry_date',
            detail: `The heading says ${claimed.weekday}, but ${iso} is a ${actual}. One of the two is wrong.`,
          });
        }
      }
    }

    // ---- fields
    for (const field of REQUIRED) {
      if (!entry[field]) {
        issues.push({
          entryIndex: index,
          severity: 'error',
          code: 'missing_field',
          field: COLUMN_OF[field],
          detail: `${FIELD_LABEL[field]} is missing or empty.`,
        });
      }
    }
    for (const field of OPTIONAL) {
      if (!entry[field]) {
        issues.push({
          entryIndex: index,
          severity: 'warning',
          code: 'missing_field',
          field: COLUMN_OF[field],
          detail: `${FIELD_LABEL[field]} is absent. The reader app simply omits the section.`,
        });
      }
    }

    if (swapped) {
      issues.push({
        entryIndex: index,
        severity: 'warning',
        code: 'field_order_swapped',
        field: null,
        detail: 'TEXT appears before TOPIC here, unlike the rest of the document.',
      });
    }

    // ---- citations
    for (const [field, text] of [
      ['scripture_ref', entry.scriptureRef],
      ['memory_verse_ref', entry.memoryVerseRef],
    ] as const) {
      if (!text) continue;
      const problem = checkReference(text);
      if (problem) {
        issues.push({
          entryIndex: index,
          severity: 'warning',
          code: 'suspect_scripture_ref',
          field,
          detail: `"${text}" — ${problem.detail}`,
        });
      }
    }

    entries.push(entry);
  });

  // ---- whole-document checks
  const seen = new Map<string, number>();
  entries.forEach((entry, index) => {
    if (!entry.entryDate) return;
    const first = seen.get(entry.entryDate);
    if (first === undefined) {
      seen.set(entry.entryDate, index);
      return;
    }
    issues.push({
      entryIndex: index,
      severity: 'error',
      code: 'duplicate_date',
      field: 'entry_date',
      detail: `${entry.entryDate} is already used by entry ${
        entries[first]?.sourceOrder ?? first + 1
      }. Only one devotional can exist per day.`,
    });
  });

  const byMonth: { month: number; found: number; expected: number; misfiled: number }[] = [];
  for (let month = 1; month <= 12; month++) {
    const mm = String(month).padStart(2, '0');

    // Counted by the month the heading names, whatever year it names.
    //
    // Counting only entries inside the declared year was wrong. An entry whose
    // year is a typo is still an entry the document holds for that month, and
    // calling the month "short" because of it describes the parse rather than
    // the document — it sends a reviewer hunting through Word for a day that is
    // not actually missing. The year itself is already reported, once, as
    // `date_outside_year`, and that error still blocks the import; nothing is
    // hidden by counting the entry where its heading puts it.
    const inMonth = entries.filter((e) => e.entryDate?.slice(5, 7) === mm);
    const misfiled = inMonth.filter((e) => !e.entryDate?.startsWith(`${declaredYear}-`)).length;
    const found = inMonth.length;
    const expected = daysInMonth(declaredYear, month);
    byMonth.push({ month, found, expected, misfiled });

    if (found !== expected && found > 0) {
      issues.push({
        entryIndex: null,
        severity: 'error',
        code: 'month_count_wrong',
        field: 'entry_date',
        detail: `${MONTH_NAMES[month - 1]} has ${found} entries but ${declaredYear} gives it ${expected} days.`,
      });
    }
  }

  const missingDates: string[] = [];
  for (let month = 1; month <= 12; month++) {
    for (let day = 1; day <= daysInMonth(declaredYear, month); day++) {
      const iso = toIsoDate(declaredYear, month, day);
      if (!seen.has(iso)) missingDates.push(iso);
    }
  }
  if (missingDates.length > 0) {
    issues.push({
      entryIndex: null,
      severity: 'warning',
      code: 'missing_days',
      field: 'entry_date',
      detail: `${missingDates.length} day${
        missingDates.length === 1 ? '' : 's'
      } of ${declaredYear} have no entry, starting with ${missingDates.slice(0, 5).join(', ')}.`,
    });
  }

  return {
    entries,
    issues,
    stats: {
      parsed: entries.length,
      errors: issues.filter((i) => i.severity === 'error').length,
      warnings: issues.filter((i) => i.severity === 'warning').length,
      dated: entries.filter((e) => e.entryDate !== null).length,
      byMonth,
      missingDates,
    },
  };
}
