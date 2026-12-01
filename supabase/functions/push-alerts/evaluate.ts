import { parse } from "./decimal.ts";
import type { Dec } from "./decimal.ts";
import type { Pricing, Spot } from "./derive.ts";
import { DEFAULT_PRICING, quoteOf, staleOf } from "./derive.ts";

export interface Rule {
  id: string; owner_id: string; asset_code: string; kind: string; direction: string | null;
  threshold_egp: string | null; basis: string; cooldown_min: number; active: boolean;
  last_triggered_at: string | null;
}
export interface Verdict { fire: boolean; reason?: string }

/** Server evaluation. Only threshold rules are evaluated here. changePct needs the on-device Cairo-day close,
 *  so it is never fired from the server (documented limitation). */
export function evaluateRule(rule: Rule, spot: Spot, nowMs: number, thr: Dec | null, c: Pricing = DEFAULT_PRICING): Verdict {
  if (!rule.active) return { fire: false, reason: "inactive" };
  if (rule.kind !== "threshold") return { fire: false, reason: "on-device-only" };
  if (thr === null || (rule.direction !== "above" && rule.direction !== "below")) return { fire: false, reason: "bad-rule" };
  const q = quoteOf(rule.asset_code, spot, c);
  if (!q) return { fire: false, reason: "unknown-asset" };
  if (staleOf(spot.capturedAtMs, nowMs) === "outdated") return { fire: false, reason: "outdated" };
  if (rule.last_triggered_at) {
    const last = Date.parse(rule.last_triggered_at);
    if (Number.isFinite(last) && Math.floor((nowMs - last) / 60000) < rule.cooldown_min) return { fire: false, reason: "cooldown" };
  }
  const price = rule.basis === "buy" ? q.buy : rule.basis === "sell" ? q.sell : rule.basis === "raw" ? q.raw : null;
  if (price === null) return { fire: false, reason: "basis-unavailable" };
  const hit = rule.direction === "above" ? price >= thr : price <= thr;
  return hit ? { fire: true } : { fire: false, reason: "no-cross" };
}

// ---- Paged traversal (F8 fairness): every active threshold rule is visited across runs, not a fixed window.
export const RULES_PAGE = 1000;
export const RULES_MAX = 10000;
export const EVAL_BUDGET_MS = 40000;

export interface Page { rows: Rule[]; error: boolean }
export interface ReadResult { rules: Rule[]; error: boolean; capped: boolean }

/** Reads active threshold rules page by page in the caller's stable order ((owner_id, id) in production).
 *  Stops on a short page (end of table) or at the hard RULES_MAX cap (capped=true); any page error aborts. */
export async function readAllRules(fetchPage: (from: number, to: number) => Promise<Page>): Promise<ReadResult> {
  const rules: Rule[] = [];
  for (let from = 0; from < RULES_MAX; from += RULES_PAGE) {
    const pg = await fetchPage(from, from + RULES_PAGE - 1);
    if (pg.error) return { rules, error: true, capped: false };
    rules.push(...pg.rows);
    if (pg.rows.length < RULES_PAGE) return { rules, error: false, capped: false };
  }
  return { rules, error: false, capped: true };
}

/** True when the run's time budget is exhausted; the caller stops evaluating and reports timedOut. */
export function budgetExhausted(t0Ms: number, nowMs: number): boolean {
  return nowMs - t0Ms > EVAL_BUDGET_MS;
}

// ---- Cross-run fairness cursor (F8): the tail is served eventually, not starved by every run restarting at the top.
export interface EvalCursor { ownerId: string; ruleId: string }

/** Merges two already-(owner_id,id)-sorted windows into one, by plain string order.
 *  Used to resume after the cursor WITHOUT PostgREST or-grammar: alerts.id is client-chosen text,
 *  and interpolating it raw into an or-clause can alter/break the shared query (review finding). */
export function mergeByKey(a: Rule[], b: Rule[]): Rule[] {
  const out: Rule[] = [];
  let i = 0, j = 0;
  const key = (r: Rule) => r.owner_id + "\u0000" + r.id;
  while (i < a.length && j < b.length) out.push(key(a[i]) <= key(b[j]) ? a[i++] : b[j++]);
  return out.concat(a.slice(i), b.slice(j));
}

