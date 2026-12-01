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

import { readAllRules, budgetExhausted, RULES_PAGE, RULES_MAX, EVAL_BUDGET_MS } from "../evaluate.ts";

test("traversal: reads every page in order until a short page (F8: no rule skipped by a fixed window)", async () => {
  const mk = (n: number, tag: string) => Array.from({ length: n }, (_, i) => ({ id: `${tag}-${i}` }) as any);
  const pages: Record<number, any[]> = { 0: mk(RULES_PAGE, "a"), [RULES_PAGE]: mk(RULES_PAGE, "b"), [2 * RULES_PAGE]: mk(7, "c") };
  const calls: [number, number][] = [];
  const r = await readAllRules(async (from, to) => { calls.push([from, to]); return { rows: pages[from] ?? [], error: false }; });
  assert.equal(r.error, false);
  assert.equal(r.capped, false);
  assert.equal(r.rules.length, 2 * RULES_PAGE + 7);
  assert.equal(r.rules[0].id, "a-0");
  assert.equal(r.rules[RULES_PAGE].id, "b-0");
  assert.equal(r.rules[2 * RULES_PAGE].id, "c-0");
  assert.deepEqual(calls, [[0, RULES_PAGE - 1], [RULES_PAGE, 2 * RULES_PAGE - 1], [2 * RULES_PAGE, 3 * RULES_PAGE - 1]]);
});

test("traversal: single partial page means one fetch, no extra requests", async () => {
  let calls = 0;
  const r = await readAllRules(async () => { calls++; return { rows: [{ id: "x" } as any], error: false }; });
  assert.equal(calls, 1);
  assert.equal(r.rules.length, 1);
  assert.equal(r.capped, false);
});

test("traversal: empty first page yields no rules and no error", async () => {
  const r = await readAllRules(async () => ({ rows: [], error: false }));
  assert.equal(r.rules.length, 0);
  assert.equal(r.error, false);
});

test("traversal: hard cap at RULES_MAX stops the run and reports capped", async () => {
  let calls = 0;
  const r = await readAllRules(async () => { calls++; return { rows: Array.from({ length: RULES_PAGE }, (_, i) => ({ id: `r-${i}` }) as any), error: false }; });
  assert.equal(calls, RULES_MAX / RULES_PAGE);
  assert.equal(r.rules.length, RULES_MAX);
  assert.equal(r.capped, true);
  assert.equal(r.error, false);
});

test("traversal: a page error aborts immediately and keeps already-read rows flagged", async () => {
  let calls = 0;
  const r = await readAllRules(async () => { calls++; return calls === 2 ? { rows: [], error: true } : { rows: Array.from({ length: RULES_PAGE }, () => ({ id: "z" }) as any), error: false }; });
  assert.equal(calls, 2);
  assert.equal(r.error, true);
  assert.equal(r.rules.length, RULES_PAGE);
});

test("budget: exhausted only strictly after EVAL_BUDGET_MS", () => {
  assert.equal(budgetExhausted(1000, 1000 + EVAL_BUDGET_MS), false);
  assert.equal(budgetExhausted(1000, 1000 + EVAL_BUDGET_MS + 1), true);
  assert.equal(EVAL_BUDGET_MS, 40000);
  assert.equal(RULES_MAX, 10000);
});

import { runWindow, passCompleted, mergeByKey, nextCursor } from "../evaluate.ts";
import type { EvalCursor } from "../evaluate.ts";

