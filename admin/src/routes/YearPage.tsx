import { useMemo, useState } from 'react';
import { useParams } from 'react-router-dom';
import {
  createEntry,
  fetchEntries,
  fetchYear,
  publishYear,
  updateEntry,
  updateYear,
} from '../lib/queries';
import { useSession } from '../lib/session';
import { ErrorBox, Field, Notice, Spinner, StatusBadge, useAsync } from '../components/ui';
import { AppPreview } from '../components/AppPreview';
import { allDatesInYear, formatLong, formatShort, weekdayOf } from '../lib/dates';
import { checkReference } from '../lib/scripture';
import type { Devotional, PublicationStatus } from '../lib/types';

type Filter = 'all' | 'incomplete' | 'draft' | 'in_review' | 'published';

export function YearPage() {
  const params = useParams();
  const year = Number(params.year);
  const { canEdit } = useSession();

  const meta = useAsync(() => fetchYear(year), [year]);
  const entries = useAsync(() => fetchEntries(year), [year]);

  const [selectedId, setSelectedId] = useState<string | null>(null);
  const [filter, setFilter] = useState<Filter>('all');
  const [query, setQuery] = useState('');
  const [publishing, setPublishing] = useState(false);
  const [publishError, setPublishError] = useState<unknown>(null);
  const [publishNote, setPublishNote] = useState<string | null>(null);

  const rows = entries.data ?? [];
  const selected = rows.find((e) => e.id === selectedId) ?? null;

  const missing = useMemo(() => {
    const have = new Set(rows.map((e) => e.entry_date));
    return allDatesInYear(year).filter((date) => !have.has(date));
  }, [rows, year]);

  const visible = useMemo(() => {
    const needle = query.trim().toLowerCase();
    return rows.filter((entry) => {
      if (filter === 'incomplete' && isComplete(entry)) return false;
      if (filter !== 'all' && filter !== 'incomplete' && entry.status !== filter) return false;
      if (!needle) return true;
      return (
        entry.topic.toLowerCase().includes(needle) ||
        entry.scripture_ref.toLowerCase().includes(needle) ||
        entry.entry_date.includes(needle)
      );
    });
  }, [rows, filter, query]);

  if (!Number.isInteger(year)) return <NotAYear />;

  async function doPublish() {
    setPublishing(true);
    setPublishError(null);
    setPublishNote(null);
    try {
      const count = await publishYear(year);
      setPublishNote(`${count} ${count === 1 ? 'day is' : 'days are'} now live in the app.`);
      meta.reload();
      entries.reload();
    } catch (cause) {
      setPublishError(cause);
    } finally {
      setPublishing(false);
    }
  }

  const incomplete = rows.filter((e) => !isComplete(e)).length;

  return (
    <main className="page page--wide">
      <div className="page__head">
        <div>
          <div className="inline">
            <h1>{year}</h1>
            {meta.data ? <StatusBadge status={meta.data.status} /> : null}
          </div>
          <p>
            {meta.data?.title ?? ''}
            {meta.data?.annual_theme ? ` · ${meta.data.annual_theme}` : ''}
          </p>
        </div>
        {canEdit ? (
          <div className="page__actions">
            <button
              className="btn"
              onClick={doPublish}
              disabled={publishing || rows.length === 0}
              title={
                incomplete > 0
                  ? `${incomplete} entries are still incomplete; the database will refuse`
                  : 'Make every entry in this year visible in the app'
              }
            >
              {publishing ? 'Publishing…' : 'Publish this year'}
            </button>
          </div>
        ) : null}
      </div>

      <div className="stack">
        <ErrorBox error={meta.error ?? entries.error} />
        {publishError ? <ErrorBox error={publishError} /> : null}
        {publishNote ? (
          <Notice kind="success" title="Published">
            {publishNote}
          </Notice>
        ) : null}

        {missing.length > 0 && rows.length > 0 ? (
          <Notice kind="warning" title={`${missing.length} days have no entry`}>
            Starting with {formatLong(missing[0]!)}. A year can be published with gaps, but readers
            will find nothing on those days.
          </Notice>
        ) : null}

        {entries.loading ? <Spinner label={`Loading ${year}`} /> : null}

        {!entries.loading && rows.length === 0 ? (
          <Notice title="This year has no days yet">
            Import a Word document, or add days one at a time below.
          </Notice>
        ) : null}

        {canEdit ? (
          <AddDay
            year={year}
            missing={missing}
            onAdded={(entry) => {
              entries.reload();
              setSelectedId(entry.id);
            }}
          />
        ) : null}

        {canEdit && meta.data ? (
          <YearDetails
            title={meta.data.title}
            theme={meta.data.annual_theme}
            watchword={meta.data.watchword}
            foreword={meta.data.foreword}
            forewordAuthor={meta.data.foreword_author}
            onSave={async (patch) => {
              await updateYear(year, patch);
              meta.reload();
            }}
          />
        ) : null}

        {rows.length > 0 ? (
          <div className="split">
            <div className="card">
              <div className="card__head">
                <h3>
                  {visible.length === rows.length
                    ? `${rows.length} days`
                    : `${visible.length} of ${rows.length} days`}
                </h3>
                <select
                  className="select"
                  value={filter}
                  aria-label="Filter days"
                  onChange={(e) => setFilter(e.target.value as Filter)}
                >
                  <option value="all">All</option>
                  <option value="incomplete">Incomplete</option>
                  <option value="draft">Draft</option>
                  <option value="in_review">In review</option>
                  <option value="published">Published</option>
                </select>
                <input
                  className="select"
                  type="search"
                  placeholder="Search topic or date"
                  value={query}
                  onChange={(e) => setQuery(e.target.value)}
                />
              </div>
              <div className="scroller">
                <table className="table">
                  <thead>
                    <tr>
                      <th>Day</th>
                      <th>Topic</th>
                      <th>Reading</th>
                      <th>Status</th>
                    </tr>
                  </thead>
                  <tbody>
                    {visible.map((entry) => (
                      <tr
                        key={entry.id}
                        className="table__clickable"
                        aria-selected={entry.id === selectedId}
                        style={
                          entry.id === selectedId
                            ? { background: 'var(--primary-container)' }
                            : undefined
                        }
                        onClick={() => setSelectedId(entry.id)}
                      >
                        <td className="num">
                          {formatShort(entry.entry_date)}
                          <div className="muted" style={{ fontSize: 11 }}>
                            {(weekdayOf(entry.entry_date) ?? '').slice(0, 3)}
                          </div>
                        </td>
                        <td>
                          {entry.topic || <span className="muted">— no topic —</span>}
                          {!isComplete(entry) ? (
                            <div>
                              <span className="badge badge--error">incomplete</span>
                            </div>
                          ) : null}
                        </td>
                        <td className="muted">{entry.scripture_ref}</td>
                        <td>
                          <StatusBadge status={entry.status} />
                        </td>
                      </tr>
                    ))}
                  </tbody>
                </table>
              </div>
            </div>

            <div>
              {selected ? (
                <EntryEditor
                  key={selected.id}
                  entry={selected}
                  readOnly={!canEdit}
                  onSaved={(saved) => entries.set(rows.map((e) => (e.id === saved.id ? saved : e)))}
                />
              ) : (
                <div className="card card--pad">
                  <Notice title="Pick a day">
                    Choose a day on the left to read or set it.
                  </Notice>
                </div>
              )}
            </div>
          </div>
        ) : null}
      </div>
    </main>
  );
}

