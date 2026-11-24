import type { Dec } from "./decimal.ts";
import { ONE, div, fromInt, mul, parse } from "./decimal.ts";

const OUNCE = parse("31.1034768");
const HUNDRED = fromInt(100);

export interface Pricing { buyPct: Dec; scrapPct: Dec; reservePct: Dec }
export const DEFAULT_PRICING: Pricing = { buyPct: 0n, scrapPct: 0n, reservePct: 0n };

export interface Spot { xauUsd: Dec; xagUsd: Dec; usdEgp: Dec; fxPerUsd: Record<string, Dec>; capturedAtMs: number }
export interface Quote { raw: Dec | null; buy: Dec | null; sell: Dec | null }

type Def =
  | { k: "gold"; karat: number }
  | { k: "silver"; purity: number }
  | { k: "piece"; karat: number; grams: Dec | "ounce" }
  | { k: "fx"; code: string };

export const ASSETS: Record<string, Def> = {
  GOLD_24: { k: "gold", karat: 24 }, GOLD_21: { k: "gold", karat: 21 },
  GOLD_18: { k: "gold", karat: 18 }, GOLD_14: { k: "gold", karat: 14 },
  GOLD_POUND: { k: "piece", karat: 21, grams: fromInt(8) },
  GOLD_OUNCE: { k: "piece", karat: 24, grams: OUNCE },
  SILVER_999: { k: "silver", purity: 999 }, SILVER_925: { k: "silver", purity: 925 },
  SILVER_800: { k: "silver", purity: 800 },
  USD: { k: "fx", code: "USD" }, EUR: { k: "fx", code: "EUR" }, SAR: { k: "fx", code: "SAR" },
  GBP: { k: "fx", code: "GBP" }, AED: { k: "fx", code: "AED" }, KWD: { k: "fx", code: "KWD" },
};

const pct = (p: Dec) => div(p, HUNDRED);
const withReserve = (r: Dec, c: Pricing) => mul(r, ONE + pct(c.reservePct));
const buyOf = (r: Dec, c: Pricing) => mul(r, ONE + pct(c.buyPct));
const sellOf = (r: Dec, c: Pricing) => mul(r, ONE - pct(c.scrapPct));

function goldGram(s: Spot, karat: number, c: Pricing): Dec {
  const base = mul(div(s.xauUsd, OUNCE), s.usdEgp);
  return withReserve(mul(base, div(fromInt(karat), fromInt(24))), c);
}
function silverGram(s: Spot, purity: number, c: Pricing): Dec {
  const base = mul(div(s.xagUsd, OUNCE), s.usdEgp);
  return withReserve(mul(base, div(fromInt(purity), fromInt(1000))), c);
}

export function quoteOf(code: string, s: Spot, c: Pricing = DEFAULT_PRICING): Quote | null {
  const d = ASSETS[code];
  if (!d) return null;
  if (d.k === "gold" || d.k === "silver") {
    const raw = d.k === "gold" ? goldGram(s, d.karat, c) : silverGram(s, d.purity, c);
    return { raw, buy: buyOf(raw, c), sell: sellOf(raw, c) };
  }
  if (d.k === "piece") {
    const g = goldGram(s, d.karat, c);
    const grams = d.grams === "ounce" ? OUNCE : d.grams;
    const p = mul(g, grams);
    return { raw: p, buy: buyOf(p, c), sell: sellOf(p, c) };
  }
  if (d.code === "USD") return { raw: s.usdEgp, buy: null, sell: null };
  const per = s.fxPerUsd[d.code];
  if (!per || per === 0n) return { raw: null, buy: null, sell: null };
  return { raw: div(s.usdEgp, per), buy: null, sell: null };
}

export type Stale = "fresh" | "stale" | "outdated";
export function staleOf(capturedAtMs: number, nowMs: number): Stale {
  const min = (nowMs - capturedAtMs) / 60000;
  if (min <= 15) return "fresh";
  if (min <= 360) return "stale";
  return "outdated";
}
