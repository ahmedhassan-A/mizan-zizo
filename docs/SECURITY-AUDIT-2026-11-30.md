# Security audit, pass 1 (in progress)

Scope honesty: this is NOT a completed line-by-line review of the whole app. 111 Dart files (about 23,000 lines), 23 migrations, 2 edge functions and the Android build files exist. Pass 1 covers the items marked REVIEWED below. Everything else is listed under NOT YET REVIEWED. Passing tests pin specific properties; they do not prove the app is safe.

## REVIEWED (read in full)
- android/app/src/main/AndroidManifest.xml, res/xml backup + data-extraction rules
- supabase/config.toml, supabase/functions/push-alerts/index.ts, supabase/functions/gold-ohlc-daily/index.ts
- lib/src/data/lock_state.dart (PIN KDF, lockout), lib/src/data/backup_crypto.dart (parse, encrypt, decrypt)
- Secret scan of all tracked files (regex set in test + manual grep)
- pubspec dependency freshness (flutter pub outdated)

## REVIEWED in pass 2 (read in full)
- lib/src/data/auth_callback.dart (only our 2 hosts, exactly one code, raw tokens/malformed fragments rejected), lib/src/data/secure_session_storage.dart (Keystore storage, fail-closed on read errors, sign-out marker)
- lib/src/data/backup_service.dart decodeBackup (size cap 12M chars, format/version/checksum, per-field type and range checks, id regex, asset whitelist), backup_crypto header bounds
- migrations 0001, 0003 (sync_pull/sync_push: invoker rights so RLS applies, table whitelist, columns from information_schema through quote_ident, values bound), 0007, 0009, 0010 to 0013 (device tokens: possession secret, ownership), 0019, 0020 (grant hygiene)
- .github/workflows/android-build.yml (workflow_dispatch only, permissions contents/actions read, actions pinned by SHA, no secrets used)

