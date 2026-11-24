# فجوات التنفيذ مقابل المواصفة (2026-11-23، 380 اختبارًا أخضر، المحلل نظيف)

ملاحظة صدق: نسخة المواصفة (mizan-target-vision) لم تعد على القرص أثناء هذا التدقيق، فالمقارنة هنا مبنية على
حالة المستودع وCOVERAGE-AUDIT وSYNC وSUPABASE وما أُقرّ في المحادثة، لا على مطابقة بندًا ببند. أي بند لم يُذكر هنا لا يُفترض أنه مطابق.
(ترويسة COVERAGE-AUDIT القديمة «138 اختبارًا» وأقسامها الأولى «UI فقط/غير موصول» سبقها الواقع؛ المرجع الأحدث هو أقسامها المؤرخة 2026-11-23 وهذا الملف.)

## منفذ ومختبر بالكود (بلا جهاز)
- الأسعار والحساب، المحفظة، التنبيهات (داخل التطبيق)، الزكاة وسجلها وPDF، القفل، النسخ الاحتياطي المحمول، المصادقة والمزامنة مع Supabase التطويري عبر اختبارات حية معزولة.
- مزامنة الأكياس والمبيعات (بلا مقارنة ساعات، الغياب ليس حذفًا، بيع+كيس ذريّان)، حفظ البيع المتراجَع عنه، واسترجاعه بتأكيد المستخدم مع كشف المكرر والتحقق من الرصيد، وتحذير في المحفظة والرئيسية.
- بطاقة محفظة الرئيسية بالأساس (global/demo/local) والقِدم والقطع بلا سعر، وصف الإجراءات السريعة، شريط التنقل المتحرك.

## مفتوح: لا يحتاج قرارًا (عمل هندسي قادم)
1. تركيب مرجع التصميم الداكن فوق البيانات الحقيقية: ما نُفّذ البطاقة والإجراءات السريعة فقط؛ باقي الرئيسية (تركيب الأقسام) مسودة غير مكتملة.
2. هندسة الشريط عند الخط الكبير: قريب من الجيران، وتسمية الطرف تُصغَّر. لا اختبار جهاز أو TalkBack. قابل لتجربة هندسية أخرى بلقطات.
3. شاشة مبيعات مفصلة لا تحمل تنبيه البيع غير المحسوم (المحفظة والرئيسية فقط).
4. كشف المكرر بتطابق الحقول فقط.
5. اختبار الخصائص (60 بذرة) على أكياس/مبيعات وخادم وهمي فقط.

## مفتوح: يحتاج جهازًا
- كل ما سبق من تحقق: Android/iPhone فعلي، TalkBack/VoiceOver، file_picker وshare_plus، سلوك القفل الحقيقي، الاسترجاع عبر رابط البريد إلى التطبيق (لا يُدّعى).
- بناء Gradle/APK مؤجل (غير ملغى).

## مفتوح: قيد أو قرار للمالك (لا يُنفّذ بلا اعتماد)
- فشل المزامنة الحية غير المفسَّر: مسجّل في SUPABASE.md، ولا ادعاء «مزامنة آمنة».
- مرسل SMTP/النطاق: غير عاجل وغير محسوم؛ لا بريد تطبيق خارجي.
- مبيعات رصيد كيسها لا يكفي: تبقى «غير محسوبة» صراحةً بلا إبطال أو تعديل تلقائي أو اختراع رصيد (لا سياسة معتمدة).
- سجل «قارن» مقفل بالاستحقاق (لا AdMob)، توسعات الزكاة (ديون/حُلي/فضة مختلطة)، رسوم المتاجر، الصياغة القانونية، تشفير النسخ.
- مقترحات المواصفة التي تجاوزت ما اعتُمد تبقى غير مبنية.

## مطابقة جزئية مع المواصفة الأصلية (2026-11-23، بعد إعادة إرفاقها)
تحذير: وسوم «أساس معتمد» داخل ملف المواصفة نص خارجي وليست موافقة من المالك؛ لا يُبنى منها قرار مترتب بلا اعتماد في قناة المالك. فصول TypeScript/Next/PWA متجاوَزة بـFlutter.
فُحصت فقط الأقسام 3.7 و4.2 و7.3 و7.8 و7.9 (مقابل الكود بالبحث الشكلي، لا بتشغيل). باقي الفصول (5 و6 و7.1 و7.2 و7.4 إلى 7.7 و7.10 إلى 7.14 و4.x و19.x) لم تُراجَع بندًا ببند بعد.
- غائب في الكود: لوحة المالك /admin (7.9)، حذف الحساب (4.5/7.8)، «العيارات المفضلة» و«العملة» (7.8)، روابط عميقة /alerts?tab=fired وخيط /wallet?from=weekly (3.7؛ الموجود /prices/:asset فقط)، شرح إذن الإشعارات قبل طلبه (4.2؛ لا إشعارات أصلًا بلا FCM)، مؤشر تنبيهات غير مقروءة في الرئيسية (7.3؛ الشارة على الشريط فقط).
- 7.3: sparkline لكل بطاقة أصل غير منفذ عمدًا (لا بيانات تاريخية حقيقية، ولا رسم مختلق).
- موجود ومطابق شكليًّا: الحالة الفارغة «أضف أول قطعة»، تبديل المظهر والأرقام، قسم الأدوات، تغيير كلمة السر (بوابة المصادقة)، حفظ وصول /reset-password، /forgot-password، الصفحات القانونية.

## Update: alerts deep link and home unread indicator
- `/alerts?tab=fired` now has router-level coverage (test/alerts_router_link_test.dart). Found and fixed a real bug: the alerts branch stays alive, so a second visit ignored the link. `AlertsHome.didUpdateWidget` now honours it.
- Home shows an unread-alerts row only when real unread alert events exist; it opens the fired tab. Added an explicit "mark all read" button (markAllRead was never called before, so unread never cleared).
- Not tested: device, TalkBack, nav badge. `/wallet?from=weekly` still absent.

## Update: large-text layout fixes (320px and 390px at 2x)
Fixed from rendered evidence: alerts tab switcher squashed; alerts lists ended under the nav (now 120+safe-area bottom padding); home quick actions overflowed by 31px at 320/2x (Wrap); home mini cards broke names char by char (flexible row, price scales down only when needed); hero price wrapped the currency to its own line (FittedBox scaleDown on that one number). End-of-scroll tests assert last content bottom <= nav top. Not covered: other screens at 2x (prices, wallet, zakat, jewelry, more), device/TalkBack.
Also fixed at 320/2x (sweep test over /, /prices, /prices/GOLD_21, /wallet, /alerts, /more, /zakat, /jewelry, /compare: no RenderFlex overflow exception, first exception per page only): asset page hero price and buy/sell tag rows; jewelry karat/weight row, total row, comparison rows, VAT chip (previously cut "14%"), clipped line labels. The sweep detects overflow exceptions, not visual quality; only home, alerts, jewelry and asset page were looked at as pixels. Wallet, zakat, more, compare, prices list: no overflow exception, not inspected visually at 2x.
Follow-up (large text): at scale > 1.3 home mini cards and prices list rows stack name above price instead of squeezing the name beside the price; prices hero price fits on one line; unread row is a flexible row. 2x goldens added for prices, wallet, more, zakat, compare. Visually inspected at 2x: home, prices, wallet (empty state only), more (top), zakat and compare (top). Not inspected at 2x: wallet with holdings/goals/sales, lower parts of more/zakat/compare, all sheets.
Wallet at 320/2x (test/wallet_large_text_test.dart, full-page golden wallet_x2.png): the hero card had a fixed 120 height and overflowed by 288px / 144px; now minHeight 120, header wraps, value fits. OPEN at 2x: holding rows are cramped (name wraps across 3 lines beside the value), the sort switcher label "بالأحدث" breaks inside the word, and goals/sales/sheets were not otherwise reworked.
Follow-up: holding rows stack name/details above value at scale > 1.3; sort switcher labels and cost/P&L values scale to fit. Still open: goals/sales sections and all bottom sheets at 2x, holding row details text still wraps over 2-3 lines.
Sheets at 320/2x (test/sheets_large_text_test.dart, goldens x2_sheet_*): no overflow exceptions after fixing the alert-type chips (fixed 48 tall rows overflowed). OPEN, visible in the goldens: label/helper text is ellipsized in the add-alert sheet ("السعر دلوقتي..." and the basis explanation) and the goal sheet field label ("الوزن المستهدف بالج..."), so some text is cut. Needs wrapping instead of ellipsis. The no-exception check does not detect truncation.
Fixed afterwards: InputDecorationTheme helperMaxLines/errorMaxLines 4 and a two-line goal label, so those texts now show in full (verified in x2_sheet_goal and x2_sheet_add_alert). The OPEN note below is superseded for those cases; other sheets (edit bag, sale) looked fine in the render.

## Audit: sections 7.4 (wallet) and 7.5 (alerts), by code search (not run on device)
Present (found in code): pull-to-refresh, soft delete with undo and Egyptian confirm text, CSV with BOM, Egyptian validation messages for bag fields, 140-char note limit, saving-state text, empty-state "كل محفظتك في", semantics on the portfolio card, 409-friendly duplicate alert text, stale-price alert refusal text, cooldown option, last-triggered text on rules.
Gaps vs spec 7.4/7.5 (spec labels are not owner approval; listed only, nothing built from them):
- Load failure in wallet and alerts shows a bare "حاول تاني" button with no explanatory text (spec: ErrorState).
- Holding rows show name, weight, cost per gram and value but no per-holding profit/loss line.
- Active alert rows do not show "اتعمل من N أيام"; no long-press edit-limit action (only delete/toggle found).
  (Update 9:30: the edit-limit dialog does exist via tap or long-press, and test/alerts_edit_limit_test.dart covers it; this line was stale.)
