import { createClient } from '@supabase/supabase-js';

const url = import.meta.env.VITE_SUPABASE_URL as string | undefined;
const key = import.meta.env.VITE_SUPABASE_PUBLISHABLE_KEY as string | undefined;

if (!url || !key) {
  throw new Error(
    'Missing VITE_SUPABASE_URL or VITE_SUPABASE_PUBLISHABLE_KEY. ' +
      'Copy admin/.env.example to admin/.env.local and fill both in.',
  );
}

/**
 * One client for the whole app.
 *
 * The publishable key in the bundle only ever grants the `anon` role, which
 * row-level security limits to published content. Everything an editor can do
 * comes from their signed-in session, not from this key — so shipping it in a
 * static bundle is the intended design, not a leak.
 */
export const supabase = createClient(url, key, {
  auth: {
    persistSession: true,
    autoRefreshToken: true,
    detectSessionInUrl: true,
  },
});

/**
 * Turns a PostgREST error into something a person can act on.
 *
 * The raw messages are written for API clients: a policy violation arrives as
 * `new row violates row-level security policy for table "devotional"`, which
 * tells an editor nothing about what to do. The database's own RAISE messages
 * (from promote_import_batch and publish_year) are already written for people,
 * so those pass through untouched.
 */
export function readableError(error: unknown): string {
  if (!error) return 'Something went wrong.';

  const e = error as { message?: string; code?: string; hint?: string; details?: string };
  const message = e.message ?? String(error);

  if (e.code === '42501' || /row-level security/i.test(message)) {
    return 'Your account is not allowed to make that change. An editor role is needed; ask an admin to grant it.';
  }
  if (e.code === '23505' || /devotional_one_per_day/.test(message)) {
    return 'There is already a devotional on that date. Each calendar day holds exactly one.';
  }
  if (/devotional_year_matches_date/.test(message)) {
    return 'That date is not inside the year it was filed under.';
  }
  if (/devotional_published_is_complete/.test(message)) {
    return 'A published devotional needs a topic, a reading and a message. Fill those in or set it back to draft.';
  }
  if (/devotional_year_published_has_date/.test(message)) {
    return 'A year cannot be marked published without a publication date. Use the Publish button rather than editing the status directly.';
  }

  return e.hint ? `${message} (${e.hint})` : message;
}
