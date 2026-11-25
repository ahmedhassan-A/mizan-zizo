// Deno-only: drives the REAL index.ts request handler with a stubbed global fetch (no network, no real client calls).
// All env values and payloads are synthetic test values (no real secrets); globals are restored in the last test.
// Run: cd supabase/functions && deno test --lock=deno.lock --frozen --cached-only --allow-env --allow-read push-alerts/test/handler.deno.test.ts
import assert from "node:assert/strict";

// deno-lint-ignore no-explicit-any
const g = globalThis as any;
const realServe = g.Deno.serve;
let handler: ((req: Request) => Promise<Response>) | undefined;
g.Deno.serve = (h: (req: Request) => Promise<Response>) => { handler = h; return {}; };
Deno.env.set("SUPABASE_URL", "https://proj.example.test");
Deno.env.set("SUPABASE_SERVICE_ROLE_KEY", "service-role-test-key");
Deno.env.set("FCM_SERVICE_ACCOUNT", "{}");

const realFetch = globalThis.fetch;
const calls: string[] = [];
function stub(xauPrice: unknown, egp: unknown) {
  const now = new Date().toISOString();
  const day = now.slice(0, 10);
  const j = (b: unknown) => new Response(JSON.stringify(b), { status: 200, headers: { "content-type": "application/json" } });
  calls.length = 0;
  g.fetch = async (u: string | URL | Request) => {
    const url = String(u);
    calls.push(url);
    if (url.includes("/price/XAU")) return j({ price: xauPrice, updatedAt: now });
    if (url.includes("/price/XAG")) return j({ price: 51.25, updatedAt: now });
    if (url.includes("frankfurter")) {
      return j([{ quote: "EGP", rate: egp, date: day }, { quote: "EUR", rate: 0.86, date: day }, { quote: "SAR", rate: 3.75, date: day },
        { quote: "GBP", rate: 0.76, date: day }, { quote: "AED", rate: 3.67, date: day }, { quote: "KWD", rate: 0.31, date: day }]);
    }
    if (url.includes("/rest/v1/rpc/push_cron_ok")) return j(true);
    return j([]); // any other call (rules read, FCM, token) answers empty; the test inspects which were made
  };
}
const evaluateReq = () => new Request("https://fn.example.test/", {
  method: "POST", headers: { "x-push-secret": "s".repeat(40), "content-type": "application/json" }, body: JSON.stringify({ mode: "evaluate" }),
});
const sideEffectCalls = () => calls.filter((u) => u.includes("/rest/v1/alerts") || u.includes("/rest/v1/push_eval_cursor") || u.includes("/rest/v1/device_tokens") || u.includes("fcm.googleapis.com") || u.includes("oauth2.googleapis.com"));

await import("../index.ts");

Deno.test("control: a VALID spot reaches the rules read (harness really exercises evaluate)", async () => {
  stub(4100.5, 48.5);
  const res = await handler!(evaluateReq());
  const body = await res.json();
  assert.notEqual(body.skipped, "no_fresh_spot");
  assert.ok(sideEffectCalls().length > 0, "valid spot should proceed to read cursor/rules");
});

for (const [name, xau, egp] of [["zero XAU", 0, 48.5], ["negative XAU", -4100, 48.5], ["negative EGP", 4100, -48.5], ["zero EGP", 4100, 0]] as const) {
  Deno.test(`bad spot (${name}): handler skips; no rules/cursor/device/FCM call is made`, async () => {
    stub(xau, egp);
    const res = await handler!(evaluateReq());
    assert.equal(res.status, 200);
    assert.deepEqual(await res.json(), { ok: true, skipped: "no_fresh_spot" });
    assert.deepEqual(sideEffectCalls(), []);
  });
}
Deno.test("restore globals (fetch, Deno.serve) and synthetic env", () => {
  g.fetch = realFetch;
  g.Deno.serve = realServe;
  for (const k of ["SUPABASE_URL", "SUPABASE_SERVICE_ROLE_KEY", "FCM_SERVICE_ACCOUNT"]) Deno.env.delete(k);
  assert.equal(globalThis.fetch, realFetch);
  assert.equal(g.Deno.serve, realServe);
});
