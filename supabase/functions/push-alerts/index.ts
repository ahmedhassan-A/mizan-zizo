// Push sender (FCM HTTP v1). NOT DEPLOYED, NOT RUN: needs the FCM service identity (Supabase function secret FCM_SERVICE_ACCOUNT)
// (function secret). Cron auth is a vault secret checked via public.push_cron_ok (no env secret). Secrets live only in Supabase function secrets, never in the app or repo.
// Modes:
//   {mode:"challenge", token}  user JWT required. Issues a 10-min nonce for the caller's OWN unconfirmed device row and sends it via FCM.
//   {mode:"evaluate"}          header x-push-secret required (cron). Evaluates server-supported threshold rules and sends data-only alerts
//                              to confirmed, fresh devices of the rule owner only. changePct rules are on-device only.
import { createClient } from "npm:@supabase/supabase-js@2.119.2";
import { parse } from "./decimal.ts";
import type { Dec } from "./decimal.ts";
import type { Spot } from "./derive.ts";
import { readAllRules, runWindow, visitRule, RULES_PAGE } from "./evaluate.ts";
import { selectWindow, persistCursor, ruleServable, windowAfter, nextScanState } from "./eval_runner.ts";
import type { Rule, EvalCursor, VisitCounts } from "./evaluate.ts";
import type { EvalClient } from "./eval_runner.ts";
import { alertMessage, confirmMessage, eligibleDevices, isUnregistered } from "./recipients.ts";

const sb = () => createClient(Deno.env.get("SUPABASE_URL")!, Deno.env.get("SUPABASE_SERVICE_ROLE_KEY")!);
const json = (b: unknown, status = 200) => new Response(JSON.stringify(b), { status, headers: { "content-type": "application/json" } });

