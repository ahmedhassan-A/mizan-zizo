# Security audit, pass 1 (in progress)

Scope honesty: this is NOT a completed line-by-line review of the whole app. 111 Dart files (about 23,000 lines), 23 migrations, 2 edge functions and the Android build files exist. Pass 1 covers the items marked REVIEWED below. Everything else is listed under NOT YET REVIEWED. Passing tests pin specific properties; they do not prove the app is safe.

## REVIEWED (read in full)
- android/app/src/main/AndroidManifest.xml, res/xml backup + data-extraction rules
- supabase/config.toml, supabase/functions/push-alerts/index.ts, supabase/functions/gold-ohlc-daily/index.ts
- lib/src/data/lock_state.dart (PIN KDF, lockout), lib/src/data/backup_crypto.dart (parse, encrypt, decrypt)
- Secret scan of all tracked files (regex set in test + manual grep)
- pubspec dependency freshness (flutter pub outdated)

## Findings
1. INFO: PIN hash comparison in verifyPinHash uses `==` on strings (not constant time). Local-only, attacker needs the device and the secure-storage value; PBKDF2 100k iterations plus lockout apply. Low. Not changed.
2. INFO: gold-ohlc-daily has verify_jwt=true but the JWT is the public anon key, so any holder of the app can call it. Bounded by design: server-computed day, one upstream call per UTC day, atomic claim. Residual: someone can trigger the one daily call early. Accepted in config.toml comments.
3. INFO: custom-scheme deep links (app.mizan.mizan://) can be claimed by another installed app. Mitigated by PKCE (single code, raw tokens and unknown hosts rejected, tested). Residual risk: a malicious app could receive the code but not the PKCE verifier.
4. INFO: pinned debug keystore (android/ci/mizan-debug.keystore, password "android") is committed on purpose in the private repo. It is a debug key only; release builds never use it (tested). Anyone with the repo can sign a debug-key APK that Google's Android OAuth client would accept for this package. Acceptable while the repo stays private and the consent screen stays in Testing.
5. INFO: 3 direct deps have newer patch versions (decimal 3.2.7, sqlite3 3.9.2, cupertino_icons 2.0.0 major). No known advisory checked (no advisory database available offline). Not upgraded (no new dependency changes without review).
6. INFO: flutter analyze: 0 errors, 57 info/warnings, one is invalid_use_of_visible_for_testing_member in tool/ (not shipped).

## Verified by test (test/security_invariants_test.dart, 17 tests)
Gates false (drive backup, account deletion, push sender); manifest: allowBackup false, no cleartext, not debuggable, only INTERNET + POST_NOTIFICATIONS, one exported activity, no services/receivers/providers, deep links limited to two hosts; backup rules exclude all domains; release build never falls back to debug key; no http:// URLs, no key/secret patterns, debug prints only under kDebugMode; SQL string interpolation only for fixed table identifiers with values bound by ?; launchUrl only external; every public table in migrations has RLS enabled; every SECURITY DEFINER function pins search_path.

## NOT YET REVIEWED (still to do)
- lib/src/data: auth_gateway, auth_callback, auth_state, secure_session_storage, sync_engine, portfolio_db, alerts_db, backup_service, drive_backup, push_service, push_display, live pricing providers
- lib/src/features/* screens (input validation, error messages leaking details, account deletion flow, backup import path: file_picker -> parse)
- supabase migrations 0001-0023 line by line against rls_check.sql on a real database (the repo's RLS check needs a live DB; not run in this pass)
- supabase/functions/push-alerts helpers (evaluate, eval_runner, recipients, spot, decimal, derive)
- CI workflow permissions, third-party Action pinning
- Runtime/device testing (not possible from here)
