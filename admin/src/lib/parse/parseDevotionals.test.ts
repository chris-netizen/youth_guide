import { describe, expect, it } from 'vitest';
import { parseDevotionals } from './parseDevotionals';
import type { ParsedIssue } from './parseDevotionals';
import { normaliseText } from './extract';
import { checkReference, parseReference, splitMemoryVerse } from '../scripture';
import { daysInMonth, dayOfYear, formatLong, ordinal, weekdayOf } from '../dates';

/** The shape the real document uses, as a template for fixtures. */
function entry(opts: {
  heading: string;
  topic?: string;
  text?: string;
  memory?: string;
  message?: string;
  prayer?: string;
  wisdom?: string;
  swapped?: boolean;
}): string {
  const topic = `TOPIC: ${opts.topic ?? 'A Steady Heart'}`;
  const text = `TEXT: ${opts.text ?? 'ACTS 4:8-13'}`;
  const head = opts.swapped ? [text, topic] : [topic, text];
  return [
    opts.heading,
    ...head,
    `MEMORY VERSE: ${opts.memory ?? '"Be strong and take heart" PSALM 31:24'}`,
    `MESSAGE: ${opts.message ?? 'The body of the reflection goes here.'}`,
    `PRAYER: ${opts.prayer ?? 'Lord, steady my heart today.'}`,
    `WISDOM SHOT: ${opts.wisdom ?? 'Courage is a habit.'}`,
  ].join('\n');
}

const codes = (issues: ParsedIssue[]) => issues.map((i) => i.code);
const forEntry = (issues: ParsedIssue[], index: number) =>
  issues.filter((i) => i.entryIndex === index);

