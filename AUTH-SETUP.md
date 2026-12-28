# Auth & RLS Setup (Phase 1 Security Lockdown)

This changeset replaces the hardcoded admin password with **Supabase Auth** and
locks both database tables with **Row Level Security (RLS)**.

What changed in code:

| File | Change |
|---|---|
| `supabase/migrations/0001_enable_rls.sql` | RLS policies: public can only INSERT survey responses; staff (signed-in) can read/delete responses and fully manage call tickets |
| `feedback-admin.js` | Hardcoded `ADM_PASS` and `sessionStorage` bypass removed; login now uses `sb.auth.signInWithPassword`; logout uses `sb.auth.signOut`; expired sessions return to login; load errors are surfaced |
| `feedback-admin.html` | Login form now takes email + password, shows inline errors |
| `call-center.html` | Page is gated: no session → redirect to admin login; content hidden until session verified; Logout button added |

The public survey form (`feedback.html` / `feedback.js`) is unchanged — anon
inserts are still allowed by policy.

> ⚠️ The old password `tantrade@2026` is in the public git history. Treat it as
> compromised: do not reuse it for the new staff account, and assume any data
> readable before this lockdown may have been accessed.

---

## Deployment steps (do them in this order)

### 1. Create the staff login (Supabase Dashboard)
1. **Authentication → Providers → Email**: turn **OFF** “Allow new users to
   sign up”. Staff accounts are created manually — the public must not be able
   to register themselves and gain dashboard access.
2. **Authentication → Users → Add user**: create the staff account with a
   strong, unique password and **Auto Confirm User** checked.
   (Repeat for each staff member who needs dashboard access.)

### 2. Apply the RLS migration
Open **SQL Editor**, paste the contents of
`supabase/migrations/0001_enable_rls.sql`, and run it.

The script enables + forces RLS, drops all previous policies on
`survey_responses` and `call_tickets`, and creates the new ones.

### 3. Deploy the updated frontend
Deploy these files together with the migration (same change window):
`feedback-admin.html`, `feedback-admin.js`, `call-center.html`.

Between step 2 and step 3 the **old** admin page will fail to load data — that
is expected and is the lockdown working. The public survey form keeps working
throughout.

### 4. Verify (checklist below)

---

## Test checklist

**Public (logged out):**
- [ ] `feedback.html`: fill and submit a survey → succeeds, “Asante!” shown.
- [ ] `feedback-admin.html`: opens the login card; wrong credentials → inline
      “Invalid email or password.”; no data visible.
- [ ] `call-center.html`: immediately redirects to `feedback-admin.html`.
- [ ] Anon API cannot read or delete (run from a terminal with the public anon
      key — both must return no rows / permission denied):

```bash
ANON="<your public anon key>"
BASE="https://fmaaudmdgmgklvqcmvad.supabase.co"

# Must return [] (RLS hides all rows from anon)
curl -s "$BASE/rest/v1/survey_responses?select=id&limit=1" \
  -H "apikey: $ANON" -H "Authorization: Bearer $ANON"

# Must return [] as well
curl -s "$BASE/rest/v1/call_tickets?select=id&limit=1" \
  -H "apikey: $ANON" -H "Authorization: Bearer $ANON"

# DELETE must affect 0 rows (permission denied / empty)
curl -s -X DELETE "$BASE/rest/v1/survey_responses?id=gt.0" \
  -H "apikey: $ANON" -H "Authorization: Bearer $ANON" -H "Prefer: return=representation"
```

**Staff (signed in):**
- [ ] `feedback-admin.html`: sign in with the staff account → dashboard loads
      with data; Refresh, Export CSV, PDF report work.
- [ ] Reload the page → session resumes without re-login.
- [ ] Logout → back to login card; `call-center.html` redirects again.
- [ ] `call-center.html`: log a call, change status, delete a test record → all
      work; Logout returns to the admin login.
- [ ] “Reset All Data” still works for staff (and now ONLY for staff — anon
      deletes are blocked by RLS).

**Policy audit (SQL Editor):**
```sql
select tablename, policyname, roles, cmd
from pg_policies
where schemaname = 'public'
  and tablename in ('survey_responses', 'call_tickets');
```
Expected: `survey_responses` → insert (anon, authenticated), select
(authenticated), delete (authenticated). `call_tickets` → select/insert/
update/delete (authenticated only).

---

## Notes & follow-ups

- The anon key staying in the frontend is **correct and safe** — it is a
  public identifier. Security now comes from RLS, not from hiding the key.
- Every manually created Auth user is treated as staff. Keep sign-ups
  disabled; if you later need roles (e.g. read-only analysts), add a
  `staff_roles` table and reference it in the policies.
- Session lifetime is controlled by Supabase Auth settings (JWT expiry +
  refresh). The frontend returns to the login screen automatically when a
  session ends.
- Next phases (not in this changeset): q10–q12 real columns, pagination past
  1,000 rows, CSV injection guard, theme/CSS cleanup.