// ---- FCM auth (service account JWT -> access token, cached per isolate)
let cached: { tok: string; exp: number } | null = null;
const b64u = (u: Uint8Array) => btoa(String.fromCharCode(...u)).replace(/\+/g, "-").replace(/\//g, "_").replace(/=+$/, "");
async function fcmAccess(sa: { client_email: string; private_key: string }): Promise<string> {
  if (cached && cached.exp > Date.now() + 60000) return cached.tok;
  const enc = new TextEncoder();
  const now = Math.floor(Date.now() / 1000);
  const head = b64u(enc.encode(JSON.stringify({ alg: "RS256", typ: "JWT" })));
  const claim = b64u(enc.encode(JSON.stringify({
    iss: sa.client_email, scope: "https://www.googleapis.com/auth/firebase.messaging",
    aud: "https://oauth2.googleapis.com/token", iat: now, exp: now + 3600,
  })));
  const pem = sa.private_key.replace(/-----[^-]+-----/g, "").replace(/\s+/g, "");
  const key = await crypto.subtle.importKey("pkcs8", Uint8Array.from(atob(pem), (c) => c.charCodeAt(0)),
    { name: "RSASSA-PKCS1-v1_5", hash: "SHA-256" }, false, ["sign"]);
  const sig = new Uint8Array(await crypto.subtle.sign("RSASSA-PKCS1-v1_5", key, enc.encode(`${head}.${claim}`)));
  const r = await fetch("https://oauth2.googleapis.com/token", {
    method: "POST", headers: { "content-type": "application/x-www-form-urlencoded" },
    body: new URLSearchParams({ grant_type: "urn:ietf:params:oauth:grant-type:jwt-bearer", assertion: `${head}.${claim}.${b64u(sig)}` }),
  });
  if (!r.ok) throw new Error("fcm_auth");
  const j = await r.json();
  cached = { tok: j.access_token, exp: Date.now() + (j.expires_in ?? 3000) * 1000 };
  return cached.tok;
}

async function fcmSend(message: unknown): Promise<{ ok: boolean; unregistered: boolean; status: number }> {
  const raw = Deno.env.get("FCM_SERVICE_ACCOUNT");
  const project = Deno.env.get("FCM_PROJECT_ID") ?? "mizan-515708";
  if (!raw) throw new Error("missing_fcm_secret");
  const tok = await fcmAccess(JSON.parse(raw));
  const r = await fetch(`https://fcm.googleapis.com/v1/projects/${project}/messages:send`, {
    method: "POST", headers: { authorization: `Bearer ${tok}`, "content-type": "application/json" },
    body: JSON.stringify({ message }),
  });
  const body = r.ok ? "" : await r.text();
  return { ok: r.ok, unregistered: !r.ok && isUnregistered(r.status, body), status: r.status };
}

// ---- spot (same sources and staleness limits as the app)
async function getSpot(): Promise<Spot | null> {
  const [x, g, fx] = await Promise.all([
    fetch("https://api.gold-api.com/price/XAU"), fetch("https://api.gold-api.com/price/XAG"),
    fetch("https://api.frankfurter.dev/v2/rates?base=USD&quotes=EGP,EUR,SAR,GBP,AED,KWD"),
  ]);
  if (!x.ok || !g.ok || !fx.ok) return null;
  const [xj, gj, fj] = [await x.json(), await g.json(), await fx.json()];
  const at = Math.min(Date.parse(xj.updatedAt), Date.parse(gj.updatedAt));
  if (!Number.isFinite(at) || Date.now() - at > 6 * 3600_000) return null;
  const per: Record<string, Dec> = {};
  let usdEgp: Dec | null = null;
  let oldestFx = Infinity;
  for (const r of fj as { quote: string; rate: number; date: string }[]) {
    oldestFx = Math.min(oldestFx, Date.parse(r.date));
    if (r.quote === "EGP") usdEgp = parse(String(r.rate));
    else per[r.quote] = parse(String(r.rate));
  }
  if (!usdEgp || Date.now() - oldestFx > 5 * 86400_000) return null;
  return { xauUsd: parse(String(xj.price)), xagUsd: parse(String(gj.price)), usdEgp, fxPerUsd: per, capturedAtMs: at };
}

async function challenge(req: Request, body: { token?: string }) {
  const jwt = (req.headers.get("authorization") ?? "").replace(/^Bearer /i, "");
  const c = sb();
  const u = await c.auth.getUser(jwt);
  if (u.error || !u.data.user || u.data.user.is_anonymous) return json({ ok: false }, 401);
  const token = body.token ?? "";
  const row = await c.from("device_tokens").select("token,user_id,confirmed_at,challenge_expires_at").eq("token", token).maybeSingle();
  // Same answer for "not yours" and "missing": no oracle for other users' tokens.
  if (!row.data || row.data.user_id !== u.data.user.id || row.data.confirmed_at) return json({ ok: false }, 404);
  // Rate limit: one challenge per minute per device (nonce lives 10 min).
  if (row.data.challenge_expires_at && Date.parse(row.data.challenge_expires_at) - Date.now() > 9 * 60000) return json({ ok: false, error: "rate" }, 429);
  const n = await c.rpc("device_issue_challenge", { p_token: token });
  if (n.error || !n.data) return json({ ok: false }, 404);
  const r = await fcmSend(confirmMessage(token, u.data.user.id, n.data as string));
  if (r.unregistered) await c.from("device_tokens").delete().eq("token", token);
  return json({ ok: r.ok });
}

async function evaluate() {
  const c = sb();
  const spot = await getSpot();
  if (!spot) return json({ ok: true, skipped: "no_fresh_spot" });
  // Paged read in a stable order (owner_id, id); a persisted cursor resumes where the last run stopped,
  // so repeated budgeted runs serve the tail eventually instead of starving it (F8).
  const t0 = Date.now();
  // Migration 0022 must be applied before deploying this function version. Until it is, the cursor
  // read fails; in that gap we still alert (from the top, like the pre-cursor version) but never write.
  // States are reported distinctly: read-error (migration/table absent), no-row-recreated (singleton
  // missing: recreated, races ignored), or ok.
  // Cursor choreography (eval_runner.ts, node-tested): which window runs, what is reported,
  // when the cursor may be written. Query construction stays here over the real client.
  // Resume after the cursor WITHOUT PostgREST or-grammar (alerts.id is client-chosen text; raw
  // interpolation can alter/break the shared query). Two parameterized queries instead:
  // A = same owner, id > cursor id (bounded by the 200-alerts-per-user server cap, one page);
  // B = owner_id > cursor owner (paged keyset via .gt with a parameterized value). Merged in memory.
  const COLS = "id,owner_id,asset_code,kind,direction,threshold_egp,basis,cooldown_min,active,last_triggered_at";
  const readTop = () => readAllRules(async (from: number, to: number) => {
    const pg = await c.from("alerts").select(COLS)
      .eq("active", true).eq("kind", "threshold").order("owner_id").order("id").range(from, to);
    return { rows: (pg.data as Rule[]) ?? [], error: !!pg.error };
  });
  const readTopOffset = (offset: number) => readAllRules(async (from: number, to: number) => {
    const pg = await c.from("alerts").select(COLS)
      .eq("active", true).eq("kind", "threshold").order("owner_id").order("id").range(offset + from, offset + to);
    return { rows: (pg.data as Rule[]) ?? [], error: !!pg.error };
  });
  const client: EvalClient = {
    fetchCursor: async () => {
      const r = await c.from("push_eval_cursor").select("owner_id,rule_id,scan_offset,version").eq("id", 1).maybeSingle();
      if (r.error) return { kind: "error" };
      if (!r.data) return { kind: "no-row" };
      return {
        kind: "ok",
        version: Number(r.data.version ?? 0),
        offset: Number(r.data.scan_offset ?? 0),
        cursor: r.data.owner_id ? { ownerId: String(r.data.owner_id), ruleId: String(r.data.rule_id) } : null,
      };
    },
    recreateCursorRow: async () => {
      const ins = await c.from("push_eval_cursor").upsert({ id: 1 }, { onConflict: "id", ignoreDuplicates: true });
      return !ins.error;
    },
    readWindow: async (cur: EvalCursor | null, offset: number) => {
      if (cur === null) return offset === 0 ? await readTop() : await readTopOffset(offset);
      // Shared qA/qB + scan-offset window logic (eval_runner.windowAfter, node-tested).
      const fetchA = async (from: number, to: number) => {
        const pg = await c.from("alerts").select(COLS)
          .eq("active", true).eq("kind", "threshold").eq("owner_id", cur.ownerId).gt("id", cur.ruleId).order("id").range(from, to);
        return { rows: (pg.data as Rule[]) ?? [], error: !!pg.error };
      };
      const fetchB = async (from: number, to: number) => {
        const pg = await c.from("alerts").select(COLS)
          .eq("active", true).eq("kind", "threshold").gt("owner_id", cur.ownerId).order("owner_id").order("id").range(from, to);
        return { rows: (pg.data as Rule[]) ?? [], error: !!pg.error };
      };
      return await windowAfter(cur, offset, RULES_PAGE, fetchA, fetchB);
    },
    // Version-CAS: the predicate carries only the numeric version, never a client-chosen id.
    writeCursor: async (prevVersion: number, next: EvalCursor | null, offset: number) => {
      const done = await c.from("push_eval_cursor").update({
        owner_id: next?.ownerId ?? null, rule_id: next?.ruleId ?? null, scan_offset: offset,
        version: prevVersion + 1, updated_at: new Date().toISOString(),
      }).eq("id", 1).eq("version", prevVersion).select("id");
      return done.error ? "write-error" : (done.data?.length ?? 0) > 0 ? "written" : "cas-lost";
    },
  };
  const sel = await selectWindow(client);
  if (sel.read.error) return json({ ok: false, error: "db_read" }, 500);
  // Rows with untransportable keys (a client wrote an oversized id) can never be a cursor target;
  // serving them would pin every run to a wrap and starve the tail. Skip and report them.
  const skippedOversize = sel.read.rules.filter((r) => !ruleServable(r)).length;
  const rules = { data: sel.read.rules.filter((r) => ruleServable(r)) };
  const now = Date.now();
  let fired = 0, sent = 0, dropped = 0, reverted = 0, noDevice = 0, claimLost = 0;
  const why: Record<string, number> = {};
  const counts: VisitCounts = { fired, sent, dropped, reverted, noDevice, claimLost, why };
  const outcome = await runWindow(rules.data as Rule[], t0, () => Date.now(), async (r: Rule, now: number) => {
    const nowIso = new Date(now).toISOString();
    const cutoffIso = new Date(now - r.cooldown_min * 60000).toISOString();
    await visitRule(r, spot, now, {
      fetchDevices: async (ownerId) => (await c.from("device_tokens").select("token,user_id,confirmed_at,last_seen_at").eq("user_id", ownerId)).data ?? [],
      claim: async (rule, nIso, cIso) => {
        const cl = await c.from("alerts").update({ last_triggered_at: nIso })
          .eq("id", rule.id).eq("owner_id", rule.owner_id).or(`last_triggered_at.is.null,last_triggered_at.lte.${cIso}`).select("id");
        return !cl.error && (cl.data?.length ?? 0) > 0;
      },
      send: async (token, ownerId, ruleId, assetCode) => await fcmSend(alertMessage(token, ownerId, ruleId, assetCode)),
      dropToken: async (token) => { await c.from("device_tokens").delete().eq("token", token); },
      revert: async (rule, nIso) => {
        const back = await c.from("alerts").update({ last_triggered_at: rule.last_triggered_at })
          .eq("id", rule.id).eq("owner_id", rule.owner_id).eq("last_triggered_at", nIso);
        return !back.error;
      },
    }, counts);
    fired = counts.fired; sent = counts.sent; dropped = counts.dropped; reverted = counts.reverted; noDevice = counts.noDevice; claimLost = counts.claimLost;
  });
  const timedOut = outcome.timedOut;
  // Persist where the next run resumes, with scan progress decoupled from delivery
  // (eval_runner.nextScanState, node-tested): the key moves to the last rule actually EVALUATED,
  // and scan_offset counts only already-transported untransportable rows behind it, so a window
  // that is entirely oversized still advances the scan instead of replaying itself forever.
  const visitedKeys = (rules.data as Rule[]).slice(0, outcome.evaluated)
    .map((r) => ({ ownerId: r.owner_id, ruleId: r.id }));
  const step = nextScanState({
    prev: { cursor: sel.prevCursor, offset: sel.prevOffset },
    windowRules: sel.read.rules, capped: sel.read.capped, timedOut, visitedKeys,
  });
  const cursorWrite = await persistCursor(client, sel, step.next);
  await c.rpc("device_purge_stale");
  return json({ ok: true, rules: rules.data.length, evaluated: outcome.evaluated, capped: sel.read.capped, fired, sent, dropped, reverted, noDevice, claimLost, why, timedOut, resumedFrom: sel.prevCursor, nextCursor: (cursorWrite === "written" || cursorWrite === "reset-oversize") ? step.next.cursor : "not-written", scanOffset: step.next.offset, scanNote: step.note, cursorRead: sel.cursorRead, cursorWrite, skippedOversize });
}

Deno.serve(async (req: Request) => {
  if (req.method !== "POST") return json({ ok: false }, 405);
  let body: { mode?: string; token?: string } = {};
  try { body = await req.json(); } catch { /* empty */ }
  try {
    if (body.mode === "challenge") return await challenge(req, body);
    if (body.mode === "evaluate") {
      const given = req.headers.get("x-push-secret") ?? "";
      const chk = given ? await sb().rpc("push_cron_ok", { p: given }) : null;
      if (!chk || chk.error || chk.data !== true) return json({ ok: false }, 401);
      return await evaluate();
    }
  } catch (_) { return json({ ok: false, error: "internal" }, 500); }
  return json({ ok: false }, 400);
});