describe('parseDevotionals', () => {
  it('reads every field of a well-formed entry', () => {
    const result = parseDevotionals(entry({ heading: 'FRIDAY 1ST JANUARY, 2027' }), 2027);

    expect(result.entries).toHaveLength(1);
    const first = result.entries[0]!;
    expect(first.entryDate).toBe('2027-01-01');
    expect(first.rawDateLine).toBe('FRIDAY 1ST JANUARY, 2027');
    expect(first.topic).toBe('A Steady Heart');
    expect(first.scriptureRef).toBe('ACTS 4:8-13');
    expect(first.memoryVerse).toBe('"Be strong and take heart"');
    expect(first.memoryVerseRef).toBe('PSALM 31:24');
    expect(first.message).toBe('The body of the reflection goes here.');
    expect(first.prayer).toBe('Lord, steady my heart today.');
    expect(first.wisdomShot).toBe('Courage is a habit.');
    expect(first.fieldOrderSwapped).toBe(false);
  });

  it('anchors on the labels, so it finds every entry even when a heading is unreadable', () => {
    const text = [
      entry({ heading: 'FRIDAY 1ST JANUARY, 2027', topic: 'One' }),
      entry({ heading: 'SATURDAY 2ND JANUARY, 2027', topic: 'Two' }),
      entry({ heading: '::: garbled :::', topic: 'Three' }),
    ].join('\n\n');

    const result = parseDevotionals(text, 2027);
    expect(result.entries.map((e) => e.topic)).toEqual(['One', 'Two', 'Three']);
    expect(codes(forEntry(result.issues, 2))).toContain('unparseable_date');
  });

  it('groups the November block correctly, where TEXT comes before TOPIC', () => {
    const text = [
      entry({ heading: 'MONDAY 8TH NOVEMBER', topic: 'Eighth', swapped: true }),
      entry({ heading: 'TUESDAY 9TH NOVEMBER', topic: 'Ninth', swapped: true }),
    ].join('\n\n');

    const result = parseDevotionals(text, 2027);

    // Two entries, not one merged pair and not three fragments.
    expect(result.entries).toHaveLength(2);
    expect(result.entries.map((e) => e.topic)).toEqual(['Eighth', 'Ninth']);
    expect(result.entries.map((e) => e.entryDate)).toEqual(['2027-11-08', '2027-11-09']);
    expect(result.entries.every((e) => e.fieldOrderSwapped)).toBe(true);
    expect(codes(forEntry(result.issues, 0))).toContain('field_order_swapped');
  });

  it('assumes the import year when the heading omits it, and says so', () => {
    const result = parseDevotionals(entry({ heading: 'TUESDAY 9TH NOVEMBER' }), 2027);

    expect(result.entries[0]!.entryDate).toBe('2027-11-09');
    const issue = result.issues.find((i) => i.code === 'year_absent');
    expect(issue?.severity).toBe('warning');
    expect(issue?.detail).toContain('2027');
  });

  it('flags a heading whose weekday disagrees with the date', () => {
    // 1 January 2027 is a Friday.
    const result = parseDevotionals(entry({ heading: 'MONDAY 1ST JANUARY, 2027' }), 2027);

    const issue = result.issues.find((i) => i.code === 'weekday_mismatch');
    expect(issue?.severity).toBe('error');
    expect(issue?.detail).toContain('FRIDAY');
    // The date is still recorded, so a reviewer can see and correct it.
    expect(result.entries[0]!.entryDate).toBe('2027-01-01');
  });

  it('accepts a heading whose weekday agrees', () => {
    const result = parseDevotionals(entry({ heading: 'FRIDAY 1ST JANUARY, 2027' }), 2027);
    expect(codes(result.issues)).not.toContain('weekday_mismatch');
  });

  it('refuses 29 February in a non-leap year', () => {
    const result = parseDevotionals(entry({ heading: 'SUNDAY 29TH FEBRUARY, 2027' }), 2027);

    const issue = result.issues.find((i) => i.code === 'unparseable_date');
    expect(issue?.severity).toBe('error');
    expect(issue?.detail).toContain('28 days');
    expect(result.entries[0]!.entryDate).toBeNull();
  });

  it('accepts 29 February in a leap year', () => {
    const result = parseDevotionals(entry({ heading: '29TH FEBRUARY, 2028' }), 2028);
    expect(result.entries[0]!.entryDate).toBe('2028-02-29');
    expect(codes(result.issues)).not.toContain('unparseable_date');
  });

  it('tolerates the FEBERUARY misspelling the 2027 edition contains', () => {
    const result = parseDevotionals(entry({ heading: 'MONDAY 1ST FEBERUARY, 2027' }), 2027);
    expect(result.entries[0]!.entryDate).toBe('2027-02-01');
  });

  it('reports a second entry claiming a day already taken', () => {
    const text = [
      entry({ heading: 'FRIDAY 1ST JANUARY, 2027', topic: 'First' }),
      entry({ heading: 'FRIDAY 1ST JANUARY, 2027', topic: 'Second' }),
    ].join('\n\n');

    const result = parseDevotionals(text, 2027);
    const issue = result.issues.find((i) => i.code === 'duplicate_date');
    expect(issue?.severity).toBe('error');
    // Reported against the later entry, which is the one to move.
    expect(issue?.entryIndex).toBe(1);
  });

  it('reports a date that falls outside the year being imported', () => {
    const result = parseDevotionals(entry({ heading: '1ST JANUARY, 2026' }), 2027);
    const issue = result.issues.find((i) => i.code === 'date_outside_year');
    expect(issue?.severity).toBe('error');
  });

  it('counts a month against the days it really has', () => {
    const text = [
      entry({ heading: '1ST JANUARY, 2027', topic: 'a' }),
      entry({ heading: '2ND JANUARY, 2027', topic: 'b' }),
    ].join('\n\n');

    const result = parseDevotionals(text, 2027);
    const issue = result.issues.find((i) => i.code === 'month_count_wrong');
    expect(issue?.severity).toBe('error');
    expect(issue?.detail).toContain('31 days');
    expect(result.stats.byMonth[0]).toEqual({ month: 1, found: 2, expected: 31, misfiled: 0 });
  });

  it('lists the days of the year that have no entry', () => {
    const result = parseDevotionals(entry({ heading: '1ST JANUARY, 2027' }), 2027);
    expect(result.stats.missingDates).toHaveLength(364);
    expect(result.stats.missingDates[0]).toBe('2027-01-02');
    expect(codes(result.issues)).toContain('missing_days');
  });

  it('flags a required field that is absent, and only notes an optional one', () => {
    const text = [
      'FRIDAY 1ST JANUARY, 2027',
      'TOPIC: Present',
      'TEXT: ACTS 4:8',
      'PRAYER: Help me.',
    ].join('\n');

    const result = parseDevotionals(text, 2027);
    const missing = result.issues.filter((i) => i.code === 'missing_field');

    const message = missing.find((i) => i.field === 'message');
    expect(message?.severity).toBe('error');

    const wisdom = missing.find((i) => i.field === 'wisdom_shot');
    expect(wisdom?.severity).toBe('warning');
  });

  it('flags a citation naming a chapter the book does not have', () => {
    // The real fault: DAN. 34:9 quoting Deuteronomy 34:9. Daniel has 12 chapters.
    const result = parseDevotionals(
      entry({ heading: '1ST JANUARY, 2027', memory: '"And Joshua was full of wisdom" DAN. 34:9' }),
      2027,
    );

    const issue = result.issues.find((i) => i.code === 'suspect_scripture_ref');
    expect(issue?.severity).toBe('warning');
    expect(issue?.detail).toContain('12 chapter');
  });

  it('keeps a multi-line message as one paragraph', () => {
    const text = [
      'FRIDAY 1ST JANUARY, 2027',
      'TOPIC: Wrapped',
      'TEXT: ACTS 4:8',
      'MESSAGE: The first line of the message',
      'continues onto a second line',
      'and a third.',
      'PRAYER: Amen.',
    ].join('\n');

    const result = parseDevotionals(text, 2027);
    expect(result.entries[0]!.message).toBe(
      'The first line of the message continues onto a second line and a third.',
    );
    expect(result.entries[0]!.prayer).toBe('Amen.');
  });

  it('separates a label glued to the previous line by a lost paragraph mark', () => {
    const text = 'FRIDAY 1ST JANUARY, 2027 TOPIC: Glued TEXT: ACTS 4:8 MESSAGE: Body.';

    const result = parseDevotionals(text, 2027);
    expect(result.entries).toHaveLength(1);
    expect(result.entries[0]!.topic).toBe('Glued');
    expect(result.entries[0]!.scriptureRef).toBe('ACTS 4:8');
    expect(result.entries[0]!.message).toBe('Body.');
  });

  it('counts errors and warnings separately', () => {
    const result = parseDevotionals(entry({ heading: 'MONDAY 1ST JANUARY, 2027' }), 2027);
    expect(result.stats.errors).toBeGreaterThan(0);
    expect(result.stats.parsed).toBe(1);
    expect(result.stats.dated).toBe(1);
  });
});

