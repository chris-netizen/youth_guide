import { useMemo, useRef, useState } from 'react';
import { Link, useNavigate, useParams } from 'react-router-dom';
import {
  deleteStaged,
  discardBatch,
  fetchBatch,
  fetchBatches,
  fetchIssues,
  fetchStaged,
  promoteBatch,
  resolveIssue,
  resolveIssuesByCode,
  saveImport,
  updateStaged,
} from '../lib/queries';
import { extractText } from '../lib/parse/extract';
import { parseDevotionals } from '../lib/parse/parseDevotionals';
import type { ParseResult } from '../lib/parse/parseDevotionals';
import { useSession } from '../lib/session';
import { ErrorBox, Field, Notice, SeverityBadge, Spinner, useAsync } from '../components/ui';
import { AppPreview } from '../components/AppPreview';
import { groupFindings, groupTitle } from '../lib/findings';
import { MONTH_NAMES, formatLong, formatShort, formatTimestamp } from '../lib/dates';
import { checkReference } from '../lib/scripture';
import type { ImportIssue, StagedEntry } from '../lib/types';

export function ImportPage() {
  const { batchId } = useParams();
  return batchId ? <ReviewBatch batchId={batchId} /> : <UploadPanel />;
}

// ----------------------------------------------------------------- uploading