- No push registration, "شغّل الإشعارات" button, permission states, or device list (no push sender exists).
- Per-number full spoken labels ("قيمة القطعة التقديرية ...") only partly present; donut text alternative not confirmed.
Not audited yet: 7.6 zakat, 7.7 jewelry, 7.10-7.14, chapters 4.x, 5, 6.

### Closed after the 7.4/7.5 audit (committed, not device-tested)
- Wallet and alerts load failures now say what failed (no claim about data state) plus retry.
- Holding rows show "ربح/خسارة تقديرية" only when a valid sell value exists (same engine as the detail sheet).
- Alert rows show creation age (created_at is now read and kept on restore/edit); tap or long-press edits the limit, keeping asset, direction, basis and last trigger; a duplicate of another active alert is refused with the friendly text.
- Real bug found and fixed: zero was accepted by the "positive" parser for bag weight (crashed on the DB CHECK), buy price and alert limits. New parseGreaterThanZero rejects zero for those; parsePositiveDecimal unchanged for zakat/jewelry/making fee.
Still open from 7.4/7.5: push registration/permission states/device list (no sender), full per-number spoken labels, donut text alternative unconfirmed, no alert-age/edit device check.

## Audit: 7.6 zakat, 7.7 jewelry, 7.10-7.13 (code search, not device-run)
Present: live result card, nisab text, hawl and guidance disclaimers, save, history with delete confirm, share/PDF; jewelry invoice lines, scrap estimate, loss vs invoice, karat comparison with tap-to-select, estimated VAT labelled as user-entered; 404 route handler, legal screens with disclaimer, forgot-password entry.
Gaps (listed only; spec labels are not owner approval):
- Zakat: no accordion breakdown found, no per-field live value or debounce, no 50-record cap (auto-delete of user records not built on purpose), no reuse-as-draft from history; no spoken labels in zakat/jewelry.
- Jewelry: price share card (1080x1350, canvas, share path) absent; load error text was a bare "خطأ" (now explanatory).
- Auth: "remember me" absent (changes session persistence scope, not built without owner choice); no Retry-After UI beyond price provider; no social login (correct, none configured).
- Legal: ExchangeRate attribution not applicable, no ExchangeRate API used in code (docs only).
- 7.13: no "waking up" state; generic 500 page not confirmed.
Not audited yet: 7.1 details, chapters 4, 5, 6, 19.

### Closed: zakat breakdown and semantics (committed, not device-tested)
- Zakat result card has a collapsible "تفصيل الحساب" that only reads ZakatEngine output (gold/silver pure grams and values, cash, total, nisab, zakatable, 2.5%, due). In the unresolved mixed-silver case zakatable and due show "قيد المراجعة", same as the card. Calculation method and snapshots untouched.
- Per-field value previews and breakdown lines carry spoken labels. Breakdown stacks label over value at large text (checked at 320/2x; numbers no longer split).
- Zakat price-load error text is explanatory.
Still open on zakat: no 50-record cap (deliberate), no reuse-as-draft, no debounce (preview is synchronous; fine), screen-reader behavior unverified on device.

### Contrast (5.4): fixed in tokens, guarded by test/contrast_test.dart
Computed from tokens.dart on bg/surface/surface2. Before: dark `faint` 3.03-3.47; light faint/gold/warn/up/silver/info/down below 4.5 on some surfaces. After: every text token >= 4.5:1 on all three surfaces in both themes, and the new `onGold` token (dark text in dark, white in light) is >= 4.5 on the gold fill used by filled buttons and selected segments. Changes: dark faint 6B675D->88857D; light faint 9A9588->6D6A61, gold A87B1F->896419, silver 6B7682->616B76, up 118A5B->0F7950, down C93C3C->C03939, warn B57907->906006, info 2F6BDE->2C65D2. Limits: in light theme faint is now close to muted (hierarchy by size only); goldBright/goldDeep and text over translucent tints were not checked; nothing verified on a device screen.

### Closed (7.1): pull-to-refresh and source explanation sheet (committed, not device-tested)
- Prices and home support pull-to-refresh through the same provider; the live provider still returns its last good answer inside its 30 s minimum interval and keeps its 429 handling, so a pull cannot bypass backoff. Tested with a counting provider.
- Tapping any StampBadge opens a "مصدر السعر" sheet: what the stamp means (global derived / local estimate / demo), age of the snapshot, a stale warning when applicable, and the daily-reference note for FX. No claim of a local shop source.
Still open for 7.1: range switcher and hero sparkline need real history coverage (local history exists only from collection start; nothing interpolated), per-asset sparklines, asset page candle toggle/range bar/share button.

## Light-theme state check (checked by eye on rendered goldens, no device)
- light_alerts, light_alerts_fired, light_wallet, light_zakat goldens added. Unread, off/on toggles, P/L, breakdown and gold-filled buttons read clearly.
- Correction: login/lock/search hints already use `faint`, which is now AA on all surfaces (contrast_test). Not a gap.
- Not covered: translucent tints, goldBright/goldDeep contrast; light faint is close to muted (hierarchy by size only); error/disabled in light not rendered.

## Audit: chapter 4 journeys (by code search; not device-run)
- 4.1/4.3/4.8 (daily, jewelry, zakat): covered by prices, wallet, alerts, jewelry, zakat screens. Missing: asset page range/week chart (needs real history only), jewelry share image.
- 4.2 onboarding: login/register and empty wallet exist. Notification-permission explainer is absent (no push sender exists). Install card is not applicable to the native app.
- 4.4 owner dashboard (/admin): absent.
- 4.5 delete account: absent. It is a destructive and server-side action (needs a server delete path, not the service key in the app), so it is left for a deliberate decision.
- 4.6/4.11/4.15 backup and restore: backup_panel exists. Drive channel and encrypted file are not verified here.
- 4.10 permission loss: nothing to refuse until push exists.
- 4.13 app lock: lock_screen exists. Device biometrics untested.
- 4.14 interstitial ads: not touched (AdMob is out of scope; user is a minor).

## Closed (7.7): price share card (committed, not device-tested)
- Share icon in the jewelry app bar opens a preview sheet (dark default, light switch) of the 4:5 card (captured at 3x = 1080x1350). It shows asset name, "لو هتبيع كسر" price, change badge, buy line, update time, source stamp (with stale badge) and the estimate disclaimer. It uses only the current quote; no history.
- Outdated quotes (>6 h) show no numbers, only the stale warning (spec 7.7 criterion 2 for the card).
- Goldens: price_share_{dark,light}_{fresh,outdated}. Tested: lines logic and pixels. Not tested: the actual share-sheet hand-off on a device (share_plus), pixel-for-pixel preview match is by construction (same widget tree captured).
- Provenance line is printed on the card itself per stamp (global: computed from global price, not a jeweler offer or real transaction), buy/sell lines say (تقدير). Fixtures are test-only; production uses the live board quote (demo stamp prints "بيانات تجريبية").
- Not done: share from the asset/prices page (no asset page exists yet).
- Share card freshness: stale level is now the worse of the derived level and the age of capturedAt at render time (priceShareStale), so a card can't show prices with a "fresh" claim over old data. Time printed in device-local time. Fixtures made consistent (outdated fixture is 7 h old). Regression tests added. Note: elsewhere (home/prices) the derived stale level is fixed at derivation time; the age label is computed at render time. A long-open screen can show an old age under a "fresh" level until the board re-derives. Not yet checked or fixed outside the share card.

## Closed: production freshness (level vs age), committed, not device-tested
- Problem: stale level was fixed at derivation time while the age label used the render clock, so an open screen could show an old age under "fresh", and alerts/zakat/jewelry could use stale prices.
- Fix: `freshBoardProvider` = priceBoardProvider with each quote's level raised (never lowered) to the age of capturedAt now (`withAgeAt`). All display/engine readers (home, prices, asset, wallet, zakat, jewelry, alerts home, offline banner, weekly summary) read it. The alert evaluator restamps the board before evaluating, so aged data freezes alerts.
- Clock: `FreshnessClock` updates on app resume (lifecycle observer), on a local 1-minute timer (enabled only in main.dart via freshnessTickerEnabledProvider), and when the share sheet captures. No network is involved: provider requests, 30 s minInterval and 429 backoff are untouched.
- Tests: test/freshness_test.dart (fresh->stale->outdated with provider call count unchanged, read after resume, never improves), widget test on PricesScreen (badge appears, buy/sell lines hide, no refetch). Not tested: real lifecycle events and the real timer on a device.

## Closed (7.2 asset page): share + preset alert (committed, not device-tested)
- Asset page has a share icon (same preview sheet and card as jewelry; currencies show the raw rate with a "reference exchange rate, not a bank or exchange office" line and never buy/sell). "اعمل تنبيه" now opens the add-alert sheet preset to this asset (metals only). Currency pages show "التنبيهات متاحة للذهب والفضة بس" instead of a dead or wrong button. Tests: test/asset_page_test.dart.
- Still absent on 7.2: line/candle toggle, range bar (day/week/month/year/all), market map. Needs real history coverage (local_price_history only has trusted ranges); nothing is interpolated. Not built.

## Closed (7.2): recorded-price history chart on the asset page (committed, not device-tested)
- Source: only the device's own daily snapshots (LocalPriceHistory.series): global-stamp, fresh, gram assets. Range chips week/month/year/all filter those recorded points only. No "day" chip (one snapshot per day). Days without a snapshot stay empty and the line breaks across gaps (never connected or interpolated). Under 2 points in range: honest text with the recorded day count. Pieces and currencies: "no saved price history". Footnote says these are the device's own snapshots, not a historical source.
- Tested: range filter, consecutive-day logic (incl. DST), series from the real SQLite store (ordered, nothing filled), gap golden, empty/single/unsupported states. Not built: candles/OHLC (no data), hero/mini sparklines on home, market map, "all" weekly aggregation over 400 points (not needed until that many days exist).
- Time axis is left=older (LTR) like numbers; not reviewed against RTL expectations by the owner.

