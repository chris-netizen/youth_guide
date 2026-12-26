-- Core content schema for Methodist Young Mind Reflection.
--
-- Design notes
-- ------------
-- * A devotional is identified by its DATE, not by its position in a list. The
--   Firestore version indexed a list by day-of-year, which only worked while the
--   documents happened to come back in chronological order.
-- * `year` is stored AND constrained to agree with `entry_date`, so the two can
--   never drift apart. It exists as a real column (rather than being derived on
--   read) so it can carry a foreign key to devotional_year.
-- * Content is never visible to the mobile app until both the year and the entry
--   are `published`. That is what makes an import reviewable instead of live.

create extension if not exists "pgcrypto";

-- ---------------------------------------------------------------- enums

create type publication_status as enum ('draft', 'in_review', 'published', 'archived');
create type app_role           as enum ('admin', 'editor', 'viewer');

-- ---------------------------------------------------------------- people

-- Mirrors auth.users with an application role. Supabase owns auth.users; this
-- table owns "what is this person allowed to do in the management app".
create table app_user (
  user_id    uuid primary key references auth.users (id) on delete cascade,
  full_name  text,
  role       app_role    not null default 'viewer',
  created_at timestamptz not null default now()
);

comment on table app_user is
  'Application roles for the management web app. A row here is required to edit content.';

-- ---------------------------------------------------------------- years

create table devotional_year (
  year         integer primary key
                 constraint devotional_year_plausible
                 check (year between 2000 and 2100),
  title        text not null,
  annual_theme text,
  foreword     text,
  status       publication_status not null default 'draft',
  published_at timestamptz,
  created_at   timestamptz not null default now(),
  updated_at   timestamptz not null default now(),

  -- A year cannot claim to be published without a timestamp saying when.
  constraint devotional_year_published_has_date
    check (status <> 'published' or published_at is not null)
);

comment on table devotional_year is
  'One row per annual edition. The management app toggles between these to browse history.';
comment on column devotional_year.foreword is
  'Replaces the misspelled Firestore "foreward" collection.';

-- ---------------------------------------------------------------- devotionals

create table devotional (
  id               uuid primary key default gen_random_uuid(),
  year             integer not null references devotional_year (year) on delete cascade,
  entry_date       date    not null,

  topic            text not null,
  scripture_ref    text not null,          -- e.g. 'ACTS 4:8-13'  (Firestore called this `text`)
  memory_verse     text,                   -- the quoted words
  memory_verse_ref text,                   -- e.g. 'ACTS 4:13', parsed out of the above
  message          text not null,
  prayer           text,
  wisdom_shot      text,

  status           publication_status not null default 'draft',

  -- Day-of-year is generated, so the off-by-one that index-based lookup invited
  -- cannot be reintroduced by a caller.
  day_of_year      integer generated always as (extract(doy from entry_date)::int) stored,

  created_at       timestamptz not null default now(),
  updated_at       timestamptz not null default now(),

  -- One devotional per calendar day, globally. This single line is what would
  -- have stopped the duplicate-February / missing-July problem in the source
  -- document from reaching readers.
  constraint devotional_one_per_day unique (entry_date),

  -- The denormalised year must agree with the date it was derived from.
  constraint devotional_year_matches_date
    check (year = extract(year from entry_date)::int),

  -- Published content must actually have content.
  constraint devotional_published_is_complete
    check (
      status <> 'published' or (
        length(btrim(topic))         > 0 and
        length(btrim(scripture_ref)) > 0 and
        length(btrim(message))       > 0
      )
    )
);

comment on table devotional is
  'One devotional per calendar day. Keyed by date; never by list position.';

create index devotional_year_doy_idx on devotional (year, day_of_year);
create index devotional_published_idx on devotional (entry_date) where status = 'published';

-- ---------------------------------------------------------------- updated_at

create or replace function touch_updated_at() returns trigger
language plpgsql as $$
begin
  new.updated_at := now();
  return new;
end;
$$;

create trigger devotional_touch_updated_at
  before update on devotional
  for each row execute function touch_updated_at();

create trigger devotional_year_touch_updated_at
  before update on devotional_year
  for each row execute function touch_updated_at();

-- ---------------------------------------------------------------- read model

-- What the mobile app sees. Both the year and the entry must be published, so a
-- half-reviewed import is invisible to readers even if some rows are marked
-- published individually.
create view published_devotional
with (security_invoker = true)
as
  select d.id,
         d.year,
         d.entry_date,
         d.day_of_year,
         d.topic,
         d.scripture_ref,
         d.memory_verse,
         d.memory_verse_ref,
         d.message,
         d.prayer,
         d.wisdom_shot
    from devotional d
    join devotional_year y on y.year = d.year
   where d.status = 'published'
     and y.status = 'published';

comment on view published_devotional is
  'Reader-facing projection. The Flutter app queries only this.';