// In-memory mirror of the production query semantics: rows sorted by (owner_id, id), keyset filter strictly after cursor.
async function simulate(totalRules: number, visitsPerRun: number) {
  const rules = Array.from({ length: totalRules }, (_, i) => ({
    owner_id: `owner-${String(Math.floor(i / 10)).padStart(4, "0")}`, id: `rule-${String(i).padStart(5, "0")}`,
  })) as any[];
  rules.sort((a, b) => a.owner_id === b.owner_id ? (a.id < b.id ? -1 : 1) : (a.owner_id < b.owner_id ? -1 : 1));
  let cursor: EvalCursor | null = null;
  const visited = new Set<string>();
  const budget = { ms: 0 };
  const runs: { evaluated: number; timedOut: boolean; capped: boolean }[] = [];
  const MAX_RUNS = Math.ceil(totalRules / visitsPerRun) + 3;
  for (let run = 0; run < MAX_RUNS && (run === 0 || cursor !== null || visited.size < totalRules); run++) {
    let windowRows = rules.filter((r) => !cursor || r.owner_id > cursor.ownerId || (r.owner_id === cursor.ownerId && r.id > cursor.ruleId));
    let capped = false;
    if (windowRows.length > RULES_MAX) { windowRows = windowRows.slice(0, RULES_MAX); capped = true; }
    if (windowRows.length === 0 && cursor) { cursor = null; windowRows = rules; } // wrap
    budget.ms = 0;
    const t0 = 0;
    const outcome = await runWindow(windowRows, t0, () => budget.ms, async (r) => {
      budget.ms += Math.ceil(EVAL_BUDGET_MS / visitsPerRun);
      visited.add(`${r.owner_id}/${r.id}`);
    });
    runs.push({ evaluated: outcome.evaluated, timedOut: outcome.timedOut, capped });
    cursor = nextCursor(outcome.lastKey ?? cursor, passCompleted(outcome.timedOut, capped));
  }
  return { visited, runs, rules };
}

test("F8 fairness: constrained budget — every rule is eventually served across runs, including the tail", async () => {
  const { visited, runs, rules } = await simulate(2500, 800);
  assert.equal(visited.size, 2500, "every rule evaluated across repeated budgeted runs");
  assert.ok(runs.some((r) => r.timedOut), "at least one run hit the budget");
  const tail = rules[rules.length - 1];
  assert.ok(visited.has(`${tail.owner_id}/${tail.id}`), "tail rule served");
  assert.ok(runs.length <= Math.ceil(2500 / 800) + 1, "converges without idle runs");
});

test("F8 fairness: table beyond the 10000 read cap is still fully served across runs", async () => {
  const { visited, runs } = await simulate(12000, 3000);
  assert.equal(visited.size, 12000);
  assert.ok(runs.some((r) => r.capped), "cap actually hit in this scenario");
});

test("mergeByKey: interleaves two sorted windows in (owner_id, id) order", () => {
  const mk = (owner: string, id: string) => ({ owner_id: owner, id } as any);
  const merged = mergeByKey([mk("o1", "r5"), mk("o1", "r9")], [mk("o1", "r7"), mk("o2", "r1")]);
  assert.deepEqual(merged.map((r) => `${r.owner_id}/${r.id}`), ["o1/r5", "o1/r7", "o1/r9", "o2/r1"]);
});

test("adversarial ids: punctuation, quotes, backslashes and long ids merge unchanged (no filter grammar involved)", () => {
  const nasty = ['a,"b', "x\\y", "(z)", "q');drop--", "r.".repeat(1200)];
  const a = nasty.map((id) => ({ owner_id: "o1", id }) as any).sort((x, y) => x.id < y.id ? -1 : 1);
  const b = [{ owner_id: "o2", id: "plain" } as any];
  const merged = mergeByKey(a, b);
  assert.equal(merged.length, nasty.length + 1);
  for (const id of nasty) assert.ok(merged.some((r) => r.id === id), `id survives: ${id.slice(0, 20)}`);
  const sorted = [...nasty].sort();
  assert.deepEqual(merged.slice(0, -1).map((r) => r.id), sorted, "plain string order preserved");
});

test("nextCursor/passCompleted semantics (cap is never a completed pass)", () => {
  assert.equal(nextCursor({ ownerId: "o1", ruleId: "r9" }, true), null, "completed pass wraps to the top");
  assert.equal(nextCursor({ ownerId: "o1", ruleId: "r9" }, false)?.ruleId, "r9", "incomplete pass resumes after the last evaluated rule");
  assert.equal(passCompleted(false, true), false, "a capped read is never a completed pass");
  assert.equal(passCompleted(true, false), false);
  assert.equal(passCompleted(false, false), true);
});