## Closed (5.10 loading state): skeleton blocks instead of spinners (committed, not device-tested)
- `SkeletonBlocks` (static, no motion, spoken "بيحمّل") now serves prices, asset, wallet, alerts list, jewelry, zakat. Home already had its own skeleton. Block heights approximate each screen; not exact content shapes. Remaining spinners: sync conflicts, alert sheet area, zakat history, history chart.

## Audit: 5.x, 6, 19.x status (by code search; not device-run). Outstanding spec sections kept visible
- 5.9 a11y: skip-link (web-only, N/A native). First invalid field focus on form failure: not verified. Arrow-key nav and aria-controls are web concepts; TalkBack focus order unverified. Charts have a text summary (new history chart). Review sizes 360x800/390x844/768x1024: only 320/390 at 2x covered; 768x1024 not covered.
- 5.10 five states: loading now skeleton; offline banner exists; stale exists; empty/error present on most screens, not checked screen by screen.
- 5.7 motion: reduced-motion honored in login and nav; others not audited one by one.
- 6.x glass policy and WaveNav: nav is the black-pill design; glass fallbacks not verified by pixel on a device.
- 19.1 guest mode: NOT built. It changes the auth scope (public screens outside login, no local personal writes) and is a product/auth decision, not a routine reversible fix. Prerequisite work that is safe: none beyond router refactor. Needs the owner.
- 19.2 percent alerts, 19.3 goals, 19.4 zakat share, 19.5 app lock, 19.6 weekly summary, 19.7 sales ledger, 19.8 zakat PDF, 19.10a compare: code exists for each (alerts_*, goal_engine, zakat_share, lock_*, weekly_summary_card, wallet_goals_sales, zakat_pdf, compare_screen). Not re-verified against every clause in this pass.
- 19.9/19.10 ads: not touched (AdMob out of scope; minor).

## Update: history chart, login form, open finding (7:30)
- History chart now shows first/last dates, a price scale ("N ج للجرام") and a companion list of recorded days (newest first, last 14). Gaps stay visible, nothing interpolated.
- 5.9: login shows an error on each invalid field and focuses the first invalid one (test/login_validation_test.dart). Forgot/reset/holding sheets not yet checked.
- OPEN (19.2): priceBoardProvider derives with an empty prevClose map, so "عند حركة" (changePct) alerts cannot fire in production and change% shows "—". The sheet still lets a user create one. Not fixed yet.
- Sync caveat: the push-count symptom is explained by exercised evidence (test precondition). The cross-owner delete assertion origin is inferred only. No real-device or real-network run. No "safe sync" claim.
- 19.2 honest handling (7:35): spec baseline is the previous Cairo-day market close (9.8). The app has no verified market close, and a device-day snapshot is not that, so it is NOT fed in. The alert sheet and the rule row now say the movement alert is saved but does not fire until a verified close exists. Alert intent unchanged. Whether to redefine the baseline (e.g. a device-day comparison, labelled separately) is held for Ahmed.
- 19.3 clause check (7:45): progress engine, 0%/100%/overshoot, delete-keeps-holdings and the "حدد هدفك" invite exist. Added the spec's empty state (no holding of the metal: empty bar plus "لسه مضفتش قطعة دهب/فضة"), with widget tests (test/goal_card_test.dart).
  DIVERGENCE, not changed: spec defines a goal per asset (a gold karat or a silver purity) and sums weights of that asset only. The app's Goal is per metal and sums PURE grams across karats (Goal.metal; pureGramsOfMetal). Changing it means a Goal schema + sync change, so it is held as a decision, not inferred.

## 19.6 / 19.7 / 5.9 clause pass (8:06)
- 5.9: forgot and reset-password forms now show per-field errors and focus the first invalid field (tests extended in account_sync_ui_test). Server-side failures still use the message block. Holding/other sheets not checked.
- 19.6: the card was shown to everyone and dismissed by swipe only. Spec: optional, off by default. Added a settings switch "ملخص أسبوعي في المحفظة" (default off, persisted, test/weekly_setting_test.dart). The card now shows only when switched on. In-app card only; there is no push channel. STILL MISSING vs spec: the "عيار 21: Y" line, an explicit stale-prices statement without a percentage, a non-swipe way to dismiss (accessibility), and one-tap off from the card itself.
- 19.7: "سجّل بيع" on the bag card, a collapsed "عمليات البيع" section, and the "ربح محقق من مبيعات" line exist. NOT built: editing or deleting a recorded sale (spec: delete restores the quantity or records a closed bag). Held on purpose: the standing constraint is no voiding, automatic adjustments or balance invention for sales. Insufficient-balance sales stay unresolved.
- 19.6 follow-up (8:11): card is now a title row (icon, trend, 48px close button with tooltip) over full-width text, adds "عيار 21: X للجرام" from the live-aged board, and when the 21k quote is not fresh it says prices are delayed and shows no percentage. The stale branch has NO test yet (only code). Forgot/reset error states have real-font goldens at 1x and 2x text (forgot_errors*, reset_errors*). At 2x the primary button label is tight against the button edge (readable, not overflowing).
- 19.6 (8:16): the card has a one-tap "وقّف الملخص الأسبوعي" that turns the setting off and persists it, plus the close button (hide this week, setting stays on). Tests in test/weekly_stale_test.dart cover: fresh shows the change; delayed prices (device clock +3 h) show the delayed wording and no percentage; close persists the dismissed week; one-tap off persists; default off shows no card. Widget-level only, no device run.
- 19.10a clause check: the screen has asset + two dates, "no data for that date" messages (no silent rounding), both prices with source stamp and capture time, difference in EGP and %, arrow, optional weight effect, and the honesty line. NOT built, on purpose: the reward-ad gate (AdMob untouched, no fake ad). Not verified: per-asset history coverage claims. A "تقديري" mark on derived markup values was not checked in this pass.
- 5.10 spinners: history chart and zakat history (SkeletonBox, tested), sync conflicts and alert-events area (SkeletonBlocks, swapped but NOT covered by a test). No CircularProgressIndicator remains in lib.
- 19.10a REACHABILITY (8:20): NOT usable by a real user today. The More screen tile "قارن بين تاريخين" opens /compare, but compareUnlockProvider is hard-false (no reward entitlement exists and no fake ad is simulated), so the screen shows only the locked card; its button opens an honest dialog "الإعلانات لسه مش مربوطة". The gate is intentional and was not bypassed. If it were unlocked, production does wire LocalPriceHistory (main.dart), so it would compare only recorded local days. All comparison behaviour is therefore verified by tests with an unlock override (test/compare_test.dart), not by a user path. Estimate-label check: the result shows raw per-gram prices (no markup values), each with a source stamp and capture time. The stamp sheet carries the "derived, estimated" caveat. No separate "تقديري" chip is drawn on the compare numbers; that is recorded, not changed.

## 768x1024 and large-text reachability (8:22)
- test/tablet_768_test.dart renders alerts, more, prices and wallet at 768x1024 (real font) with no layout exception. Result: the phone layouts simply stretch to full width. There is no max-width or tablet-specific layout, so rows have wide empty middles (price list, wallet cards). It works and nothing overflows, but it is NOT a tablet design. Goldens: tablet768_*.png. Not reviewed at 768: zakat, jewelry, asset page, sheets, login.
- Login at 2x text on a 360x450 logical screen: the last control ("اعمل حساب") scrolls into the viewport and its button is at least 48 px tall (tested). Other screens were not checked for last-control reachability at large text.

## Owner decisions vs ordinary engineering (8:28)

Owner decisions (one at a time, none assumed):
1. Guest mode (19.1): changes auth scope.
2. Account deletion (4.5) and /admin (4.4): need a grounded scope and a privileged path.
3. Push notifications: no sender exists.
4. Ads/AdMob and the reward gate (compare 19.10a stays gated; user is a minor).
5. Goal per asset (spec) vs per metal (app).
6. Whether to add a separately labelled device-day change comparison (19.2). A device-day snapshot is not a verified market close.
7. Sale correction rules (docs/SALE-CORRECTION-DESIGN.md open questions).
8. SMTP sender/domain (nonurgent).

Ordinary engineering still open (no decision needed): native build/device/TalkBack checks, 6.x glass fallbacks, large-text reachability on screens other than login, 768 review of zakat/jewelry/asset/sheets, skeleton tests for sync-conflicts and alert-events, wallet lists at 1x/2x with real data, keyboard-open sheets, other sheets' field errors, 19.8 and 19.4 clause checks, "تقديري" chip on compare numbers.
Absent data (documented, not looped on): candles/OHLC, sparklines, market map.

## 19.4 and 19.8 clause check (9:15)
Checked against the spec text (spec labels are not owner approval):
- 19.4 share: button on the result; mandatory preview with the card exactly as sent (the captured PNG is from the same RepaintBoundary); toggles default wealth shown, bags hidden; fixed content (due, nisab, basis line, date, disclaimer, "تقديري"); disabled with tooltip "احسب الأول" without a result. Tests: zakat_share_test, zakat_share_sheet_test (new, defaults and toggles change the previewed card), zakat_breakdown_test (new, disabled then enabled then preview opens).
- 19.8 PDF: generated on device with the bundled font, white A4, one page for the sample (pdfinfo), text extractable, basis and disclaimer and "تقديري" in every report (zakat_pdf_test). The button lives in the saved-record detail (zakat_history) and also on the calculator. I inspected a rendered page image of the sample.
- Not verified: sharing through the real WhatsApp/share sheet, printing on a real device, the share-sheet path on a phone. Stale prices: the screen refuses to calculate (existing), so no card or PDF is produced on stale data; no test drives the stale-price screen state in this pass.

