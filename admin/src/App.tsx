import { NavLink, Navigate, Route, Routes, useLocation, useNavigate } from 'react-router-dom';
import { useSession } from './lib/session';
import { fetchYearSummaries } from './lib/queries';
import { Notice, Spinner, useAsync } from './components/ui';
import { ResetPasswordPage, SignInPage } from './routes/SignInPage';
import { YearsPage } from './routes/YearsPage';
import { YearPage } from './routes/YearPage';
import { ImportPage } from './routes/ImportPage';

export function App() {
  const { session, role, loading, recoveryMode, signOut } = useSession();

  if (loading) {
    return (
      <div className="centre">
        <Spinner label="Checking your sign-in" />
      </div>
    );
  }

  if (recoveryMode && session) return <ResetPasswordPage />;

  if (!session) return <SignInPage />;

  // Signed in, but nobody has granted a role yet. Distinct from being a viewer,
  // and worth saying plainly rather than showing a page full of nothing.
  if (role === null) {
    return (
      <div className="centre">
        <div className="card card--pad auth stack">
          <h1>Almost there</h1>
          <Notice kind="warning" title="Your account has no role yet">
            You are signed in as <strong>{session.user.email}</strong>, but an administrator still
            needs to add you to the management team before you can see or set any devotionals.
          </Notice>
          <p className="muted">
            Ask an admin to add a row for you in <code>app_user</code> with the role{' '}
            <code>editor</code>. Once they have, reload this page.
          </p>
          <div className="inline">
            <button className="btn btn--ghost" onClick={() => window.location.reload()}>
              Reload
            </button>
            <button className="btn btn--quiet" onClick={signOut}>
              Sign out
            </button>
          </div>
        </div>
      </div>
    );
  }

  return (
    <div className="shell">
      <TopBar />
      <Routes>
        <Route path="/" element={<YearsPage />} />
        <Route path="/year/:year" element={<YearPage />} />
        <Route path="/import" element={<ImportPage />} />
        <Route path="/import/:batchId" element={<ImportPage />} />
        <Route path="*" element={<Navigate to="/" replace />} />
      </Routes>
    </div>
  );
}

function TopBar() {
  const { session, role, canEdit, signOut } = useSession();
  const navigate = useNavigate();
  const years = useAsync(fetchYearSummaries, []);

  // Read off the path rather than with useParams: this bar sits outside the
  // <Routes>, so no route has matched here and useParams would always be empty.
  const { pathname } = useLocation();
  const onYearPage = /^\/year\/(\d{4})/.exec(pathname);
  const current = onYearPage ? Number(onYearPage[1]) : null;

  return (
    <header className="topbar">
      <div className="topbar__brand">
        Young Mind Reflection
        <span>Management</span>
      </div>

      <nav className="topbar__nav">
        <NavLink to="/" className="navlink" end>
          Years
        </NavLink>
        <NavLink to="/import" className="navlink">
          Import
        </NavLink>
      </nav>

      {/* The year switcher the editors asked for: every edition ever, always
          one click away, wherever you are in the app. */}
      <label className="switcher">
        <span className="switcher__label">Edition</span>
        <select
          className="select"
          value={current ?? ''}
          aria-label="Switch edition year"
          onChange={(e) => {
            if (e.target.value) navigate(`/year/${e.target.value}`);
          }}
        >
          <option value="">Choose…</option>
          {(years.data ?? []).map((year) => (
            <option key={year.year} value={year.year}>
              {year.year} — {year.status === 'published' ? 'published' : year.status}
            </option>
          ))}
        </select>
      </label>

      <div className="topbar__spacer" />

      <div className="topbar__who">
        <strong>{session?.user.email}</strong>
        {role}
        {!canEdit ? ' · read only' : ''}
      </div>
      <button className="btn btn--ghost btn--small" onClick={signOut}>
        Sign out
      </button>
    </header>
  );
}