test("source guard: the entrypoint never interpolates cursor values into PostgREST or-grammar", () => {
  const src = readFileSync(new URL("../index.ts", import.meta.url), "utf8");
  assert.ok(!src.includes("cursorFilter"), "raw cursor filter grammar must stay removed");
  const ors = src.match(/\.or\(/g) ?? [];
  assert.ok(ors.length <= 1, "only the claim's constant cooldown or-clause may remain");
});

import { visitRule } from "../evaluate.ts";
import type { VisitOps, VisitCounts } from "../evaluate.ts";

const NOW = Date.parse("2026-11-22T12:00:00Z");
const freshSpot: Spot = {
  xauUsd: parse("2650.37"), xagUsd: parse("31.2"), usdEgp: parse("50.4321"),
  fxPerUsd: {}, capturedAtMs: NOW,
};
const fireRule: Rule = {
  id: "r1", owner_id: "owner-1", asset_code: "GOLD_21", kind: "threshold", direction: "above",
  threshold_egp: "100", basis: "raw", cooldown_min: 60, active: true, last_triggered_at: null,
};
const dev = (token: string) => ({ token, user_id: "owner-1", confirmed_at: new Date(NOW - 3600e3).toISOString(), last_seen_at: new Date(NOW - 60e3).toISOString() });
const zeroCounts = (): VisitCounts => ({ fired: 0, sent: 0, dropped: 0, reverted: 0, noDevice: 0, claimLost: 0, why: {} });
const ops = (over: Partial<VisitOps>): VisitOps => ({
  fetchDevices: async () => [dev("tok-1")],
  claim: async () => true,
  send: async () => ({ ok: true }),
  dropToken: async () => {},
  revert: async () => true,
  ...over,
});

test("handler: no-fire verdict counts the reason and never touches devices", async () => {
  const counts = zeroCounts();
  let devCalls = 0;
  await visitRule({ ...fireRule, threshold_egp: "99999999" }, freshSpot, NOW, ops({ fetchDevices: async () => { devCalls++; return []; } }), counts);
  assert.equal(counts.why["no-cross"], 1);
  assert.equal(devCalls, 0);
  assert.equal(counts.fired, 0);
});

test("handler: no eligible device does not burn the cooldown claim", async () => {
  const counts = zeroCounts();
  let claims = 0;
  await visitRule(fireRule, freshSpot, NOW, ops({ fetchDevices: async () => [], claim: async () => { claims++; return true; } }), counts);
  assert.equal(counts.noDevice, 1);
  assert.equal(claims, 0);
  assert.equal(counts.fired, 0);
});

test("handler: lost claim (overlap) sends nothing", async () => {
  const counts = zeroCounts();
  let sends = 0;
  await visitRule(fireRule, freshSpot, NOW, ops({ claim: async () => false, send: async () => { sends++; return { ok: true }; } }), counts);
  assert.equal(counts.claimLost, 1);
  assert.equal(sends, 0);
  assert.equal(counts.fired, 0);
});

test("handler: successful send counts fired+sent and never reverts", async () => {
  const counts = zeroCounts();
  let reverts = 0;
  await visitRule(fireRule, freshSpot, NOW, ops({ revert: async () => { reverts++; return true; } }), counts);
  assert.deepEqual([counts.fired, counts.sent, counts.reverted], [1, 1, 0]);
  assert.equal(reverts, 0);
});

test("handler: unregistered token is dropped, other failures revert the claim", async () => {
  const counts = zeroCounts();
  const dropped: string[] = [];
  let reverts = 0;
  await visitRule(fireRule, freshSpot, NOW, ops({
    fetchDevices: async () => [dev("tok-dead"), dev("tok-broken")],
    send: async (token) => token === "tok-dead" ? { ok: false, unregistered: true } : { ok: false },
    dropToken: async (t) => { dropped.push(t); },
    revert: async () => { reverts++; return true; },
  }), counts);
  assert.deepEqual(dropped, ["tok-dead"]);
  assert.equal(counts.dropped, 1);
  assert.equal(counts.sent, 0);
  assert.equal(counts.reverted, 1, "every send failed: claim returned so the next run retries");
  assert.equal(reverts, 1);
});

test("handler: throw from send is treated as failure and reverted", async () => {
  const counts = zeroCounts();
  await visitRule(fireRule, freshSpot, NOW, ops({ send: async () => { throw new Error("network"); } }), counts);
  assert.deepEqual([counts.fired, counts.sent, counts.reverted], [1, 0, 1]);
});

import { selectWindow, persistCursor, cursorTransportable, ruleServable, nextScanState, windowAfter, CURSOR_TRANSPORT_MAX } from "../eval_runner.ts";
import type { EvalClient, CursorFetch, ScanState } from "../eval_runner.ts";
import type { EvalCursor } from "../evaluate.ts";
import { readAllRules as readAllRules2 } from "../evaluate.ts";

// Fake client driving the REAL selectWindow/persistCursor paths (not helper re-implementations).
function fakeClient(over: Partial<EvalClient> & { fetch: CursorFetch }): EvalClient & { calls: string[] } {
  const calls: string[] = [];
  const ok = { rules: [{ id: "r1", owner_id: "o1" } as any], error: false, capped: false };
  return {
    calls,
    fetchCursor: async () => { calls.push("fetch"); return over.fetch; },
    recreateCursorRow: async () => { calls.push("recreate"); return over.recreateCursorRow?.() ?? true; },
    readWindow: async (cur, offset) => { calls.push(`read:${cur?.ruleId ?? "top"}@${offset}`); return over.readWindow ? over.readWindow(cur, offset) : ok; },
    writeCursor: async (v, next, offset) => { calls.push(`write:v${v}->${next?.ruleId ?? "null"}@${offset}`); return over.writeCursor?.(v, next, offset) ?? "written"; },
  };
}

test("runner: cursor read error degrades to top read, no write allowed, state reported", async () => {
  const cl = fakeClient({ fetch: { kind: "error" } });
  const sel = await selectWindow(cl);
  assert.equal(sel.cursorRead, "read-error");
  assert.equal(sel.writeAllowed, false);
  assert.deepEqual(cl.calls, ["fetch", "read:top@0"]);
  assert.equal(await persistCursor(cl, sel, { cursor: { ownerId: "o1", ruleId: "r1" }, offset: 0 }), "skipped");
});

test("runner: missing singleton is recreated and re-read for its version; recreate failure disables the write", async () => {
  const cl = fakeClient({ fetch: { kind: "no-row" } });
  let n = 0;
  cl.fetchCursor = async () => { n++; cl.calls.push("fetch"); return n === 1 ? { kind: "no-row" } : { kind: "ok", cursor: null, offset: 0, version: 0 }; };
  const sel = await selectWindow(cl);
  assert.equal(sel.cursorRead, "no-row-recreated");
  assert.equal(sel.prevVersion, 0);
  assert.equal(sel.writeAllowed, true);
  const cl2 = fakeClient({ fetch: { kind: "no-row" }, recreateCursorRow: async () => false });
  const sel2 = await selectWindow(cl2);
  assert.equal(sel2.cursorRead, "no-row-create-failed");
  assert.equal(await persistCursor(cl2, sel2, { cursor: null, offset: 0 }), "skipped");
});

test("runner: empty resume window (tail deleted/deactivated) wraps BUT keeps the read version, so the CAS matches", async () => {
  const cl = fakeClient({ fetch: { kind: "ok", cursor: { ownerId: "o9", ruleId: "r9" }, offset: 0, version: 41 },
    readWindow: async (cur) => cur === null
      ? { rules: [{ id: "r1", owner_id: "o1" } as any], error: false, capped: false }
      : { rules: [], error: false, capped: false } });
  const sel = await selectWindow(cl);
  assert.equal(sel.prevVersion, 41, "version preserved across wrap");
  assert.equal(sel.cursorRead, "ok-wrapped");
  assert.deepEqual(cl.calls, ["fetch", "read:r9@0", "read:top@0"]);
  assert.equal(await persistCursor(cl, sel, { cursor: null, offset: 0 }), "written");
  assert.ok(cl.calls.includes("write:v41->null@0"));
});

test("runner: version-CAS outcomes surfaced distinctly; never an id in the write", async () => {
  const base = { fetch: { kind: "ok", cursor: null, offset: 0, version: 7 } as CursorFetch };
  for (const [out, want] of [["written", "written"], ["cas-lost", "cas-lost"], ["write-error", "write-error"]] as const) {
    const cl = fakeClient({ ...base, writeCursor: async () => out });
    const sel = await selectWindow(cl);
    assert.equal(await persistCursor(cl, sel, { cursor: { ownerId: "o1", ruleId: "r2" }, offset: 0 }), want);
  }
});

test("runner: transport measured in UTF-8 BYTES, not JS length (multibyte id over the byte limit)", () => {
  // 300 Arabic-Indic digits: 300 UTF-16 units but 600 bytes -> untransportable despite "short" length.
  const multibyte = { ownerId: "o1", ruleId: "١".repeat(300) };
  assert.equal(multibyte.ruleId.length < CURSOR_TRANSPORT_MAX, true, "char count alone would pass");
  assert.equal(cursorTransportable(multibyte), false, "byte count must fail it");
  assert.equal(cursorTransportable({ ownerId: "o1", ruleId: "alert-1732435200123456" }), true);
});

test("runner: oversized next cursor is never stored (wrap written instead), offset reset", async () => {
  const huge: EvalCursor = { ownerId: "o1", ruleId: "y".repeat(CURSOR_TRANSPORT_MAX) };
  const cl = fakeClient({ fetch: { kind: "ok", cursor: null, offset: 0, version: 3 } });
  const sel = await selectWindow(cl);
  assert.equal(await persistCursor(cl, sel, { cursor: huge, offset: 9 }), "reset-oversize");
  assert.deepEqual(cl.calls.filter((c) => c.startsWith("write")), ["write:v3->null@0"], "wrap persisted, oversized id never sent");
});

// Stateful end-to-end: real selectWindow + windowAfter + nextScanState + persistCursor over an
// in-memory table, mimicking the entrypoint's run loop (budget cut => timedOut). When
// failOnOversizeKey is set, reads carrying an untransportable key fail, like a URL that is too long.
function tableSim(table: any[], opts: { failOnOversizeKey?: boolean } = {}) {
  const state = { stored: null as EvalCursor | null, offset: 0, version: 0 };
  const reports: string[] = [];
  const reads: string[] = [];
  const served: string[] = [];
  const skippedIds = new Set<string>();
  const cl: EvalClient = {
    fetchCursor: async () => ({ kind: "ok", cursor: state.stored, offset: state.offset, version: state.version }),
    recreateCursorRow: async () => true,
    readWindow: async (cur, offset) => {
      reads.push(`${cur?.ruleId?.slice(0, 12) ?? "top"}@${offset}`);
      if (cur && opts.failOnOversizeKey && !cursorTransportable(cur)) return { rules: [], error: true, capped: false };
      if (cur === null) {
        return await readAllRules2(async (from, to) => ({ rows: table.slice(offset + from, offset + to + 1), error: false }));
      }
      const fetchA = async (from: number, to: number) => ({
        rows: table.filter((r) => r.owner_id === cur.ownerId && r.id > cur.ruleId).slice(from, to + 1), error: false });
      const fetchB = async (from: number, to: number) => ({
        rows: table.filter((r) => r.owner_id > cur.ownerId).slice(from, to + 1), error: false });
      return await windowAfter(cur, offset, 1000, fetchA, fetchB);
    },
    writeCursor: async (v, next, offset) => {
      if (v !== state.version) return "cas-lost";
      state.stored = next; state.offset = offset; state.version++;
      return "written";
    },
  };
  async function run(budget: number, timedOut = false) {
    const sel = await selectWindow(cl);
    assert.equal(sel.read.error, false);
    const servable = sel.read.rules.filter((r: any) => ruleServable(r));
    for (const r of sel.read.rules) if (!ruleServable(r)) skippedIds.add(r.id);
    const visited = servable.slice(0, timedOut ? budget : servable.length);
    for (const r of visited) served.push(r.id);
    const step = nextScanState({
      prev: { cursor: sel.prevCursor, offset: sel.prevOffset },
      windowRules: sel.read.rules, capped: sel.read.capped, timedOut,
      visitedKeys: visited.map((r: any) => ({ ownerId: r.owner_id, ruleId: r.id })),
    });
    const w = await persistCursor(cl, sel, step.next);
    reports.push(`${sel.cursorRead}/${step.note}/${w}`);
    return step;
  }
  return { state, reports, reads, served, run, skipped: () => skippedIds.size };
}

test("runner: poisoned stored cursor breaks the resume READ, recovers via version-CAS, no re-poisoning", async () => {
  const table = Array.from({ length: 12 }, (_, i) => ({ owner_id: "o1", id: `r${String(i).padStart(3, "0")}` }) as any);
  const sim = tableSim(table, { failOnOversizeKey: true });
  sim.state.stored = { ownerId: "o1", ruleId: "x,".repeat(5000) }; // hostile poison
  sim.state.version = 100;
  for (let r = 0; r < 3; r++) await sim.run(12);
  assert.equal(sim.reports[0], "resume-read-failed/wrap-completed/written", `run 1 still evaluates and clears the poison, got ${sim.reports[0]}`);
  assert.ok(!sim.reports.slice(1).some((r) => r.includes("failed")), "no re-poisoning after recovery");
  assert.equal(sim.state.stored, null, "cursor no longer poisoned");
  assert.equal(new Set(sim.served).size, 12, "every rule served despite the poison");
});

test("runner: oversized table row is skipped (labeled limitation), neighbors served", async () => {
  const table = [
    { owner_id: "o1", id: "r001" },
    { owner_id: "o1", id: "y".repeat(2000) }, // malicious client write: never a cursor target
    { owner_id: "o1", id: "r099" },
  ] as any[];
  const sim = tableSim(table);
  await sim.run(10);
  assert.deepEqual([...new Set(sim.served)].sort(), ["r001", "r099"], "transportable neighbors served");
  assert.equal(sim.skipped(), 1, "oversized row reported as skipped, never blocking");
});

test("runner: timeout mid-window keeps servable rows reachable (offset counts ONLY the contiguous oversized prefix)", async () => {
  const table = [
    ...[1, 2, 3, 4, 5].map((i) => ({ owner_id: "o1", id: `r00${i}` })),
    { owner_id: "o1", id: "zz" + "q".repeat(600) },
    { owner_id: "o1", id: "zz" + "q".repeat(601) },
    { owner_id: "o2", id: "r100" },
  ] as any[];
  const sim = tableSim(table);
  const step1 = await sim.run(3, true); // budget cut after r003
  assert.deepEqual(step1.next, { cursor: { ownerId: "o1", ruleId: "r003" }, offset: 0 },
    "r004/r005 are servable but unvisited: the offset must NOT skip them");
  const step2 = await sim.run(2, true); // budget cut after r005
  assert.deepEqual(step2.next, { cursor: { ownerId: "o1", ruleId: "r005" }, offset: 2 },
    "the 2 oversized rows right after r005 ARE the contiguous prefix: skipped positionally");
  assert.equal(sim.reads[sim.reads.length - 1], "r003@0");
  const step3 = await sim.run(10);
  assert.equal(step3.note, "wrap-completed");
  assert.equal(sim.reads[sim.reads.length - 1], "r005@2", "offset rides the resume read");
  assert.deepEqual([...new Set(sim.served)].sort(), ["r001", "r002", "r003", "r004", "r005", "r100"],
    "every servable rule served, none starved behind the offset");
  assert.equal(sim.skipped(), 2);
});

test("runner: 10k oversized head + normal tail — capped all-oversized windows still advance the scan", async () => {
  const block = Array.from({ length: 10001 }, (_, i) => ({
    owner_id: "o0", id: "b".repeat(600) + String(i).padStart(6, "0"),
  }) as any);
  const tail = [1, 2, 3].map((i) => ({ owner_id: "o2", id: `r00${i}` }) as any);
  const sim = tableSim([...block, ...tail]);
  const step1 = await sim.run(1000);
  assert.equal(sim.reports[0], "ok/scan-advanced/written", `run 1 capped on the block, got ${sim.reports[0]}`);
  assert.equal(step1.next.offset, 10000, "scan advanced by the full capped window without a transportable key");
  assert.equal(step1.next.cursor, null, "key stays null; offset carries the position");
  const step2 = await sim.run(1000);
  assert.equal(step2.note, "wrap-completed", "run 2 scans past the block remnant and completes the pass over the tail");
  assert.deepEqual([...new Set(sim.served)].sort(), ["r001", "r002", "r003"], "normal tail reached after the hostile block");
  assert.equal(sim.skipped(), 10001, "every oversized row reported, none claimed served");
  assert.equal(sim.state.stored, null, "wrapped after the completed pass");
});

test("runWindow: a throwing rule is counted, does not abort the run, and the cursor moves past it", async () => {
  const mk = (id: string): Rule => ({ ...fireRule, id });
  const rules = [mk("a"), mk("b"), mk("c")];
  const seen: string[] = [];
  const out = await runWindow(rules, 0, () => 0, async (r) => {
    seen.push(r.id);
    if (r.id === "b") throw new Error("network down");
  });
  assert.deepEqual(seen, ["a", "b", "c"], "rules behind the thrower are still visited");
  assert.equal(out.errors, 1);
  assert.equal(out.evaluated, 3);
  assert.equal(out.timedOut, false);
  assert.deepEqual(out.lastKey, { ownerId: "owner-1", ruleId: "c" });
});
