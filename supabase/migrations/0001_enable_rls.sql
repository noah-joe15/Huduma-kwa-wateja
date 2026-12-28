-- ============================================================
-- TANTRADE: Lock down survey_responses and call_tickets
-- Run this in the Supabase SQL Editor (Dashboard > SQL Editor).
--
-- BEFORE running:
--   1. Authentication > Providers > Email: turn OFF "Allow new users to sign up"
--      (staff accounts are created manually by an administrator).
--   2. Authentication > Users: create one staff user (email + strong password,
--      "Auto Confirm User" checked). Do NOT reuse the old password
--      'tantrade@2026' — it is exposed in the public git history.
--
-- AFTER running: deploy the updated frontend in the same change window.
-- The old admin page (hardcoded password) will stop reading data — intended.
-- The public survey form keeps working: anon INSERT is still allowed.
-- ============================================================

-- 1. Enable (and force) Row Level Security.
--    FORCE applies policies even to the table owner, so nothing bypasses them
--    through the API roles.
alter table public.survey_responses enable row level security;
alter table public.survey_responses force row level security;
alter table public.call_tickets enable row level security;
alter table public.call_tickets force row level security;

-- 2. Remove ALL existing policies on these tables (previous setups allowed
--    anon full access; names are unknown, so drop whatever exists).
do $$
declare p record;
begin
  for p in
    select policyname, tablename
    from pg_policies
    where schemaname = 'public'
      and tablename in ('survey_responses', 'call_tickets')
  loop
    execute format('drop policy %I on public.%I', p.policyname, p.tablename);
  end loop;
end $$;

-- ============================================================
-- survey_responses
-- ============================================================

-- Public survey form: INSERT only, with basic payload size limits to blunt
-- spam/abuse. No SELECT/UPDATE/DELETE policy for anon => denied by default.
create policy "survey_insert_public"
  on public.survey_responses
  for insert
  to anon, authenticated
  with check (
    coalesce(char_length(name), 0)    <= 200
    and coalesce(char_length(phone), 0)   <= 30
    and coalesce(char_length(email), 0)   <= 200
    and coalesce(char_length(region), 0)  <= 100
    and coalesce(char_length(district), 0) <= 100
    and coalesce(char_length(comment), 0) <= 5000
  );

-- Staff (signed-in Supabase Auth users): read and delete.
-- No UPDATE policy: responses are immutable once submitted.
create policy "survey_select_staff"
  on public.survey_responses
  for select
  to authenticated
  using (true);

create policy "survey_delete_staff"
  on public.survey_responses
  for delete
  to authenticated
  using (true);

-- ============================================================
-- call_tickets: staff only, full CRUD
-- ============================================================

create policy "tickets_select_staff"
  on public.call_tickets
  for select
  to authenticated
  using (true);

create policy "tickets_insert_staff"
  on public.call_tickets
  for insert
  to authenticated
  with check (true);

create policy "tickets_update_staff"
  on public.call_tickets
  for update
  to authenticated
  using (true)
  with check (true);

create policy "tickets_delete_staff"
  on public.call_tickets
  for delete
  to authenticated
  using (true);

-- ============================================================
-- Verify after running:
--   select tablename, policyname, roles, cmd
--   from pg_policies
--   where schemaname = 'public'
--     and tablename in ('survey_responses', 'call_tickets');
--
-- Expected: 3 policies on survey_responses (insert: anon+authenticated,
-- select/delete: authenticated), 4 on call_tickets (all: authenticated).
-- ============================================================
