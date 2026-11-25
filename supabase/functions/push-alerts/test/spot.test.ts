import test from "node:test";
import assert from "node:assert/strict";
import { readFileSync } from "node:fs";
import { getSpot } from "../spot.ts";

const NOW = Date.parse("2026-11-25T12:00:00Z");
const fresh = new Date(NOW - 60_000).toISOString();
const day = "2026-11-25";
const jsonRes = (body: unknown, ok = true) => ({ ok, json: async () => body }) as unknown as Response;
function fakeFetch(xj: unknown, gj: unknown, fj: unknown): typeof fetch {
  return (async (u: string | URL | Request) => {
    const url = String(u);
    if (url.includes("/price/XAU")) return jsonRes(xj);
    if (url.includes("/price/XAG")) return jsonRes(gj);
    return jsonRes(fj);
  }) as unknown as typeof fetch;
}
const fx = (...a: unknown[]) => { const egp = a.length ? a[0] : 48.5; return [
  { quote: "EGP", rate: egp, date: day }, { quote: "EUR", rate: 0.86, date: day },
  { quote: "SAR", rate: 3.75, date: day }, { quote: "GBP", rate: 0.76, date: day },
  { quote: "AED", rate: 3.67, date: day }, { quote: "KWD", rate: 0.31, date: day },
]; };
const metal = (price: unknown, updatedAt: string = fresh) => ({ price, updatedAt });
const spot = (xj: unknown, gj: unknown, fj: unknown) => getSpot(fakeFetch(xj, gj, fj), NOW);

test("valid upstream bodies build a spot (numbers and numeric strings, unchanged behaviour)", async () => {
  const s = await spot(metal(4100.5), metal(51.25), fx());
  assert.ok(s && s.xauUsd > 0n && s.xagUsd > 0n && s.usdEgp > 0n);
  assert.equal(Object.keys(s.fxPerUsd).length, 5);
  assert.ok(await spot(metal("4100.5"), metal("51.25"), fx("48.5")));
});

test("non-ok upstream, stale metal timestamp, stale or junk fx date, missing EGP give no spot", async () => {
  const old = new Date(NOW - 7 * 3600_000).toISOString();
  assert.equal(await spot(metal(4100, old), metal(51), fx()), null);
  assert.equal(await spot(metal(4100), metal(51), fx().map((r) => ({ ...r, date: "2026-11-01" }))), null);
  assert.equal(await spot(metal(4100), metal(51), fx().map((r) => ({ ...r, date: "not-a-date" }))), null);
  assert.equal(await spot(metal(4100), metal(51), fx().filter((r) => r.quote !== "EGP")), null);
  const notOk = (async () => jsonRes({}, false)) as unknown as typeof fetch;
  assert.equal(await getSpot(notOk, NOW), null);
});

const BAD: [string, unknown][] = [["zero", 0], ["negative", -4100], ["NaN", NaN], ["Infinity", Infinity], ["null", null],
  ["undefined", undefined], ["string junk", "abc"], ["exponent form", 1e21], ["tiny exponent", 1e-7], ["object", {}],
  ["tiny decimal that truncates to 0", "0.00000000000000000000000000001"], ["negative string", "-1"]];
for (const [name, bad] of BAD) {
  test(`XAU ${name}: no spot, run cannot reach alerts`, async () => {
    assert.equal(await spot(metal(bad), metal(51), fx()), null);
  });
  test(`XAG ${name}: no spot`, async () => {
    assert.equal(await spot(metal(4100), metal(bad), fx()), null);
  });
  test(`EGP rate ${name}: no spot`, async () => {
    assert.equal(await spot(metal(4100), metal(51), fx(bad)), null);
  });
  test(`non-EGP fx rate ${name}: no spot`, async () => {
    const rows = fx().map((r) => (r.quote === "EUR" ? { ...r, rate: bad } : r));
    assert.equal(await spot(metal(4100), metal(51), rows), null);
  });
}

test("malformed fx body (not an array) gives no spot", async () => {
  assert.equal(await spot(metal(4100), metal(51), { error: "x" }), null);
});

test("a null spot returns before any rule is read, so nothing is sent and no cooldown is burned (index.ts structure)", () => {
  const src = readFileSync(new URL("../index.ts", import.meta.url), "utf8");
  const i = src.indexOf("const spot = await getSpot();");
  assert.ok(i > 0);
  const next = src.slice(i, i + 160);
  assert.match(next, /if \(!spot\) return json\(\{ ok: true, skipped: "no_fresh_spot" \}\)/);
  assert.ok(src.indexOf("readAllRules", i) > i + next.indexOf("no_fresh_spot"));
});
