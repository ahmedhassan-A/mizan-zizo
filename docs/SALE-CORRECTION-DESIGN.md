# Sale correction: design note (design only, nothing built)

Status: proposal for review. No code, no schema change, no migration. Nothing here is approved.

## Problem
A recorded sale (سجّل بيع) can be wrong (wrong weight, wrong price, wrong date). Today a sale cannot be edited or deleted. That is deliberate: no silent void, no automatic adjustment, no invented balance.

## Principles
1. A sale is a real transaction. A correction never erases it.
2. Corrections are new, visible records that point at the original. The original stays readable.
3. The user confirms every correction, seeing before and after (grams, price, realized profit, bag balance).
4. Nothing is applied automatically. No background "fix".
5. A correction that would make a bag balance negative is refused and stays unresolved. The app never invents balance.
6. Sync: a correction is an append-only record with its own id and revision. Absence is never deletion. Pushed atomically with the bag change it causes.

## Shape (sketch)
- `sale_correction`: id, original_sale_id, created_at (device clock, display only), reason (free text, optional), new_grams, new_price_per_gram, status (applied | refused).
- Effective sale = original + latest applied correction. History view shows both, with the correction labelled.
- Realized profit is recomputed from the effective sale and shown with "بعد التصحيح".

## Flow
Sale row, then "صحّح هذا البيع", then enter new values, then a review screen (before/after, balance effect), then explicit confirm. If the balance would go below zero: refusal message, no record applied.

## Open questions for the owner (not for engineering)
- Should a correction be allowed after a zakat snapshot that included the bag? Snapshots are immutable, so a correction would not change them. Needs a rule on how that is shown.
- Should deleting a mistaken duplicate sale (as opposed to correcting values) exist at all, or only as a correction to zero grams?
- Unresolved insufficient-balance sales stay as they are until the owner chooses a path.

## Not covered
Sync conflict behavior of corrections across two devices is not designed here beyond the append-only rule.
