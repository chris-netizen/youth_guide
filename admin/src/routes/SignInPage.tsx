import { useState } from 'react';
import { useSession } from '../lib/session';
import { ErrorBox, Field, Notice } from '../components/ui';

/**
 * Sign-in only — there is deliberately no sign-up.
 *
 * An account that can set what thousands of readers see every morning should
 * not be self-serve. An admin creates the account and grants the role, which
 * also means the `app_user` row and the auth user are always created together
 * by someone who meant to.
 */
export function SignInPage() {
  const { signIn, sendPasswordReset, authError } = useSession();
  const [email, setEmail] = useState('');
  const [password, setPassword] = useState('');
  const [forgot, setForgot] = useState(false);
  const [resetSent, setResetSent] = useState(false);
  const [busy, setBusy] = useState(false);
  const [error, setError] = useState<unknown>(null);

  async function submit(event: React.FormEvent) {
    event.preventDefault();
    setBusy(true);
    setError(null);
    setResetSent(false);
    try {
      if (forgot) {
        await sendPasswordReset(email.trim());
        setResetSent(true);
      } else {
        await signIn(email.trim(), password);
      }
    } catch (cause) {
      setError(cause);
    } finally {
      setBusy(false);
    }
  }

  return (
    <div className="centre">
      <form className="card card--pad auth stack" onSubmit={submit}>
        <div>
          <h1>Young Mind Reflection</h1>
          <p className="muted" style={{ marginTop: 'var(--space-xxs)' }}>
            {forgot ? 'Reset your password' : 'Management sign-in'}
          </p>
        </div>

        {authError ? (
          <Notice kind="warning" title="Sign-in link expired or invalid">
            {authError}. Request a fresh reset link below.
          </Notice>
        ) : null}

        <ErrorBox error={error} />

        {resetSent ? (
          <Notice kind="success" title="Reset link sent">
            Check your inbox for a fresh password reset email and open it in this browser.
          </Notice>
        ) : null}

        <div>
          <Field label="Email" type="email" value={email} onChange={setEmail} />
          {!forgot ? (
            <Field label="Password" type="password" value={password} onChange={setPassword} />
          ) : null}
        </div>

        <button
          className="btn"
          type="submit"
          disabled={busy || !email || (!forgot && !password)}
        >
          {busy
            ? forgot
              ? 'Sending…'
              : 'Signing in…'
            : forgot
              ? 'Send password reset email'
              : 'Sign in'}
        </button>

        <button
          type="button"
          className="btn btn--quiet"
          onClick={() => {
            setForgot((v) => !v);
            setError(null);
            setResetSent(false);
          }}
        >
          {forgot ? 'Back to sign-in' : 'Forgot password?'}
        </button>

        <Notice>
          Accounts are created by an administrator, not here. If you need access, ask one of them to
          add you as an editor.
        </Notice>
      </form>
    </div>
  );
}

export function ResetPasswordPage() {
  const { updatePassword, signOut } = useSession();
  const [password, setPassword] = useState('');
  const [confirm, setConfirm] = useState('');
  const [busy, setBusy] = useState(false);
  const [error, setError] = useState<unknown>(null);

  const mismatch = confirm.length > 0 && password !== confirm;
  const tooShort = password.length > 0 && password.length < 8;

  async function submit(event: React.FormEvent) {
    event.preventDefault();
    if (password.length < 8 || password !== confirm) return;
    setBusy(true);
    setError(null);
    try {
      await updatePassword(password);
    } catch (cause) {
      setError(cause);
    } finally {
      setBusy(false);
    }
  }

  return (
    <div className="centre">
      <form className="card card--pad auth stack" onSubmit={submit}>
        <div>
          <h1>Set a new password</h1>
          <p className="muted" style={{ marginTop: 'var(--space-xxs)' }}>
            Choose a strong password (at least 8 characters) for your management account.
          </p>
        </div>

        <ErrorBox error={error} />

        <div>
          <Field label="New password" type="password" value={password} onChange={setPassword} />
          <Field label="Confirm password" type="password" value={confirm} onChange={setConfirm} />
        </div>

        {tooShort ? <Notice kind="warning">Use at least 8 characters.</Notice> : null}
        {mismatch ? <Notice kind="error">Passwords do not match.</Notice> : null}

        <button
          className="btn"
          type="submit"
          disabled={busy || password.length < 8 || password !== confirm}
        >
          {busy ? 'Updating…' : 'Save new password'}
        </button>

        <button type="button" className="btn btn--quiet" onClick={signOut}>
          Cancel and sign out
        </button>
      </form>
    </div>
  );
}
