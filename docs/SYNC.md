# Sync (local SQLite to Supabase)

Status: engine, server functions, wiring and UI exist. The engine and the real Supabase client were run together against the live dev project by `test/live_sync_test.dart` (two in-memory devices for one user, plus a second user). It has NOT run on a device, and no native build has been made.

## Rules
- No clock comparison anywhere. The server gives every row a `rev` (global sequence, bumped on each write) and records a persistent tombstone for every delete (`public.sync_tombstones`, owner-only select).
- A local row is "dirty" when its content differs from the snapshot taken at the last sync (not by `updated_at`). The remote version is the `rev`.
- Missing remote row without a tombstone is never a deletion. The client keeps its row and uploads it again. Only an explicit tombstone deletes locally.
- `sync_pull()` returns one consistent snapshot of all five tables plus tombstones in a single statement (`complete: true`). A snapshot that is not complete is rejected and nothing changes.
- `sync_push(changes)` is atomic and compare-and-swap: update and delete apply only if the row still has the `rev` the client saw. One conflict aborts the whole batch and nothing is applied. The client pulls again, resolves, and retries (3 times at most).
- All pending changes go in one batch, so a sale and its bag change commit together or not at all.
- If a push committed but the answer was lost, the next sync finds the same content on the server and links it: no duplicate, no conflict.
- Conflict outcome: what the server committed wins. The local loser (edit, or a delete) is saved in the local table `sync_conflicts` and counted (`SyncEngine.unseenConflicts`). First sync with different content on both sides: server wins, local copy saved.
- Sale safety: a local sale not yet uploaded on a bag whose local change lost to the server is rolled back and saved in `sync_conflicts` (kind `sale-rolled-back`), so holdings are not double counted. Equal bag content on the server is not accepted as "our own upload whose reply was lost" while an unuploaded local sale on that bag exists (the sale is not on the server); two devices each selling the same amount offline otherwise end with the same remaining weight by coincidence and both sales would count against a bag reduced once. Found by the bags/sales sequence test, fixed in the engine.
- Sales and zakat records are snapshots: inserted once, never updated. A differing remote copy is recorded as a conflict, not applied.
- Pulled rows are written by UPSERT (not REPLACE), so alert events are not cascade-deleted. A remote id that matches a local row of another owner is not written and is reported.
- Guest ("local") is refused. Triggers: app start (signed in), resume, after sign-in, manual button. No debounced background sync yet.
- Migrations: 0003 (rev, tombstones, sync_pull, sync_push) and 0004 (sequence grant, found by the live test) are applied to the dev project.

## What the live test covered
Two devices converge; a concurrent edit on the same bag resolves to the server version with the loser stored; a sale plus bag update upload in one batch; a delete reaches the other device as a tombstone; a brand new device does not bring a deleted row back; a second user sees no rows or tombstones of the first and cannot change them. The test data and both test users were removed afterwards (verified: 0 rows, 0 tombstones, 0 test users).

## Known gaps
- Not run on a device or with the real app UI on a phone.
- No UI yet to review or resolve rows in `sync_conflicts`; only the count exists. Nothing is lost, but the user cannot yet act on it.
- Pull/push send everything (no incremental pagination). Fine for personal-size data; the response of `sync_pull` has no size cap, so a very large account would need paging.
- Deleting an account's data on the server with the account removes its tombstones too.
- Guest data is not uploaded or merged on sign-in.
- alert_events and valuation_snapshots are not synced.
- Signing out keeps that account's rows on the device, hidden until sign-in.
- Password reset: see docs/SUPABASE.md.

## اختبارات التسلسل العشوائي (بذرة ثابتة)
`test/sync_sequence_property_test.dart`: 60 بذرة، كل منها 50 خطوة لجهازين (كتابة، حذف، تعديل/حذف من الخادم، انقطاع دفع، ضياع رد بعد التثبيت، لقطة تُخفي صفًّا) ثم إزالة الأعطال والمزامنة حتى الاستقرار.
الثوابت: تطابق الأجهزة والخادم، لا قيمة لم تُكتب قط، المزامنة التالية لا تفعل شيئًا، والغياب ليس حذفًا أثناء الإخفاء.
فُحصت فعاليته بطفرة مقصودة (جعل الغياب حذفًا محليًّا) فسقط 12 من 60؛ ثم أُعيد المحرك كما كان. يغطي الجداول goals فقط. اختبار تسلسلات ثانٍ للأكياس والمبيعات (test/sync_bags_sales_property_test.dart، 60 بذرة في المجموعة؛ جُرّبت 400 بذرة ومرّت) يفحص ثابتًا صارمًا: وزن الكيس على الخادم = وزنه الأول − مجموع مبيعاته، ولا بيع بلا كيسه، وتطابق الجهازين مع الخادم. كشف أول تشغيل له 13 من 60 فشلًا، سببها الحقيقي تطابق الأوزان صدفة (إصلاح في المحرك + اختبار موجَّه يسقط بدون الإصلاح). قيوده: الأجهزة لا تعدّل وزنًا إلا بالبيع، ولا حذف أكياس، ولا صفوف أخرى (تنبيهات/زكاة) في هذا الاختبار.