describe('headings lost to a missing paragraph mark', () => {
  it('recovers a heading glued to the end of the previous entry', () => {
    // What a hand count of the source document exposed: July held 31 days but
    // the parser placed 30, because one heading had been swallowed into the
    // tail of the entry before it.
    const text = [
      'FRIDAY 1ST JANUARY, 2027',
      'TOPIC: First',
      'TEXT: ACTS 4:8',
      'MESSAGE: Body one.',
      'WISDOM SHOT: Courage is a habit. SATURDAY 2ND JANUARY, 2027',
      'TOPIC: Second',
      'TEXT: ACTS 4:9',
      'MESSAGE: Body two.',
    ].join('\n');

    const result = parseDevotionals(text, 2027);

    expect(result.entries).toHaveLength(2);
    expect(result.entries.map((e) => e.entryDate)).toEqual(['2027-01-01', '2027-01-02']);
    // The heading is taken out of the value it was glued to, not left in it.
    expect(result.entries[0]!.wisdomShot).toBe('Courage is a habit.');
    expect(codes(result.issues)).not.toContain('unparseable_date');
  });

  it('does not split a sentence that mentions a weekday in prose', () => {
    const text = [
      'FRIDAY 1ST JANUARY, 2027',
      'TOPIC: Only one',
      'TEXT: ACTS 4:8',
      'MESSAGE: They met on Sunday 10th August and prayed together.',
    ].join('\n');

    const result = parseDevotionals(text, 2027);

    expect(result.entries).toHaveLength(1);
    expect(result.entries[0]!.entryDate).toBe('2027-01-01');
    expect(result.entries[0]!.message).toBe(
      'They met on Sunday 10th August and prayed together.',
    );
  });

  it('does not split an all-capitals sentence that names a weekday', () => {
    // Capitals alone are not enough of a signal, which is why the split also
    // requires sentence-ending punctuation before the weekday.
    const text = [
      'FRIDAY 1ST JANUARY, 2027',
      'TOPIC: Only one',
      'TEXT: ACTS 4:8',
      'MESSAGE: THEY MET ON SUNDAY 10TH AUGUST AND PRAYED TOGETHER.',
    ].join('\n');

    const result = parseDevotionals(text, 2027);

    expect(result.entries).toHaveLength(1);
    expect(result.entries[0]!.entryDate).toBe('2027-01-01');
    expect(result.entries[0]!.message).toContain('SUNDAY 10TH AUGUST');
  });

  it('never lets a mid-message weekday take over the next entry s date', () => {
    const text = [
      'FRIDAY 1ST JANUARY, 2027',
      'TOPIC: First',
      'TEXT: ACTS 4:8',
      'MESSAGE: The service was held on Monday 5th April that year.',
      'SATURDAY 2ND JANUARY, 2027',
      'TOPIC: Second',
      'TEXT: ACTS 4:9',
      'MESSAGE: Body two.',
    ].join('\n');

    const result = parseDevotionals(text, 2027);

    expect(result.entries.map((e) => e.entryDate)).toEqual(['2027-01-01', '2027-01-02']);
  });
});

