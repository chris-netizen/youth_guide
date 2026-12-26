import { useCallback, useEffect, useRef, useState } from 'react';
import type { ReactNode } from 'react';
import type { IssueSeverity, PublicationStatus } from '../lib/types';
import { STATUS_LABEL } from '../lib/types';
import { readableError } from '../lib/supabase';

export function StatusBadge({ status }: { status: PublicationStatus }) {
  return <span className={`badge badge--${status}`}>{STATUS_LABEL[status]}</span>;
}

export function SeverityBadge({ severity, count }: { severity: IssueSeverity; count?: number }) {
  const label = severity === 'error' ? 'Error' : 'Warning';
  return (
    <span className={`badge badge--${severity}`}>
      {count === undefined ? label : `${count} ${label.toLowerCase()}${count === 1 ? '' : 's'}`}
    </span>
  );
}

export function Notice({
  kind = 'info',
  title,
  children,
}: {
  kind?: 'info' | 'error' | 'warning' | 'success';
  title?: string;
  children?: ReactNode;
}) {
  return (
    <div className={kind === 'info' ? 'notice' : `notice notice--${kind}`} role={kind === 'error' ? 'alert' : undefined}>
      <div>
        {title ? <strong>{title}</strong> : null}
        {children}
      </div>
    </div>
  );
}

export function ErrorBox({ error }: { error: unknown }) {
  if (!error) return null;
  return (
    <Notice kind="error" title="That did not work">
      {readableError(error)}
    </Notice>
  );
}

export function Spinner({ label }: { label?: string }) {
  return (
    <div className="inline" role="status">
      <div className="spin" />
      <span className="muted">{label ?? 'Loading'}</span>
    </div>
  );
}

export function Meter({ value, max }: { value: number; max: number }) {
  const pct = max > 0 ? Math.min(100, Math.round((value / max) * 100)) : 0;
  return (
    <div
      className="meter"
      role="progressbar"
      aria-valuenow={value}
      aria-valuemin={0}
      aria-valuemax={max}
    >
      <i style={{ width: `${pct}%` }} />
    </div>
  );
}

export interface Async<T> {
  data: T | null;
  error: unknown;
  loading: boolean;
  reload: () => void;
  /** Replaces the held value without a round trip, after a known-good write. */
  set: (next: T) => void;
}

/**
 * Runs an async read and keeps its result.
 *
 * `cancelled` is checked before every state write: without it, a reload that
 * resolves after a newer one would overwrite fresher data with staler data, and
 * switching years quickly is exactly how that happens.
 */
export function useAsync<T>(run: () => Promise<T>, deps: unknown[]): Async<T> {
  const [data, setData] = useState<T | null>(null);
  const [error, setError] = useState<unknown>(null);
  const [loading, setLoading] = useState(true);
  const [nonce, setNonce] = useState(0);
  const runRef = useRef(run);
  runRef.current = run;

  useEffect(() => {
    let cancelled = false;
    setLoading(true);
    setError(null);

    runRef
      .current()
      .then((value) => {
        if (!cancelled) setData(value);
      })
      .catch((cause: unknown) => {
        if (!cancelled) setError(cause);
      })
      .finally(() => {
        if (!cancelled) setLoading(false);
      });

    return () => {
      cancelled = true;
    };
    // eslint-disable-next-line react-hooks/exhaustive-deps
  }, [...deps, nonce]);

  const reload = useCallback(() => setNonce((n) => n + 1), []);

  return { data, error, loading, reload, set: setData };
}

/** A labelled text input or textarea, so forms stay consistent. */
export function Field({
  label,
  value,
  onChange,
  hint,
  multiline,
  rows,
  type = 'text',
  disabled,
  placeholder,
}: {
  label: string;
  value: string;
  onChange: (next: string) => void;
  hint?: string;
  multiline?: boolean;
  rows?: number;
  type?: string;
  disabled?: boolean;
  placeholder?: string;
}) {
  return (
    <label className="field">
      <span>{label}</span>
      {multiline ? (
        <textarea
          value={value}
          rows={rows ?? 4}
          disabled={disabled}
          placeholder={placeholder}
          onChange={(e) => onChange(e.target.value)}
        />
      ) : (
        <input
          type={type}
          value={value}
          disabled={disabled}
          placeholder={placeholder}
          onChange={(e) => onChange(e.target.value)}
        />
      )}
      {hint ? <span className="field__hint">{hint}</span> : null}
    </label>
  );
}
