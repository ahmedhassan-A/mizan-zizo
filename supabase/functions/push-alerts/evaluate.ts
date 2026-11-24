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