describe('headings the real editions actually contain', () => {
  // Every one of these was taken from the 2027 document, where each cost a
  // whole day until it was handled.

  it('reads a heading whose weekday is misspelled, and keeps the day', () => {
    const result = parseDevotionals(entry({ heading: 'THUSDAY 5TH AUGUST, 2027' }), 2027);

    expect(result.entries[0]!.entryDate).toBe('2027-08-05');

    const issue = result.issues.find((i) => i.code === 'weekday_unrecognised');
    expect(issue?.severity).toBe('warning');
    expect(issue?.detail).toContain('THUSDAY');
    // 5 August 2027 really is a Thursday, so the note says what it is.
    expect(issue?.detail).toContain('THURSDAY');
    expect(codes(result.issues)).not.toContain('unparseable_date');
  });

  it('reads MONRDAY too', () => {
    const result = parseDevotionals(entry({ heading: 'MONRDAY 22ND NOVEMBER' }), 2027);
    expect(result.entries[0]!.entryDate).toBe('2027-11-22');
  });

  it('reads a heading with a note after the date', () => {
    const result = parseDevotionals(
      entry({ heading: 'SATURDAY 13TH FEBRUARY (Valentine Day)' }),
      2027,
    );
    expect(result.entries[0]!.entryDate).toBe('2027-02-13');
    expect(result.entries[0]!.rawDateLine).toBe('SATURDAY 13TH FEBRUARY (Valentine Day)');
  });

  it('reads a heading with no weekday at all', () => {
    const result = parseDevotionals(entry({ heading: '18TH OCTOBER, 2027' }), 2027);
    expect(result.entries[0]!.entryDate).toBe('2027-10-18');
    expect(codes(result.issues)).not.toContain('weekday_unrecognised');
  });

  it('reads a heading with a comma after the weekday', () => {
    const result = parseDevotionals(entry({ heading: 'MONDAY, 1ST FEBRUARY, 2027' }), 2027);
    expect(result.entries[0]!.entryDate).toBe('2027-02-01');
  });

  it('still catches a correctly spelled weekday that is simply wrong', () => {
    // Accepting misspellings must not blunt the check that catches a wrong day.
    const result = parseDevotionals(entry({ heading: 'MONDAY 1ST JANUARY, 2027' }), 2027);

    const issue = result.issues.find((i) => i.code === 'weekday_mismatch');
    expect(issue?.severity).toBe('error');
    expect(codes(result.issues)).not.toContain('weekday_unrecognised');
  });
});

describe('entries that must not be torn in half', () => {
  it('keeps one entry together when MESSAGE appears twice', () => {
    // The 2027 edition carries 379 bare MESSAGE lines across 365 days.
    // Splitting on the second one invented phantom entries.
    const text = [
      'FRIDAY 1ST JANUARY, 2027',
      'TOPIC: Whole',
      'TEXT: ACTS 4:8',
      'MESSAGE',
      'The first part of the reflection.',
      'MESSAGE',
      'The second part of the reflection.',
      'PRAYER: Amen.',
    ].join('\n');

    const result = parseDevotionals(text, 2027);

    expect(result.entries).toHaveLength(1);
    expect(result.entries[0]!.message).toBe(
      'The first part of the reflection. The second part of the reflection.',
    );
    expect(result.entries[0]!.entryDate).toBe('2027-01-01');
  });

  it('does not treat the word "topic:" inside a sentence as a label', () => {
    const text = [
      'FRIDAY 1ST JANUARY, 2027',
      'TOPIC: Whole',
      'TEXT: ACTS 4:8',
      'MESSAGE: Take the challenge of todays topic: never stop learning.',
      'PRAYER: Amen.',
    ].join('\n');

    const result = parseDevotionals(text, 2027);

    expect(result.entries).toHaveLength(1);
    expect(result.entries[0]!.topic).toBe('Whole');
    expect(result.entries[0]!.message).toContain('never stop learning');
  });

  it('starts a new entry at each date heading, even without a TOPIC', () => {
    const text = [
      'FRIDAY 1ST JANUARY, 2027',
      'TEXT: ACTS 4:8',
      'MESSAGE: One.',
      'SATURDAY 2ND JANUARY, 2027',
      'TEXT: ACTS 4:9',
      'MESSAGE: Two.',
    ].join('\n');

    const result = parseDevotionals(text, 2027);

    expect(result.entries.map((e) => e.entryDate)).toEqual(['2027-01-01', '2027-01-02']);
    expect(result.entries.map((e) => e.message)).toEqual(['One.', 'Two.']);
  });

  it('gives a heading with nothing after it an entry of its own', () => {
    // Otherwise the heading is swallowed, the day vanishes, and the month comes
    // up short with nothing to show for it.
    const text = [
      'FRIDAY 1ST JANUARY, 2027',
      'SATURDAY 2ND JANUARY, 2027',
      'TOPIC: Second',
      'TEXT: ACTS 4:9',
      'MESSAGE: Two.',
    ].join('\n');

    const result = parseDevotionals(text, 2027);

    expect(result.entries.map((e) => e.entryDate)).toEqual(['2027-01-01', '2027-01-02']);
    expect(result.entries[0]!.topic).toBeNull();
    // The empty day is reported rather than quietly dropped.
    expect(
      result.issues.filter((i) => i.code === 'missing_field' && i.entryIndex === 0).length,
    ).toBeGreaterThan(0);
  });
});