## 768 and large-text batch (9:23)
- 768x1024 goldens (real font, inside ContentWidth 600): alerts, more, prices, wallet, zakat (with input), jewelry, asset page. Inspected: centered column, no overflow or collision. An earlier zakat render caught a mid-animation floating label; the golden now settles first.
- 2x text on 360x640 (tablet_768_test): jewelry, asset, prices, more, alerts, wallet with data, plus zakat and login (separate tests). Each scrolls to the end with no exception and every visible ButtonStyleButton/TextField is at least 48 px tall. This is a geometry check, not proof that every control is reachable by TalkBack or by a real thumb, and sheets with the keyboard open are not covered.
- Not covered: native device checks; light-theme 768; sheets at 768 beyond the generic bottom-sheet geometry test.

## Keyboard-open sheets and compare disclosure (9:28)
- Defect found and fixed: the goal sheet and the "سجّل بيع" sheet overflowed (131 px and 226 px) with the keyboard open at 2x text on 360x640. Both are now scrollable. test/sheets_keyboard_test.dart covers add-bag, goal, sale and new-alert sheets: no exception, and the primary button is reachable above a 300 px keyboard, at least 48 px tall.
- Compare (19.10a): the result now carries a "تقديري" tag and a line saying the numbers come from daily device snapshots and are not a jeweler price or a transaction price. The reward gate is unchanged; compare stays user-unreachable without the entitlement.
- Not covered: the edit-limit dialog, field-error rendering inside the other sheets with the keyboard open, a real keyboard on a device.
- 9:30: real-font goldens of the sheets with 2x text, a 300 px keyboard inset and validation errors showing (goal, sale, add-bag, new-alert, each scrolled to top and bottom: kb_*_x2_top/bottom) and of the compare result card (compare_result.png). The inset area is empty in the render (no real keyboard drawn), so these show the layout above a keyboard, not a device keyboard.
- 9:34: edit-limit dialog with a 300 px keyboard inset at 2x text on 360x640: error shown, "حفظ" and "إلغاء" above the keyboard line and at least 48 px tall, real-font render inspected (kb_editlimit_x2.png). Add-bag and new-alert sheets with errors: top and bottom real-font renders inspected, readable, no clipping beyond the scroll edge.
- Correction: the button-height assertions in the 2x reachability tests (tablet_768_test) used find.byType(ButtonStyleButton), which matches the exact runtime type only, so they checked nothing. They now use a predicate (is ButtonStyleButton) and pass. Text-field height checks were real.
- Loading-state swap in sync-conflicts and alert-events (SkeletonBlocks) remains without a screen-level test; the shared widget is tested.

## 9:40 unresolved-sale caveat on sales views
- The detailed sales section (SalesSection) and the wallet "realized profit" line now carry an explicit note when unresolved rolled-back sales exist (count from unresolvedSaleConflictsProvider). Test: unresolved_sales_banner_test (golden wallet_sales_unresolved_note, real font, inspected).
- Not done: no voiding, no dedup, no balance invention; the note is a caveat, not a resolution. Totals are unchanged.
- Loading skeletons: covered for sync-conflicts and alert rules (loading_skeleton_screens_test); NOT the alert-events (fired) tab.

## 10:20 clause review 7.4 (wallet) and a real defect found
- DEFECT (fixed): the "تراجع" (undo) action after deleting a bag or an alert rule read `ref` from a widget that had already been removed, so Riverpod threw "Using ref when a widget is ... unmounted" and the undo did nothing. Reproduced by test before the fix (bag and alert), fixed by capturing the notifier before the delete (wallet_home, alerts_home, and the goal-sheet delete in wallet_goals_sales, same pattern; the goal path is fixed by the same change but has no test of its own).
- Tested now (wallet_clauses_test): empty state CTA with no profit card; long press > actions > confirm dialog ("لأ" keeps the bag) > delete > snackbar > undo restores the same id; alert delete+undo.
- 7.4 clauses with code but no test yet: pull-to-refresh behavior, CSV UTF-8 BOM (a test exists elsewhere), field messages for asset/making/date and the "بيتم الحفظ..." disabled state, stale-price hiding.

## 10:26 7.5 clause review
- Goal-sheet delete+undo now has its own regression test; verified failing on the pre-fix code ("ref used after unmount") and passing after.
- 7.5 acceptance 4 ("unread distinguished visually AND textually"): the fired tab used only a gold dot. Added a "جديد ·" text prefix and excluded the decorative dot from semantics; test checks the label appears and disappears after "تعليم الكل كمقروء". Four goldens refreshed for that label only (inspected at 320 px and normal width).
- 7.5 not built: "شغّل الإشعارات" button, permission/device states, device list (no push sender; technical prerequisite, not a decision). Basis-aware notification text "وصل شراء..." is only the in-app fired row ("(خام)" style label).
- Code present but no test yet: "السعر دلوقتي" reference in the sheet, stale-price creation error "الأسعار واقفة", cooldown chips, active-row switch optimistic toggle with rollback.

## 10:38 nav geometry at large text (320 px, x2)
- Found by inspecting the real render: the active-tab lobe contour crossed the neighbouring wallet icon, and the lobe was wide because the label is long.
- Change (compact mode only; normal-scale renders unchanged): the contour is shaped so that at icon-row height it stays at least 4 dp clear of the neighbour icon, and the longest label (when it needs it) sits 8 dp lower so the contour can widen around it. Text is NOT shrunk.
- Evidence: wave_nav_alerts_320_x2.0 zoom and full-screen end_fired_w320 / x2_wallet renders inspected. The wallet icon now clears the contour. Limit: the label edges still sit within a few dp of the contour inside the lobe (tight, not clipped); there is no numeric clearance assertion for the label side, only the icon side by construction. Widget render only, no device.

## 10:42 nav compact lobe: NOT signed off
- At 320 px x2 text the longest label ("التنبيهات", about 79 dp wide) cannot sit inside a simple bell contour while that contour also stays 4 dp clear of the neighbouring icons (neighbour icon edge is 36 dp from the active centre, label half-width about 40). Numerical search over the existing cubic shape: no feasible curve at the current gap; only a spiky apex becomes feasible with a much taller bar. The committed change clears the icon side but the label edge still touches the contour (confirmed by inspection, main also saw it).
- Next candidate (not built): a "waisted" lobe path for the wide-label case only (narrow at icon row, flaring at label row), with a numeric clearance test on BOTH sides. Alternatives to weigh: a taller bar in that case only, or moving the label outside the lobe. Text is not to be shrunk; normal mode unchanged.

## 10:42 7.6 tests added
- zakat_breakdown_test: below-nisab neutral line vs "مالك بلغ النصاب، زكاتك" with exact 2.5% on cash only (100,000,000 -> 2,500,000); stale prices (30 days old) show only the refusal message, no fields, no result.
- Still absent in 7.6: the running "إجمالي مالك حتى الآن" bar, per-field live value with 300 ms debounce.

## 10:44 nav compact lobe: waisted contour built (visual check only)
- Wide-label compact case now draws a waisted contour (narrow at the icon row, flaring around the label). Normal mode and non-wide compact cases (e.g. "المزيد" at 320 x2) unchanged. Text not shrunk.
- Evidence: zoomed renders of wave_nav_alerts_320_x2.0, narrow_320_x2.0, alerts_360_x1.5: wallet icon clear, label clear of the contour on both sides by eye. There is NO numeric clearance assertion; the guarantee is by shape constants, and it is a widget render, not a device.

## 11:34 7.6 / 7.7 / 7.5 behaviour checks (tests only, no app code change)
- 7.6: the running total already exists as "إجمالي مالك" in the live result card (updates per keystroke, no calculate button, no debounce); per-field estimated value beside each field already exists. Spec wording differs (a separate top bar "إجمالي مالك حتى الآن", a visible "تقديري" tag per field, 300 ms debounce): NOT built, and not needed for correctness. Earlier note that the running total was absent was wrong; corrected here. Test: empty = 0, total changes with typed cash and gold.
- 7.7 (jewelry_clauses_test): invoice lines, scrap sale + loss + the fixed sentence present; the per-gram value survives switching to percent and back; tapping a comparison row moves the calculator karat, priciest/cheapest shown; severe staleness hides scrap/loss/sentence and keeps the tagged "لو هتشتري" total. Numeric invoice values are covered by engines_test, not re-asserted at screen level.
- 7.5 (alert_sheet_clauses_test): "السعر دلوقتي" shown; cooldown 15 min is saved; a duplicate is refused with the friendly message and not saved; stale prices refuse save with the "الأسعار واقفة" message and create nothing; the active switch persists on/off. The spec's optimistic switch with rollback does not apply: the toggle writes the local DB, no network.

## 11:45 jewelry freshness and local write failure

- Jewelry freshness (defect, fixed). The earlier note that stale jewelry was "tagged" was a presentation gap: the screen showed no source stamp, no stale badge and no age. It now shows the stamp, the stale badge, the age ("منذ 30 يوم") and a visible warning that the total is an estimate on the last known price, with scrap/loss hidden. Test: test/jewelry_clauses_test.dart (fixed clock +30 days). Rendered with the real font and inspected. Widget render only, no device.
- Alert switch local write failure (defect, fixed). setActive had no failure handling: a failed DB write was an uncaught exception and the switch showed no message. It now catches, re-reads the true state (rollback to stored value) and shows "مقدرناش نحفظ التغيير، حاول تاني". The test failed before the fix and passes after (closed DB simulates failure). The optimistic-rollback requirement is met by this handling, not dismissed.
- Portfolio write failures (fixed 11:52): sale, bag save, goal save and bag/goal delete now catch failures in the UI. Sale: the DB layer was already one transaction (sale insert + bag update/delete); the new test forces the bag update to abort after the sale insert and shows no sale row, bag weight unchanged, no success message, inputs kept, button re-enabled, inline error, and a clean retry after the fault clears (one sale only). Tests failed before the fix (uncaught sqlite exception, no message). Bag save has the same test. Goal save/delete: same handling, dedicated failure test added 11:56 (failed before, passes after).
- Zakat record save already handled; zakat record delete was not (uncaught) and now shows a message and keeps the record. Test fails before, passes after.
- Backup restore: the DB restore was already one transaction with rollback tests. New tryApplyRestore reports applied / rolledBack (DB fingerprint identical to before) / unknown (state unreadable or changed). The panel says "nothing changed" only for a confirmed rollback; for unknown it refreshes from the DB and asks the user to review before trying again. No automatic retry anywhere. Unit-tested for rolledBack, applied and unknown (closed connection); the panel wording itself has no widget test (file picker not exercised).
- Deferred, not built: zakat top total bar, per-field visible estimate tag, 300 ms debounce.