function UploadPanel() {
  const { canEdit } = useSession();
  const navigate = useNavigate();
  const fileInput = useRef<HTMLInputElement>(null);

  const [year, setYear] = useState(String(new Date().getFullYear() + 1));
  const [file, setFile] = useState<File | null>(null);
  const [parsing, setParsing] = useState(false);
  const [result, setResult] = useState<ParseResult | null>(null);
  const [note, setNote] = useState<string | undefined>(undefined);
  const [error, setError] = useState<unknown>(null);
  const [saving, setSaving] = useState(false);
  const [dragging, setDragging] = useState(false);

  const batches = useAsync(() => fetchBatches(), []);
  const parsedYear = Number(year);
  const yearValid = Number.isInteger(parsedYear) && parsedYear >= 2000 && parsedYear <= 2100;

  async function take(next: File) {
    setFile(next);
    setResult(null);
    setNote(undefined);
    setError(null);
    if (!yearValid) return;

    setParsing(true);
    try {
      const extraction = await extractText(next);
      setNote(extraction.note);
      setResult(parseDevotionals(extraction.text, parsedYear));
    } catch (cause) {
      setError(cause);
    } finally {
      setParsing(false);
    }
  }

  async function save() {
    if (!result || !file) return;
    setSaving(true);
    setError(null);
    try {
      const id = await saveImport({
        year: parsedYear,
        filename: file.name,
        bytes: file.size,
        entries: result.entries,
        issues: result.issues,
        note,
      });
      navigate(`/import/${id}`);
    } catch (cause) {
      setError(cause);
    } finally {
      setSaving(false);
    }
  }

  if (!canEdit) {
    return (
      <main className="page">
        <Notice kind="warning" title="Read-only access">
          Importing a document needs an editor role.
        </Notice>
      </main>
    );
  }

  return (
    <main className="page page--wide stack">
      <div className="page__head">
        <div>
          <h1>Import a document</h1>
          <p>
            Upload the Word file for a year and it is read into a holding area, never straight into
            the app. Anything the reader cannot vouch for is listed for you to clear first.
          </p>
        </div>
      </div>

      <ErrorBox error={error} />

      <div className="card card--pad stack">
        <label className="field" style={{ maxWidth: 220, marginBottom: 0 }}>
          <span>Which year is this?</span>
          <input
            type="number"
            value={year}
            min={2000}
            max={2100}
            onChange={(e) => setYear(e.target.value)}
          />
          <span className="field__hint">
            Used where a date heading omits the year, as the November block does.
          </span>
        </label>

        <div
          className={dragging ? 'dropzone dropzone--over' : 'dropzone'}
          onDragOver={(e) => {
            e.preventDefault();
            setDragging(true);
          }}
          onDragLeave={() => setDragging(false)}
          onDrop={(e) => {
            e.preventDefault();
            setDragging(false);
            const dropped = e.dataTransfer.files[0];
            if (dropped) void take(dropped);
          }}
        >
          <p style={{ marginTop: 0 }}>
            <strong>{file ? file.name : 'Drop the Word document here'}</strong>
          </p>
          <p className="muted" style={{ fontSize: 13 }}>
            .doc, .docx or .txt{file ? ` · ${(file.size / 1_048_576).toFixed(1)} MB` : ''}
          </p>
          <input
            ref={fileInput}
            type="file"
            accept=".doc,.docx,.txt,.md"
            style={{ display: 'none' }}
            onChange={(e) => {
              const picked = e.target.files?.[0];
              if (picked) void take(picked);
            }}
          />
          <button
            className="btn btn--ghost"
            disabled={!yearValid}
            onClick={() => fileInput.current?.click()}
          >
            Choose a file
          </button>
        </div>

        {!yearValid ? (
          <Notice kind="warning">Enter a year between 2000 and 2100 first.</Notice>
        ) : null}

        {parsing ? <Spinner label="Reading the document" /> : null}

        {note ? (
          <Notice kind="warning" title="This file needed the fallback reader">
            {note}
          </Notice>
        ) : null}
      </div>

      {result ? (
        <>
          <ParseSummary result={result} year={parsedYear} />
          <div className="inline">
            <button className="btn" onClick={save} disabled={saving || result.entries.length === 0}>
              {saving ? 'Saving…' : `Save ${result.entries.length} entries for review`}
            </button>
            <span className="muted" style={{ fontSize: 13 }}>
              Nothing reaches the app at this step.
            </span>
          </div>
        </>
      ) : null}

      <div className="card">
        <div className="card__head">
          <h3>Earlier imports</h3>
        </div>
        <div className="card__body">
          {batches.loading ? <Spinner /> : null}
          <ErrorBox error={batches.error} />
          {(batches.data ?? []).length === 0 && !batches.loading ? (
            <p className="muted" style={{ margin: 0 }}>
              None yet.
            </p>
          ) : (
            <table className="table">
              <thead>
                <tr>
                  <th>Uploaded</th>
                  <th>Year</th>
                  <th>File</th>
                  <th>Entries</th>
                  <th>Findings</th>
                  <th>Status</th>
                </tr>
              </thead>
              <tbody>
                {(batches.data ?? []).map((batch) => (
                  <tr key={batch.id}>
                    <td className="num">{formatTimestamp(batch.uploaded_at)}</td>
                    <td className="num">{batch.year}</td>
                    <td>
                      <Link to={`/import/${batch.id}`}>{batch.source_filename}</Link>
                    </td>
                    <td className="num">{batch.parsed_count}</td>
                    <td>
                      <div className="inline">
                        {batch.error_count > 0 ? (
                          <SeverityBadge severity="error" count={batch.error_count} />
                        ) : null}
                        {batch.warning_count > 0 ? (
                          <SeverityBadge severity="warning" count={batch.warning_count} />
                        ) : null}
                      </div>
                    </td>
                    <td>
                      <span className="badge">{batch.status.replace('_', ' ')}</span>
                    </td>
                  </tr>
                ))}
              </tbody>
            </table>
          )}
        </div>
      </div>
    </main>
  );
}

