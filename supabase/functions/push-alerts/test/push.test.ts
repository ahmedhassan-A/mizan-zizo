import type { Spot, Pricing } from "../derive.ts";
import type { Rule } from "../evaluate.ts";
import test from "node:test";
import assert from "node:assert/strict";
import { readFileSync } from "node:fs";
import { ONE, parse, fromInt, div } from "../decimal.ts";
import { quoteOf, staleOf } from "../derive.ts";
import { evaluateRule } from "../evaluate.ts";
import { eligibleDevices, isUnregistered, alertMessage, confirmMessage } from "../recipients.ts";

const fixtures = JSON.parse(readFileSync(new URL("./parity.fixture.json", import.meta.url), "utf8"));
const TOL = ONE / 10n ** 18n; // 1e-18 EGP

test("parity with Dart-derived boards (all assets, all bases, 3 configs)", () => {
  let n = 0;
  for (const f of fixtures) {
    const spot: Spot = {
      xauUsd: parse(f.xau), xagUsd: parse(f.xag), usdEgp: parse(f.usdEgp),
      fxPerUsd: Object.fromEntries(Object.entries(f.perUsd).map(([k, v]) => [k, parse(v as string)])),
      capturedAtMs: 0,
    };
    const c: Pricing = { buyPct: parse(f.buyPct), scrapPct: parse(f.scrapPct), reservePct: parse(f.reservePct) };
    for (const [code, want] of Object.entries<any>(f.quotes)) {
      const q = quoteOf(code, spot, c)!;
      for (const k of ["raw", "buy", "sell"] as const) {
        if (want[k] === null) { assert.equal(q[k], null, `${code}.${k}`); continue; }
        const d = q[k]! - parse(want[k]);
        assert.ok((d < 0n ? -d : d) <= TOL, `${code}.${k} diff ${d}`);
        n++;
      }
    }
  }
  assert.ok(n >= 90, String(n));
});

const spot: Spot = { xauUsd: parse("2650.37"), xagUsd: parse("31.52"), usdEgp: parse("50.4321"), fxPerUsd: {}, capturedAtMs: 1_000_000 };
const rule = (o: Partial<Rule> = {}): Rule => ({ id: "r", owner_id: "u", asset_code: "GOLD_21", kind: "threshold", direction: "above",
  threshold_egp: "3000", basis: "raw", cooldown_min: 60, active: true, last_triggered_at: null, ...o });
const now = 1_000_000 + 60_000;
const thr = (r: Rule) => parse(r.threshold_egp!);

test("threshold fire is >= / <= and exact at the boundary", () => {
  const raw = quoteOf("GOLD_21", spot)!.raw!;
  const eq = (raw / ONE).toString();
  assert.equal(evaluateRule(rule({ threshold_egp: "3000" }), spot, now, parse("3000")).fire, true);
  assert.equal(evaluateRule(rule(), spot, now, raw).fire, true);
  assert.equal(evaluateRule(rule(), spot, now, raw + 1n).fire, false);
  assert.equal(evaluateRule(rule({ direction: "below" }), spot, now, raw).fire, true);
  assert.equal(evaluateRule(rule({ direction: "below" }), spot, now, raw - 1n).fire, false);
  assert.ok(eq);
});
test("outdated blocks, stale allowed", () => {
  assert.equal(staleOf(0, 16 * 60000), "stale");
  assert.equal(evaluateRule(rule(), spot, 1_000_000 + 7 * 3600_000, parse("1")).reason, "outdated");
  assert.equal(evaluateRule(rule(), spot, 1_000_000 + 3 * 3600_000, parse("1")).fire, true);
});
test("cooldown in whole minutes", () => {
  const last = new Date(now - 59 * 60000).toISOString();
  assert.equal(evaluateRule(rule({ last_triggered_at: last }), spot, now, parse("1")).reason, "cooldown");
  const last2 = new Date(now - 60 * 60000).toISOString();
  assert.equal(evaluateRule(rule({ last_triggered_at: last2 }), spot, now, parse("1")).fire, true);
});
test("changePct, inactive, bad rule, buy basis on currency never fire", () => {
  assert.equal(evaluateRule(rule({ kind: "changePct" }), spot, now, parse("1")).reason, "on-device-only");
  assert.equal(evaluateRule(rule({ active: false }), spot, now, parse("1")).fire, false);
  assert.equal(evaluateRule(rule({ direction: null }), spot, now, parse("1")).reason, "bad-rule");
  assert.equal(evaluateRule(rule(), spot, now, null).fire, false);
  assert.equal(evaluateRule(rule({ asset_code: "USD", basis: "buy" }), spot, now, parse("1")).reason, "basis-unavailable");
  assert.equal(evaluateRule(rule({ asset_code: "NOPE" }), spot, now, parse("1")).reason, "unknown-asset");
  assert.equal(evaluateRule(rule({ asset_code: "EUR" }), spot, now, parse("1")).reason, "basis-unavailable".replace("basis-unavailable", "basis-unavailable"));
});

test("recipients: owner match, confirmed, fresh only", () => {
  const t = Date.parse("2026-11-24T12:00:00Z");
  const iso = (ms: number) => new Date(ms).toISOString();
  const rows = [
    { token: "a", user_id: "u", confirmed_at: iso(t), last_seen_at: iso(t - 3600_000) },
    { token: "b", user_id: "other", confirmed_at: iso(t), last_seen_at: iso(t) },
    { token: "c", user_id: "u", confirmed_at: null, last_seen_at: iso(t) },
    { token: "d", user_id: "u", confirmed_at: iso(t), last_seen_at: iso(t - 25 * 3600_000) },
    { token: "e", user_id: "u", confirmed_at: iso(t), last_seen_at: iso(t + 3600_000) },
  ];
  assert.deepEqual(eligibleDevices(rows, "u", t).map((r) => r.token), ["a"]);
});
test("messages are data-only with uid; unregistered detection", () => {
  const m = alertMessage("tok", "u", "r", "GOLD_21") as any;
  assert.equal(m.data.uid, "u"); assert.equal(m.notification, undefined);
  assert.equal((confirmMessage("t", "u", "n") as any).data.kind, "confirm");
  assert.equal(isUnregistered(404, ""), true);
  assert.equal(isUnregistered(400, '{"error":{"details":[{"errorCode":"UNREGISTERED"}]}}'), true);
  assert.equal(isUnregistered(500, "internal"), false);
  assert.equal(div(fromInt(1), fromInt(4)), ONE / 4n);
});