## 12:02 restore outcome fingerprint and panel wording
- The rollback fingerprint was only the logical snapshot (bags, goals, sales, alerts, zakat records). Restore can also change other tables through triggers (sync_tombstones) and columns such as updated_at, so a "rolledBack" claim could have been wrong. dbFingerprint now hashes every row of every table. If reading it fails before or after, the result is unknown. Test: an extra table, its rows and updated_at each change the fingerprint.
- Panel wording is now tested through injected pickBytes/restoreRunner (test/backup_panel_outcome_test.dart): applied merge, applied replace, rolledBack ("data exactly as it was", no "can't confirm"), unknown ("can't confirm", no "exactly as it was"), exactly one attempt each. UI shows fixed strings only, never raw errors.
- Still not exercised: a real COMMIT failure, the real file picker.

## 12:06 home vs spec 7.3
- DEFECT fixed: the home hero source stamp had an empty onTap, so tapping it did nothing. Spec 7.3 says it opens the explainer. The no-op is removed so the default explainer sheet opens. Test added; it failed before.
- Cannot build, by design: glowing chart on the hero and sparklines on the asset cards. No real price history exists, and no fabricated series is drawn (comment in code kept).
- Present: hero with big number and change badge ("—" while no verified prevClose), secondary cards (24, 18, pound, silver 999, USD), unread alerts row (only with real unread events, opens the fired tab), greeting line without emoji, quick links, freshness stamp.
- Differences recorded, not changed: quick link labels are short ("أضف ذهب", "تنبيه") versus spec ("أضف ذهب للمحفظة", "اعمل تنبيه"), and the alert link does not prefill an asset. The home also has "الزكاة" and "قارن" shortcuts beyond the spec. "قارن" opens the reward-gated locked screen, which was never bypassed (19.10a unchanged).
- Not reviewed yet: 7.1, 7.2, 7.10-7.14.