describe('the labels the editions actually use', () => {
  it('reads an entry written with THEME, PASSAGE, M.V and PRAYERS', () => {
    // The 16 July 2027 entry, which had neither a topic nor a reading recorded
    // purely because it used different words for them.
    const text = [
      'FRIDAY 16TH JULY, 2027',
      'THEME: ONLY LET IT BE OF GOD',
      'PASSAGE: ACTS 5:30 - 39',
      'M.V: ACTS 5:39 "But if it is of God, you will not be able to overthrow them"',
      'MESSAGE',
      'The high Priest and Sadducees arrested the Apostles.',
      'PRAYERS: God empower me as you empowered the Apostles of old.',
      'WISDOM SHOT: When God is happy with you, no harm can befall you.',
    ].join('\n');

    const result = parseDevotionals(text, 2027);
    const e = result.entries[0]!;

    expect(e.topic).toBe('ONLY LET IT BE OF GOD');
    expect(e.scriptureRef).toBe('ACTS 5:30 - 39');
    expect(e.memoryVerseRef).toBe('ACTS 5:39');
    expect(e.memoryVerse).toBe('"But if it is of God, you will not be able to overthrow them"');
    expect(e.message).toBe('The high Priest and Sadducees arrested the Apostles.');
    expect(e.prayer).toBe('God empower me as you empowered the Apostles of old.');
    expect(e.wisdomShot).toBe('When God is happy with you, no harm can befall you.');
    expect(result.issues.filter((i) => i.code === 'missing_field')).toHaveLength(0);
  });

  it('reads MASSAGE as MESSAGE', () => {
    const text = [
      'THURSDAY 11TH FEBRUARY, 2027',
      'TOPIC: WALK WITH GOD',
      'TEXT: MATT 6:6-8',
      'MASSAGE',
      'The privilege of seeing another new week.',
    ].join('\n');

    expect(parseDevotionals(text, 2027).entries[0]!.message).toBe(
      'The privilege of seeing another new week.',
    );
  });

  it('does not read a message beginning "Prayer is…" as a prayer label', () => {
    // This emptied the message of two real July entries.
    const text = [
      'SATURDAY 3RD JULY, 2027',
      'TOPIC: THE POWER OF PRAYER',
      'TEXT: ACTS 4:29 - 31',
      'MESSAGE',
      'Prayer is the act of communicating your desires to the one you believe can help.',
      'Prayer is not just a religious activity; it is a powerful connection.',
      'PRAYER: Lord, teach me to pray.',
    ].join('\n');

    const result = parseDevotionals(text, 2027);
    const e = result.entries[0]!;

    expect(e.message).toBe(
      'Prayer is the act of communicating your desires to the one you believe can help. ' +
        'Prayer is not just a religious activity; it is a powerful connection.',
    );
    expect(e.prayer).toBe('Lord, teach me to pray.');
  });

  it('accepts a capitalised label with no colon, as the documents sometimes write', () => {
    const text = [
      'FRIDAY 1ST JANUARY, 2027',
      'TOPIC: A Day',
      'TEXT: ACTS 4:8',
      'MESSAGE: Body.',
      'WISDOM SHOT When God is happy with you, no harm can befall you.',
    ].join('\n');

    expect(parseDevotionals(text, 2027).entries[0]!.wisdomShot).toBe(
      'When God is happy with you, no harm can befall you.',
    );
  });

  it('takes unlabelled paragraphs as the message when no MESSAGE label exists', () => {
    // The 9 February entry: body written as bare paragraphs after the verse.
    // Without this the paragraphs were swallowed into the memory verse.
    const text = [
      'TUESDAY 9TH FEBRUARY, 2027',
      'TOPIC: GOD LOVES YOU',
      'TEXT: ROMANS 5:6-9',
      'MEMORY VERSE: John 3:16 For God so loved the world that he gave his only Son.',
      'God is love. The mystery behind the love of God for man cannot be explained.',
      'Everyone who simply keys into Gods plans is saved.',
      'PRAYER: God locate me at my point of need.',
    ].join('\n');

    const result = parseDevotionals(text, 2027);
    const e = result.entries[0]!;

    expect(e.memoryVerse).toBe('For God so loved the world that he gave his only Son.');
    expect(e.memoryVerseRef).toBe('John 3:16');
    expect(e.message).toBe(
      'God is love. The mystery behind the love of God for man cannot be explained. ' +
        'Everyone who simply keys into Gods plans is saved.',
    );
    expect(e.prayer).toBe('God locate me at my point of need.');
  });

  it('does not let a short field run on into the next entry', () => {
    const text = [
      'FRIDAY 1ST JANUARY, 2027',
      'TOPIC: One',
      'TEXT: ACTS 4:8',
      'MESSAGE: Body one.',
      'SATURDAY 2ND JANUARY, 2027',
      'TOPIC: Two',
      'TEXT: ACTS 4:9',
      'MESSAGE: Body two.',
    ].join('\n');

    const result = parseDevotionals(text, 2027);
    expect(result.entries[0]!.message).toBe('Body one.');
    expect(result.entries[1]!.message).toBe('Body two.');
  });
});

