# Young Mind Reflection — management app

The editor-facing half of the project. The Flutter app in the repository root is
what readers use; this is where the team sets what those readers see.

It does four things:

- **Browse every edition.** One card per year with its status and how many of its
  days are filled, and a year switcher in the top bar that works from anywhere.
  Past years stay readable without anything being restored or re-imported.
- **Set a day.** Topic, reading, memory verse, message, prayer, wisdom shot —
  with the scripture reference checked as you type.
- **Import a Word document.** The annual edition arrives as a Word file. It is
  read in the browser, landed in a holding area, and everything the reader could
  not vouch for is listed for a person to clear before any of it is applied.
- **Publish a year.** One deliberate act, which the database refuses while any
  entry is still incomplete.

Nothing here decides who may do what. The row-level security policies in
`../supabase/migrations/` do, and this app just shows what the database allows
or refuses. A check repeated in the browser would only be a second opinion that
can drift from the real one.

## Running it

```powershell
cd admin; npm install
```

Copy `.env.example` to `.env.local` and fill in the two values from the Supabase
dashboard (Project Settings → API):

```
VITE_SUPABASE_URL=https://YOUR-PROJECT-REF.supabase.co
VITE_SUPABASE_PUBLISHABLE_KEY=sb_publishable_...
```

Both are safe to commit to a bundle — the publishable key only ever grants the
`anon` role, which row-level security limits to published content. Editors get
their power from signing in, not from the key. `.env.local` is gitignored
anyway, so each person sets their own.

```powershell
npm run dev
```

| Script | What it does |
| --- | --- |
| `npm run dev` | Dev server on http://localhost:5173 |
| `npm run build` | Typecheck, then build to `dist/` |
| `npm test` | The parser and reference-checker tests |
| `npm run typecheck` | Types only |

## Creating the first account

There is deliberately no sign-up page. An account that decides what thousands of
people read every morning should not be self-serve.

Create the first one by hand, once:

1. In the Supabase dashboard, go to **Authentication → Users → Add user**, and
   set an email and password. Choose the password yourself — it is the key to
   the whole content set, so it should not come from a chat log or a script.
2. Grant it the admin role. In the SQL editor, with the email you just used:

   ```sql
   insert into app_user (user_id, full_name, role)
   select id, 'Your Name', 'admin'
     from auth.users
    where email = 'you@example.com';
   ```

After that, admins add everyone else the same way — step 1 in the dashboard,
then step 2 with `'editor'` instead of `'admin'`.

The three roles:

| Role | Can do |
| --- | --- |
| `viewer` | Read every year, including unpublished ones. Change nothing. |
| `editor` | Everything above, plus set days, import documents, publish a year. |
| `admin` | Everything above, plus delete content and manage who has a role. |

A signed-in account with **no** `app_user` row is not a viewer — it is someone
nobody has admitted yet, and the app says so rather than showing empty screens.

## How an import actually goes

The source documents are not clean. The 2027 edition has February carrying 29
entries in a non-leap year while July carries 30, a month heading spelled
`FEBERUARY`, twenty November entries with `TEXT:` before `TOPIC:` and no year in
the heading, a memory verse citing `DAN. 34:9` for a verse in Deuteronomy, and
uneven field coverage. An importer that accepted all that would put devotionals
on the wrong days — quietly, and only noticed by a reader on the day.

So the flow has a person in the middle of it:

1. **Upload.** Pick the year and drop the file. `.doc`, `.docx` and `.txt` all
   work; the legacy `.doc` reader walks Word's piece table so the text comes out
   in reading order.
2. **Parse.** Entries are found by their `TOPIC:` labels, never by the date
   headings — only about 251 of 365 headings match a strict pattern, while
   `TOPIC:` appears exactly 365 times. Each parsed date is cross-checked against
   the weekday the document itself states, which is what catches a day typed
   wrong.
3. **Review.** Findings are grouped by kind, with errors first. Fix a date right
   in the staged row, or mark a finding as checked if the document is actually
   right. Months that do not add up to their real number of days show as errors.
4. **Apply.** `promote_import_batch()` refuses while any error-severity finding
   is unresolved. What it applies lands as `in_review`, never published.
5. **Publish.** Separately, per year, once the team is satisfied.

Steps 4 and 5 are enforced in the database, not here, so they hold however the
rows are reached.

## Deploying

The build is static — `npm run build` leaves `dist/`, which goes on any static
host (Netlify, Vercel, Cloudflare Pages, GitHub Pages). There is no server to
run: the app talks to Supabase directly.

Two things to set up wherever it lands:

- The two `VITE_` variables as build-time environment variables.
- A redirect sending unknown paths to `/index.html`, since routing is
  client-side. Without it, reloading `/year/2027` returns a 404.

## Layout

```
src/
  lib/
    supabase.ts            the one client, plus error messages people can act on
    session.tsx            who is signed in and what role they hold
    queries.ts             every database call, in one place
    types.ts               hand-written mirror of the Postgres schema
    dates.ts               calendar-day handling, deliberately zone-free
    scripture.ts           reference parsing and the chapter-range check
    parse/
      extract.ts           .doc / .docx / .txt to plain text
      parseDevotionals.ts  plain text to staged entries plus findings
      parseDevotionals.test.ts
  routes/                  sign-in, years, one year, import
  components/ui.tsx        the shared pieces
  styles/tokens.css        mirrors the Flutter app's design tokens
```

`extract.ts` imports mammoth and the OLE2 reader dynamically. Between them they
are most of the JavaScript here, and nobody needs either until they choose a
file — so the rest of the app does not pay for a screen used once a year.
