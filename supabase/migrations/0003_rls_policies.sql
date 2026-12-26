-- NOTE: migration 0005 moved current_app_role / is_editor / is_admin into the
-- `app` schema and recreated every policy below to call them there, so that
-- they stop being PostgREST RPC endpoints. The definitions in this file are
-- history; `app.is_editor()` is the live one.

-- Row-level security.
--
-- Two audiences:
--   * the Flutter app, signed in as `anon`, which must see published content and
--     nothing else -- no drafts, no staging, no import history;
--   * the management web app, signed in as `authenticated`, where what you may
--     do depends on your row in app_user.
--
-- The anon key ships inside the APK and is therefore public. These policies are
-- the only thing standing between it and unpublished content, so they are
-- written to be restrictive by default: RLS on, then grant back narrowly.

-- ---------------------------------------------------------------- role helpers

-- security definer so that a policy on app_user can call these without
-- re-entering app_user's own policy and recursing forever.
create or replace function current_app_role()
returns app_role
language sql
stable
security definer
set search_path = public
as $fn$
  select role from app_user where user_id = auth.uid();
$fn$;

create or replace function is_editor()
returns boolean
language sql
stable
security definer
set search_path = public
as $fn$
  select coalesce(
    (select role in ('admin', 'editor') from app_user where user_id = auth.uid()),
    false
  );
$fn$;

create or replace function is_admin()
returns boolean
language sql
stable
security definer
set search_path = public
as $fn$
  select coalesce(
    (select role = 'admin' from app_user where user_id = auth.uid()),
    false
  );
$fn$;

-- ---------------------------------------------------------------- enable RLS

alter table app_user           enable row level security;
alter table devotional_year    enable row level security;
alter table devotional         enable row level security;
alter table import_batch       enable row level security;
alter table devotional_staging enable row level security;
alter table import_issue       enable row level security;

-- ---------------------------------------------------------------- app_user

create policy app_user_reads_self on app_user
  for select to authenticated
  using (user_id = auth.uid() or is_admin());

create policy app_user_admin_writes on app_user
  for all to authenticated
  using (is_admin())
  with check (is_admin());

-- ---------------------------------------------------------------- devotional_year

-- Readers: published years only.
create policy devotional_year_public_read on devotional_year
  for select to anon, authenticated
  using (status = 'published');

-- Editors: every year, in any state.
create policy devotional_year_editor_read on devotional_year
  for select to authenticated
  using (is_editor());

create policy devotional_year_editor_write on devotional_year
  for insert to authenticated
  with check (is_editor());

create policy devotional_year_editor_update on devotional_year
  for update to authenticated
  using (is_editor())
  with check (is_editor());

-- Deleting a year cascades to its devotionals, so it is admin-only.
create policy devotional_year_admin_delete on devotional_year
  for delete to authenticated
  using (is_admin());

-- ---------------------------------------------------------------- devotional

-- Readers: a published entry inside a published year. The EXISTS is spelled out
-- rather than leaning on devotional_year's own policy, so this rule holds even
-- if that policy is later loosened.
create policy devotional_public_read on devotional
  for select to anon, authenticated
  using (
    status = 'published'
    and exists (
      select 1 from devotional_year y
       where y.year = devotional.year
         and y.status = 'published'
    )
  );

create policy devotional_editor_read on devotional
  for select to authenticated
  using (is_editor());

create policy devotional_editor_write on devotional
  for insert to authenticated
  with check (is_editor());

create policy devotional_editor_update on devotional
  for update to authenticated
  using (is_editor())
  with check (is_editor());

create policy devotional_admin_delete on devotional
  for delete to authenticated
  using (is_admin());

-- ---------------------------------------------------------------- import tables

-- No anon access at all: an unreviewed import is not content.
create policy import_batch_editor_all on import_batch
  for all to authenticated
  using (is_editor())
  with check (is_editor());

create policy devotional_staging_editor_all on devotional_staging
  for all to authenticated
  using (is_editor())
  with check (is_editor());

create policy import_issue_editor_all on import_issue
  for all to authenticated
  using (is_editor())
  with check (is_editor());

-- ---------------------------------------------------------------- grants

-- RLS filters rows; grants decide whether the role may touch the table at all.
-- Both are needed.
revoke all on all tables in schema public from anon, authenticated;

grant select on devotional, devotional_year, published_devotional to anon, authenticated;

grant select, insert, update on devotional, devotional_year to authenticated;
grant delete on devotional, devotional_year to authenticated;
grant select, insert, update, delete
  on import_batch, devotional_staging, import_issue to authenticated;
grant select on app_user to authenticated;
grant insert, update, delete on app_user to authenticated;

grant execute on function promote_import_batch(uuid) to authenticated;
grant execute on function publish_year(integer)       to authenticated;
revoke execute on function promote_import_batch(uuid) from anon;
revoke execute on function publish_year(integer)      from anon;