describe('entries that cannot be placed', () => {
  it('attaches the surrounding text so the entry can be found in the document', () => {
    const text = [
      'FRIDAY 1ST JANUARY, 2027',
      'TOPIC: First',
      'TEXT: ACTS 4:8',
      'MESSAGE: Body one.',
      'WISDOM SHOT: Courage is a habit',
      'SATURDY 2N JANUARY 2027',
      'TOPIC: Second',
      'TEXT: ACTS 4:9',
      'MESSAGE: Body two.',
    ].join('\n');

    const result = parseDevotionals(text, 2027);
    const unplaced = result.entries[1]!;

    expect(unplaced.entryDate).toBeNull();
    // The mangled heading is reported rather than discarded.
    expect(unplaced.rawDateLine).toBe('SATURDY 2N JANUARY 2027');

    const issue = result.issues.find(
      (i) => i.code === 'unparseable_date' && i.entryIndex === 1,
    );
    expect(issue?.detail).toContain('SATURDY 2N JANUARY 2027');
  });

  it('says so plainly when there is no text before the entry at all', () => {
    const result = parseDevotionals('TOPIC: Orphan\nTEXT: ACTS 4:8\nMESSAGE: Body.', 2027);

    expect(result.entries[0]!.rawDateLine).toBeNull();
    const issue = result.issues.find((i) => i.code === 'unparseable_date');
    expect(issue?.detail).toContain('No date heading was found');
  });

  it('shows only the tail of a long line, where a lost heading would be', () => {
    const long = 'x'.repeat(400);
    const text = [
      'FRIDAY 1ST JANUARY, 2027',
      'TOPIC: First',
      'TEXT: ACTS 4:8',
      `MESSAGE: ${long} MANGLED HEADING HERE`,
      'TOPIC: Second',
      'TEXT: ACTS 4:9',
      'MESSAGE: Body two.',
    ].join('\n');

    const result = parseDevotionals(text, 2027);
    const context = result.entries[1]!.rawDateLine!;

    expect(context.length).toBeLessThanOrEqual(141);
    expect(context).toContain('MANGLED HEADING HERE');
    expect(context.startsWith('…')).toBe(true);
  });
});

