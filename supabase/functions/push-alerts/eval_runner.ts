// Cursor choreography for push-alerts evaluate: read-window selection with graceful degradation
// and CAS persist, behind a minimal injectable client so node tests drive the REAL decision paths.
// Query construction (A/B keyset) stays in the Deno entrypoint; everything about WHICH read runs,
// what gets reported, and when the cursor may be written lives here.
import type { EvalCursor, ReadResult } from "./evaluate.ts";

export type CursorFetch =
  | { kind: "error" }                       // table/migration absent or unreadable
  | { kind: "no-row" }                      // singleton row missing
  | { kind: "ok"; cursor: EvalCursor | null };

export interface EvalClient {
  fetchCursor(): Promise<CursorFetch>;
  recreateCursorRow(): Promise<boolean>;
  readTop(): Promise<ReadResult>;
  readAfter(cur: EvalCursor): Promise<ReadResult>;
  writeCursorCas(prev: EvalCursor | null, next: EvalCursor | null): Promise<"written" | "cas-lost" | "write-error">;
  /** Unconditional reset (no id in the filter): the only safe way past a poisoned cursor,
   *  whose own value may be too large to transport inside a CAS predicate. */
  resetCursor(next: EvalCursor | null): Promise<"written" | "write-error">;
}

/** Above this combined key length the value is not transported again (URL limits); the app only
 *  ever generates ~22-char "alert-<microseconds>" ids, so this bounds transport, not user data. */
export const CURSOR_TRANSPORT_MAX = 512;
export function cursorTransportable(cur: EvalCursor | null): boolean {
  return cur === null || cur.ownerId.length + cur.ruleId.length <= CURSOR_TRANSPORT_MAX;
}

export interface WindowSelection {
  read: ReadResult;
  /** The cursor value this run started from (CAS precondition); null = fresh pass. */
  prevCursor: EvalCursor | null;
  /** Distinct states: ok | no-row-recreated | no-row-create-failed | read-error | resume-read-failed. */
  cursorRead: string;
  /** Whether a cursor write is allowed at the end of this run. */
  writeAllowed: boolean;
}

/** Picks this run's rule window. Never hard-fails alerting on cursor problems:
 *  unreadable/absent cursor or a failed resume read (e.g. oversized client id breaking the
 *  transport) degrades to a from-the-top pass with the cursor left un-advanced rather than
 *  a repeated 500 that denies every tenant their alerts. */
export async function selectWindow(client: EvalClient): Promise<WindowSelection> {
  const cur = await client.fetchCursor();
  if (cur.kind === "error") {
    return { read: await client.readTop(), prevCursor: null, cursorRead: "read-error", writeAllowed: false };
  }
  if (cur.kind === "no-row") {
    if (await client.recreateCursorRow()) {
      return { read: await client.readTop(), prevCursor: null, cursorRead: "no-row-recreated", writeAllowed: true };
    }
    return { read: await client.readTop(), prevCursor: null, cursorRead: "no-row-create-failed", writeAllowed: false };
  }
  if (cur.cursor === null) {
    return { read: await client.readTop(), prevCursor: null, cursorRead: "ok", writeAllowed: true };
  }
  const resumed = await client.readAfter(cur.cursor);
  if (!resumed.error) {
    // Cursor at/past the tail (or its rows went inactive): wrap to the top for this run.
    if (resumed.rules.length === 0) {
      return { read: await client.readTop(), prevCursor: null, cursorRead: "ok", writeAllowed: true };
    }
    return { read: resumed, prevCursor: cur.cursor, cursorRead: "ok", writeAllowed: true };
  }
  // Resume read failed (oversized id, transport limit, ...): serve from the top this run.
  // The poison must then be CLEARED by persistCursor via resetCursor (no id in the request);
  // a plain CAS would carry the same oversized value and fail again, re-poisoning every run.
  return { read: await client.readTop(), prevCursor: cur.cursor, cursorRead: "resume-read-failed", writeAllowed: true };
}

/** Where the next cursor lands, with poisoning recovery and re-poison prevention.
 *  Outcomes: written | reset-written | reset-oversize | cas-lost | write-error | skipped. */
export async function persistCursor(
  client: EvalClient, sel: WindowSelection, next: EvalCursor | null,
): Promise<string> {
  if (!sel.writeAllowed) return "skipped";
  // Never store a key we cannot transport next run.
  if (!cursorTransportable(next)) {
    const r = sel.cursorRead === "resume-read-failed" ? await client.resetCursor(null) : await client.writeCursorCas(sel.prevCursor, null);
    return r === "written" ? "reset-oversize" : r;
  }
  if (sel.cursorRead === "resume-read-failed") {
    return (await client.resetCursor(next)) === "written" ? "reset-written" : "write-error";
  }
  return await client.writeCursorCas(sel.prevCursor, next);
}

