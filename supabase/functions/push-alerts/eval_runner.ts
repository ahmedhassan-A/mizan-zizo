// Cursor choreography for push-alerts evaluate (F8 fairness), node-tested behind an injectable client.
//
// Design: VERSION-CAS. The cursor row carries a numeric version; every write is
// `WHERE id=1 AND version=<read version>` with version+1. The CAS predicate therefore never
// contains a client-chosen id, so an oversized/malicious stored id can never break the write
// path, and concurrent runs are serialized by the version, not by comparing ids.
//
// Untransportable rows: a rule whose (owner_id, id) exceeds CURSOR_TRANSPORT_MAX can never be a
// cursor target. Such rows are NOT served by push (labeled limitation, reported as
// skippedOversize); excluding them lets the cursor advance past their position on transportable
// keys instead of pinning every run to a wrap that starves the tail.
import type { EvalCursor, ReadResult } from "./evaluate.ts";

export type CursorFetch =
  | { kind: "error" }                       // table/migration absent or unreadable
  | { kind: "no-row" }                      // singleton row missing
  | { kind: "ok"; cursor: EvalCursor | null; version: number };

export interface EvalClient {
  fetchCursor(): Promise<CursorFetch>;
  recreateCursorRow(): Promise<boolean>;
  readTop(): Promise<ReadResult>;
  readAfter(cur: EvalCursor): Promise<ReadResult>;
  /** Version-CAS write: prevVersion is the version this run read. Never carries an id. */
  writeCursor(prevVersion: number, next: EvalCursor | null): Promise<"written" | "cas-lost" | "write-error">;
}

/** Above this combined key length the value is not transported again (URL limits); the app only
 *  ever generates ~22-char "alert-<microseconds>" ids, so this bounds transport, not user data. */
export const CURSOR_TRANSPORT_MAX = 512;
export function cursorTransportable(cur: EvalCursor | null): boolean {
  return cur === null || cur.ownerId.length + cur.ruleId.length <= CURSOR_TRANSPORT_MAX;
}
export function ruleServable(r: { owner_id: string; id: string }): boolean {
  return r.owner_id.length + r.id.length <= CURSOR_TRANSPORT_MAX;
}

export interface WindowSelection {
  read: ReadResult;
  /** Cursor value this run started from (reporting only; CAS uses prevVersion). */
  prevCursor: EvalCursor | null;
  prevVersion: number;
  /** Distinct states: ok | no-row-recreated | no-row-create-failed | read-error | resume-read-failed. */
  cursorRead: string;
  writeAllowed: boolean;
}

/** Picks this run's rule window. Never hard-fails alerting on cursor problems: an unreadable or
 *  absent cursor, or a failed resume read (oversized id breaking transport), degrades to a
 *  from-the-top pass rather than a repeated 500 denying every tenant. On an empty resume window
 *  (tail deleted/deactivated) the run wraps to the top BUT keeps the version it read, so the
 *  end-of-run CAS still matches the stored row. */
export async function selectWindow(client: EvalClient): Promise<WindowSelection> {
  const cur = await client.fetchCursor();
  if (cur.kind === "error") {
    return { read: await client.readTop(), prevCursor: null, prevVersion: -1, cursorRead: "read-error", writeAllowed: false };
  }
  if (cur.kind === "no-row") {
    if (await client.recreateCursorRow()) {
      const again = await client.fetchCursor();
      if (again.kind === "ok") {
        return { read: await client.readTop(), prevCursor: null, prevVersion: again.version, cursorRead: "no-row-recreated", writeAllowed: true };
      }
      return { read: await client.readTop(), prevCursor: null, prevVersion: -1, cursorRead: "no-row-create-failed", writeAllowed: false };
    }
    return { read: await client.readTop(), prevCursor: null, prevVersion: -1, cursorRead: "no-row-create-failed", writeAllowed: false };
  }
  if (cur.cursor === null) {
    return { read: await client.readTop(), prevCursor: null, prevVersion: cur.version, cursorRead: "ok", writeAllowed: true };
  }
  const resumed = await client.readAfter(cur.cursor);
  if (!resumed.error) {
    if (resumed.rules.length === 0) {
      // Wrap: evaluate from the top, CAS still against the version we read.
      return { read: await client.readTop(), prevCursor: null, prevVersion: cur.version, cursorRead: "ok-wrapped", writeAllowed: true };
    }
    return { read: resumed, prevCursor: cur.cursor, prevVersion: cur.version, cursorRead: "ok", writeAllowed: true };
  }
  // Resume read failed (oversized id, transport limit): serve from the top; the version-CAS
  // write below clears the poison without ever transporting it.
  return { read: await client.readTop(), prevCursor: cur.cursor, prevVersion: cur.version, cursorRead: "resume-read-failed", writeAllowed: true };
}

/** Persists the next cursor. Outcomes: written | reset-oversize | cas-lost | write-error | skipped.
 *  An oversized next key is never stored; a wrap (null) is written instead so the next run does
 *  not re-read a window it cannot transport. */
export async function persistCursor(
  client: EvalClient, sel: WindowSelection, next: EvalCursor | null,
): Promise<string> {
  if (!sel.writeAllowed) return "skipped";
  if (!cursorTransportable(next)) {
    return (await client.writeCursor(sel.prevVersion, null)) === "written" ? "reset-oversize" : "write-error";
  }
  return await client.writeCursor(sel.prevVersion, next);
}