describe('month counting', () => {
  /** A full June, with the 9th carrying the year typo the 2027 edition has. */
  function june(options: { typoOnThe9th: boolean }): string {
    const days: string[] = [];
    for (let day = 1; day <= 30; day++) {
      const heading =
        options.typoOnThe9th && day === 9
          ? 'WEDNESDAY 9TH JUNE, 2026'
          : `${day}TH JUNE, 2027`;
      days.push(entry({ heading, topic: `Day ${day}` }));
    }
    return days.join('\n\n');
  }

  it('does not call a month short because one entry carries the wrong year', () => {
    // Counted by month-of-heading, the document really does hold 30 June
    // entries. Counting only those inside the declared year reported 29 and
    // sent the reviewer looking for a day that was never missing.
    const result = parseDevotionals(june({ typoOnThe9th: true }), 2027);
    const june2027 = result.stats.byMonth[5]!;

    expect(june2027).toEqual({ month: 6, found: 30, expected: 30, misfiled: 1 });
    expect(
      result.issues.filter((i) => i.code === 'month_count_wrong' && i.detail.includes('June')),
    ).toHaveLength(0);
  });

  it('still reports the misfiled year as a blocking error', () => {
    const result = parseDevotionals(june({ typoOnThe9th: true }), 2027);

    const outside = result.issues.find((i) => i.code === 'date_outside_year');
    expect(outside?.severity).toBe('error');
    expect(outside?.detail).toContain('2026');

    // And the weekday check independently disagrees with the printed year:
    // 9 June 2027 is a Wednesday, 9 June 2026 is a Tuesday.
    const weekday = result.issues.find((i) => i.code === 'weekday_mismatch');
    expect(weekday?.severity).toBe('error');
    expect(weekday?.detail).toContain('TUESDAY');
  });

  it('counts a month clean once the year is corrected', () => {
    const result = parseDevotionals(june({ typoOnThe9th: false }), 2027);

    expect(result.stats.byMonth[5]).toEqual({
      month: 6,
      found: 30,
      expected: 30,
      misfiled: 0,
    });
    expect(result.issues.filter((i) => i.severity === 'error')).toHaveLength(0);
  });

  it('still reports a month that is genuinely short', () => {
    const text = june({ typoOnThe9th: false })
      .split('\n\n')
      .slice(0, 29)
      .join('\n\n');

    const result = parseDevotionals(text, 2027);
    expect(result.stats.byMonth[5]).toMatchObject({ found: 29, expected: 30 });
    expect(
      result.issues.find((i) => i.code === 'month_count_wrong' && i.detail.includes('June')),
    ).toBeDefined();
  });

  it('still reports a month with too many entries', () => {
    const text = [june({ typoOnThe9th: false }), entry({ heading: '30TH JUNE, 2027', topic: 'Extra' })].join(
      '\n\n',
    );

    const result = parseDevotionals(text, 2027);
    expect(result.stats.byMonth[5]).toMatchObject({ found: 31, expected: 30 });
    expect(
      result.issues.find((i) => i.code === 'month_count_wrong' && i.detail.includes('June')),
    ).toBeDefined();
    // The extra one lands on a day already taken, which is its own error.
    expect(result.issues.find((i) => i.code === 'duplicate_date')).toBeDefined();
  });
});

describe('normaliseText', () => {
  it('collapses whitespace without merging paragraphs', () => {
    expect(normaliseText('a  \r\n\r\n\r\n  b')).toBe('a\n\nb');
  });

  it('straightens curly quotes so the parser sees one form', () => {
    expect(normaliseText('“Be strong” — he’s right')).toBe(
      '"Be strong" — he\'s right',
    );
  });
});

describe('scripture references', () => {
  it('reads a single verse', () => {
    expect(parseReference('JOHN 3:16')).toMatchObject({
      book: 'John',
      chapter: 3,
      verseStart: 16,
      verseEnd: null,
    });
  });

  it('reads a verse range', () => {
    expect(parseReference('ACTS 4:8-13')).toMatchObject({
      book: 'Acts',
      chapter: 4,
      verseStart: 8,
      verseEnd: 13,
    });
  });

  it('reads an en-dash range', () => {
    expect(parseReference('ACTS 4:8–13')?.verseEnd).toBe(13);
  });

  it('reads a numbered book, in Arabic or Roman numerals', () => {
    expect(parseReference('1 COR. 13:4')?.book).toBe('1 Corinthians');
    expect(parseReference('II TIM 2:15')?.book).toBe('2 Timothy');
  });

  it('reads a multi-word book', () => {
    expect(parseReference('SONG OF SOLOMON 2:1')?.book).toBe('Song of Solomon');
  });

  it('treats PHIL as Philippians and PHLM as Philemon', () => {
    expect(parseReference('PHIL 4:13')?.book).toBe('Philippians');
    expect(parseReference('PHLM 1:6')?.book).toBe('Philemon');
  });

  it('does not read a leading I as the numeral one', () => {
    // The dangerous case: ISA parsed as "1 SA" resolved to 1 Samuel, so a
    // reference to Isaiah quietly pointed at a different book with no warning.
    expect(parseReference('ISAIAH 43:1-3')?.book).toBe('Isaiah');
    expect(parseReference('ISA 49:25')?.book).toBe('Isaiah');
    expect(parseReference('ISA 12:3')?.book).toBe('Isaiah');
    expect(checkReference('ISA 12:3')).toBeNull();
  });

  it('still reads Roman numerals when they stand alone', () => {
    expect(parseReference('I KINGS 3:5-13')?.book).toBe('1 Kings');
    expect(parseReference('I CORINTHIANS 1:28-29')?.book).toBe('1 Corinthians');
    expect(parseReference('III JOHN 1:4')?.book).toBe('3 John');
  });

  it('accepts the misspellings the editions actually use', () => {
    const cases: [string, string][] = [
      ['HEBREW 4:14-16', 'Hebrews'],
      ['COLOSSIAN 2:15-19', 'Colossians'],
      ['MATHEW 11:25-27', 'Matthew'],
      ['PHILIPIANS 4:15-20', 'Philippians'],
      ['PROVERB 24:30-34', 'Proverbs'],
      ['1 CORINTH. 15:9-10', '1 Corinthians'],
      ['REVELATIONS 22:1', 'Revelation'],
    ];
    for (const [text, expected] of cases) {
      expect(parseReference(text)?.book, text).toBe(expected);
      expect(checkReference(text), text).toBeNull();
    }
  });

  it('returns null rather than guessing at an unknown book', () => {
    expect(parseReference('ZORGON 4:8')).toBeNull();
  });

  it('accepts a full stop where a colon was meant', () => {
    expect(parseReference('PSALM 23.1')?.verseStart).toBe(1);
  });

  it('reports a chapter the book does not have', () => {
    expect(checkReference('DAN. 34:9')).toMatchObject({ kind: 'chapter_out_of_range' });
    expect(checkReference('REV 23:1')).toMatchObject({ kind: 'chapter_out_of_range' });
  });

  it('accepts the last real chapter of a book', () => {
    expect(checkReference('DAN 12:1')).toBeNull();
    expect(checkReference('PSALM 150:6')).toBeNull();
  });

  it('reports an unknown book that was clearly meant as a reference', () => {
    expect(checkReference('ZORGON 4:8')).toMatchObject({ kind: 'unknown_book' });
  });

  it('reports a backwards range', () => {
    expect(checkReference('ACTS 4:13-8')).toMatchObject({ kind: 'backwards_range' });
  });

  it('stays quiet about text that is not a citation at all', () => {
    expect(checkReference('Be strong and take heart')).toBeNull();
    expect(checkReference('')).toBeNull();
  });
});

