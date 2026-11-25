// Cursor choreography for push-alerts evaluate (F8 fairness), node-tested behind an injectable client.
//
// Design: VERSION-CAS. The cursor row carries a numeric version; every write is
// `WHERE id=1 AND version=<read version>` with version+1. The CAS predicate therefore never
// contains a client-chosen id, so an oversized/malicious stored id can never break the write
// path, and concurrent runs are serialized by the version, not by comparing ids.
//
// Scan progress is decoupled from delivery (reviewer 120): an all-oversized window, or a hostile
// oversized block ending at the read cap, contains no transportable key to advance to. The cursor
// row therefore also carries scan_offset: the count of already-transported UNTRANSPORTABLE rows in
// the keyset stream after the stored key. Only untransportable rows are ever counted, so a servable
// rule can never be skipped behind the offset, and every capped zero-delivery run still advances
// the scan (offset grows by the window size), bounding a hostile block of length B to
// ceil(B / window cap) extra runs. The offset is recounted behind the new key whenever a
// transportable rule is evaluated, and resets to 0 on wrap.
// Known limitation (labeled, not claimed as delivered): a rule inserted into a region already
// bypassed by scan_offset waits until the key advances past it or a pass wraps. And rules with
// untransportable keys are never served by push at all (reported as skippedOversize).
//
// Transport is measured in UTF-8 BYTES (TextEncoder), not JS string length: rule ids can hold
// arbitrary Unicode whose byte length exceeds its UTF-16 length, and URL percent-encoding inflates
// further; 512 bytes stays far under common URL limits (8 KB+) even fully percent-encoded.
import type { EvalCursor, ReadResult, Rule, Page } from "./evaluate.ts";
import { mergeByKey, RULES_MAX } from "./evaluate.ts";

export type CursorFetch =
  | { kind: "error" } // table/migration absent or unreadable
  | { kind: "no-row" } // singleton row missing
  | { kind: "ok"; cursor: EvalCursor | null; offset: number; version: number };

export interface EvalClient {
  fetchCursor(): Promise<CursorFetch>;
  recreateCursorRow(): Promise<boolean>;
  /** Keyset window after cur (from the top when null), skipping `offset` already-scanned
   *  untransportable rows. Offset applies with a null cursor too: a scan-advanced state can be
   *  (null, N) mid-block, and readTop-without-offset would replay the block forever. */
  readWindow(cur: EvalCursor | null, offset: number): Promise<ReadResult>;
  /** Version-CAS write: prevVersion is the version this run read. Never carries an id. */
  writeCursor(prevVersion: number, next: EvalCursor | null, offset: number): Promise<"written" | "cas-lost" | "write-error">;
}

/** Above this combined key size in UTF-8 bytes the value is not transported again (URL limits);
 *  the app only ever generates ~22-char ASCII "alert-<microseconds>" ids, so this bounds
 *  transport, not user data. NOTE: that audit covers the app generator only; nothing proves
 *  every legitimate existing/imported id fits, which is exactly why oversized rows are skipped
 *  and reported instead of rejected or claimed as served. */
export const CURSOR_TRANSPORT_MAX = 512;
const utf8 = new TextEncoder();
export function cursorTransportable(cur: EvalCursor | null): boolean {
  return cur === null || utf8.encode(cur.ownerId).length + utf8.encode(cur.ruleId).length <= CURSOR_TRANSPORT_MAX;
}
export function ruleServable(r: { owner_id: string; id: string }): boolean {
  return utf8.encode(r.owner_id).length + utf8.encode(r.id).length <= CURSOR_TRANSPORT_MAX;
}

export interface ScanState {
  cursor: EvalCursor | null;
  offset: number;
}

/** Pure next-state step over one read window. windowRules is the FULL ordered read window
 *  (including unservable rows); visitedKeys are the servable rules actually evaluated, in order. */
export function nextScanState(args: {
  prev: ScanState;
  windowRules: { id: string; owner_id: string }[];
  capped: boolean; // the read hit the window cap (more rows may exist after it)
  timedOut: boolean;
  visitedKeys: EvalCursor[];
}): { next: ScanState; wrap: boolean; note: string } {
  const { prev, windowRules, capped, timedOut, visitedKeys } = args;
  if (!timedOut && !capped) {
    // Complete pass over the stream's tail: wrap. Any oversized rows in this final window were
    // scanned and are re-skipped cheaply on later passes from the top.
    return { next: { cursor: null, offset: 0 }, wrap: true, note: "wrap-completed" };
  }
  if (timedOut && visitedKeys.length === 0) {
    // Nothing was scanned; writing any advancement would skip rows never transported.
    return { next: prev, wrap: false, note: "kept" };
  }
  if (visitedKeys.length > 0) {
    const lastKey = visitedKeys[visitedKeys.length - 1];
    // The offset is POSITIONAL in the stream after the new key, so it may only count the
    // CONTIGUOUS untransportable prefix immediately after that key: a servable-but-unvisited
    // row sitting between oversized ones would otherwise be skipped behind the offset and
    // starve. Anything past the first servable row is re-read next run (harmless re-scan).
    let past = false;
    let trailing = 0;
    for (const r of windowRules) {
      if (past) {
        if (ruleServable(r)) break;
        trailing++;
      }
      if (r.owner_id === lastKey.ownerId && r.id === lastKey.ruleId) past = true;
    }
    return { next: { cursor: lastKey, offset: trailing }, wrap: false, note: "written" };
  }
  // Capped, zero servable evaluations, not a pre-first-visit timeout: the whole window was
  // scanned and delivered nothing transportable. Advance the scan past it without moving the
  // key — monotone progress even against a single-owner 10k oversized block.
  return {
    next: { cursor: prev.cursor, offset: prev.offset + windowRules.length },
    wrap: false,
    note: "scan-advanced",
  };
}

