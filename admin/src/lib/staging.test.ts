import { describe, expect, it } from 'vitest';
import { claimDate } from './staging';

describe('claimDate', () => {
  it('keeps the first entry to claim a day', () => {
    const taken = new Set<string>();
    expect(claimDate('2027-02-01', taken)).toBe('2027-02-01');
  });

  it('takes the date from a second entry claiming the same day', () => {
    // Not the row — the date. The row survives so a person can see its heading
    // and decide where it belongs; the insert survives because the staging
    // table allows only one row per date per batch.
    const taken = new Set<string>();
    claimDate('2027-02-01', taken);
    expect(claimDate('2027-02-01', taken)).toBeNull();
  });

  it('leaves unrelated days alone', () => {
    const taken = new Set<string>();
    claimDate('2027-02-01', taken);
    expect(claimDate('2027-02-02', taken)).toBe('2027-02-02');
    expect(claimDate('2027-02-03', taken)).toBe('2027-02-03');
  });

  it('passes an absent date through without claiming anything', () => {
    const taken = new Set<string>();
    expect(claimDate(null, taken)).toBeNull();
    expect(claimDate(null, taken)).toBeNull();
    expect(taken.size).toBe(0);
  });

  it('survives a third entry on the same day', () => {
    const taken = new Set<string>();
    const dates = ['2027-02-01', '2027-02-01', '2027-02-01'];
    expect(dates.map((d) => claimDate(d, taken))).toEqual(['2027-02-01', null, null]);
  });

  it('produces no repeated date across a whole run', () => {
    // The property that matters: whatever comes in, what goes out never
    // repeats a day, so the unique constraint on staging cannot be hit.
    const taken = new Set<string>();
    const input = [
      '2027-01-01',
      '2027-01-02',
      '2027-01-01',
      null,
      '2027-01-03',
      '2027-01-02',
      null,
    ];

    const output = input.map((d) => claimDate(d, taken)).filter((d): d is string => d !== null);

    expect(new Set(output).size).toBe(output.length);
    expect(output).toEqual(['2027-01-01', '2027-01-02', '2027-01-03']);
  });
});
