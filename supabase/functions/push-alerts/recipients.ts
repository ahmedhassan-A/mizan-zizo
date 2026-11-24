export interface DeviceRow { token: string; user_id: string; confirmed_at: string | null; last_seen_at: string }
export const FRESH_MS = 24 * 3600 * 1000;

/** Only confirmed, recently seen devices of the rule's own owner ever receive an alert. */
export function eligibleDevices(rows: DeviceRow[], ownerId: string, nowMs: number): DeviceRow[] {
  return rows.filter((r) =>
    r.user_id === ownerId && r.confirmed_at !== null &&
    nowMs - Date.parse(r.last_seen_at) <= FRESH_MS && nowMs >= Date.parse(r.last_seen_at) - 60000);
}

/** Data-only payloads. Every message carries the intended uid so the device can fence by account. */
export const confirmMessage = (token: string, uid: string, nonce: string) =>
  ({ token, data: { kind: "confirm", uid, nonce }, android: { priority: "HIGH" } });
export const alertMessage = (token: string, uid: string, ruleId: string, asset: string) =>
  ({ token, data: { kind: "alert", uid, rule: ruleId, asset }, android: { priority: "HIGH" } });

export const isUnregistered = (status: number, body: string) =>
  status === 404 || /UNREGISTERED|registration-token-not-registered/.test(body);
