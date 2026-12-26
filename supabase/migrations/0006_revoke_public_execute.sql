-- Fixes a mistake in 0003, found by probing the live REST API as `anon`.
--
-- 0003 ended with:
--
--     revoke execute on function publish_year(integer) from anon;
--
-- which does nothing useful. Postgres grants EXECUTE on every new function to
-- PUBLIC by default, and revoking a privilege from one role does not touch a
-- grant held by PUBLIC. So `anon` kept its EXECUTE, inherited through PUBLIC,
-- and `POST /rest/v1/rpc/publish_year` with the key that ships inside the APK
-- really did enter the function body.
--
-- Nothing was exposed by this. Both functions are SECURITY INVOKER, so once
-- inside, every statement ran as `anon` and the first one hit the table grants:
--
--     permission denied for table devotional
--
-- The data was therefore safe the whole time -- but by accident of a second
-- barrier, not by the barrier that was supposed to stop it. That also made the
-- in-database test misleading: it asserted "anon cannot execute publish_year"
-- and passed, because a privilege failure raised INSIDE the function carries
-- the same SQLSTATE (42501) as being refused the call. The test could not tell
-- the two apart. Probing over HTTP could, because PostgREST reports a refused
-- call differently from a failure during one.
--
-- Revoking from PUBLIC is what was meant. After this, an anonymous caller is
-- turned away at the door:
--
--     permission denied for function publish_year

revoke execute on function publish_year(integer)       from public, anon;
revoke execute on function promote_import_batch(uuid)  from public, anon;

-- A trigger function has no business being callable over HTTP either. The
-- trigger itself is unaffected: it resolves the function by OID and no EXECUTE
-- check happens when it fires.
revoke execute on function touch_updated_at() from public, anon;

revoke execute on function app.current_app_role()          from public, anon;
revoke execute on function app.is_editor()                 from public, anon;
revoke execute on function app.is_admin()                  from public, anon;
revoke execute on function app.record_devotional_revision() from public, anon;

-- Re-granted narrowly, because the blanket revokes above also took these away
-- from the role that genuinely needs them. `authenticated` must keep EXECUTE on
-- the role helpers: an RLS policy expression is evaluated as the querying role,
-- so without it every editor query would fail.
grant execute on function publish_year(integer)      to authenticated;
grant execute on function promote_import_batch(uuid) to authenticated;
grant execute on function app.current_app_role()     to authenticated;
grant execute on function app.is_editor()            to authenticated;
grant execute on function app.is_admin()             to authenticated;

-- Stops the same trap being laid for whoever adds the next function: without
-- this, every new function in `public` is again created with EXECUTE for
-- PUBLIC, and a `revoke ... from anon` again looks like it worked.
alter default privileges in schema public  revoke execute on functions from public;
alter default privileges in schema app     revoke execute on functions from public;