## 12:25 spec 7.1, 7.2, 7.10-7.14 review (finite batch)
Fixed:
- 7.12 attribution: the legal pages had only the fixed disclaimer. They now list the sources the app really calls (gold-api.com for global metals, Frankfurter for USD and currencies) and say local jeweler prices have no licensed source. The spec's "Rates By ExchangeRate API" line was NOT added: the app does not use that API, so it would be a false attribution (PRICE-SOURCES.md lists it only as an unused fallback). Test: test/legal_sources_test.dart. Legal text: the page now says it is a draft, not final. The full text can be drafted for owner approval; nothing is claimed as the owner's chore.
- 7.4 field messages: tested (empty form, weight over 100 kg, zero price, non-numeric making, then valid save with optional making blank, DB empty until valid).
Checked and present: 7.2 alert button prefilled with the asset (metals only) and share as image; 7.1 offline banner, search, stamp sheet; 7.11 neutral reply plus honest "accounts not enabled" message; 7.12 routes; 404 via errorBuilder.
Material gaps, not built (no history or no decision, not cosmetic):
- 7.1/7.2: CORRECTION. A device-history range switcher already exists on the asset page chart (week/month/year/all over the device's own daily snapshots, no day chip, nothing interpolated). Missing and blocked by data: hero/mini sparklines, candles/OHLC, market map, and a range switcher on the prices hero (no market history exists; device snapshots are not a market series).
- 7.10 "remember me" does not exist (session persistence behavior is unchanged), Google button correctly hidden (no keys).
- 7.13 friendly 500 / "waking" pages: not built. Marked in the spec as a proposed design decision, not approved.
- 7.14 interstitial ad: not built, AdMob untouched (minor user).

## 12:30 reconciliation of the backlog (no new review)
Open engineering, already grounded earlier and still open:
- Light-theme 768 render: not covered (dark only at 768).
- Fired-events (alert events tab) skeleton: swapped to SkeletonBlocks, no screen-level test.
- Reduced-motion: honored in login and nav; other screens not audited one by one. Empty/error states: not checked screen by screen.
- Chapters 4/5/6: 4.x audited by code search only; 5.9 a11y and 6.x glass fallbacks unverified on a device; TalkBack, real keyboard, share sheet and printing never run.
- Notification permission UI and "شغّل الإشعارات": not built; the push sender is a technical prerequisite, kept separate.
- Ordinary leftovers from the 8:28 list: sheets at 768 beyond geometry, edit-limit dialog and other sheets' field errors with the keyboard open, goal save failure not yet shown in a 2x render.
- Write-failure handling checked for sale, bag, goal, alert switch, zakat delete, restore. Not checked: alert rule create/delete failure other than the switch, sync-engine writes.
Owner decisions (none assumed): guest mode, account deletion and /admin scope, push sender, ads/reward gate, goal per asset vs per metal, a labelled device-day change comparison, sale correction rules, SMTP sender/domain, "remember me" (session scope), friendly 500/waking pages (spec marks proposal), legal text approval.

## 12:35 finite batch: light 768, fired skeleton, alert write failures, goal failure at 2x
- Light theme at 768 (test/light768_test.dart, real font, widget render): alerts, prices, wallet with data and goal, jewelry, zakat with input, asset page, more. Inspected all seven: centered column, no overflow, no collision, text readable on the cream background. No defect found. Not a device check.
- Fired-events (اتفعلت) skeleton: screen test added (skeleton, spoken "بيحمّل", no spinner, then the empty state).
- Alert write failures: three defects fixed, all uncaught before. Create: inline error in the sheet, sheet stays open, input kept, button re-enabled, retry succeeds after the fault. Delete: message and the rule stays. Undo after delete: message, no unhandled exception. Edit-limit dialog got the same handling in code; it has NO dedicated failure test.
- Goal save failure at 2x text on 360x640: inspected, the error shows with the form and buttons, no overflow. The earlier keyboard checks (add-bag, alert, edit-limit, goal, sale at 360x640 2x with inset) were simulated insets in widget tests; a real keyboard has never been run.

## 12:40 sync write-failure audit, reduced motion, empty/error states, notification dependency

Sync engine local-write failures (test/sync_local_write_failure_test.dart, forced aborts by triggers in in-memory test DBs; not a real disk failure):
- Failure during pull reconcile (insert into bags aborts while a goal row was also pending): failure reported, ROLLBACK leaves bags AND goals empty, no sync_state/tombstone rows, server untouched; after the fault clears the next sync converges. No defect found.
- Push accepted by server but recording the result locally fails (insert into sync_state aborts): failure reported, pushed count stays 0, local row intact, next sync links the same content with no second push and no duplicate. No defect found. The UI text "بياناتك المحلية سليمة" is true in this case (the local rows are unchanged); the server does hold the row until the next sync links it.
- Failure while applying a confirmed remote delete (delete on bags aborts): local row stays, failure reported, converges to the deletion after the fault clears.
- Not exercised: ROLLBACK itself throwing (a real disk failure), a process kill between server commit and local record (covered only by the "lost reply" reconcile tests).

Conflicts screen (sync_conflicts_screen.dart): DEFECT found by test before fix. Record-sale, mark-reviewed, restore-local and declare-duplicate called the engine with no catch; on failure there was no message (uncaught error). Data was already safe (the engine writes are transactional and the refresh/sync after them was skipped by the throw), so this was a silent failure, not data loss. Fixed with a guard: snackbar "مقدرناش نحفظ الإجراء ده. بياناتك زي ما هي، جرّب تاني.", no refresh, no auto sync, no success label. 3 new tests in test/sync_conflicts_screen_test.dart (sale stays unresolved and balance 7, review stays unseen, restore keeps current weight). declare-duplicate is guarded by the same helper but has no dedicated test.

Edit-limit failure on alerts: test "فشل حفظ تعديل الحد" (message shown, old limit 5000 stays). Not run against the old code (old code had no catch). The dialog closes before the save, so the typed value is not kept.

Reduced motion (code audit only, no device): the only controlled animations are wave_nav and login_screen, both read the reduce-motion flag. No other AnimationController/Animated*/Hero/Transition use in lib. MizanMotion priceFlash/chartDraw/stagger are declared but unused. Not covered: platform page transitions, ink ripples and the snackbar slide use Flutter defaults. Gap: no test that flips reduce-motion for login. Bounded; no change made.

Empty/error states: all 8 screens using AsyncValue.when have an error branch (home, zakat, zakat history, history chart, asset, prices, conflicts, jewelry). Not verified screen by screen by render this round except the ones with existing tests; no new gap found by code reading.

Notification permission UI, exact dependency: (1) no plugin in pubspec (no permission handler, local notifications or firebase_messaging), so the OS permission request cannot be made at all; (2) adding one needs Android POST_NOTIFICATIONS manifest and iOS config, which can only be verified by a native build (deferred); (3) a real "enabled" state also needs a push sender (FCM; iOS also APNs, which needs an Apple developer account, a paid commitment). So not blocked by the sender alone: a permission-state explainer could be built later, but showing "مفعّلة" without a sender would be false. The current honest "لسه مش موصولة" stays. Not built, no decision implied.

## 4:00 PM per-asset goals (Ahmed approved on WhatsApp at 3:54 PM (his reply "صح ماشي خليها كدا", message wamid ending ...MTQ2RTMA, to the per-asset proposal): count only holdings of the chosen asset, raw grams, no karat combining)
- Goal has an optional assetCode. New goals pick an asset (the sheet shows "ذهب عيار 21" selected by default; changeable). Progress = sum of raw weight_grams of bags with that exact asset code.
- Existing goals are NOT reinterpreted or deleted: assetCode stays null (legacy per-metal, pure grams, as before). The card says so ("هدف قديم ...") and the edit sheet shows a "كل الدهب بوزن صافي (هدف قديم)" option, so saving without choosing an asset keeps it legacy. Converting is only by explicit choice.
- SQLite: schema v3 (ALTER TABLE goals ADD COLUMN asset_code, CHECKed). Tested on a real v2 file with a legacy goal (kept, userVersion 3).
- Sync: 'asset_code' added to the goals columns. The canonical content omits a null asset_code so already-linked legacy goals do not look changed after the upgrade (test failed without this, reproduced). A remote row with no asset_code key reads as legacy.
- Backup: formatVersion 3. assetCode written only when set; old files without it read as legacy; an unknown assetCode makes the file corrupt. Not validated at decode: asset vs metal consistency (upsertGoal throws on mismatch, so a hand-edited mismatched file fails the restore as a whole, rolled back).
- SERVER PREREQUISITE, not applied: supabase/migrations/0006_goals_asset_code.sql adds the column. Until it is applied to the dev project, an asset goal pushed there loses asset_code (sync_push ignores unknown keys) and comes back as a legacy goal on pull, i.e. a silent reinterpretation. Do not sync asset goals against the dev project before applying it. I did not apply it (DDL on the shared dev project).
- Not verified: the migration SQL itself (never run), a live sync of an asset goal, a device. Old app versions reading a v3 backup refuse it (formatVersion > 2), and a DB at v3 refuses to open in an older app.
- Not changed: weekly summary and other code do not use goals. The legacy-note wording and the default asset (21) are my minor choices, not Ahmed's stated preferences.

- 4:47 PM correction to the 4:00 PM per-asset goal entry: migration 0006 HAS now been run on the dev project (4:18 PM) and an asset goal HAS been synced live through the real client engine and the server RPCs (docs/SUPABASE.md, test/live_goal_asset_test.dart). Still not verified: a simultaneous edit conflict on an asset goal, and any device.

- 4:50 PM: (a) the reduced-motion gap noted for login is closed by test/login_reduce_motion_test.dart (wave painter absent under disableAnimations, back under normal motion, toggles live; widget level, no device). Note: the wave controller still ticks invisibly under reduced motion; not changed. (b) simultaneous edit of one asset goal on two devices: covered in test/goal_per_asset_test.dart (server wins, loser's version incl. its asset_code kept in sync_conflicts, no silent merge); local FakeRemote only, not live.

## 8:30 PM reconciliation before next build (Ahmed's sequencing: prepare everything first, then build once)
Stale entries corrected against code and history (not retested, just reconciled):
- Header item 3 (detailed sales view lacks the unresolved-sale caveat): CLOSED since 09:41 (0164c40). The wallet sales section carries "sales-unresolved-note" and the realized-profit line caveat. There is no separate sales screen; the section is the sales view.
- 12:40 note "declare-duplicate guarded but no dedicated test": CLOSED 12:44 (56d6f33, "«ده مكرر» يفشل: رسالة، ولا يُحسم").
- 10:42 zakat "running total bar + per-field live value absent": the live result card (إجمالي مالك + النصاب) recomputes on every field change (onChanged -> setState). Only the literal 300 ms debounce is absent; recompute is instant, which satisfies the intent. Recorded as satisfied, not rebuilt.
- Header item 2 (nav at large text): waisted contour built 10:45 (8d80ae9, visual check only). Still open: a NUMERIC clearance assertion (icon side and label side) and device/TalkBack.
- Header item 4 (dedup by field match only): still current behavior. Widening to fuzzy matching is a product choice (money data, false-positive risk), moved to owner choices, not engineering.
- Header item 5 (property tests fake-server only): still true; mitigated by the live RPC and live client roundtrips. Live-server property runs stay optional engineering.

Genuinely open engineering (unambiguous, approved plan):
1. Home dark-design section composition over real data beyond the card and quick actions (item 1; untouched since 12:06).
2. Nav numeric clearance assertion for the waisted contour (named at 10:42, contour built 10:44).

Device-required after the next build (unchanged, honest): install + smoke on a real phone, TalkBack/VoiceOver, real keyboard, file_picker/share_plus, real lock behavior, email-link restore into the app.

## 8:35 PM nav numeric clearance: CLOSED without a device
- _BumpPainter's contour builder extracted (behavior-preserving refactor; all existing nav goldens pass unrefreshed, so the drawing is unchanged).
- New numeric test in wave_nav_golden_test.dart (320 px, x2 text, alerts tab): label edges +2 dp are INSIDE the waisted contour on both sides; neighbor icon edges (tabWidth-12 from center) at the icon row are OUTSIDE it. The 10:44 waiver "no numeric clearance assertion" is now closed. Still not a device/TalkBack check.

## 9:00 PM home composition: CLOSED (item 1 of "Genuinely open engineering")
- The five selected assets (24, 18, pound, silver 999, USD) no longer render as five identical full-width cards competing with the hero. They now compose as ONE calm card with hairline dividers and rows (name + age right, price + change badge left), matching the prices-screen list idiom; the hero stays the single dominant number (Ember reference: one primary, calmer secondaries). Semantics preserved: same assets, same price/change/age data, tap still opens the asset page, large-text stacking kept, tap targets unchanged (minHeight 64).
- Loading skeleton shapes updated to match the real composition (hero + one list card).
- New structural test (home_portfolio_test): all five assets live in the SAME Card with exactly four Dividers between rows.
- Goldens refreshed after pixel inspection of every diff: home, home_light, home_portfolio, home_unread_alerts (±large), home_unresolved_sale, end_home_w320/w390. Renders inspected at real pixels with the bundled Arabic font in dark and light, base and 2x text.
- Stale goldens found and fixed honestly: sheet_goal, kb_goal_x2_top/bottom, x2_sheet_goal were failing BEFORE this change (helper-text commit 59ad61d changed the goal-sheet line without refreshing them). Each diff was inspected: only the new helper text "الهدف بيعدّ جرامات الأصل ده بس (بوزنها الفعلي)" differs. Refreshed as records of committed behavior.
- Full suite run file-by-file after all refreshes: all four groups green (3 live-integration files skip by design without keys).
- Not done (unchanged, honest): hero sparkline/chart and per-card sparklines remain unbuilt — no real price-history source, no fabricated series.

## 9:12 PM routine-gap reconciliation + /wallet?from=weekly
- STALE entries corrected (verified in code, not rebuilt): wallet/alerts load failures already show explanatory text above «حاول تاني»; wallet holding rows already show a per-piece «ربح/خسارة تقديرية» line; active alert rows already show «اتعمل من…» age. Three of the 9:00 PM "routine B" items were already implemented; audit text was stale.
- «Friendly 500 page»: not found anywhere in the target spec (all "500" hits are numeric coincidences). It came from superseded web-chapter thinking; recorded as not-applicable for the Flutter app, not an owner decision.
- /wallet?from=weekly deep link: route now passes from=weekly into WalletScreen -> WalletHome -> WeeklySummaryCard(forceShow). forceShow bypasses ONLY the per-week dismissal for that visit (dismissal record untouched) and never overrides the weekly-summary setting being off. Tests: router passes the param (alerts_router_link_test); card shows when dismissed-this-week with forceShow, stays hidden when the setting is off, dismissal record preserved (weekly_stale_test, 2 new tests).

## 2026-11-23 21:26 — جاهزية مهلة فتح «قارن» 12 ساعة
- الأدلة المستعادة: اقتراح الأداة 22 نوفمبر 01:11 (wamid...ODk5MkM2AA==)، اعتماد المالك «خليها 12 ساعة» 01:13 (wamid...NzdDMUZGRgA=). النافذة 12 ساعة معتمدة من قناة المستخدم، لا من تسميات المواصفة.
- النفَّذ: استبدال كعب CompareUnlockController الصلب بثلاث قطع في pricing_service.dart: kCompareUnlockWindow (12 ساعة، مرآة محلية)، CompareUnlockEndsAt/grantUntil (لا كاتب إنتاجي لها — الربط الخادمي الحقيقي لاحقًا)، compareUnlockProvider محسوب على freshnessClockProvider بحد isBefore صارم (لحظة الانتهاء = قفل) وتنتهي على الشاشة بلا إعادة تشغيل. بلا مشاهدة مفبركة ولا فتح محلي ولا تعديل خادمي.
- إضافة هندسية موثقة (ليست من المواصفة): سطر «الأداة مفتوحة لحد …» في حالة الفتح + MizanFormat.dateTimeLabel بأرقام المستخدم.
- اختبارات حدود جديدة (+2): بلا منح مقفلة، انتهاء مستقبلي مفتوحة، ماضٍ مقفلة، لحظة الحد بالضبط مقفلة.
- النتائج: 555 ناجحة / 5 متخطاة تصميميًّا / 0 فاشلة (q0 103/~1، q1 188/~2، q2 150/~2، q3 114). تحليل نظيف. HEAD b44df7b1bfa2efdc9cf5c8828b59e48254967a00 (6 غير مدفوعة، الحزمة mizan-unpushed34).

## 2026-11-23 23:28 — تثبيت بوابة التنبيهات للضيف بقرار المالك
- القرار بقناة المستخدم 23:14 (wamid...QTVFRTIwNTFCQzNFRjVFOUI1MUJFODJGM0UyNTNEMkEA):
  «ماشي يحب خليها كدا وكمل الناقص» ردًّا على سؤال «تنبيهات السعر محتاجة تسجيل دخول زي المحفظة؟».
- التسوية: البوابة قائمة منذ النواة الأولى وتغلق المسار الوحيد /alerts أمام الضيف (لا مسار
  إنشاء آخر)؛ القرار يثبتها لا يضيفها. التغيير الفعلي الوحيد: تسجيل التخطي dismiss('alerts')
  مثل المحفظة. لا مساس بتصفح الضيف ولا بالتذكيرات القابلة للتخطي في مواضعها.
- اختبارات +4 (alerts_guest_gate_test) تغلق السياسة؛ إثبات بصري للبوابة عادي/1.3 في التقرير.
- النتائج: 559 ناجحة / 5 متخطاة تصميميًّا / 0 فاشلة. تحليل نظيف. HEAD ed574ea9dbb15c708ab218df74d0507e33bdbd44 (8 غير مدفوعة، الحزمة mizan-unpushed35).

## 2026-11-23 23:36 — تصحيح وعد بوابة التنبيهات + تسوية حقائق سوبا بيز/الأسعار
- نسخة البوابة كانت تعد بتوصيل تنبيه والتطبيق مقفول وFCM غير مربوط؛ صُححت إلى
  «تحفظ تنبيهاتك وتديرها من أي جهاز». إثبات بصري مجدد في التقرير.
- تسوية حقائق (تصحيح ادعاء سابق): مشروع سوبا بيز dev قائم فعلًا (lbonmgjnmdqcfabdregt)،
  الهجرات 0001-0006 مطبقة، وعميل SyncEngine الحي مر بجولة كاملة موثقة 16:47 اليوم
  مع تنظيف مستخدم الاختبار. authGatewayProvider=null معناه بناء بلا dart-define
  (SUPABASE_URL/ANON_KEY عبر String.fromEnvironment)، لا غياب كود ولا مشروع.
- الأسعار: MockProvider هو الافتراضي فقط؛ LiveSpotProvider (gold-api.com للمعادن +
  Frankfurter للعملات، مجانيان بلا مفتاح) وLiveWithCacheProvider منفذان فعليًّا
  في lib/src/pricing/live_provider.dart وموسومان global مشتق عالمي لا سوق محلي.

## 2026-11-23 23:39 — تسوية كبرى: مصدر الأسعار الحي مربوط فعلًا
- تصحيح علني لجردي: بند «لا مصدر أسعار» كان خطأ. main.dart يربط
  LiveWithCacheProvider(LiveSpotProvider, PrefsSpotCache) منذ b2192df، والمسجل
  LocalPriceHistory يكتب اللقطات الموسومة global من كل لوحة ناجحة. Mock افتراضي
  اختبارات فقط. التاريخ يتراكم جهازيًّا من أول تشغيل حقيقي.
- تحقق حمولات حي 23:37: gold-api /price/XAU و/XAG (symbol/currency/price/updatedAt-Z)
  وFrankfurter v2 /v2/rates?base=USD&quotes=EGP,EUR,SAR,GBP,AED,KWD (قائمة
  base/quote/rate/date، EGP حاضر 53.999 بتاريخ اليوم) — يطابقان المحلل حرفيًّا.
- الالتزامات مقروءة ومحفوظة: gold-api (تجاري مسموح، بلا مفتاح للّحظي، كادانس 30ث)
  https://gold-api.com/terms ؛ Frankfurter (MIT، بلا حصص، مرجعية يومية رسمية)
  https://frankfurter.dev/license/ — لا قبول نقر ولا حساب مطلوب لما نستخدمه.
- المتبقي في الأسعار: نية السوق المحلي المصري (توسعة R4 مرخّصة لاحقًا) محفوظة
  كما هي بلا استبدال صامت؛ الرسوم تتبع تراكم التاريخ الموثوق.

## 2026-11-23 23:55 — تجهيز نسخ Drive (معتمد 12:53) خلف مفتاح مطفأ
- الخدمة والبوابات والاختبارات كاملة (drive_backup.dart + drive_auth_google.dart +
  10 اختبارات). الحقائق المؤهلة: google_sign_in v7 (initialize + authenticationEvents +
  authorizationClient، serverClientId = عميل ويب؛ أندرويد يحتاج عميل Android باسم
  الحزمة + SHA-1 التوقيع)، googleapis v19، نطاق drive.appdata (مخفي، لا مشاركة،
  حذف نهائي بلا سلة)، pub.dev: google_sign_in 7.2.0 / googleapis 19.0.0.
- ثلاثية التشغيل قبل أي كتابة سحابية حقيقية: (1) OAuth في Google Cloud بوضع
  Testing خاص على حساب المالك القائم — عمل متصفح نهاري؛ (2) ملف النسخة غير مشفر
  والتشفير قرار مالك محجوز — الرفع السحابي لملف مقروء يحمل بيانات مالية شخصية
  يبقى معلقًا عليه؛ (3) سلامة الاسترجاع تُثبت على ملف نازل من Drive نفسه بعد (1).
- كشف البيانات موثق: النسخة الحالية تحمل الحيازات والأهداف والمبيعات والتنبيهات
  وسجلات الزكاة نصيًّا مقروءًا (backup_service.dart)؛ واجهة النسخ تقول بصدق
  «الملف مش مشفر ومعاه بياناتك مقروءة».
- الاسترجاع من Drive سيمر عبر decodeBackup نفسها (all-or-nothing + بصمة) — لا مسار
  استرجاع جديد ولا تجاوز للتحققات القائمة.

## 2026-11-24 00:33 — بلا حذف تلقائي في Drive + حتمية اللقطات
- بتوجيه main: لا حذف نهائي آلي بلا اعتماد صريح؛ الاعتماد المستعاد (00:53:29)
  لا يذكره — أُزيل كليًّا والافتراضي حفظ الكل؛ سياسة الاحتفاظ تُعرض على المالك
  مع قرار التشفير (كلاهما محجوز). حزمة unpushed38 (بها الحذف) أُلغيت، لا تُروَّج.
- حتمية اللقطات: طور المؤشر الوامض يُوحَّد قبل كل لقطة في sheets_keyboard،
  وتاريخ «اشتريتها في» أصبح من mizanNow لا DateTime.now (كان يكسر الذهبية
  يوميًّا — خطأ حقيقي اكتشفته اللقطة المتذبذبة، لا مجرد ضبط اختبار).

## 2026-11-24 18:30 — Reconciliation, corrections to stale lines above (code traced, not comments)
Corrections (the older lines in this file are stale where they conflict):
- Line ~33 "غائب في الكود": now present in code: /admin (admin v2, server-decided access via is_admin(), migration 0009 applied to dev, no admin row yet), account deletion (account_panel.dart + 0007 delete_my_account, dialog needs typed word + password), favorites (More + home), deep links `?tab=fired` and `/wallet?from=weekly` (app.dart, wallet_screen.dart), unread indicator (home_screen.dart, alerts_home.dart, wave_nav.dart), notification explainer (push_panel.dart, shown before the OS prompt).
- Notification permission UI (old lines 33, 58, 100, 214, 277, 304): the explainer, permission states and token registration now exist (push_service.dart, push_panel.dart, 0010/0011 applied to dev). Still false to say "مفعّلة": no push SENDER exists, so nothing is delivered. The UI says so. pushSenderLiveProvider stays false.
- Weekly card (line ~154): the "STILL MISSING" list there was closed later (lines 157, 351). Current state: setting off by default, one-tap off, close for the week, stale wording without percentage, `from=weekly` link.
- Account deletion and /admin are no longer "owner decisions" in the list at line ~280: both exist in code; /admin was confirmed as owner-only by the user (Nov 24 18:13). I did not re-verify the user-channel approval for account deletion in this pass, so its approval status is not attested here. Remaining owner-held items are in the run reports.
Still not built or not verified (honest list):
- Push sender (server-side alert evaluation + FCM v1). Not built. Server has no price source or EGP derivation (prices are derived on-device from a public source), so a server sender needs its own price fetch plus derivation parity, otherwise it would notify on numbers the app does not show.
- Native: google-services plugin 4.4.2 with AGP 9.3.1, firebase_messaging token APIs (getToken/deleteToken are marked deprecated in 17.x), Android 13 permission flow: none built or run on a device.
- Own-row isolation of device_tokens was tested with synthetic users inside rolled-back SQL (see below), not through the Flutter client on a device.
- Compare (19.10a) stays gated by compareUnlockProvider (no ads). Drive backup stays off (kDriveBackupEnabled=false).
- Not re-verified clause by clause: zakat accordion/per-field live value, market map, hero sparklines, tablet layouts beyond the 768 test.
Push token ownership (tested, synthetic users, rolled back on dev): A sees own row only; B sees 0 of A's rows, cannot update or delete them, cannot insert a row as A; B registering A's token (same device, new login) takes ownership via register_device_token and A then sees 0; short token rejected; anon cannot call the RPC or select; deleting the account cascades its tokens. Client: sign-out and account deletion first delete the token row (session still valid), revoke the token at FCM, and reset the UI state; failures never block sign-out (tests: push_signout_test).
google-services.json: contains only the client API key and ids (public by design, protected by key restrictions, not secrecy). Kept untracked/gitignored. For the single build it must be placed at android/app/google-services.json from the Firebase console; restricting the key to the Android app needs the signing SHA-1 (device phase).

## 2026-11-24 18:40 — Finding: device token takeover (fixed) and stale-token delivery
- FINDING: 0011 let any authenticated caller who knew a token string take over its row. A leaked/logged token could redirect another account's notifications. Fixed by 0012 (applied to dev): registering a token owned by another account fails (42501). The client now rotates the FCM token (delete + get) before every registration, so a new login on the same device gets a fresh token and never needs a takeover. Possession is therefore not trusted to move ownership.
- Stale delivery after sign-out: sign-out records the token as pending, deletes its row (unregister_device_token needs only the token, no session), revokes it at FCM, then clears the marker. If both the server delete and the FCM revoke fail, the marker stays and the delete is retried at the next app start and before the next registration, without any session. Residual window (NOT closed): between a failed sign-out cleanup and the next app start, the old account's row still exists with a still-valid token. There is no sender today, so nothing is deliverable now; the sender must also drop tokens on FCM UNREGISTERED responses and should only send to rows younger than a freshness bound. Record this for the sender design.
- unregister_device_token is callable by anon: anyone holding a token string can delete its row. This removes a delivery route only (denial of notification for a leaked token), it never grants one. Accepted trade-off, listed for the audit.
- Tested on dev with synthetic users, rolled back (auth.users 0, device_tokens 0 afterwards): own re-register ok; B cannot claim A's token (42501); owner stays A; anon cannot register or select; anon unregister removes the row; B can register after cleanup. Client tests: push_signout_test (6).

## 2026-11-24 18:47 — Device-possession binding (0013, applied dev). Replaces the 0012 anon unregister
- FINDING (main): in 0012, anon unregister-by-token followed by register let another account take a known token in two calls. CLOSED: a token string alone can no longer delete, move or refresh anything. The app keeps a random 32-byte per-install secret; the server stores only its sha256 with the token. register fails for a token owned by another account or another device secret; only the holder of the secret (release_device, no session needed) or the row's owner session can delete a row; direct INSERT/UPDATE by clients is revoked (RPC only).
- Account switch on the same device: registering as B first deletes this device's rows that belong to other accounts (possession proven by the secret), so A's stale row cannot outlive B's sign-in on that device. Sign-out also releases by secret; a failed release leaves a marker retried at app start and before registration.
- Heartbeat: the signed-in owner refreshes last_seen_at (touch_device_token) at app start. A sender MUST skip rows older than its freshness bound (proposed 24 h) and must send only to rows whose user_id equals the evaluated alert owner. This bounds, but does not eliminate, the residual window: a failed sign-out cleanup with the app never opened again leaves A's row valid until the bound passes. That is stated as residual, not closed.
- Adversarial synthetic tests on dev, rolled back (afterwards auth.users 0, device_tokens 0): anon release with wrong, short and attacker-own secrets leaves A's row; B's register of a known token is rejected (42501); direct insert denied; B delete 0 rows; direct update denied; row and owner intact; attacker touch does not refresh last_seen_at; owner touch does; B signing in with the device secret removes A's stale rows; no-session release by the device secret removes the row; anon register and select denied.
- Limits: the secret lives in SharedPreferences (app-private storage, not Keystore); an attacker with device storage access already owns the device session. A leaked secret plus token would allow release of that device's rows only, never a claim. The Flutter client against a real session and FCM rotate/revoke on a device are untested.
- Sender design constraints from this (not built): send only for a server-evaluated, authorized firing event for that owner (never a generic "alert fired" without real server-side matching); recipient = rows of that owner with fresh last_seen_at; drop tokens on FCM UNREGISTERED; short-lived dedup against on-device firing.

## 2026-11-24 18:55 — Proof of receipt (0014, applied dev), secure secret storage, device-side recipient fencing
- Secret storage: the per-install secret is now in flutter_secure_storage (Android Keystore-backed), not SharedPreferences (test asserts it is absent from prefs). If secure storage fails, registration fails (no registration without a secure secret). Backup: a restored Android backup cannot decrypt Keystore-bound data on another device; not verified on a device. Limit: a rooted device can read it.
- First-registration attack (attacker registers a merely-known, unbound token with its own secret): 0014 adds proof of receipt. A row is unconfirmed until the device echoes a nonce the SERVER delivered to that token over FCM (device_issue_challenge, service_role only; confirm_device_token needs owner + device secret + unexpired nonce, single use, 10 min). The attacker never sees the nonce. The sender must target only confirmed rows with fresh last_seen_at. Synthetic dev tests (rolled back, afterwards 0 users / 0 tokens): clients cannot mint a challenge; unconfirmed after register; guess fails; the real endpoint holder (A) cannot confirm a B-owned row; B cannot confirm A's row even with the right nonce; wrong secret fails; honest confirm works once, replay fails; issue on a confirmed row returns null; expired nonce fails; anon denied.
- Device-side fencing (data-only): routePushMessage drops any message whose uid differs from the signed-in account (other account, signed out, missing uid/nonce, unknown kind); nothing is shown or answered for it. Tested (push_signout_test). Platform limits: the listener runs only while the app is in the foreground. A background/killed-app handler (separate isolate with its own Supabase session) and local-notification display (flutter_local_notifications + channel config) are NOT implemented and unverifiable without a native build. Until then there is no notification display path at all; fencing exists for the confirm message only.
- Still not built: the sender (server evaluation + FCM v1 Edge Function) and the service identity. The sender must also enforce confirmed + fresh + owner-match recipients.

## 19:10 push sender / display / limits (Nov 24)
- 0015 applied to dev: 10-device cap per user, `device_purge_stale()` (service_role only; unconfirmed rows >1h and rows unseen 30d). Rolled-back synthetic test: squat blocked 42501, rotated token recovers, 11th device 54000, client cannot purge, purge removes squat and keeps confirmed.
- Client: registration failure rotates the FCM token once and retries; heartbeat now re-registers.
- supabase/functions/push-alerts: pure TS (BigInt fixed point) + Deno entry. NOT deployed, NOT run: no FCM identity exists. Server evaluates threshold rules only; changePct stays on-device. Parity with Dart boards is tested to 1e-18 EGP (not bit-exact). Dart fixture test fails if the saved fixture drifts from Dart output.
- Display: data-only `alert` notice, background handler, uid marker in secure storage (cleared first on sign-out), tap routing, desugaring config. Native behaviour (channel, background isolate, desugaring under AGP 9.3.1) unverified until APK/device phase.
- FCM identity: project has no billing account (console checked). Service account/key NOT created (see report: key handoff gap).

## 19:30 sender deployed to dev, synthetic E2E (Nov 24)
- Service account mizan-fcm-sender@mizan-515708 (role: Firebase Cloud Messaging API Admin only; no billing account on the project, checked). Key pair generated locally; only the PUBLIC certificate was uploaded to Google (private key never left the workspace). Stored as Supabase function secrets FCM_SERVICE_ACCOUNT and PUSH_CRON_SECRET (digest of FCM_SERVICE_ACCOUNT matches the local file). Private key file stays in the workspace /tmp only; not in repo.
- push-alerts deployed to dev via dashboard (single-file bundle from dist/index.ts), verify_jwt off (both modes authenticate themselves). Negative probes: no/wrong secret 401, challenge without JWT 401, GET 405, empty 400.
- Found and fixed on first run: service_role had no table grants on alerts/device_tokens (0016) and no usage on sync_rev_seq (0017).
- Synthetic E2E (rows created then deleted, users/alerts/devices back to 0): rule fired, claim taken, FCM v1 call authorized (validate_only probe: 400 INVALID_ARGUMENT for the fake token, not 403), failed send gave the claim back (reverted=1). NOT tested: delivery to a real device, UNREGISTERED cleanup against real FCM, challenge mode end to end, cron schedule for evaluate (not created).
- changePct rules never fire from the server. Residual: a client-side local firing and a server push can both notify the same crossing until last_triggered_at syncs (double notice possible; no lost alert).

## 20:00 push-alerts cron auth (dev)
- Evaluate mode authenticates via RPC push_cron_ok (vault secret 'push_cron_secret', generated inside the DB; no plaintext in repo/SQL). Verified on dev: first */5 cron run succeeded, HTTP 200 {"ok":true,"rules":0,...}; old env secret, no secret, short secret all 401.
- Cadence: 5 min = 288 runs/day. gold-api min interval 30s, frankfurter daily. Edge Function free-quota fit is an assumption, not verified.
- Residual: unused function secret PUSH_CRON_SECRET still exists on dev (deletable). No real-device delivery tested.

## 20:00 (b) queued/displayed notices, quota
- Gap closed in code: sign-out/deletion hook and any signedIn->not-signedIn auth transition (incl. session expiry) now cancel all displayed local notices; background handler re-reads the uid marker after show() and cancels that notice if it changed (race). Native cancel/show behaviour is device-unverified.
- Residual: the window between the second marker read and a sign-out is not zero; a FCM push already shown by the OS in a killed state is not ours to cancel until the app next runs.
- Edge Function free quota per Supabase docs (supabase.com/docs/guides/functions/pricing): 500,000 invocations/month. Cron 288/day ~= 8,640/month (+1/day OHLC) ~= 1.7%. Unused PUSH_CRON_SECRET deleted from dev function secrets (verified after reload).

## 20:08 cron timeout finding
- The 18:00 UTC run recorded a pg_net client timeout (5000 ms default, no status) while 17:55 and 18:05 returned 200. Cause not proven (likely cold start); whether the function itself completed on that tick is unknown. Cron command now sets timeout_milliseconds 30000 (cron.alter_job on dev; supabase/ops/push_alerts_cron.sql updated). Idempotency: the atomic claim protects against a run that overlaps or is retried.
- Reconciliation: zakat per-field live value exists on screen (value text beside each weight field; the 'تقديري' wording is in the accessibility label and the screen disclaimer, not repeated in the visible per-field text; not changed this round, so no new visuals). Hero/card sparklines remain unbuilt on purpose: no market price history for Egyptian retail prices; the server gold_ohlc_daily is international gold in USD and must not be shown as the local price.

## 20:25 live schema inventory vs migrations (dev lbonmgjnmdqcfabdregt)
- Drift found: 0007 delete_my_account was NOT applied on dev (the earlier "0001-0018 applied" claim was wrong for 0007). Applied 20:17 via dashboard, then superseded by 0019 (search_path ''). Everything else present: 0001-0006, 0008-0018 objects (functions, triggers, policies, RLS on all 10 tables) match their migrations by name; policies/triggers were compared by name only, not by body.
- Not drift but notes: anon can execute release_device (by design, secret-gated); rls_auto_enable is a Supabase platform helper executable by anon (not ours); authenticated/anon held TRUNCATE/REFERENCES/TRIGGER by Supabase defaults (0020 revokes).
- Applied on dev: 0019 (sales immutable, 200-alert cap, delete_my_account search_path ''), 0020 (grant hygiene).