function NotAYear() {
  return (
    <main className="page">
      <Notice kind="error" title="That is not a year">
        Pick an edition from the switcher at the top.
      </Notice>
    </main>
  );
}

function isComplete(entry: Devotional): boolean {
  return (
    entry.topic.trim().length > 0 &&
    entry.scripture_ref.trim().length > 0 &&
    entry.message.trim().length > 0
  );
}

function EntryEditor({
  entry,
  readOnly,
  onSaved,
}: {
  entry: Devotional;
  readOnly: boolean;
  onSaved: (saved: Devotional) => void;
}) {
  const [topic, setTopic] = useState(entry.topic);
  const [scripture, setScripture] = useState(entry.scripture_ref);
  const [memory, setMemory] = useState(entry.memory_verse ?? '');
  const [memoryRef, setMemoryRef] = useState(entry.memory_verse_ref ?? '');
  const [message, setMessage] = useState(entry.message);
  const [prayer, setPrayer] = useState(entry.prayer ?? '');
  const [wisdom, setWisdom] = useState(entry.wisdom_shot ?? '');
  const [status, setStatus] = useState<PublicationStatus>(entry.status);
  const [busy, setBusy] = useState(false);
  const [error, setError] = useState<unknown>(null);
  const [saved, setSaved] = useState(false);
  const [showPreview, setShowPreview] = useState(true);

  const scriptureProblem = checkReference(scripture);
  const memoryProblem = checkReference(memoryRef);

  async function save() {
    setBusy(true);
    setError(null);
    setSaved(false);
    try {
      const next = await updateEntry(entry.id, {
        topic: topic.trim(),
        scripture_ref: scripture.trim(),
        memory_verse: memory.trim() || null,
        memory_verse_ref: memoryRef.trim() || null,
        message: message.trim(),
        prayer: prayer.trim() || null,
        wisdom_shot: wisdom.trim() || null,
        status,
      });
      onSaved(next);
      setSaved(true);
    } catch (cause) {
      setError(cause);
    } finally {
      setBusy(false);
    }
  }

  return (
    <div className={showPreview ? 'editor-preview-grid' : undefined}>
      <div className="card">
        <div className="card__head">
          <h3>{formatLong(entry.entry_date)}</h3>
          <StatusBadge status={entry.status} />
          <button
            type="button"
            className="btn btn--ghost btn--small"
            onClick={() => setShowPreview((v) => !v)}
          >
            {showPreview ? 'Hide preview' : 'Show app preview'}
          </button>
        </div>
        <div className="card__body">
          <ErrorBox error={error} />
          {saved ? <Notice kind="success">Saved.</Notice> : null}

          <Field label="Topic" value={topic} onChange={setTopic} disabled={readOnly} />
          <Field
            label="Today's reading"
            value={scripture}
            onChange={setScripture}
            disabled={readOnly}
            hint={scriptureProblem ? undefined : 'e.g. ACTS 4:8-13'}
          />
          {scriptureProblem ? (
            <Notice kind="warning" title="Check this reference">
              {scriptureProblem.detail}
            </Notice>
          ) : null}

          <Field
            label="Memory verse"
            value={memory}
            onChange={setMemory}
            disabled={readOnly}
            multiline
            rows={2}
          />
          <Field
            label="Memory verse reference"
            value={memoryRef}
            onChange={setMemoryRef}
            disabled={readOnly}
          />
          {memoryProblem ? (
            <Notice kind="warning" title="Check this reference">
              {memoryProblem.detail}
            </Notice>
          ) : null}

          <Field
            label="Message"
            value={message}
            onChange={setMessage}
            disabled={readOnly}
            multiline
            rows={10}
          />
          <Field label="Prayer" value={prayer} onChange={setPrayer} disabled={readOnly} multiline rows={3} />
          <Field label="Wisdom shot" value={wisdom} onChange={setWisdom} disabled={readOnly} multiline rows={2} />

          {!readOnly ? (
            <div className="inline">
              <label className="inline">
                <span className="muted" style={{ fontSize: 13 }}>
                  Status
                </span>
                <select
                  className="select"
                  value={status}
                  onChange={(e) => setStatus(e.target.value as PublicationStatus)}
                >
                  <option value="draft">Draft</option>
                  <option value="in_review">In review</option>
                  <option value="published">Published</option>
                  <option value="archived">Archived</option>
                </select>
              </label>
              <button className="btn" onClick={save} disabled={busy}>
                {busy ? 'Saving…' : 'Save'}
              </button>
            </div>
          ) : (
            <Notice>You have read-only access, so this day cannot be changed here.</Notice>
          )}
        </div>
      </div>

      {showPreview ? (
        <div className="editor-preview-sticky">
          <AppPreview
            yearFallback={entry.year}
            devotional={{
              entryDate: entry.entry_date,
              topic,
              scriptureRef: scripture,
              memoryVerse: memory,
              memoryVerseRef: memoryRef,
              message,
              prayer,
              wisdomShot: wisdom,
            }}
          />
        </div>
      ) : null}
    </div>
  );
}

