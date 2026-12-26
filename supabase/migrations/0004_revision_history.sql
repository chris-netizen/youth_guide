-- NOTE: migration 0005 moved record_devotional_revision() into the `app`
-- schema and repointed this trigger at it. The definition below is history.

-- Edit history for devotional content.
--
-- A content team needs to answer "who changed this, and what did it say
-- before?" -- both to undo a bad edit and to settle disagreements. Firestore
-- offered nothing here. One trigger buys it.

create table devotional_revision (
  id            bigserial primary key,
  devotional_id uuid not null,
  entry_date    date not null,
  changed_at    timestamptz not null default now(),
  changed_by    uuid references auth.users (id) on delete set null,
  operation     text not null check (operation in ('insert', 'update', 'delete')),
  before        jsonb,
  after         jsonb
);

create index devotional_revision_entry_idx
  on devotional_revision (devotional_id, changed_at desc);
create index devotional_revision_date_idx
  on devotional_revision (entry_date, changed_at desc);

comment on table devotional_revision is
  'Append-only audit of every change to devotional content. Never written to directly.';

create or replace function record_devotional_revision()
returns trigger
language plpgsql
security definer
set search_path = public
as $fn$
begin
  if tg_op = 'INSERT' then
    insert into devotional_revision (devotional_id, entry_date, changed_by, operation, after)
    values (new.id, new.entry_date, auth.uid(), 'insert', to_jsonb(new));
    return new;

  elsif tg_op = 'UPDATE' then
    -- Skip no-op updates so the trail stays readable.
    if to_jsonb(new) - 'updated_at' = to_jsonb(old) - 'updated_at' then
      return new;
    end if;
    insert into devotional_revision (devotional_id, entry_date, changed_by, operation, before, after)
    values (new.id, new.entry_date, auth.uid(), 'update', to_jsonb(old), to_jsonb(new));
    return new;

  else
    insert into devotional_revision (devotional_id, entry_date, changed_by, operation, before)
    values (old.id, old.entry_date, auth.uid(), 'delete', to_jsonb(old));
    return old;
  end if;
end;
$fn$;

create trigger devotional_record_revision
  after insert or update or delete on devotional
  for each row execute function record_devotional_revision();

-- Readable by editors, writable by nobody: the trigger is security definer, so
-- it still writes even with no insert policy present.
alter table devotional_revision enable row level security;

create policy devotional_revision_editor_read on devotional_revision
  for select to authenticated
  using (is_editor());

grant select on devotional_revision to authenticated;

-- Explicit, even though RLS would already filter anon out. Supabase applies
-- default privileges to anon for new objects in `public`, and this table is
-- created after 0003 did its blanket revoke, so it would otherwise be granted
-- to anon with only RLS standing in the way. Audit rows name who edited what;
-- two independent barriers is the right number.
revoke all on devotional_revision from anon;

-- ---------------------------------------------------------------- year summary

-- Powers the year switcher in the management app: one row per year with enough
-- counts to render a status badge without fetching 365 rows.
create or replace view devotional_year_summary
with (security_invoker = true)
as
  select y.year,
         y.title,
         y.annual_theme,
         y.status,
         y.published_at,
         count(d.id)                                              as entry_count,
         count(d.id) filter (where d.status = 'published')         as published_count,
         count(d.id) filter (where d.status = 'in_review')         as in_review_count,
         count(d.id) filter (where d.status = 'draft')             as draft_count,
         -- A complete year has an entry for every day that year actually has.
         (date_part('doy', make_date(y.year, 12, 31))::int)        as days_in_year,
         min(d.entry_date)                                         as first_entry,
         max(d.entry_date)                                         as last_entry
    from devotional_year y
    left join devotional d on d.year = y.year
   group by y.year, y.title, y.annual_theme, y.status, y.published_at;

comment on view devotional_year_summary is
  'Per-year rollup for the management app year switcher. days_in_year accounts for leap years.';

grant select on devotional_year_summary to authenticated;
revoke all on devotional_year_summary from anon;