describe('splitMemoryVerse', () => {
  it('separates the quoted words from the trailing reference', () => {
    expect(splitMemoryVerse('"Be strong and take heart" PSALM 31:24')).toEqual({
      text: '"Be strong and take heart"',
      reference: 'PSALM 31:24',
    });
  });

  it('drops a dash left between the words and the reference', () => {
    expect(splitMemoryVerse('Be strong - ACTS 4:13').text).toBe('Be strong');
  });

  it('separates a citation that comes BEFORE the words', () => {
    // The 2027 edition writes most of its memory verses this way round. Taking
    // only the text before the citation recorded a reference with no words,
    // which lost the verse for most of the year.
    expect(
      splitMemoryVerse('2 Timothy 4:7 I have fought the good fight, I have kept the faith.'),
    ).toEqual({
      text: 'I have fought the good fight, I have kept the faith.',
      reference: '2 Timothy 4:7',
    });
  });

  it('handles a citation first with the words in quotation marks', () => {
    expect(splitMemoryVerse('PSALM 31:24 "Be strong and take heart"')).toEqual({
      text: '"Be strong and take heart"',
      reference: 'PSALM 31:24',
    });
  });

  it('keeps the words when there is no reference to find', () => {
    expect(splitMemoryVerse('Be strong and take heart')).toEqual({
      text: 'Be strong and take heart',
      reference: null,
    });
  });

  it('handles a bare reference with no quotation', () => {
    expect(splitMemoryVerse('PSALM 31:24')).toEqual({
      text: null,
      reference: 'PSALM 31:24',
    });
  });
});

describe('dates', () => {
  it('knows 1 January 2027 is a Friday', () => {
    expect(weekdayOf('2027-01-01')).toBe('FRIDAY');
  });

  it('handles the leap rule, including the century cases', () => {
    expect(daysInMonth(2027, 2)).toBe(28);
    expect(daysInMonth(2028, 2)).toBe(29);
    expect(daysInMonth(1900, 2)).toBe(28);
    expect(daysInMonth(2000, 2)).toBe(29);
  });

  it('counts day-of-year across a leap boundary', () => {
    expect(dayOfYear('2027-12-31')).toBe(365);
    expect(dayOfYear('2028-12-31')).toBe(366);
  });

  it('gets the awkward ordinals right', () => {
    expect([1, 2, 3, 4, 11, 12, 13, 21, 22, 23].map(ordinal)).toEqual([
      '1st',
      '2nd',
      '3rd',
      '4th',
      '11th',
      '12th',
      '13th',
      '21st',
      '22nd',
      '23rd',
    ]);
  });

  it('formats a date the way the reader app does', () => {
    expect(formatLong('2027-01-01')).toBe('Friday, 1st January 2027');
  });

  it('returns the input unchanged when it is not a date', () => {
    expect(formatLong('not-a-date')).toBe('not-a-date');
    expect(weekdayOf('2027-02-30')).toBeNull();
  });
});
