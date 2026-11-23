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

## Password reset (link flow)
The default Supabase mailer sends a **link**, not a code, and templates cannot be edited without custom SMTP. So the app uses the link flow: `resetPasswordForEmail(redirectTo: app.mizan.mizan://reset-callback)`; opening the link returns to the app (supabase_flutter handles the deep link and emits `passwordRecovery`), which routes to `/reset-password` and calls `updateUser(password)`.

Status:
- Tested: forgot screen (neutral reply, failure message), reset screen (short/mismatch rejected, success signs in, no-session state) with a fake gateway.
- **Not verified**: the link actually returning to the app on Android/iOS (URL scheme is declared in AndroidManifest.xml and Info.plist but no native build was run); real email delivery.
- Dashboard (dev project): `app.mizan.mizan://reset-callback` is in Redirect URLs (added; Site URL is still the default localhost). Whether the link then opens the app is unverified.
- Default mailer: only delivers to project team addresses and is capped at about 2 messages per hour, so real users get no reset email until custom SMTP is set up.

### Free custom SMTP feasibility (researched, nothing created)
- Brevo: free plan, no time limit, 300 emails/day, no card; listed by Supabase as a working SMTP provider (https://developers.brevo.com/docs/supabase-smtp-integration, https://help.brevo.com/hc/en-us/articles/208580669-FAQs-What-are-the-limits-of-the-Free-plan). Needs an account in Ahmed's identity and a verified sender. Researched: Brevo recommends authenticating an owned domain (DKIM/DMARC) and says not to send from free addresses such as @gmail.com, because Gmail and Yahoo sender rules since Feb 2024 make delivery unreliable (https://help.brevo.com/hc/en-us/articles/14925263522578-Comply-with-Gmail-Yahoo-and-Microsoft-s-requirements-for-email-senders, https://help.brevo.com/hc/en-us/articles/208836149-Create-a-new-sender-From-name-and-From-email). So a free account works technically, but reliable delivery to real users needs an owned domain, which is a paid commitment. Not tested: whether a single verified sender address delivers at all in practice.
- Resend: free 3,000 emails/month but SMTP requires a verified domain (https://resend.com/docs/send-with-smtp), so it needs a domain Ahmed does not have (a domain is a paid commitment).
- Not done: no provider account was created (needs Ahmed's identity/consent). Next step if Ahmed agrees: Brevo account with a verified sender address.

## Sync tests
`test/live_sync_test.dart` is skipped unless SUPABASE_URL, SUPABASE_PUBLISHABLE_KEY, TEST_A_EMAIL, TEST_B_EMAIL and TEST_PASSWORD_FILE are set. Create two users in the dashboard (Auth, Add user, Auto confirm, address ending @example.invalid), run it, then delete the users (their rows go with them).


## Isolation checks (rerun after migrations 0003/0004, dev project)
- `supabase/tests/live_session_check.py`: two real sessions over HTTP on every table (direct insert/read/update/delete, forged owner_id, same-id collision, anon). 70/70 passed.
- `supabase/tests/live_sync_isolation_check.py`: sync RPCs and tombstones. anon denied on sync_pull/sync_push and trigger functions not callable by anon or authenticated; forged owner_id/rev inside rows and at top level ignored; B cannot update/delete/read A's rows or tombstones through the RPC; stale or missing base_rev never writes; snapshot tables insert-only; tombstones cannot be written directly; sequence usable by authenticated (empty push and inserts succeed). 32/32 passed.
- Not rerun this round: `rls_check_all.sql` in the SQL editor (the HTTP checks above cover the same operations with real sessions).
- Test users were created with the dashboard (reserved domain, confirmed by SQL), then deleted; bags, sales, goals, alerts, zakat and tombstones verified at 0.
- Direct `rev` writes: tested live. Updates already bump rev (trigger from 0003). Direct INSERT with a chosen rev WAS possible (3 live checks failed) and is fixed by `0005_force_rev_on_insert.sql` (applied to the dev project; 45/45 live checks pass after). nextval/setval/currval are not reachable by anon or authenticated over REST.
- Live two-device regression (status: NOT REPRODUCED, cause of the earlier failure unidentified): after 0005 the live test once failed at its first pull assertion (second device pulled 1 new row, expected 2) on accounts used by earlier aborted runs. On two brand-new isolated users (created by SQL in the dev project, auto-confirmed, reserved non-deliverable addresses) `test/live_sync_test.dart` passed on the first run and again on an immediate re-run with the same users. All test users and data were removed afterwards (0 users, bags, goals, sales, tombstones). Likely contributor is leftover state from the aborted runs (not proven; those accounts were deleted before it could be inspected). No 'safe sync' claim: the original failure was never explained, so it stays open until a failure with state capture either reproduces or is ruled out.
- Live diagnostic, EXERCISED (2026-11-23, fresh isolated users iso-e/iso-f, auto-confirmed, reserved domain, removed afterwards; `test/live_sync_diag_test.dart`). Correction first: the earlier failure was misdescribed above and in earlier reports as "second device pulled 1 new row". Recovered from the original transcript, the failing assertion was `expect(r1.pushed, 2)` (line 66), actual 1: the FIRST device's first sync pushed one row, not two.
  - Reproduced: leave a bag with identical content on the server (what an aborted run leaves after its first push), then run the scenario on a fresh device. Result: `pushed=1`, `pulledNew=2`, no failures, 0 conflicts, and a second fresh device ends with both rows. The engine links an identical-content server row instead of pushing it (the designed "lost reply or other device already synced it" path). So the assertion `pushed == 2` is only valid on an account with no leftover rows. This matches the failing accounts (earlier aborted runs).
  - Exercised and eliminated: recreating a bag and a goal with the same ids after a previous delete (server tombstones present) works. The insert trigger clears the tombstone, and a fresh device pulls both rows. The baseline full live test also passed twice on fresh users, the second time on top of leftover tombstones.
  - Second failure (`expect(hitDel.ok, isTrue)` got false, user B deleting an id A owns), investigated against the actual function and exercised live (`test/live_sync_delete_semantics_test.dart`, fresh users iso-g/iso-h). Semantics from `sync_push` (0003): a delete whose id has no row owned by the caller returns ok=true with no effect, and the existence check is scoped to the caller. Observed responses: B deleting A's id with A's rev returns ok=true, no conflicts, and A's row is still there. B deleting B's OWN row with a stale rev returns ok=false with a 'changed' conflict; with the right rev, ok=true. So `ok=false` can only happen when B owns a row with that same id at a different rev. Therefore at the time of the original failure the second account very likely owned a row with the id `live-b1` (cross-contamination from earlier runs or helper scripts). That is an inference from the semantics: I cannot show which action created that row, since that account's state was deleted before it was inspected. Still open as to origin; the server behaviour itself is as designed (no cross-owner effect).
  - Status: the main symptom (pushed=1) is explained by exercised evidence as a test-precondition problem, not a server or engine fault. That is not a "safe sync" claim: the second failure is open, and nothing has run on a real device or network outside the dev project. Reading the design alone ruled out nothing here: the cursor-skip idea was set aside only because pull is a full snapshot, which is architecture reasoning, not evidence.

## فحص مسار المرسل للبريد (2026-11-23، بحث فقط، غير مكتمل)
- المفحوص: ذاكرة المالك وبريده المتزامن (بحث نصي محدود) لم يُظهرا نطاقًا أو مزوّد نطاق/DNS. هذا لا يثبت عدم وجود نطاق أو حساب يملكه، فملكية النطاق **غير محسومة**.
- المتحقق منه من مصادر المزوّدين المذكورة أعلاه (Brevo وResend فقط): شروطهم وحدودهم كما وُثّقت. لم تُفحص مزودات أخرى ولا مسارات بديلة، فتغطية المسارات **ناقصة** ولا تُقدَّم قائمة الخيارات كاملة.
- لم يُنشأ حساب ولم يُرسل بريد، ولا يُستعمل Gmail المالك مرسلًا للتطبيق بلا تفويض صريح. نطاق التوثيق (تسجيل ببريد) لم يتغيّر.
- الحالة: إعداد مرسل/نطاق غير محسوم، غير عاجل، ينتظر سؤال المالك وفحصًا أوسع قبل أي قرار أو تكلفة.

## 0006 goals.asset_code (Nov 23 2026, 4:18 PM)
Applied to the dev project through the dashboard SQL editor (additive, one transaction). Before: goals had 0 rows and no asset_code column. After (read back): column asset_code text, CHECK goals_asset_code_check, CHECK goals_asset_matches_metal, existing goals_metal_check intact. sync_push uses jsonb populate_record (accepts the column), sync_pull uses to_jsonb(row) (returns it). NOT exercised: a live authenticated push/pull roundtrip of an asset goal. Do that with two dashboard test users before enabling sync for real use. Rollback while no goal has asset_code: see the comment in the migration.

### 0006 live roundtrip (Nov 23 2026, 4:30 PM)
Isolated test user (@example.invalid, inserted and deleted by SQL, no mail) through the real sync_push/sync_pull as role authenticated with that user's claims, on the dev project. Exercised: push of a goal with asset_code GOLD_21 -> pull returns GOLD_21; push of a goal without asset_code -> pull returns asset_code null (legacy); update carrying asset_code GOLD_24 -> pull returns GOLD_24, rev 225 -> 228; push of GOLD + SILVER_999 -> rejected by goals_asset_matches_metal (whole push aborted). Cleanup verified: test users, goals, tombstones, bags all 0. NOT exercised: the Flutter client against the live project (needs real sign-in), concurrent two-device conflict on goals with asset_code.

### 0006 live CLIENT roundtrip (Nov 23 2026, 4:46 PM)
test/live_goal_asset_test.dart (skipped unless env is set): real supabase_flutter sign-in with one isolated dashboard test user (asset-rt2@example.invalid, auto-confirmed, no mail, random password in a temp file, shredded), real SyncEngine, two in-memory SQLite devices, dev project. Passed in 5s: asset goal GOLD_21 and a legacy goal pushed from device 1 (pushed 2), device 2 pulled asset_code GOLD_21 and null (legacy preserved), device 2 edited the weight to 60 keeping the asset, device 1 pulled it, 0 sync_conflicts on both, then both goals deleted via tombstones. User deleted afterwards; counts of test users, goals, tombstones, bags = 0. Not exercised: a true simultaneous edit conflict on an asset goal, Android/iOS runtime.
