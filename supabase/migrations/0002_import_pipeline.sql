-- Word-document import pipeline: parse -> stage -> review -> promote.
--
-- Why staging exists
-- ------------------
-- The 2027 source document contains at least one genuinely wrong date (February
-- holds 29 entries in a non-leap year while July holds 30), a block of 20
-- November entries with the fields in a different order, and several entries
-- missing a field. Writing a parser's output straight into live content would
-- publish those faults. So a parse lands in `devotional_staging`, the parser
-- records what it could not vouch for in `import_issue`, a human clears the
-- blocking issues in the web app, and only then is the batch promoted -- in a
-- single transaction.

create type import_status  as enum ('parsing', 'in_review', 'applied', 'discarded', 'failed');
create type issue_severity as enum ('error', 'warning');

-- ---------------------------------------------------------------- batches

create table import_batch (
  id              uuid primary key default gen_random_uuid(),
  year            integer not null,
  source_filename text    not null,
  source_bytes    bigint,
  uploaded_by     uuid references auth.users (id) on delete set null,
  uploaded_at     timestamptz not null default now(),
  status          import_status not null default 'parsing',
  parsed_count    integer not null default 0,
  error_count     integer not null default 0,
  warning_count   integer not null default 0,
  applied_at      timestamptz,
  notes           text,

  constraint import_batch_year_plausible check (year between 2000 and 2100)
);

create index import_batch_year_idx on import_batch (year, uploaded_at desc);

-- ---------------------------------------------------------------- staging

-- Deliberately looser than `devotional`: a parse must be able to land even when
-- it is incomplete or self-contradictory, because that is exactly what the
-- reviewer needs to see. The only hard rule is one row per date per batch.
create table devotional_staging (
  id               uuid primary key default gen_random_uuid(),
  batch_id         uuid not null references import_batch (id) on delete cascade,

  source_order     integer not null,       -- position in the document, 1-based
  raw_date_line    text,                   -- heading exactly as written, e.g. 'TUESDAY 9TH NOVEMBER'
  entry_date       date,                   -- null when the heading could not be parsed
  topic            text,
  scripture_ref    text,
  memory_verse     text,
  memory_verse_ref text,
  message          text,
  prayer           text,
  wisdom_shot      text,

  reviewed         boolean not null default false,

  constraint devotional_staging_one_per_date_per_batch
    unique (batch_id, entry_date),
  constraint devotional_staging_source_order_unique
    unique (batch_id, source_order)
);

create index devotional_staging_batch_idx on devotional_staging (batch_id, source_order);

-- ---------------------------------------------------------------- issues

create table import_issue (
  id          uuid primary key default gen_random_uuid(),
  batch_id    uuid not null references import_batch (id) on delete cascade,
  staging_id  uuid references devotional_staging (id) on delete cascade,
  severity    issue_severity not null,
  code        text not null,
  field       text,
  detail      text not null,
  resolved    boolean not null default false,
  resolved_by uuid references auth.users (id) on delete set null,
  resolved_at timestamptz,

  constraint import_issue_resolved_has_timestamp
    check (resolved = false or resolved_at is not null)
);

create index import_issue_batch_idx on import_issue (batch_id, severity, resolved);

-- Issue kinds the parser emits:
--   unparseable_date      - the heading did not yield a date
--   weekday_mismatch      - document says TUESDAY but that date is a Wednesday
--   month_count_wrong     - a month has the wrong number of entries
--   duplicate_date        - two entries claim the same day
--   missing_field         - a required field was absent
--   field_order_swapped   - TEXT appeared before TOPIC
--   year_absent           - the heading omitted the year and it was inferred
--   suspect_scripture_ref - the reference does not resolve against the Bible
comment on column import_issue.code is 'Machine-readable issue kind; see the migration for the list.';

-- ---------------------------------------------------------------- promotion