function AddDay({
  year,
  missing,
  onAdded,
}: {
  year: number;
  missing: string[];
  onAdded: (entry: Devotional) => void;
}) {
  const [open, setOpen] = useState(false);
  const [date, setDate] = useState(missing[0] ?? `${year}-01-01`);
  const [topic, setTopic] = useState('');
  const [busy, setBusy] = useState(false);
  const [error, setError] = useState<unknown>(null);

  async function submit(event: React.FormEvent) {
    event.preventDefault();
    setBusy(true);
    setError(null);
    try {
      const created = await createEntry({
        year,
        entry_date: date,
        topic: topic.trim(),
        scripture_ref: '',
        message: '',
      });
      onAdded(created);
      setOpen(false);
      setTopic('');
    } catch (cause) {
      setError(cause);
    } finally {
      setBusy(false);
    }
  }

  if (!open) {
    return (
      <div>
        <button className="btn btn--ghost btn--small" onClick={() => setOpen(true)}>
          Add a day
        </button>
      </div>
    );
  }

  return (
    <form className="card card--pad stack" onSubmit={submit}>
      <h3>Add a day</h3>
      <ErrorBox error={error} />
      <div className="row">
        <label className="field">
          <span>Date</span>
          <input
            type="date"
            value={date}
            min={`${year}-01-01`}
            max={`${year}-12-31`}
            onChange={(e) => setDate(e.target.value)}
          />
          <span className="field__hint">
            {missing.length > 0
              ? `${missing.length} days of ${year} are still empty.`
              : `Every day of ${year} already has an entry.`}
          </span>
        </label>
        <Field label="Topic" value={topic} onChange={setTopic} hint="You can fill the rest after." />
      </div>
      <div className="inline">
        <button className="btn" type="submit" disabled={busy || !date}>
          {busy ? 'Adding…' : 'Add'}
        </button>
        <button className="btn btn--quiet" type="button" onClick={() => setOpen(false)}>
          Cancel
        </button>
      </div>
    </form>
  );
}

