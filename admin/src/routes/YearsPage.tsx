import { useState } from 'react';
import { Link } from 'react-router-dom';
import { createYear, fetchYearSummaries } from '../lib/queries';
import { useSession } from '../lib/session';
import { ErrorBox, Field, Meter, Notice, Spinner, StatusBadge, useAsync } from '../components/ui';
import { formatShort, formatTimestamp } from '../lib/dates';
import type { YearSummary } from '../lib/types';

/**
 * The history of editions, newest first — the view the team asked for, so a
 * past year can be looked at without anything being restored or re-imported.
 *
 * Every number comes from the `devotional_year_summary` view, which rolls the
 * counts up in the database. Fetching 365 rows per year to count them in the
 * browser would make opening this page cost thousands of rows.
 */
export function YearsPage() {
  const { canEdit } = useSession();
  const years = useAsync(fetchYearSummaries, []);
  const [adding, setAdding] = useState(false);

  return (
    <main className="page">
      <div className="page__head">
        <div>
          <h1>Editions</h1>
          <p>
            Every year of the devotional, newest first. Open one to read or set its days; a year
            stays invisible to the app until it is published.
          </p>
        </div>
        {canEdit ? (
          <div className="page__actions">
            <Link className="btn btn--ghost" to="/import">
              Import a document
            </Link>
            <button className="btn" onClick={() => setAdding((v) => !v)}>
              {adding ? 'Cancel' : 'New edition'}
            </button>
          </div>
        ) : null}
      </div>

      {adding ? (
        <NewYearForm
          onDone={() => {
            setAdding(false);
            years.reload();
          }}
        />
      ) : null}

      <ErrorBox error={years.error} />

      {years.loading ? <Spinner label="Loading editions" /> : null}

      {!years.loading && (years.data ?? []).length === 0 ? (
        <Notice title="No editions yet">
          {canEdit
            ? 'Create one above, or import a Word document and the year will be created for you.'
            : 'Nothing has been set up yet.'}
        </Notice>
      ) : null}

      <div className="grid grid--years">
        {(years.data ?? []).map((year) => (
          <YearCard key={year.year} year={year} />
        ))}
      </div>
    </main>
  );
}

function YearCard({ year }: { year: YearSummary }) {
  const complete = year.entry_count >= year.days_in_year;

  return (
    <Link to={`/year/${year.year}`} className="card" style={{ textDecoration: 'none', color: 'inherit' }}>
      <div className="card__head">
        <h2 style={{ fontSize: 24 }}>{year.year}</h2>
        <StatusBadge status={year.status} />
      </div>
      <div className="card__body stack stack--tight">
        <div style={{ fontWeight: 600 }}>{year.title}</div>
        {year.annual_theme ? <div className="muted">{year.annual_theme}</div> : null}

        <div style={{ marginTop: 'var(--space-xs)' }}>
          <Meter value={year.entry_count} max={year.days_in_year} />
          <div className="muted" style={{ fontSize: 13, marginTop: 4 }}>
            {year.entry_count} of {year.days_in_year} days
            {complete ? ' · complete' : ` · ${year.days_in_year - year.entry_count} still empty`}
          </div>
        </div>

        <div className="inline" style={{ marginTop: 'var(--space-xs)' }}>
          {year.published_count > 0 ? (
            <span className="badge badge--published">{year.published_count} live</span>
          ) : null}
          {year.in_review_count > 0 ? (
            <span className="badge badge--in_review">{year.in_review_count} to review</span>
          ) : null}
          {year.draft_count > 0 ? (
            <span className="badge badge--draft">{year.draft_count} draft</span>
          ) : null}
        </div>

        <div className="muted" style={{ fontSize: 12, marginTop: 'var(--space-xs)' }}>
          {year.first_entry && year.last_entry
            ? `${formatShort(year.first_entry)} – ${formatShort(year.last_entry)}`
            : 'No entries yet'}
          {year.published_at ? ` · published ${formatTimestamp(year.published_at)}` : ''}
        </div>
      </div>
    </Link>
  );
}

function NewYearForm({ onDone }: { onDone: () => void }) {
  const thisYear = new Date().getFullYear();
  const [year, setYear] = useState(String(thisYear + 1));
  const [title, setTitle] = useState(`${thisYear + 1} Young Mind Reflection`);
  const [theme, setTheme] = useState('');
  const [busy, setBusy] = useState(false);
  const [error, setError] = useState<unknown>(null);

  const parsed = Number(year);
  const valid = Number.isInteger(parsed) && parsed >= 2000 && parsed <= 2100 && title.trim() !== '';

  async function submit(event: React.FormEvent) {
    event.preventDefault();
    if (!valid) return;
    setBusy(true);
    setError(null);
    try {
      await createYear({ year: parsed, title: title.trim(), annual_theme: theme.trim() || null });
      onDone();
    } catch (cause) {
      setError(cause);
    } finally {
      setBusy(false);
    }
  }

  return (
    <form className="card card--pad stack" style={{ marginBottom: 'var(--space-lg)' }} onSubmit={submit}>
      <h2>New edition</h2>
      <ErrorBox error={error} />
      <div className="row">
        <Field
          label="Year"
          value={year}
          onChange={(next) => {
            setYear(next);
            // Keep the title in step while it still looks auto-generated, and
            // leave it alone once someone has written their own.
            const n = Number(next);
            if (Number.isInteger(n) && /^\d{4} Young Mind Reflection$/.test(title)) {
              setTitle(`${next} Young Mind Reflection`);
            }
          }}
          hint="Between 2000 and 2100."
        />
        <Field label="Title" value={title} onChange={setTitle} />
      </div>
      <Field
        label="Annual theme"
        value={theme}
        onChange={setTheme}
        hint="Optional. Shown on the edition card."
      />
      <div className="inline">
        <button className="btn" type="submit" disabled={busy || !valid}>
          {busy ? 'Creating…' : 'Create edition'}
        </button>
        <span className="muted" style={{ fontSize: 13 }}>
          It starts as a draft, so nothing reaches readers yet.
        </span>
      </div>
    </form>
  );
}