function ParseSummary({ result, year }: { result: ParseResult; year: number }) {
  const { stats } = result;
  const grouped = groupFindings(result.issues);
  const [previewIdx, setPreviewIdx] = useState(0);
  const [showPreview, setShowPreview] = useState(result.entries.length > 0);

  const clampedIdx = Math.min(previewIdx, Math.max(0, result.entries.length - 1));
  const sampleEntry = result.entries[clampedIdx] ?? null;

  return (
    <div className="stack">
      <div className="card">
        <div className="card__head">
          <h3>What the reader found</h3>
          <div className="inline">
            {stats.errors > 0 ? <SeverityBadge severity="error" count={stats.errors} /> : null}
            {stats.warnings > 0 ? <SeverityBadge severity="warning" count={stats.warnings} /> : null}
            {result.entries.length > 0 ? (
              <button
                type="button"
                className="btn btn--ghost btn--small"
                onClick={() => setShowPreview((v) => !v)}
              >
                {showPreview ? 'Hide app preview' : 'Preview in app'}
              </button>
            ) : null}
          </div>
        </div>
        <div className="card__body stack">
          <p style={{ margin: 0 }}>
            <strong>{stats.parsed}</strong> entries, <strong>{stats.dated}</strong> of them with a
            readable date.
          </p>

          <div className="scroller" style={{ maxHeight: '32vh' }}>
            <table className="table">
              <thead>
                <tr>
                  <th>Month</th>
                  <th>Found</th>
                  <th>Days in {year}</th>
                  <th />
                </tr>
              </thead>
              <tbody>
                {stats.byMonth.map((month) => (
                  <tr key={month.month}>
                    <td>{MONTH_NAMES[month.month - 1]}</td>
                    <td className="num">{month.found}</td>
                    <td className="num">{month.expected}</td>
                    <td>
                      <div className="inline">
                        {month.found === month.expected ? (
                          <span className="badge badge--published">matches</span>
                        ) : month.found === 0 ? (
                          <span className="badge badge--draft">none</span>
                        ) : (
                          <span className="badge badge--error">
                            {month.found > month.expected ? 'too many' : 'short'}
                          </span>
                        )}
                        {/* Says why a month can read "matches" while an entry in
                            it is still flagged — the heading names this month,
                            but its year is wrong. */}
                        {month.misfiled > 0 ? (
                          <span className="muted" style={{ fontSize: 12 }}>
                            {month.misfiled === 1
                              ? '1 entry dated in another year'
                              : `${month.misfiled} entries dated in another year`}
                          </span>
                        ) : null}
                      </div>
                    </td>
                  </tr>
                ))}
              </tbody>
            </table>
          </div>

          {grouped.length > 0 ? (
            <div className="stack stack--tight">
              <h4 style={{ margin: 0 }}>Findings</h4>
              {grouped.map((group) => (
                <div key={group.key} className="notice">
                  <div style={{ width: '100%' }}>
                    <div className="inline">
                      <SeverityBadge severity={group.severity} />
                      <strong>{groupTitle(group)}</strong>
                      <span className="muted">
                        {group.count} {group.count === 1 ? 'time' : 'times'}
                      </span>
                    </div>
                    <div className="muted" style={{ fontSize: 13, marginTop: 4 }}>
                      {group.sample}
                    </div>
                  </div>
                </div>
              ))}
            </div>
          ) : (
            <Notice kind="success" title="Nothing looked wrong">
              Every entry parsed with a date, the months add up and the citations resolve.
            </Notice>
          )}
        </div>
      </div>

      {showPreview && sampleEntry ? (
        <div className="card">
          <div className="card__head">
            <h3>How this document will look in the app</h3>
            <div className="inline">
              <button
                type="button"
                className="btn btn--ghost btn--small"
                disabled={clampedIdx <= 0}
                onClick={() => setPreviewIdx((i) => Math.max(0, i - 1))}
              >
                Prev
              </button>
              <select
                className="select"
                aria-label="Pick entry to preview"
                value={clampedIdx}
                onChange={(e) => setPreviewIdx(Number(e.target.value))}
                style={{ maxWidth: 280 }}
              >
                {result.entries.map((entry, idx) => (
                  <option key={entry.sourceOrder} value={idx}>
                    #{entry.sourceOrder} · {entry.entryDate ? formatShort(entry.entryDate) : 'Undated'} —{' '}
                    {entry.topic ?? '(no topic)'}
                  </option>
                ))}
              </select>
              <button
                type="button"
                className="btn btn--ghost btn--small"
                disabled={clampedIdx >= result.entries.length - 1}
                onClick={() => setPreviewIdx((i) => Math.min(result.entries.length - 1, i + 1))}
              >
                Next
              </button>
            </div>
          </div>
          <div className="card__body">
            <AppPreview
              yearFallback={year}
              devotional={{
                entryDate: sampleEntry.entryDate,
                topic: sampleEntry.topic,
                scriptureRef: sampleEntry.scriptureRef,
                memoryVerse: sampleEntry.memoryVerse,
                memoryVerseRef: sampleEntry.memoryVerseRef,
                message: sampleEntry.message,
                prayer: sampleEntry.prayer,
                wisdomShot: sampleEntry.wisdomShot,
              }}
            />
          </div>
        </div>
      ) : null}
    </div>
  );
}

// ----------------------------------------------------------------- reviewing

