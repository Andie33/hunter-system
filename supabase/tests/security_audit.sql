-- Security audit: fails if anything in the schema drifts from the rules in CLAUDE.md. Read-only.
do $$
declare bad text;
begin
  -- 1. signed-out visitors can't call any function
  select string_agg(p.proname, ', ') into bad from pg_proc p join pg_namespace n on n.oid = p.pronamespace
   where n.nspname = 'public' and p.prokind = 'f' and has_function_privilege('anon', p.oid, 'execute');
  if bad is not null then raise exception 'FAIL: anon can execute %', bad; end if;
  -- 2. clients can't call private.*
  select string_agg(p.proname, ', ') into bad from pg_proc p join pg_namespace n on n.oid = p.pronamespace
   where n.nspname = 'private' and has_function_privilege('authenticated', p.oid, 'execute');
  if bad is not null then raise exception 'FAIL: authenticated can execute private %', bad; end if;
  -- 3. every SECURITY DEFINER function pins search_path
  select string_agg(n.nspname || '.' || p.proname, ', ') into bad from pg_proc p join pg_namespace n on n.oid = p.pronamespace
   where n.nspname in ('public','private') and p.prosecdef
     and not coalesce(array_to_string(p.proconfig, ',') like '%search_path=%', false);
  if bad is not null then raise exception 'FAIL: definer without search_path %', bad; end if;
  -- 4. RLS on every public table
  select string_agg(c.relname, ', ') into bad from pg_class c join pg_namespace n on n.oid = c.relnamespace
   where n.nspname = 'public' and c.relkind = 'r' and not c.relrowsecurity;
  if bad is not null then raise exception 'FAIL: no RLS on %', bad; end if;
  -- 5. clients may write (table-level) only to their private Deen/journal tables and their push devices
  select string_agg(distinct c.relname, ', ') into bad from pg_class c join pg_namespace n on n.oid = c.relnamespace,
         unnest(array['INSERT','UPDATE','DELETE']) priv
   where n.nspname = 'public' and c.relkind = 'r' and has_table_privilege('authenticated', c.oid, priv)
     and c.relname not like 'deen\_%' and c.relname not in ('journal_entries', 'push_subscriptions');
  if bad is not null then raise exception 'FAIL: clients can write to %', bad; end if;
  -- 6. nothing for signed-out visitors except reference data
  select string_agg(c.relname, ', ') into bad from pg_class c join pg_namespace n on n.oid = c.relnamespace
   where n.nspname = 'public' and c.relkind in ('r','v') and has_table_privilege('anon', c.oid, 'select')
     and c.relname not in ('areas', 'cities');
  if bad is not null then raise exception 'FAIL: anon can read %', bad; end if;
  -- 7. scoring tables are server-only
  if has_table_privilege('authenticated', 'public.xp_logs', 'INSERT') or has_table_privilege('authenticated', 'public.user_stats', 'UPDATE')
     or has_table_privilege('authenticated', 'public.ladder_entries', 'SELECT') or has_table_privilege('authenticated', 'public.league_members', 'SELECT')
    then raise exception 'FAIL: scoring tables writable/readable'; end if;
  -- 8. bots can't sign in (no password, no identity, banned)
  if exists (select 1 from auth.users u join public.profiles p on p.id = u.id where p.is_bot
             and (u.encrypted_password is not null and u.encrypted_password <> '' or u.banned_until is null
                  or exists (select 1 from auth.identities i where i.user_id = u.id)))
    then raise exception 'FAIL: a bot account can sign in'; end if;
end $$;
select 'ALL PASSED' as result;
