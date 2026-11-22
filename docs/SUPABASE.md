# Supabase (dev project)

Project ref `lbonmgjnmdqcfabdregt`, region eu-central-1, free plan. Applied migrations: `0001_init.sql`, `0002_zakat_records.sql`.

## Run the app against it
```
flutter run \
  --dart-define=SUPABASE_URL=https://lbonmgjnmdqcfabdregt.supabase.co \
  --dart-define=SUPABASE_PUBLISHABLE_KEY=<publishable key from Project Settings > API Keys>
```
Without these defines the app runs in guest/local mode and the login screen says accounts are not enabled. Only the publishable key ever goes in the app. Never ship a secret key or the DB password.

## Security checks (not a production sign-off)
- `supabase/tests/rls_check_all.sql`: 68 checks in one rolled-back transaction (every table, every operation, cross-owner insert/update/delete/upsert, same-id collision, anon). Result 68/68 on 2026-11-22; no test rows or users left.
- `supabase/tests/live_session_check.py`: 70 checks through the real HTTP API with two real signed-in sessions (users created with auto-confirm, `@example.invalid`, no mail sent, deleted afterwards). Result 70/70.
- Not yet covered: sync client behaviour, email confirmation flow and password reset through a real mail provider (the default Supabase mailer is rate limited and not for production), rate limits, a security review by a person.
- `zakat_records` are immutable snapshots in the cloud schema too (no update policy, plus a trigger).

## Password reset (in-app code flow)
The app asks for the email, then the code from the email plus a new password (`verifyOTP(recovery)` then `updateUser`). Tested with a fake gateway only.

Not working end to end yet, two reasons found while checking:
1. The default Supabase reset email carries a link, not the 6-digit code, and the dashboard refuses to edit templates without custom SMTP ("Set up SMTP to edit templates"). So the code never reaches the user with the free default mailer.
2. The default mailer is rate limited and only delivers to project team addresses.
Options: set up a free custom SMTP provider and add `{{ .Token }}` to the Reset password template, or build a deep link flow (needs a native build to test). Both need Ahmed's decision or an account. Until then password reset must not be called working.

## Sync tests
`test/live_sync_test.dart` is skipped unless SUPABASE_URL, SUPABASE_PUBLISHABLE_KEY, TEST_A_EMAIL, TEST_B_EMAIL and TEST_PASSWORD_FILE are set. Create two users in the dashboard (Auth, Add user, Auto confirm, address ending @example.invalid), run it, then delete the users (their rows go with them).