-- Moves a reviewed batch into live content. Refuses while blocking issues
-- remain, which is the entire safeguard. Runs as one statement, so a batch is
-- either fully applied or not applied at all.
create or replace function promote_import_batch(p_batch_id uuid)
returns table (inserted integer, updated integer)
language plpgsql
as $fn$
declare
  v_year        integer;
  v_open_errors integer;
  v_undated     integer;
begin
  select year into v_year from import_batch where id = p_batch_id;
  if v_year is null then
    raise exception 'import batch % does not exist', p_batch_id;
  end if;

  select count(*) into v_open_errors
    from import_issue
   where batch_id = p_batch_id and severity = 'error' and resolved = false;

  if v_open_errors > 0 then
    raise exception
      'cannot promote batch %: % unresolved error(s) still open',
      p_batch_id, v_open_errors
      using hint = 'Resolve or downgrade every error-severity issue first.';
  end if;

  select count(*) into v_undated
    from devotional_staging
   where batch_id = p_batch_id and entry_date is null;

  if v_undated > 0 then
    raise exception
      'cannot promote batch %: % staged row(s) have no date', p_batch_id, v_undated;
  end if;

  -- Ensure the target year exists before rows reference it.
  insert into devotional_year (year, title)
  values (v_year, v_year || ' Young Mind Reflection')
  on conflict (year) do nothing;

  -- `xmax = 0` is true only for a freshly inserted row, which is how an upsert
  -- distinguishes what it created from what it overwrote.
  return query
  with upserted as (
    insert into devotional (
      year, entry_date, topic, scripture_ref, memory_verse,
      memory_verse_ref, message, prayer, wisdom_shot, status
    )
    select v_year,
           s.entry_date,
           coalesce(s.topic, ''),
           coalesce(s.scripture_ref, ''),
           s.memory_verse,
           s.memory_verse_ref,
           coalesce(s.message, ''),
           s.prayer,
           s.wisdom_shot,
           'in_review'
      from devotional_staging s
     where s.batch_id = p_batch_id
       and s.entry_date is not null
     order by s.entry_date
    on conflict (entry_date) do update set
           topic            = excluded.topic,
           scripture_ref    = excluded.scripture_ref,
           memory_verse     = excluded.memory_verse,
           memory_verse_ref = excluded.memory_verse_ref,
           message          = excluded.message,
           prayer           = excluded.prayer,
           wisdom_shot      = excluded.wisdom_shot,
           status           = 'in_review'
    returning (xmax = 0) as was_insert
  )
  select count(*) filter (where was_insert)::integer,
         count(*) filter (where not was_insert)::integer
    from upserted;

  update import_batch
     set status = 'applied', applied_at = now()
   where id = p_batch_id;
end;
$fn$;

-- Rows land as `in_review`, never `published`. Going live stays a separate,
-- deliberate act performed per year.
comment on function promote_import_batch is
  'Applies a staged batch to live content as in_review rows. Refuses while error-severity issues are unresolved.';

-- ---------------------------------------------------------------- publishing

-- Publishing a whole year in one call, with the same refusal discipline: a year
-- cannot go live while any of its entries is still incomplete.
create or replace function publish_year(p_year integer)
returns integer
language plpgsql
as $fn$
declare
  v_incomplete integer;
  v_count      integer;
begin
  select count(*) into v_incomplete
    from devotional
   where year = p_year
     and (length(btrim(coalesce(topic, '')))         = 0
       or length(btrim(coalesce(scripture_ref, ''))) = 0
       or length(btrim(coalesce(message, '')))       = 0);

  if v_incomplete > 0 then
    raise exception
      'cannot publish %: % entr(ies) are missing a topic, scripture reference or message',
      p_year, v_incomplete;
  end if;

  update devotional set status = 'published' where year = p_year;
  get diagnostics v_count = row_count;

  update devotional_year
     set status = 'published', published_at = now()
   where year = p_year;

  return v_count;
end;
$fn$;
