# Local check of the emailed-code password reset (no hosted Supabase, no outbound mail)
Synthetic accounts only. Needs: Postgres (embedded via `pip install pgserver`), Supabase Auth built from github.com/supabase/auth (`go build`), Mailpit binary.
1. Postgres on unix socket /tmp/lt/pgdata; `create schema auth; alter role postgres set search_path = auth;` then `./auth migrate` with gotrue.env.sh sourced.
2. Serve recovery.html (`python3 -m http.server 8099`), start `./auth` (env: gotrue.env.sh), `mailpit --smtp 127.0.0.1:1025`, and `python3 proxy.py` (adds the /auth/v1 prefix the client expects, port 54321).
3. `LOCAL_GOTRUE_URL=http://127.0.0.1:54321 LOCAL_MAILPIT_URL=http://127.0.0.1:8025 flutter test test/local_auth_e2e_test.dart`
Without those variables the test is skipped. The default Supabase recovery email has a link and no code; the template here adds `{{ .Token }}`.