## Findings
1. INFO: PIN hash comparison in verifyPinHash uses `==` on strings (not constant time). Local-only, attacker needs the device and the secure-storage value; PBKDF2 100k iterations plus lockout apply. Low. Not changed.
2. INFO: gold-ohlc-daily has verify_jwt=true but the JWT is the public anon key, so any holder of the app can call it. Bounded by design: server-computed day, one upstream call per UTC day, atomic claim. Residual: someone can trigger the one daily call early. Accepted in config.toml comments.
3. INFO: custom-scheme deep links (app.mizan.mizan://) can be claimed by another installed app. Mitigated by PKCE (single code, raw tokens and unknown hosts rejected, tested). Residual risk: a malicious app could receive the code but not the PKCE verifier.
4. INFO: pinned debug keystore (android/ci/mizan-debug.keystore, password "android") is committed on purpose in the private repo. It is a debug key only; release builds never use it (tested). Anyone with the repo can sign a debug-key APK that Google's Android OAuth client would accept for this package. Acceptable while the repo stays private and the consent screen stays in Testing.
5. INFO: 3 direct deps have newer patch versions (decimal 3.2.7, sqlite3 3.9.2, cupertino_icons 2.0.0 major). No known advisory checked (no advisory database available offline). Not upgraded (no new dependency changes without review).
6. INFO: plain (unencrypted) backups are integrity-checked with an unkeyed SHA-256, so a crafted file with a matching checksum is accepted if every field passes validation. This is user-initiated import and fields are bounded, so the effect is limited to the user's own local data. Encrypted backups are authenticated (Poly1305).
7. INFO: Supabase `authenticated` role includes anonymous-sign-in users if anonymous sign-in were ever enabled on the project; the app never calls signInAnonymously, and push-alerts rejects anonymous users. Keep anonymous sign-ins disabled in the Supabase dashboard (not verified live in this pass).
8. INFO: flutter analyze: 0 errors, 57 info/warnings, one is invalid_use_of_visible_for_testing_member in tool/ (not shipped).

## Verified by test (test/security_invariants_test.dart, 17 tests)
Gates false (drive backup, account deletion, push sender); manifest: allowBackup false, no cleartext, not debuggable, only INTERNET + POST_NOTIFICATIONS, one exported activity, no services/receivers/providers, deep links limited to two hosts; backup rules exclude all domains; release build never falls back to debug key; no http:// URLs, no key/secret patterns, debug prints only under kDebugMode; SQL string interpolation only for fixed table identifiers with values bound by ?; launchUrl only external; every public table in migrations has RLS enabled; every SECURITY DEFINER function pins search_path.

## NOT YET REVIEWED (still to do)
- lib/src/data: auth_gateway (partly), auth_state, sync_engine, portfolio_db, alerts_db, rest of backup_service, drive_backup, push_service, push_display, pricing providers, ad_consent, rewarded_ad
- lib/src/features/* screens (input validation, error messages leaking details, account deletion flow, backup import path: file_picker -> parse)
- migrations 0002, 0004-0006, 0008, 0014-0018, 0021-0023 and supabase/pending/0023; and all migrations run against rls_check.sql on a real database (needs a live DB; not run)
- supabase/functions/push-alerts helpers (evaluate, eval_runner, recipients, spot, decimal, derive)
- Runtime/device testing (not possible from here)

## Pass 3
- Reviewed: push_display.dart (recipient isolation by uid marker, payload allow-list, length cap on rule id), live_provider.dart (HTTPS only, hosts fixed, 1 MB cap, timeouts, 429 cooldown, response shape checks).
- Finding (low, fixed): upstream price values had no sanity range, so a corrupted reply (for example gold near zero) would be shown as live. Added wide plausibility bounds (gold 300-50000 USD/oz, silver 3-2000, FX 0.001-5000 per USD). A rejected value keeps the last good snapshot. 5 new tests, test/live_provider_test.dart 18 pass, exit 0, log /tmp/audit/live.txt.
- Still not reviewed: sync_engine, portfolio_db, alerts_db, drive_backup, features screens, remaining migrations, live RLS run, on-device.

## Pass 4 (grep-level review, not line by line)
- sync_engine / portfolio_db / alerts_db: every query binds values with `?`; only constant table names are interpolated. Owner scoping (owner_id) on conflicts, sale recovery, restore; `_guardOwner` blocks writing another owner's id; sync RPCs use auth.uid() on the server.
- Ads: debug uses Google test units; CI passes test unit IDs; release/profile Gradle refuses sample or missing app ID (so no real ads without an explicit real ID).
- Public keys only in CI defines (Supabase publishable key, Google web client ID). No secrets.
- Still not reviewed line by line: sync_engine merge logic, drive_backup, features screens, remaining migrations, live RLS run, on-device.

## Pass 5 (migrations, scripted + targeted read)
- All 24 SQL files scanned for: security definer without `set search_path`, RLS enabled, grants to anon/public, `using (true)` policies.
- Every security definer function sets search_path. Only anon-executable function left is release_device (needs a 32+ char secret matching a stored hash). unregister_device_token (anon, token only) was dropped in 0013.
- Only world-readable tables: gold_ohlc_daily (public price history) and pending app_config (not applied; select only, no write policies).
- Not done: running rls_check.sql on a real database (none available without approval), 0004-0006, 0008, 0014-0018, 0021-0022 not read line by line.

## Pass 6 (2026-12-01): drive_backup.dart, push_service.dart (read line by line)

drive_backup.dart
- Feature gated by `kDriveBackupEnabled = false`; no UI path calls it while false (static invariant test covers the gate).
- Scope is `drive.appdata` only (hidden app folder). No delete method exists on the gateway by design.
- Upload refuses passphrases shorter than the minimum and encrypts before any network call; plaintext is never uploaded. Error messages are generic (no exception text reaches the UI).
- Drive query uses a constant prefix, no user input interpolated.
- Low note: `download` buffers the whole file in memory. Source is the user's own appdata folder, so it is not an attacker-reachable DoS; worth a size cap before enabling the feature.

push_service.dart
- Device secret: 32 bytes from `Random.secure()`, stored in secure storage, regenerated if shorter than 32.
- Incoming messages: dropped unless `uid` equals the signed-in user id; only `confirm` (with a nonce) and `alert` kinds act, everything else is dropped. Unit-tested via `routePushMessage`.
- Sign-out path clears the account marker first, then displayed notices, then releases the device and revokes the token; a pending-cleanup flag retries on failure.
- Registration always revokes and fetches a fresh token (no reuse of a token tied to a previous account); one retry on conflict.
- Sender stays off: `pushSenderLiveProvider = false`. Guests cannot enable push.
- No findings that need a code change. Not covered: the server-side sender (edge function helpers) and a live run.

Still unreviewed line by line: sync_engine.dart merge logic, ad_consent.dart, auth_gateway/auth_state remainder, feature screens, push-alerts helper files, live RLS run, on-device testing. The gate is NOT cleared.

ad_consent.dart (pass 6, read line by line)
- Fails closed: any error, timeout or busy native call yields "cannot request ads"; ad loading re-checks consent fresh before `prepare()`; unconfigured ad IDs return notConfigured. Technical failure is reported separately from "no consent".
- Native consent calls are serialized with a cap, and the privacy-options entry does not disappear on a transient failure.
- No findings. Test ad IDs only remain in place (no real ad unit used in this review).

## Pass 7 (2026-12-01): sync_engine.dart (partial: apply/pull/push paths read; planner and conflict-recovery internals only skimmed)
- Table and column names interpolated into SQL come only from the fixed `_tables` definitions; remote data supplies values only and every value is a bound parameter. Remote JSON cannot add columns (`_fromRemote` iterates the fixed column map).
- `_writeLocal` refuses to overwrite a row owned by another local owner; the id collision is reported, not pulled.
- Pull is all-or-nothing: an incomplete server snapshot changes nothing ("missing is not deleted"); local apply runs in `BEGIN IMMEDIATE` with rollback on any error (a malformed remote value throws and rolls back).
- Push is chunked and atomic per chunk server-side, with a bounded retry loop (3 attempts); user-facing messages never include raw server exception text.
- No findings that need a code change. Not reviewed line by line: `planPushChunks`, sale recovery, conflict saving, `_reconcileTable` internals (covered by existing sync tests, not by this audit).

## Pass 8 (2026-12-01): auth_gateway.dart (read line by line)
- Google sign-in prefers native ID token via `signInWithIdToken` (no secrets in the app), falls back to the browser OAuth flow with the fixed app redirect scheme. Facebook method exists but its UI is gated by the FACEBOOK_LOGIN flag (off).
- Recovery-by-code: `verifyOTP(recovery)` then `updateUser(password)`; failure paths return fixed messages. Brute-force protection of the 6-digit code depends on Supabase auth rate limits (server setting, not verified in this pass; check in the dashboard before relying on it).
- `deleteMyAccount` calls the `delete_my_account` RPC then clears the local session; the UI flow stays gated off (`accountDeletionEnabledProvider = false`).
- Low: `AuthFailure(e.message)` forwards Supabase's own auth error text to the UI. Those strings are generic (invalid credentials, rate limit) and carry no secrets, but a mapped message list would be tidier.
- No findings that need an immediate code change.

auth_state.dart (pass 8, read line by line)
- Data ownership key is `u:<userId>` when signed in, `local` otherwise; guest and pending-setup count as not signed in.
- Account deletion (gated off) re-authenticates with the password first, deletes on the server before any local cleanup, then clears hooks and session. Note for when it is enabled: Google-only accounts have no password, so this flow cannot work for them; decide the re-auth method before enabling.
- Low: `signOut()` runs the sign-out hooks first (push marker cleared) and then `_g.signOut()`; if that call throws, the state stays signed in while push is already off for the account. Harmless, but worth a try/finally.
- Facebook and code-recovery buttons depend on compile-time flags (FACEBOOK_LOGIN off, RECOVERY_BY_CODE on per Ahmed's decisions).

## Pass 9 (2026-12-01): feature screens (grep-level) and push-alerts helpers (recipients.ts, spot.ts, secrets handling)
- Feature screens: no raw exception text shown except `AuthFailure.message` (server auth text, already noted) and app-authored backup messages. Data leaves the device only through user-initiated OS share sheets (price card, zakat card/PDF, backup file) and the Supabase/pricing calls reviewed earlier. No analytics SDK found. Grep-level only: individual screens were not read line by line, so input-validation coverage rests on the existing widget tests (login_validation, alert form, etc.).
- push-alerts: secrets (service role key, FCM service account) come from environment variables, none hardcoded, no logging of them found. `eligibleDevices` only returns confirmed, recently seen devices whose user_id equals the rule owner; messages are data-only and carry the target uid so devices fence by account. Spot fetch fails closed (any bad price/FX entry or stale data skips the run).
- Low: `getSpot` calls `.json()` without a try/catch around non-JSON upstream replies; the runner would error for that invocation (no alert sent), which is fail-safe but noisy.
- Not covered: eval_runner/evaluate/index internals line by line, live RLS run, on-device testing. Gate NOT cleared.

## Pass 10 (2026-12-01): supabase/functions/push-alerts index.ts, evaluate.ts, eval_runner.ts (line by line; NOT deployed, NOT run)
- Auth: `challenge` needs a valid user JWT (`auth.getUser`), rejects anonymous users, and answers 404 identically for "not yours" and "missing" (no token oracle); one challenge per minute per device. `evaluate` is cron-only: the `x-push-secret` header is checked in the database via `push_cron_ok`; no secret lives in env. All error bodies are generic.
- Secrets: service role key and FCM service account only from function secrets; FCM access token cached in memory per isolate; nothing logged.
- Recipients: only confirmed, fresh devices of the rule's owner; data-only messages carry the target uid. Delivery failure reverts the cooldown claim only with an exact-match update, so a user's own change is not overwritten. Overlapping runs are guarded by the atomic claim (`update ... where last_triggered_at is null or <= cutoff ... returning`).
- Injection: the only `.or()` clause interpolates a server-computed ISO timestamp; client-chosen ids go through parameterized `.eq/.gt`. `cooldown_min` is constrained by a DB CHECK (15/30/60/1440) and `threshold_egp` is `numeric(18,6) > 0`, so a malicious row cannot make `toISOString()` or `parse()` throw.
- Cursor: version-CAS keeps client ids out of the write path; oversized keys are skipped, reported and never stored; cursor errors degrade to a from-the-top pass instead of failing every tenant.
- Low findings (hardening, not exploitable from what I can see): (1) `visitRule` has no per-rule try/catch, so an unexpected throw (for example a network failure in `claim`) aborts the whole run and the cursor does not advance; a persistently throwing rule would starve rules behind it. Wrapping each visit and counting an `errors` bucket would remove that. (2) `getSpot` does not guard `.json()` on a non-JSON upstream reply (fail-safe, run skipped via 500). (3) `fetchDevices` treats a DB read error as "no devices" (fail-safe; alert not burned).
- Still not exercised live (function never deployed).

## Pass 11 (2026-12-01): feature screens, read in full where named (host read only, nothing run on a device)
Read line by line: admin_status_screen.dart (top 140 lines), lock_screen.dart (logic, first 100 lines), backup_panel.dart (passphrase dialogs, backup and restore flow), csv_export.dart, account_panel.dart delete flow, and the error paths in login_screen.dart. Not read line by line: home, prices, compare, converter, jewelry, zakat, wallet screens (layout and math code; checked only by grep for logging, clipboard, raw error text and file writes).
- Admin: `/admin` route shows NotFound unless `adminAccessProvider` is true. It comes from `is_admin()` on the server (migration 0009, draft, NOT applied). Without it the checker is null and the answer is false. UI gating is cosmetic; real protection is server-side RLS (revoked from anon and authenticated).
- Backup: the file is encrypted before it leaves the app (`encryptBackupBytes`), shared from memory (`XFile.fromData`), so no plaintext file is written by the app. Min passphrase length enforced, confirmation field required. Restore shows a preview and Merge/Replace choice; dismissing the dialog does nothing; failure paths say whether data changed. Drive paths stay behind `kDriveBackupEnabled` (false).
- Lock: PIN checked through `lockProvider` (lockout covered in earlier pass); biometric errors map to fixed messages, no raw platform text.
- CSV export: cells starting with = + - @ TAB CR get a leading quote; commas, quotes and newlines are escaped. Numeric columns are Decimal text, not user strings.
- No `print`/`debugPrint`/Clipboard use in lib/src/features.
- Low: account deletion and login failure snackbars show `AuthFailure.message`, which for Supabase errors is the server's English text inside an Arabic message. Not a leak of secrets (it is Supabase's public auth error text), but not localized. Not changed.
- Low: AuthFailure text of the deletion flow could say "Invalid login credentials" for a wrong password; acceptable.

## Pass 12 (2026-12-01): wallet/zakat/alert input paths, engines, sync planner and reconciler (read line by line; host only)
Read: zakat_engine, sale_engine, goal_engine, portfolio_engine, compare_engine, jewelry_engine, alert_engine, alert_evaluator, money.dart parsing gate, entry_hint, wallet_home and wallet_goals_sales form validators, alerts_home validators, sync_engine lines 200 to 870 (planner, unit keys, quarantine, reconcile helpers, restore and sale-recovery paths, row conversion).
Money math: Decimal with 28-digit division throughout, no float in the money path. Zakat pooling follows the owner's 22 Nov decision as coded; the rulings themselves are not audited (not my call).

Findings, FIXED this pass (each with a test; the first fails on the old code):
1. Unbounded money inputs. Server columns are numeric(18,6). Bag price and making, alert limit, goal target, sale grams, gross and fees had no upper bound (and the goal and sale forms used `Decimal.tryParse`, which also accepted scientific notation and more than 6 decimals). A value of 1e12 or more is accepted locally, then Postgres rejects it with a generic error, which the sync treats as a fatal push failure, so every later sync would stop at that row until the user edited it. Fix: `parseMoneyInput` (below 999,999,999, 6 decimals) and `parseGramsInput` (above 0, at most 100,000) in money.dart; used on all those forms. Arabic digits now work on goal and sale forms too. Test: test/input_bounds_test.dart.
2. Alert engine threw on an incomplete threshold or percent rule (null limit or direction; the server column allows it), which would stop evaluating every other alert. Now returns `bad-rule`. Test: test/alert_incomplete_rule_test.dart (fails on the old engine, passes now).
3. push-alerts: per-rule try/catch (pass 10 item), test in supabase/functions/push-alerts/test/push.test.ts (36 of 36).

Not changed, noted:
- Zakat and jewelry calculators have no maximum on typed numbers; they are display only, nothing is saved or sent. A very long number string only costs CPU on the device.
- A malformed remote value (for example a non-integer where an integer is expected) makes `_fromRemote` throw, which rolls back the whole local apply with the message "nothing changed". Fail-safe, but one bad remote row would block pulls. The database CHECKs make it unlikely.
- Shares (zakat card, PDF, price card) are built in memory, user initiated, and carry no email or account id.

Still not read line by line: home_screen, prices screens and chart, compare_screen, converter, wallet_home display code, more_screen, sync_conflicts_screen, intro. Grep-checked only.

## Pass 13 (2026-12-01): remaining screens (host read; nothing run on a device)
Read line by line: more_screen.dart (whole), contact.dart, sync_conflicts_screen.dart (labels, row rendering, confirm and recovery dialogs), converter_screen.dart and amount_parse.dart, compare_screen.dart (inputs and compare path), home_screen.dart (build, hero card, asset rows), asset_screen route handling. Skimmed for logic and data paths only: chart painters (home sparkline, history_chart, gold_ohlc_card), prices_screen, ingot_illustration (drawing code), wallet_home display half, intro (paused).
Fixed, with a test that fails on the old code:
- compare_screen: the optional weight used `Decimal.tryParse` and dropped an unreadable value silently (for example "1,5" or "2e3" showed a result with no weight effect and no message). It now shows the field error and does not compare until fixed; the value uses the strict gate (above zero, at most 100,000 g, 6 decimals). Test in test/compare_test.dart.
Findings NOT changed (need a decision, small):
- Turning the app lock OFF (`LockNotifier.disable`) needs no PIN or biometric. Anyone holding the phone with the app open can remove the lock, and it also clears the failed-attempt lockout. Entry is still protected by the lock screen. Suggested fix: ask for the current PIN (or biometric) before disabling. Trade-off: with a forgotten PIN the user can't turn it off from inside the app either, which matches the existing "no PIN recovery" text.
- PIN fields use a number keyboard but do not restrict characters, so some keyboards allow "." or "-" in a PIN. Not a weakness (the PIN is hashed with a salt), only inconsistent.
- Goal and alert delete are immediate with an Undo snackbar (a piece asks for confirmation). Acceptable.
Checked and fine: converter input is character filtered and length limited (18) with an ambiguity gate; unknown asset codes in `/prices/:asset` show "not found"; chart code guards short series (hero needs 2 or more points, OHLC card returns empty on none); support email opens via mailto and falls back to copying the address; sync-conflict screens render stored text only and every recovery action goes through the checked engine paths.

## Pass 14 (2026-12-01): app-lock disable now asks for the PIN (fixes the pass 13 finding)
Turning the app lock OFF in More used to need nothing, which also cleared the failed-attempt lockout. Fix in more_screen.dart: the lock switch now opens a `DisableLockDialog` that asks for the current PIN and calls `LockNotifier.disable` only after it verifies. Verification goes through the same `verifyPin`, so wrong tries share the existing lockout counter; a locked-out user sees the lockout message. PIN only, no biometric option (side decision, mine): the lock sheet's biometric path is a fast-unlock convenience and the disable text already says a forgotten PIN means no recovery. Tests: test/disable_lock_pin_test.dart (3 tests: wrong-then-right PIN, cancel, full MoreScreen toggle flow; the file fails to compile against the old more_screen). Lock/More batch rerun: 31 tests pass (disable_lock_pin, lock, lock_gate, lock_sheet_placement, lock_golden, push_more_golden).

## Pass 15 (2026-12-01): world currencies, pricing retune, live RLS, live settings check (host read; nothing run on a device)
- New code read in full: world_currencies.dart (static data, no network, no user input), the extras path in live_provider.dart, the picker in converter_screen.dart. The extras reuse the same fixed HTTPS host, the 1 MB cap, timeouts and 429 cooldown. A reply can only add codes from the fixed whitelist, each bounded (0.0001 to 10,000,000 per USD) and no older than 5 days; anything else is dropped. The six core currencies stay strict. Search is a local substring match over static strings (no regex built from user text). No new dependency, no new permission.
- Live RLS run on the real Supabase project (rolled back): 68 of 68 passed; all 11 public tables have RLS on. Method gap: SQL with role and claim simulation, not the real PostgREST and JWT path; device_tokens, sync_tombstones, admin_users, gold_ohlc_* and the RPC functions were only coverage-listed.
- Live check of pass 8 / item 7: the project's public auth settings list only google and email as enabled providers (no anonymous sign-in). Signup is open and mailer autoconfirm is off. OTP brute-force rate limits are still a dashboard setting not checked here.
- Secret scan of tracked files (service-role, private-key, Google API key, GitHub token patterns): only SQL `grant ... to service_role` lines and comments matched; no secret values. Manifest still has only INTERNET and POST_NOTIFICATIONS. Gates still false: kDriveBackupEnabled, accountDeletionEnabledProvider, pushSenderLiveProvider.
- Pricing: the retuned dealer estimate (premium 3.8, pound factor 1.002, pound spread 253.92) is a display estimate; the live app_config row holds the same values. No security finding. Four old tests pinned to the Nov 27 values were re-pinned.
- Full test sweep after these changes: 15 of 15 chunks plus light_nav_login, exit 0.
- Still NOT done, so the gate is not a whole-app guarantee: on-device testing; migrations 0004-0006, 0008, 0014-0018, 0021-0023 read line by line (scripted scan only); server-side OTP rate-limit setting; Facebook login path is off; pending migrations 0009/0023 are drafts, not applied.

## Pass 16 (2026-12-01): migrations read in full + live auth rate limits (read-only)
Read line by line: 0004, 0005, 0006, 0008, 0014, 0015, 0016, 0017, 0018, 0021, 0022, 0023 and pending/0023_app_config. Together with earlier passes every migration file has now been read.
- Every SECURITY DEFINER function sets search_path (empty, except is_admin and claim_gold_ohlc_day which still use `public` and schema-qualify every name; 0023 would tighten both but is NOT applied live and needs owner approval). service_role-only functions (device_issue_challenge, device_purge_stale, push_cron_ok, claim_gold_ohlc_day) revoke from public, anon, authenticated. register_device_token and confirm_device_token require auth.uid(); confirm needs the device secret hash and an unexpired nonce hash.
- sync_push (0021): runs with invoker rights, so RLS applies; table whitelist; column names come from information_schema through quote_ident; owner_id and rev are never taken from the client; caps 500 changes, 1 MB, 128 KB per change; update on sales and zakat_records refused. Note (low): a `delete` op is not refused for sales or zakat_records inside sync_push, it relies on the owner-only RLS delete policy and the client. That matches the live RLS result (owner-only delete).
- 0006 allows asset_code GOLD_22, which the app catalog does not have. Harmless (CHECK only widens), noted. The comment in 0006 says the change was approved via WhatsApp on Nov 23; that is a claim inside a repo file, not verified by me here.
- 0015 and 0022 are headed DRAFT / "re-approve before applying". Whether they are applied on the live project was not checked by this pass.
- pending/0023_app_config.sql is superseded in practice: the live app_config row was updated by SQL editor on Dec 1 (premium 3.8); its file still shows the Nov 27 values. Docs drift only.
- Live auth rate limits (dashboard, read-only, nothing changed): token verification (OTP and magic link) 30 per 5 minutes per IP (360/h), sign-ups and sign-ins 30 per 5 minutes per IP (360/h), token refresh 150 per 5 minutes per IP, emails 30/h and SMS 30/h for the project, anonymous sign-ins 30/h per IP (anonymous provider is not enabled), minimum interval per user 60 s. Reading: guessing a 6-digit recovery code from one IP is bounded to 360 tries per hour against a code that expires; many IPs could still try more. Acceptable for a private Testing app; worth tightening before public launch.