function ReviewBatch({ batchId }: { batchId: string }) {
  const { canEdit } = useSession();
  const navigate = useNavigate();

  const batch = useAsync(() => fetchBatch(batchId), [batchId]);
  const staged = useAsync(() => fetchStaged(batchId), [batchId]);
  const issues = useAsync(() => fetchIssues(batchId), [batchId]);

  const [working, setWorking] = useState(false);
  const [error, setError] = useState<unknown>(null);
  const [applied, setApplied] = useState<string | null>(null);

  const issueList = issues.data ?? [];
  const openErrors = issueList.filter((i) => i.severity === 'error' && !i.resolved);
  const byStaging = useMemo(() => {
    const map = new Map<string, ImportIssue[]>();
    for (const issue of issueList) {
      if (!issue.staging_id) continue;
      const list = map.get(issue.staging_id) ?? [];
      list.push(issue);
      map.set(issue.staging_id, list);
    }
    return map;
  }, [issueList]);

  async function apply() {
    setWorking(true);
    setError(null);
    setApplied(null);
    try {
      const outcome = await promoteBatch(batchId);
      setApplied(
        `${outcome.inserted} added and ${outcome.updated} updated in ${batch.data?.year}. ` +
          'They are in review, not yet live.',
      );
      batch.reload();
    } catch (cause) {
      setError(cause);
    } finally {
      setWorking(false);
    }
  }

  if (batch.loading) {
    return (
      <main className="page">
        <Spinner label="Loading the import" />
      </main>
    );
  }

  if (!batch.data) {
    return (
      <main className="page">
        <Notice kind="error" title="No such import">
          It may have been discarded. <Link to="/import">Back to imports</Link>.
        </Notice>
      </main>
    );
  }

  const info = batch.data;

  return (
    <main className="page page--wide stack">
      <div className="page__head">
        <div>
          <div className="inline">
            <h1>{info.year}</h1>
            <span className="badge">{info.status.replace('_', ' ')}</span>
          </div>
          <p>
            {info.source_filename} · uploaded {formatTimestamp(info.uploaded_at)} ·{' '}
            {info.parsed_count} entries
          </p>
        </div>
        {canEdit && info.status === 'in_review' ? (
          <div className="page__actions">
            <button
              className="btn btn--ghost"
              disabled={working}
              onClick={async () => {
                setWorking(true);
                try {
                  await discardBatch(batchId);
                  navigate('/import');
                } catch (cause) {
                  setError(cause);
                } finally {
                  setWorking(false);
                }
              }}
            >
              Discard
            </button>
            <button className="btn" onClick={apply} disabled={working || openErrors.length > 0}>
              {working ? 'Applying…' : `Apply to ${info.year}`}
            </button>
          </div>
        ) : null}
      </div>

      <ErrorBox error={error ?? staged.error ?? issues.error} />

      {info.notes ? (
        <Notice kind="warning" title="About the file">
          {info.notes}
        </Notice>
      ) : null}

      {applied ? (
        <Notice kind="success" title="Applied">
          {applied} <Link to={`/year/${info.year}`}>Open {info.year}</Link> to read them, then
          publish when you are satisfied.
        </Notice>
      ) : null}

      {openErrors.length > 0 ? (
        <Notice kind="error" title={`${openErrors.length} findings still block this import`}>
          The database refuses to apply a batch with open errors, so each one has to be fixed in the
          staged rows below or marked as checked.
        </Notice>
      ) : info.status === 'in_review' ? (
        <Notice kind="success" title="Nothing is blocking this import">
          Apply it when you are ready. Entries arrive as in review, so the year still has to be
          published separately.
        </Notice>
      ) : null}

      <IssuePanel
        issues={issueList}
        canEdit={canEdit}
        onChanged={() => issues.reload()}
        batchId={batchId}
      />

      <StagedTable
        year={info.year}
        rows={staged.data ?? []}
        issuesByStaging={byStaging}
        canEdit={canEdit && info.status === 'in_review'}
        onSaved={() => {
          staged.reload();
          issues.reload();
        }}
      />
    </main>
  );
}

