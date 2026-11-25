import { parse } from "./decimal.ts";
import type { Dec } from "./decimal.ts";
import type { Spot } from "./derive.ts";

// ---- spot (same sources and staleness limits as the app); fetch and clock are injectable for tests
export async function getSpot(f: typeof fetch = fetch, nowMs: number = Date.now()): Promise<Spot | null> {
  const [x, g, fx] = await Promise.all([
    f("https://api.gold-api.com/price/XAU"), f("https://api.gold-api.com/price/XAG"),
    f("https://api.frankfurter.dev/v2/rates?base=USD&quotes=EGP,EUR,SAR,GBP,AED,KWD"),
  ]);
  if (!x.ok || !g.ok || !fx.ok) return null;
  const [xj, gj, fj] = [await x.json(), await g.json(), await fx.json()];
  const at = Math.min(Date.parse(xj.updatedAt), Date.parse(gj.updatedAt));
  if (!Number.isFinite(at) || nowMs - at > 6 * 3600_000) return null;
  const per: Record<string, Dec> = {};
  let usdEgp: Dec | null = null;
  let oldestFx = Infinity;
  for (const r of fj as { quote: string; rate: number; date: string }[]) {
    oldestFx = Math.min(oldestFx, Date.parse(r.date));
    if (r.quote === "EGP") usdEgp = parse(String(r.rate));
    else per[r.quote] = parse(String(r.rate));
  }
  if (!usdEgp || nowMs - oldestFx > 5 * 86400_000) return null;
  return { xauUsd: parse(String(xj.price)), xagUsd: parse(String(gj.price)), usdEgp, fxPerUsd: per, capturedAtMs: at };
}
