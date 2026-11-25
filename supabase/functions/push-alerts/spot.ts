import { parse } from "./decimal.ts";
import type { Dec } from "./decimal.ts";
import type { Spot } from "./derive.ts";

/** A usable price/rate: a finite number or numeric string whose PARSED value is strictly positive (tiny values that truncate to 0 are rejected). */
function positiveDec(v: unknown): Dec | null {
  if (typeof v !== "number" && typeof v !== "string") return null;
  if (typeof v === "number" && !Number.isFinite(v)) return null;
  let d: Dec;
  try { d = parse(String(v)); } catch { return null; }
  return d > 0n ? d : null;
}

// ---- spot (same sources and staleness limits as the app); fetch and clock are injectable for tests
export async function getSpot(f: typeof fetch = fetch, nowMs: number = Date.now()): Promise<Spot | null> {
  const [x, g, fx] = await Promise.all([
    f("https://api.gold-api.com/price/XAU"), f("https://api.gold-api.com/price/XAG"),
    f("https://api.frankfurter.dev/v2/rates?base=USD&quotes=EGP,EUR,SAR,GBP,AED,KWD"),
  ]);
  if (!x.ok || !g.ok || !fx.ok) return null;
  const [xj, gj, fj] = [await x.json(), await g.json(), await fx.json()];
  if (!xj || !gj) return null;
  const at = Math.min(Date.parse(xj.updatedAt), Date.parse(gj.updatedAt));
  if (!Number.isFinite(at) || nowMs - at > 6 * 3600_000) return null;
  const xau = positiveDec(xj.price), xag = positiveDec(gj.price);
  if (!xau || !xag) return null;
  if (!Array.isArray(fj)) return null;
  const per: Record<string, Dec> = {};
  let usdEgp: Dec | null = null;
  let oldestFx = Infinity;
  for (const r of fj as { quote: string; rate: unknown; date: string }[]) {
    const rate = positiveDec(r?.rate);
    if (!rate) return null; // any unusable FX entry makes the whole spot unusable (fail closed, run skipped)
    oldestFx = Math.min(oldestFx, Date.parse(r.date));
    if (r.quote === "EGP") usdEgp = rate;
    else per[r.quote] = rate;
  }
  if (!usdEgp || !Number.isFinite(oldestFx) || nowMs - oldestFx > 5 * 86400_000) return null;
  return { xauUsd: xau, xagUsd: xag, usdEgp, fxPerUsd: per, capturedAtMs: at };
}
