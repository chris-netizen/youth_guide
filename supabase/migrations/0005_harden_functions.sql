-- Hardening pass, written after running the Supabase security advisor against
-- the live database with 0001-0004 applied. Both findings were real.
--
-- 1. `function_search_path_mutable` on touch_updated_at, promote_import_batch
--    and publish_year. A function with no search_path of its own resolves
--    unqualified names using the CALLER's search_path, and the temporary schema
--    is searched before anything listed. A caller who can create a temp table
--    named `devotional` could therefore steer publish_year's writes. Every
--    function below is pinned to `search_path = ''` and spells out its schemas.
--
-- 2. current_app_role / is_editor / is_admin / record_devotional_revision were
--    reachable as PostgREST RPC endpoints, because anything in `public` is.
--    Revoking EXECUTE is not an option for the role helpers: an RLS policy
--    expression is evaluated as the querying role, so `authenticated` genuinely
--    needs EXECUTE on is_editor() for its own policies to run. Moving them into
--    a schema PostgREST does not expose gets both -- the policies still call
--    them, the REST API cannot.
--
-- What is deliberately left exposed: promote_import_batch and publish_year are
-- the management app's RPC endpoints and are meant to be callable by signed-in
-- editors. They are SECURITY INVOKER, so RLS still applies to every row they
-- touch; a viewer who calls publish_year updates nothing and gets 0 back.

create schema if not exists app;

comment on schema app is
  'Internal helpers. Deliberately absent from PostgREST''s exposed schema list, so nothing here is reachable over HTTP.';

grant usage on schema app to authenticated;

-- ---------------------------------------------------------------- role helpers

create or replace function app.current_app_role()
returns public.app_role
language sql
stable
security definer
set search_path = ''
as $fn$
  select role from public.app_user where user_id = auth.uid();
$fn$;

create or replace function app.is_editor()
returns boolean
language sql
stable
security definer
set search_path = ''
as $fn$
  select coalesce(
    (select role in ('admin', 'editor') from public.app_user where user_id = auth.uid()),
    false
  );
$fn$;

create or replace function app.is_admin()
returns boolean
language sql
stable
security definer
set search_path = ''
as $fn$
  select coalesce(
    (select role = 'admin' from public.app_user where user_id = auth.uid()),
    false
  );
$fn$;

grant execute on function app.current_app_role() to authenticated;
grant execute on function app.is_editor()        to authenticated;
grant execute on function app.is_admin()         to authenticated;

-- ------------------------------------------------- policies, repointed at app.

-- Dropped and recreated rather than altered: a policy's expression cannot be
-- changed in place, and the old public.* functions cannot be dropped while any
-- policy still depends on them.

drop policy app_user_reads_self   on app_user;
drop policy app_user_admin_writes on app_user;

create policy app_user_reads_self on app_user
  for select to authenticated
  using (user_id = auth.uid() or app.is_admin());

create policy app_user_admin_writes on app_user
  for all to authenticated
  using (app.is_admin())
  with check (app.is_admin());

drop policy devotional_year_editor_read   on devotional_year;
drop policy devotional_year_editor_write  on devotional_year;
drop policy devotional_year_editor_update on devotional_year;
drop policy devotional_year_admin_delete  on devotional_year;

create policy devotional_year_editor_read on devotional_year
  for select to authenticated
  using (app.is_editor());

create policy devotional_year_editor_write on devotional_year
  for insert to authenticated
  with check (app.is_editor());

create policy devotional_year_editor_update on devotional_year
  for update to authenticated
  using (app.is_editor())
  with check (app.is_editor());

create policy devotional_year_admin_delete on devotional_year
  for delete to authenticated
  using (app.is_admin());

drop policy devotional_editor_read   on devotional;
drop policy devotional_editor_write  on devotional;
drop policy devotional_editor_update on devotional;
drop policy devotional_admin_delete  on devotional;

create policy devotional_editor_read on devotional
  for select to authenticated
  using (app.is_editor());

create policy devotional_editor_write on devotional
  for insert to authenticated
  with check (app.is_editor());

create policy devotional_editor_update on devotional
  for update to authenticated
  using (app.is_editor())
  with check (app.is_editor());

create policy devotional_admin_delete on devotional
  for delete to authenticated
  using (app.is_admin());

drop policy import_batch_editor_all       on import_batch;
drop policy devotional_staging_editor_all on devotional_staging;
drop policy import_issue_editor_all       on import_issue;

create policy import_batch_editor_all on import_batch
  for all to authenticated
  using (app.is_editor())
  with check (app.is_editor());

