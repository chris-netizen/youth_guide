import { createContext, useCallback, useContext, useEffect, useMemo, useState } from 'react';
import type { ReactNode } from 'react';
import type { Session } from '@supabase/supabase-js';
import { supabase } from './supabase';
import type { AppRole } from './types';

interface SessionState {
  session: Session | null;
  /**
   * The signed-in person's application role, or null when they have no
   * `app_user` row at all. Those are different situations: a viewer has been
   * given the lowest role deliberately, while null means nobody has granted
   * them anything yet, and the app says so rather than showing empty screens.
   */
  role: AppRole | null;
  loading: boolean;
  canEdit: boolean;
  isAdmin: boolean;
  recoveryMode: boolean;
  authError: string | null;
  signIn(email: string, password: string): Promise<void>;
  signOut(): Promise<void>;
  sendPasswordReset(email: string): Promise<void>;
  updatePassword(newPassword: string): Promise<void>;
  refreshRole(): Promise<void>;
}

const Ctx = createContext<SessionState | null>(null);

function readHashAuthError(): string | null {
  const hash = window.location.hash.replace(/^#/, '');
  if (!hash) return null;
  const params = new URLSearchParams(hash);
  const desc = params.get('error_description') ?? params.get('error');
  if (!desc) return null;
  return desc.replace(/\+/g, ' ');
}

export function SessionProvider({ children }: { children: ReactNode }) {
  const [session, setSession] = useState<Session | null>(null);
  const [role, setRole] = useState<AppRole | null>(null);
  const [loading, setLoading] = useState(true);
  const [recoveryMode, setRecoveryMode] = useState(
    () => window.location.hash.includes('type=recovery'),
  );
  const [authError, setAuthError] = useState<string | null>(() => readHashAuthError());

  const loadRole = useCallback(async (userId: string | undefined) => {
    if (!userId) {
      setRole(null);
      return;
    }
    // `maybeSingle` rather than `single`: no row is an expected state here, not
    // an error, and `single` would turn it into one.
    const { data, error } = await supabase
      .from('app_user')
      .select('role')
      .eq('user_id', userId)
      .maybeSingle();

    if (error) {
      console.error('could not read app_user role', error);
      setRole(null);
      return;
    }
    setRole((data?.role as AppRole | undefined) ?? null);
  }, []);

  useEffect(() => {
    let cancelled = false;

    supabase.auth.getSession().then(async ({ data }) => {
      if (cancelled) return;
      setSession(data.session);
      await loadRole(data.session?.user.id);
      if (!cancelled) setLoading(false);
    });

    const { data: sub } = supabase.auth.onAuthStateChange((event, next) => {
      if (event === 'PASSWORD_RECOVERY') {
        setRecoveryMode(true);
        setAuthError(null);
      } else if (event === 'SIGNED_OUT') {
        setRecoveryMode(false);
      }
      setSession(next);
      // Not awaited: the listener must stay synchronous or Supabase warns, and
      // a stale role for one render is harmless because every write is checked
      // again by row-level security anyway.
      void loadRole(next?.user.id);
    });

    return () => {
      cancelled = true;
      sub.subscription.unsubscribe();
    };
  }, [loadRole]);

  const signIn = useCallback(async (email: string, password: string) => {
    setAuthError(null);
    const { error } = await supabase.auth.signInWithPassword({ email, password });
    if (error) throw error;
  }, []);

  const signOut = useCallback(async () => {
    await supabase.auth.signOut();
    setRole(null);
    setRecoveryMode(false);
  }, []);

  const sendPasswordReset = useCallback(async (email: string) => {
    setAuthError(null);
    const { error } = await supabase.auth.resetPasswordForEmail(email, {
      redirectTo: window.location.origin,
    });
    if (error) throw error;
  }, []);

  const updatePassword = useCallback(async (newPassword: string) => {
    const { error } = await supabase.auth.updateUser({ password: newPassword });
    if (error) throw error;
    setRecoveryMode(false);
    if (window.location.hash) {
      window.history.replaceState(null, '', window.location.pathname + window.location.search);
    }
  }, []);

  const refreshRole = useCallback(
    () => loadRole(session?.user.id),
    [loadRole, session?.user.id],
  );

  const value = useMemo<SessionState>(
    () => ({
      session,
      role,
      loading,
      canEdit: role === 'admin' || role === 'editor',
      isAdmin: role === 'admin',
      recoveryMode,
      authError,
      signIn,
      signOut,
      sendPasswordReset,
      updatePassword,
      refreshRole,
    }),
    [
      session,
      role,
      loading,
      recoveryMode,
      authError,
      signIn,
      signOut,
      sendPasswordReset,
      updatePassword,
      refreshRole,
    ],
  );

  return <Ctx.Provider value={value}>{children}</Ctx.Provider>;
}

export function useSession(): SessionState {
  const ctx = useContext(Ctx);
  if (!ctx) throw new Error('useSession must be used inside a SessionProvider');
  return ctx;
}