function YearDetails({
  title,
  theme,
  watchword,
  foreword,
  forewordAuthor,
  onSave,
}: {
  title: string;
  theme: string | null;
  watchword: string | null;
  foreword: string | null;
  forewordAuthor: string | null;
  onSave: (patch: {
    title: string;
    annual_theme: string | null;
    watchword: string | null;
    foreword: string | null;
    foreword_author: string | null;
  }) => Promise<void>;
}) {
  const [open, setOpen] = useState(false);
  const [nextTitle, setTitle] = useState(title);
  const [nextTheme, setTheme] = useState(theme ?? '');
  const [nextWatchword, setWatchword] = useState(watchword ?? '');
  const [nextForeword, setForeword] = useState(foreword ?? '');
  const [nextAuthor, setAuthor] = useState(forewordAuthor ?? '');
  const [busy, setBusy] = useState(false);
  const [error, setError] = useState<unknown>(null);

  if (!open) {
    return (
      <div>
        <button className="btn btn--ghost btn--small" onClick={() => setOpen(true)}>
          Edit title, theme, watchword and foreword
        </button>
      </div>
    );
  }

  return (
    <div className="card card--pad stack">
      <h3>Edition details</h3>
      <ErrorBox error={error} />
      <Field label="Title" value={nextTitle} onChange={setTitle} />
      <Field
        label="Conference theme"
        value={nextTheme}
        onChange={setTheme}
        hint="e.g. Your SEASON OF DIVINE VISITATION has come. John 5:8"
      />
      <Field
        label="Watchword"
        value={nextWatchword}
        onChange={setWatchword}
        multiline
        rows={2}
      />
      <Field
        label="Foreword"
        value={nextForeword}
        onChange={setForeword}
        multiline
        rows={8}
        hint="Shown on the Foreword screen in the app, not against any single day."
      />
      <Field
        label="Foreword author & sign-off"
        value={nextAuthor}
        onChange={setAuthor}
        multiline
        rows={5}
        hint="Name, title, and address (each on its own line)."
      />
      <div className="inline">
        <button
          className="btn"
          disabled={busy || !nextTitle.trim()}
          onClick={async () => {
            setBusy(true);
            setError(null);
            try {
              await onSave({
                title: nextTitle.trim(),
                annual_theme: nextTheme.trim() || null,
                watchword: nextWatchword.trim() || null,
                foreword: nextForeword.trim() || null,
                foreword_author: nextAuthor.trim() || null,
              });
              setOpen(false);
            } catch (cause) {
              setError(cause);
            } finally {
              setBusy(false);
            }
          }}
        >
          {busy ? 'Saving…' : 'Save details'}
        </button>
        <button className="btn btn--quiet" onClick={() => setOpen(false)}>
          Cancel
        </button>
      </div>
    </div>
  );
}
