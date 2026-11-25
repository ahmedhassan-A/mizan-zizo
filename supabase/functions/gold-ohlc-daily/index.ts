// Fetches the previous full UTC day's XAU candle from gold-api.com and stores it in gold_ohlc_daily.
// Deployed to the dev project (JWT verify on). Secret GOLD_API_KEY lives only in Supabase function secrets (never in the app or repo).
// Idempotent and quota-safe: if yesterday's row exists it makes NO upstream call, so at most one call per UTC day
// (the free plan allows 10 history+OHLC requests per hour account-wide).
import { createClient } from "npm:@supabase/supabase-js@2.119.2";

const DAY = 86400;

Deno.serve(async () => {
  const key = Deno.env.get("GOLD_API_KEY");
  if (!key) return json({ ok: false, error: "missing_secret" }, 500);
  const sb = createClient(Deno.env.get("SUPABASE_URL")!, Deno.env.get("SUPABASE_SERVICE_ROLE_KEY")!);

  const nowSec = Math.floor(Date.now() / 1000);
  const start = Math.floor(nowSec / DAY) * DAY - DAY; // yesterday 00:00 UTC
  const end = start + DAY - 1; // inclusive end bound not verified upstream: stay inside the day
  const day = new Date(start * 1000).toISOString().slice(0, 10);

  const have = await sb.from("gold_ohlc_daily").select("day").eq("day", day).maybeSingle();
  if (have.error) return json({ ok: false, error: "db_read" }, 500);
  if (have.data) return json({ ok: true, day, skipped: "already_stored" });

  // Atomic claim: concurrent triggers cannot both call upstream; the day is server-computed (no caller-supplied dates).
  const claim = await sb.rpc("claim_gold_ohlc_day", { d: day });
  if (claim.error) return json({ ok: false, error: "claim" }, 500);
  if (!claim.data) return json({ ok: true, day, skipped: "claimed_recently" });

  const url = `https://api.gold-api.com/ohlc/XAU?startTimestamp=${start}&endTimestamp=${end}`;
  const r = await fetch(url, { headers: { "x-api-key": key } });
  if (!r.ok) return json({ ok: false, error: "upstream_status", status: r.status }, 502);
  const c = await r.json();
  const [o, h, l, cl] = [c.open, c.high, c.low, c.close].map(Number);
  const sane = [o, h, l, cl].every((v) => Number.isFinite(v) && v > 0) &&
    h >= Math.max(o, cl) && l <= Math.min(o, cl);
  if (!sane) return json({ ok: false, error: "bad_candle" }, 502);
  // The upstream must echo the window we asked for; otherwise it is not this day's candle.
  if (Number(c.startTimestamp) !== start) return json({ ok: false, error: "window_mismatch" }, 502);

  const ins = await sb.from("gold_ohlc_daily").insert({ day, symbol: "XAU", open: o, high: h, low: l, close: cl });
  if (ins.error) return json({ ok: false, error: "db_write" }, 500);
  return json({ ok: true, day, stored: true });
});

function json(b: unknown, status = 200) {
  return new Response(JSON.stringify(b), { status, headers: { "content-type": "application/json" } });
}