function IssuePanel({
  issues,
  canEdit,
  batchId,
  onChanged,
}: {
  issues: ImportIssue[];
  canEdit: boolean;
  batchId: string;
  onChanged: () => void;
}) {
  const [expanded, setExpanded] = useState<string | null>(null);
  const [busy, setBusy] = useState(false);

  const groups = groupFindings(issues.filter((i) => !i.resolved));
  const resolvedCount = issues.filter((i) => i.resolved).length;

  if (issues.length === 0) return null;

  return (
    <div className="card">
      <div className="card__head">
        <h3>Findings</h3>
        <span className="muted" style={{ fontSize: 13 }}>
          {resolvedCount} of {issues.length} cleared
        </span>
      </div>
      <div className="card__body stack stack--tight">
        {groups.length === 0 ? (
          <Notice kind="success">Every finding has been cleared.</Notice>
        ) : null}

        {groups.map((group) => {
          const members = issues.filter(
            (i) =>
              !i.resolved &&
              i.code === group.code &&
              i.severity === group.severity &&
              (i.field ?? null) === group.field,
          );
          const open = expanded === group.key;
          return (
            <div key={group.key} className="notice" style={{ display: 'block' }}>
              <div className="inline">
                <SeverityBadge severity={group.severity} />
                <strong>{groupTitle(group)}</strong>
                <span className="muted">
                  {group.count} {group.count === 1 ? 'entry' : 'entries'}
                </span>
                <span style={{ flex: 1 }} />
                <button
                  className="btn btn--quiet"
                  onClick={() => setExpanded(open ? null : group.key)}
                >
                  {open ? 'Hide' : 'Show'}
                </button>
                {canEdit ? (
                  <button
                    className="btn btn--ghost btn--small"
                    disabled={busy}
                    onClick={async () => {
                      setBusy(true);
                      try {
                        await resolveIssuesByCode(batchId, group.code, group.severity, group.field);
                        onChanged();
                      } finally {
                        setBusy(false);
                      }
                    }}
                    title="Mark exactly these findings as checked, without changing the data"
                  >
                    Mark all checked
                  </button>
                ) : null}
              </div>

              {open ? (
                <ul style={{ margin: 'var(--space-xs) 0 0', paddingLeft: '1.1rem' }}>
                  {members.slice(0, 60).map((issue) => (
                    <li key={issue.id} style={{ marginBottom: 4 }}>
                      {issue.detail}
                      {canEdit ? (
                        <button
                          className="btn btn--quiet btn--small"
                          disabled={busy}
                          onClick={async () => {
                            setBusy(true);
                            try {
                              await resolveIssue(issue.id, true);
                              onChanged();
                            } finally {
                              setBusy(false);
                            }
                          }}
                        >
                          checked
                        </button>
                      ) : null}
                    </li>
                  ))}
                  {members.length > 60 ? (
                    <li className="muted">…and {members.length - 60} more of this kind.</li>
                  ) : null}
                </ul>
              ) : null}
            </div>
          );
        })}
      </div>
    </div>
  );
}

