# Scope reconciliation (2026-11-23, 9:40)

Four buckets. Source of detail: docs/GAP-AUDIT.md. Spec "approved" labels are external text, not owner approval; nothing below treats them as such.
Nothing here is device-tested. "Verified" means widget, unit or golden tests (and rendered real-font images where stated), not a phone.

## 1. Implemented and verified (tests, no device)
Prices and derived stamps, wallet, sales ledger (record only), alerts in app (threshold, percent with the honest no-fire note), zakat engine, history, share card (19.4) and PDF (19.8), app lock, portable backup, auth and sync against the isolated dev project, weekly summary (19.6, in-app only), goals (per metal), skeleton loading states, history chart with gaps, price share card, asset page share and preset alert, contrast tokens, 768 max-width layout, 2x text reachability (login, zakat, jewelry, asset, prices, more, alerts, wallet), keyboard-open sheets (add-bag, goal, sale, new alert, edit-limit), per-field form errors with focus, compare screen (gated, with estimate disclosure).
Qualification: the 2x button-height assertions in tablet_768_test were vacuous until 9:33 (exact-type finder); text-field checks were real; both real now.

## 2. Engineering not yet done (no owner choice, no external prerequisite)
- Screen-level tests for the SkeletonBlocks swap in sync-conflicts and alert-events.
- Clause-by-clause review of spec chapters not yet reviewed: 5.x partly, 6, 7.1, 7.2, 7.4 to 7.7 and 7.10 to 7.14 (partial passes exist, see audit), 4.x.
- Home screen section composition from the design reference (card and quick actions done, rest a draft).
- Nav geometry at large text (close to neighbours), more experiments with screenshots.
- Detailed sales screen does not carry the unresolved-sale warning (wallet and home do).
- Duplicate detection is field-match only; property tests use fake data only.
- Light-theme at 768; light-theme error/disabled states not rendered.
- Reduced-motion not audited screen by screen. Empty/error states not checked screen by screen.
- Sale-correction mechanism: design note exists, build waits on the owner questions below.

## 3. External prerequisite (technical, not a decision)
- Real Android/iPhone run, TalkBack/VoiceOver, share sheet, file picker, real keyboard, lock behaviour, recovery link back to the app. Native Gradle/APK build is deferred, not cancelled.
- GitHub push: the temporary token flow returned an unknown error twice; the 9 commits are local and in recovery bundles. Needs a new signal or route.
- Push notifications need a sender (FCM project and a delivery path). Not yet checked whether a free route exists; do not read this as ruled out.
- SMTP sender/domain for auth mail: unresolved, nonurgent.
- Local history coverage: candles/OHLC, sparklines, range bar and market map need real historical data the app does not have; nothing is interpolated.
- Verified market close source for percent-change alerts (19.2).
- Unexplained live-sync failure history: the push-count symptom is explained by exercised evidence; the delete assertion's origin is inferred only. No real-network device run; no "safe sync" claim.

## 4. Actual owner choices
- Ads/AdMob and the reward gate (19.9, 19.10, 19.10a): hold. Ahmed is a minor, so eligibility and policy need verification before any step; do not wire anything meanwhile. Compare stays gated.
- Goal per asset (spec) or per metal (app).
- Whether to add a separately labelled device-day change comparison (19.2).
- Sale-correction rules (append-only design) and what happens to unresolved insufficient-balance sales.
- Guest mode (19.1): changes auth scope.
- Account deletion (4.5) and /admin (4.4): a secure user-confirmed deletion capability is buildable engineering; executing deletion on a real account or deploying a privileged path needs grounded scope.
- Zakat extensions (debts, jewelry, mixed silver), store fees, legal wording, backup encryption.