/** The qA/qB keyset window read with scan-offset, shared by the Deno handler and the node tests
 *  so both run the SAME pagination logic. qA = same owner, id > key (one bounded fetch of
 *  offset + pageSize rows, first `offset` dropped locally — exactly how many the offset consumed
 *  is observable from what came back). qB = owner_id > key, paged, starting after the remaining
 *  offset. Parameterized fetchers keep PostGREST or-grammar out of client-chosen ids. */
export async function windowAfter(
  cur: EvalCursor,
  offset: number,
  pageSize: number,
  fetchA: (from: number, to: number) => Promise<Page>,
  fetchB: (from: number, to: number) => Promise<Page>,
): Promise<ReadResult> {
  const a = await fetchA(0, offset + pageSize - 1);
  if (a.error) return { rules: [], error: true, capped: false };
  const consumedA = Math.min(offset, a.rows.length);
  const aRows = a.rows.slice(consumedA);
  const skipB = offset - consumedA;
  const bRows: Rule[] = [];
  let capped = a.rows.length >= offset + pageSize; // qA itself may hold more beyond the fetch
  let from = skipB;
  for (;;) {
    const pg = await fetchB(from, from + pageSize - 1);
    if (pg.error) return { rules: [], error: true, capped: false };
    bRows.push(...pg.rows);
    if (pg.rows.length < pageSize) break;
    from += pageSize;
    if (bRows.length + aRows.length >= RULES_MAX) {
      capped = true;
      break;
    }
  }
  return { rules: mergeByKey(aRows, bRows), error: false, capped };
}

export interface WindowSelection {
  read: ReadResult;
  /** Cursor value this run started from (reporting only; CAS uses prevVersion). */
  prevCursor: EvalCursor | null;
  prevOffset: number;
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
    return { read: await client.readWindow(null, 0), prevCursor: null, prevOffset: 0, prevVersion: -1, cursorRead: "read-error", writeAllowed: false };
  }
  if (cur.kind === "no-row") {
    if (await client.recreateCursorRow()) {
      const again = await client.fetchCursor();
      if (again.kind === "ok") {
        return { read: await client.readWindow(null, 0), prevCursor: null, prevOffset: 0, prevVersion: again.version, cursorRead: "no-row-recreated", writeAllowed: true };
      }
      return { read: await client.readWindow(null, 0), prevCursor: null, prevOffset: 0, prevVersion: -1, cursorRead: "no-row-create-failed", writeAllowed: false };
    }
    return { read: await client.readWindow(null, 0), prevCursor: null, prevOffset: 0, prevVersion: -1, cursorRead: "no-row-create-failed", writeAllowed: false };
  }
  if (cur.cursor === null) {
    // A (null, N) state is a scan mid-block: the offset MUST ride along or the block replays.
    return { read: await client.readWindow(null, cur.offset), prevCursor: null, prevOffset: cur.offset, prevVersion: cur.version, cursorRead: "ok", writeAllowed: true };
  }
  const resumed = await client.readWindow(cur.cursor, cur.offset);
  if (!resumed.error) {
    if (resumed.rules.length === 0) {
      // Wrap: evaluate from the top, CAS still against the version we read.
      return { read: await client.readWindow(null, 0), prevCursor: null, prevOffset: 0, prevVersion: cur.version, cursorRead: "ok-wrapped", writeAllowed: true };
    }
    return { read: resumed, prevCursor: cur.cursor, prevOffset: cur.offset, prevVersion: cur.version, cursorRead: "ok", writeAllowed: true };
  }
  // Resume read failed (oversized id, transport limit): serve from the top; the version-CAS
  // write below clears the poison without ever transporting it.
  return { read: await client.readWindow(null, 0), prevCursor: cur.cursor, prevOffset: 0, prevVersion: cur.version, cursorRead: "resume-read-failed", writeAllowed: true };
}

/** Persists the next scan state. Outcomes: written | reset-oversize | cas-lost | write-error | skipped.
 *  An oversized next key is never stored; a wrap (null, offset 0) is written instead so the next
 *  run does not re-read a window it cannot transport. */
export async function persistCursor(
  client: EvalClient, sel: WindowSelection, next: ScanState,
): Promise<string> {
  if (!sel.writeAllowed) return "skipped";
  if (!cursorTransportable(next.cursor)) {
    return (await client.writeCursor(sel.prevVersion, null, 0)) === "written" ? "reset-oversize" : "write-error";
  }
  return await client.writeCursor(sel.prevVersion, next.cursor, next.offset);
}