function StagedTable({
  year,
  rows,
  issuesByStaging,
  canEdit,
  onSaved,
}: {
  year: number;
  rows: StagedEntry[];
  issuesByStaging: Map<string, ImportIssue[]>;
  canEdit: boolean;
  onSaved: () => void;
}) {
  const [onlyFlagged, setOnlyFlagged] = useState(true);
  const [selectedId, setSelectedId] = useState<string | null>(null);
  const [savingId, setSavingId] = useState<string | null>(null);
  const [error, setError] = useState<unknown>(null);

  const visible = onlyFlagged
    ? rows.filter((row) => (issuesByStaging.get(row.id) ?? []).some((i) => !i.resolved))
    : rows;

  const selectedRow = rows.find((r) => r.id === selectedId) ?? null;

  return (
    <div className="stack">
      <div className="card">
        <div className="card__head">
          <h3>Staged entries</h3>
          <label className="inline" style={{ fontSize: 13 }}>
            <input
              type="checkbox"
              checked={onlyFlagged}
              onChange={(e) => setOnlyFlagged(e.target.checked)}
            />
            Only those with open findings
          </label>
          <span className="muted" style={{ fontSize: 13 }}>
            {visible.length} of {rows.length}
          </span>
        </div>
        <div className="card__body">
          <ErrorBox error={error} />
          <div className="scroller" style={{ maxHeight: '46vh' }}>
            <table className="table">
              <thead>
                <tr>
                  <th>#</th>
                  <th>Heading as written</th>
                  <th>Date</th>
                  <th>Topic</th>
                  <th>Findings</th>
                  <th />
                </tr>
              </thead>
              <tbody>
                {visible.map((row) => {
                  const open = (issuesByStaging.get(row.id) ?? []).filter((i) => !i.resolved);
                  const isSelected = row.id === selectedId;
                  return (
                    <tr
                      key={row.id}
                      style={isSelected ? { background: 'var(--primary-container)' } : undefined}
                    >
                      <td className="num muted">{row.source_order}</td>
                      <td style={{ maxWidth: 220 }}>
                        {row.raw_date_line ?? <span className="muted">— none found —</span>}
                      </td>
                      <td className="num">
                        {canEdit ? (
                          <input
                            className="select"
                            type="date"
                            defaultValue={row.entry_date ?? ''}
                            disabled={savingId === row.id}
                            onBlur={async (e) => {
                              const next = e.target.value || null;
                              if (next === row.entry_date) return;
                              setSavingId(row.id);
                              setError(null);
                              try {
                                await updateStaged(row.id, { entry_date: next });
                                onSaved();
                              } catch (cause) {
                                setError(cause);
                              } finally {
                                setSavingId(null);
                              }
                            }}
                          />
                        ) : (
                          (row.entry_date ?? '—')
                        )}
                        {row.entry_date ? (
                          <div className="muted" style={{ fontSize: 11 }}>
                            {formatShort(row.entry_date)}
                          </div>
                        ) : null}
                      </td>
                      <td>{row.topic ?? <span className="muted">— none —</span>}</td>
                      <td>
                        {open.length === 0 ? (
                          <span className="badge badge--published">clear</span>
                        ) : (
                          <div className="stack stack--tight">
                            {open.map((issue) => (
                              <div key={issue.id} className="inline">
                                <SeverityBadge severity={issue.severity} />
                                <span style={{ fontSize: 13 }}>{issue.detail}</span>
                              </div>
                            ))}
                          </div>
                        )}
                      </td>
                      <td>
                        <div className="inline" style={{ justifyContent: 'flex-end', flexWrap: 'nowrap' }}>
                          <button
                            type="button"
                            className="btn btn--ghost btn--small"
                            onClick={() => setSelectedId(isSelected ? null : row.id)}
                          >
                            {isSelected ? 'Close' : canEdit ? 'Edit & preview' : 'Preview'}
                          </button>
                          {canEdit ? (
                            <button
                              type="button"
                              className="btn btn--quiet btn--small"
                              disabled={savingId === row.id}
                              title="Drop this row from the holding area. Nothing live is touched."
                              onClick={async () => {
                                const what = row.topic ?? row.raw_date_line ?? `entry ${row.source_order}`;
                                if (!window.confirm(`Remove "${what}" from this import?`)) return;
                                setSavingId(row.id);
                                setError(null);
                                try {
                                  await deleteStaged(row.id);
                                  if (selectedId === row.id) setSelectedId(null);
                                  onSaved();
                                } catch (cause) {
                                  setError(cause);
                                } finally {
                                  setSavingId(null);
                                }
                              }}
                            >
                              Remove
                            </button>
                          ) : null}
                        </div>
                      </td>
                    </tr>
                  );
                })}
              </tbody>
            </table>
          </div>
        </div>
      </div>

      {selectedRow ? (
        <StagedInspector
          key={selectedRow.id}
          year={year}
          row={selectedRow}
          issues={(issuesByStaging.get(selectedRow.id) ?? []).filter((i) => !i.resolved)}
          canEdit={canEdit}
          onClose={() => setSelectedId(null)}
          onSaved={onSaved}
        />
      ) : null}
    </div>
  );
}

