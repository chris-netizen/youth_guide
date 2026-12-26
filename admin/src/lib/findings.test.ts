import { describe, expect, it } from 'vitest';
import { groupFindings, groupTitle, humanCode } from './findings';
import type { Finding } from './findings';

const missingMessage: Finding = {
  code: 'missing_field',
  severity: 'error',
  field: 'message',
  detail: 'MESSAGE is missing or empty.',
};

const absentWisdom: Finding = {
  code: 'missing_field',
  severity: 'warning',
  field: 'wisdom_shot',
  detail: 'WISDOM SHOT is absent. The reader app simply omits the section.',
};

const absentMemory: Finding = {
  code: 'missing_field',
  severity: 'warning',
  field: 'memory_verse',
  detail: 'MEMORY VERSE is absent. The reader app simply omits the section.',
};

describe('groupFindings', () => {
  it('does not merge an error and a warning that share a code', () => {
    // The bug this replaces: one row reading "A field is missing — ERROR —
    // 354 times", over an example about a field whose absence is a warning.
    const groups = groupFindings([missingMessage, absentWisdom, absentWisdom]);

    expect(groups).toHaveLength(2);
    expect(groups.map((g) => [g.severity, g.count])).toEqual([
      ['error', 1],
      ['warning', 2],
    ]);
  });

  it('does not merge two warnings about different fields', () => {
    const groups = groupFindings([absentWisdom, absentMemory]);
    expect(groups).toHaveLength(2);
    expect(new Set(groups.map((g) => g.field))).toEqual(new Set(['wisdom_shot', 'memory_verse']));
  });

  it('takes each group s example from that group, not from a neighbour', () => {
    const groups = groupFindings([missingMessage, absentMemory]);
    const error = groups.find((g) => g.severity === 'error');
    const warning = groups.find((g) => g.severity === 'warning');

    expect(error?.sample).toContain('MESSAGE');
    expect(warning?.sample).toContain('MEMORY VERSE');
  });

  it('puts errors first, then the most numerous', () => {
    const groups = groupFindings([
      absentWisdom,
      absentWisdom,
      absentWisdom,
      absentMemory,
      missingMessage,
    ]);

    expect(groups.map((g) => g.severity)).toEqual(['error', 'warning', 'warning']);
    expect(groups[1]?.count).toBe(3);
    expect(groups[2]?.count).toBe(1);
  });

  it('gives every group a key that identifies it exactly', () => {
    const groups = groupFindings([missingMessage, absentWisdom, absentMemory]);
    const keys = groups.map((g) => g.key);
    expect(new Set(keys).size).toBe(3);
    expect(keys).toContain('missing_field|error|message');
  });

  it('keeps a null field distinct from a named one', () => {
    const groups = groupFindings([
      { code: 'field_order_swapped', severity: 'warning', field: null, detail: 'a' },
      { code: 'field_order_swapped', severity: 'warning', field: 'topic', detail: 'b' },
    ]);
    expect(groups).toHaveLength(2);
  });

  it('treats a missing field property the same as an explicit null', () => {
    const groups = groupFindings([
      { code: 'missing_days', severity: 'warning', detail: 'a' },
      { code: 'missing_days', severity: 'warning', field: null, detail: 'b' },
    ]);
    expect(groups).toHaveLength(1);
    expect(groups[0]?.count).toBe(2);
  });

  it('counts an empty list as no groups', () => {
    expect(groupFindings([])).toEqual([]);
  });
});

describe('groupTitle', () => {
  it('names the field, and says missing for a required one', () => {
    const [group] = groupFindings([missingMessage]);
    expect(groupTitle(group!)).toBe('MESSAGE is missing');
  });

  it('says absent for an optional one, which reads less alarming on purpose', () => {
    const [group] = groupFindings([absentMemory]);
    expect(groupTitle(group!)).toBe('MEMORY VERSE is absent');
  });

  it('names the field a suspect reference was found in', () => {
    const [group] = groupFindings([
      {
        code: 'suspect_scripture_ref',
        severity: 'warning',
        field: 'memory_verse_ref',
        detail: '"DAN. 34:9" — Daniel has 12 chapters.',
      },
    ]);
    expect(groupTitle(group!)).toBe('The memory verse reference looks wrong');
  });

  it('falls back to the code for findings that have no field', () => {
    const [group] = groupFindings([
      { code: 'weekday_mismatch', severity: 'error', field: 'entry_date', detail: 'x' },
    ]);
    expect(groupTitle(group!)).toBe('The weekday does not match the date');
  });

  it('renders an unknown code readably rather than raw', () => {
    expect(humanCode('some_new_code')).toBe('some new code');
  });
});