/** Where the NEXT run resumes: null after a completed full pass (wrap to top), else the last evaluated rule's key. */
export function nextCursor(lastEvaluated: EvalCursor | null, completedPass: boolean): EvalCursor | null {
  return completedPass ? null : lastEvaluated;
}

/** One run over the given ordered rules: evaluates in order until the budget is exhausted.
 *  Returns how many were actually evaluated and the last evaluated key, so the caller can persist
 *  a resume cursor. The caller decides rule order and which rules are in the window. */
export interface RunOutcome { evaluated: number; timedOut: boolean; lastKey: EvalCursor | null; errors: number }
export async function runWindow(
  rules: Rule[], t0Ms: number, nowMs: () => number,
  visit: (r: Rule, now: number) => Promise<void>,
): Promise<RunOutcome> {
  let evaluated = 0, errors = 0, lastKey: EvalCursor | null = null;
  for (const r of rules) {
    if (budgetExhausted(t0Ms, nowMs())) return { evaluated, timedOut: true, lastKey, errors };
    // One throwing rule must not abort the run or pin the cursor in front of it (it would starve the rules behind it).
    try { await visit(r, nowMs()); } catch (_) { errors++; }
    evaluated++;
    lastKey = { ownerId: r.owner_id, ruleId: r.id };
  }
  return { evaluated, timedOut: false, lastKey, errors };
}

/** A pass is complete only when nothing stopped it early: no budget exhaustion AND no read cap. */
export function passCompleted(timedOut: boolean, capped: boolean): boolean {
  return !timedOut && !capped;
}

// ---- Per-rule visit (the real handler logic), with side effects injected so node tests exercise it directly.
import { eligibleDevices, alertMessage } from "./recipients.ts";

export interface VisitOps {
  fetchDevices(ownerId: string): Promise<any[]>;
  claim(rule: Rule, nowIso: string, cutoffIso: string): Promise<boolean>;
  send(token: string, ownerId: string, ruleId: string, assetCode: string): Promise<{ ok: boolean; unregistered?: boolean }>;
  dropToken(token: string): Promise<void>;
  revert(rule: Rule, nowIso: string): Promise<boolean>;
}
export interface VisitCounts { fired: number; sent: number; dropped: number; reverted: number; noDevice: number; claimLost: number; why: Record<string, number> }

export async function visitRule(r: Rule, spot: Spot, now: number, ops: VisitOps, counts: VisitCounts): Promise<void> {
  const thr = r.threshold_egp === null ? null : parse(String(r.threshold_egp));
  const v = evaluateRule(r, spot, now, thr);
  if (!v.fire) { counts.why[v.reason ?? "?"] = (counts.why[v.reason ?? "?"] ?? 0) + 1; return; }
  const devs = await ops.fetchDevices(r.owner_id);
  const ok = eligibleDevices(devs, r.owner_id, now);
  if (ok.length === 0) { counts.noDevice++; return; } // nothing deliverable: do not burn the cooldown
  // Atomic claim so overlapping runs cannot double-notify.
  const nowIso = new Date(now).toISOString();
  const cutoffIso = new Date(now - r.cooldown_min * 60000).toISOString();
  if (!(await ops.claim(r, nowIso, cutoffIso))) { counts.claimLost++; return; }
  counts.fired++;
  let okCount = 0, failed = 0;
  for (const d of ok) {
    let s;
    try { s = await ops.send(d.token, r.owner_id, r.id, r.asset_code); } catch (_) { failed++; continue; }
    if (s.ok) { counts.sent++; okCount++; }
    else if (s.unregistered) { await ops.dropToken(d.token); counts.dropped++; }
    else failed++;
  }
  // Nothing was delivered and at least one send failed for a transient/other reason: give the claim back so the next run retries.
  // (Only exact-match revert: if a client or another run already moved last_triggered_at, leave it.)
  if (okCount === 0 && failed > 0) {
    counts.reverted += (await ops.revert(r, nowIso)) ? 1 : 0;
  }
}