function StagedInspector({
  year,
  row,
  issues,
  canEdit,
  onClose,
  onSaved,
}: {
  year: number;
  row: StagedEntry;
  issues: ImportIssue[];
  canEdit: boolean;
  onClose: () => void;
  onSaved: () => void;
}) {
  const [entryDate, setEntryDate] = useState(row.entry_date ?? '');
  const [topic, setTopic] = useState(row.topic ?? '');
  const [scripture, setScripture] = useState(row.scripture_ref ?? '');
  const [memory, setMemory] = useState(row.memory_verse ?? '');
  const [memoryRef, setMemoryRef] = useState(row.memory_verse_ref ?? '');
  const [message, setMessage] = useState(row.message ?? '');
  const [prayer, setPrayer] = useState(row.prayer ?? '');
  const [wisdom, setWisdom] = useState(row.wisdom_shot ?? '');
  const [busy, setBusy] = useState(false);
  const [error, setError] = useState<unknown>(null);
  const [saved, setSaved] = useState(false);

  const scriptureProblem = checkReference(scripture);
  const memoryProblem = checkReference(memoryRef);

  async function save(clearRowIssues: boolean) {
    setBusy(true);
    setError(null);
    setSaved(false);
    try {
      await updateStaged(row.id, {
        entry_date: entryDate || null,
        topic: topic.trim() || null,
        scripture_ref: scripture.trim() || null,
        memory_verse: memory.trim() || null,
        memory_verse_ref: memoryRef.trim() || null,
        message: message.trim() || null,
        prayer: prayer.trim() || null,
        wisdom_shot: wisdom.trim() || null,
        reviewed: true,
      });
      if (clearRowIssues) {
        for (const issue of issues) {
          await resolveIssue(issue.id, true);
        }
      }
      setSaved(true);
      onSaved();
    } catch (cause) {
      setError(cause);
    } finally {
      setBusy(false);
    }
  }

  return (
    <div className="editor-preview-grid">
      <div className="card">
        <div className="card__head">
          <h3>
            Staged entry #{row.source_order}
            {entryDate ? ` · ${formatLong(entryDate)}` : ''}
          </h3>
          <button type="button" className="btn btn--ghost btn--small" onClick={onClose}>
            Close
          </button>
        </div>
        <div className="card__body">
          <ErrorBox error={error} />
          {saved ? <Notice kind="success">Staged row updated.</Notice> : null}

          {issues.length > 0 ? (
            <div className="stack stack--tight" style={{ marginBottom: 'var(--space-md)' }}>
              {issues.map((issue) => (
                <div
                  key={issue.id}
                  className={issue.severity === 'error' ? 'notice notice--error' : 'notice notice--warning'}
                >
                  <SeverityBadge severity={issue.severity} />
                  <span style={{ flex: 1 }}>{issue.detail}</span>
                  {canEdit ? (
                    <button
                      type="button"
                      className="btn btn--quiet btn--small"
                      disabled={busy}
                      onClick={async () => {
                        setBusy(true);
                        try {
                          await resolveIssue(issue.id, true);
                          onSaved();
                        } catch (cause) {
                          setError(cause);
                        } finally {
                          setBusy(false);
                        }
                      }}
                    >
                      Mark checked
                    </button>
                  ) : null}
                </div>
              ))}
            </div>
          ) : null}

          <label className="field">
            <span>Date</span>
            <input
              type="date"
              value={entryDate}
              disabled={!canEdit}
              onChange={(e) => setEntryDate(e.target.value)}
            />
            {row.raw_date_line ? (
              <span className="field__hint">Document heading: {row.raw_date_line}</span>
            ) : null}
          </label>

          <Field label="Topic" value={topic} onChange={setTopic} disabled={!canEdit} />
          <Field
            label="Today's reading"
            value={scripture}
            onChange={setScripture}
            disabled={!canEdit}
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
            disabled={!canEdit}
            multiline
            rows={2}
          />
          <Field
            label="Memory verse reference"
            value={memoryRef}
            onChange={setMemoryRef}
            disabled={!canEdit}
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
            disabled={!canEdit}
            multiline
            rows={8}
          />
          <Field label="Prayer" value={prayer} onChange={setPrayer} disabled={!canEdit} multiline rows={3} />
          <Field label="Wisdom shot" value={wisdom} onChange={setWisdom} disabled={!canEdit} multiline rows={2} />

          {canEdit ? (
            <div className="inline">
              <button type="button" className="btn" disabled={busy} onClick={() => save(false)}>
                {busy ? 'Saving…' : 'Save staged entry'}
              </button>
              {issues.length > 0 ? (
                <button
                  type="button"
                  className="btn btn--ghost"
                  disabled={busy}
                  onClick={() => save(true)}
                >
                  Save & mark {issues.length === 1 ? 'finding' : `${issues.length} findings`} checked
                </button>
              ) : null}
            </div>
          ) : null}
        </div>
      </div>

      <div className="editor-preview-sticky">
        <AppPreview
          yearFallback={year}
          devotional={{
            entryDate: entryDate || null,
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
    </div>
  );
}