create policy devotional_staging_editor_all on devotional_staging
  for all to authenticated
  using (app.is_editor())
  with check (app.is_editor());

create policy import_issue_editor_all on import_issue
  for all to authenticated
  using (app.is_editor())
  with check (app.is_editor());

drop policy devotional_revision_editor_read on devotional_revision;

create policy devotional_revision_editor_read on devotional_revision
  for select to authenticated
  using (app.is_editor());

drop function public.current_app_role();
drop function public.is_editor();
drop function public.is_admin();

-- --------------------------------------------------------- revision trigger

-- A trigger stores the function it calls by OID, and no EXECUTE check happens
-- when it fires -- that check is made once, at CREATE TRIGGER. So the function
-- can live somewhere unreachable by HTTP and the trail still gets written.

create or replace function app.record_devotional_revision()
returns trigger
language plpgsql
security definer
set search_path = ''
as $fn$
begin
  if tg_op = 'INSERT' then
    insert into public.devotional_revision
      (devotional_id, entry_date, changed_by, operation, after)
    values (new.id, new.entry_date, auth.uid(), 'insert', to_jsonb(new));
    return new;

  elsif tg_op = 'UPDATE' then
    -- Skip no-op updates so the trail stays readable.
    if to_jsonb(new) - 'updated_at' = to_jsonb(old) - 'updated_at' then
      return new;
    end if;
    insert into public.devotional_revision
      (devotional_id, entry_date, changed_by, operation, before, after)
    values (new.id, new.entry_date, auth.uid(), 'update', to_jsonb(old), to_jsonb(new));
    return new;

  else
    insert into public.devotional_revision
      (devotional_id, entry_date, changed_by, operation, before)
    values (old.id, old.entry_date, auth.uid(), 'delete', to_jsonb(old));
    return old;
  end if;
end;
$fn$;

drop trigger devotional_record_revision on devotional;

create trigger devotional_record_revision
  after insert or update or delete on devotional
  for each row execute function app.record_devotional_revision();

drop function public.record_devotional_revision();

-- ------------------------------------------- the three SECURITY INVOKER ones

create or replace function public.touch_updated_at()
returns trigger
language plpgsql
set search_path = ''
as $fn$
begin
  new.updated_at := now();
  return new;
end;
$fn$;

create or replace function public.promote_import_batch(p_batch_id uuid)
returns table (inserted integer, updated integer)
language plpgsql
set search_path = ''
as $fn$
declare
  v_year        integer;
  v_open_errors integer;
  v_undated     integer;
begin
  select year into v_year from public.import_batch where id = p_batch_id;
  if v_year is null then
    raise exception 'import batch % does not exist', p_batch_id;
  end if;

  select count(*) into v_open_errors
    from public.import_issue
   where batch_id = p_batch_id and severity = 'error' and resolved = false;

  if v_open_errors > 0 then
    raise exception
      'cannot promote batch %: % unresolved error(s) still open',
      p_batch_id, v_open_errors
      using hint = 'Resolve or downgrade every error-severity issue first.';
  end if;

  select count(*) into v_undated
    from public.devotional_staging
   where batch_id = p_batch_id and entry_date is null;

  if v_undated > 0 then
    raise exception
      'cannot promote batch %: % staged row(s) have no date', p_batch_id, v_undated;
  end if;

  insert into public.devotional_year (year, title)
  values (v_year, v_year || ' Young Mind Reflection')
  on conflict (year) do nothing;

  -- `xmax = 0` is true only for a freshly inserted row, which is how an upsert
  -- distinguishes what it created from what it overwrote.
  return query
  with upserted as (
    insert into public.devotional (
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
      from public.devotional_staging s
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

  update public.import_batch
     set status = 'applied', applied_at = now()
   where id = p_batch_id;
end;
$fn$;

create or replace function public.publish_year(p_year integer)
returns integer
language plpgsql
set search_path = ''
as $fn$
declare
  v_incomplete integer;
  v_count      integer;
begin
  select count(*) into v_incomplete
    from public.devotional
   where year = p_year
     and (length(btrim(coalesce(topic, '')))         = 0
       or length(btrim(coalesce(scripture_ref, ''))) = 0
       or length(btrim(coalesce(message, '')))       = 0);

  if v_incomplete > 0 then
    raise exception
      'cannot publish %: % entr(ies) are missing a topic, scripture reference or message',
      p_year, v_incomplete;
  end if;

  update public.devotional set status = 'published' where year = p_year;
  get diagnostics v_count = row_count;

  update public.devotional_year
     set status = 'published', published_at = now()
   where year = p_year;

  return v_count;
end;
$fn$;
