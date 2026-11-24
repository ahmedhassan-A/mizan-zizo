// Fixed-point decimals (scale 1e28) with BigInt. Mirrors the app's Decimal use closely enough
// that boards agree to far below 1e-18 EGP; parity is checked against Dart-generated fixtures.
export const SCALE = 28n;
export const ONE = 10n ** SCALE;
export type Dec = bigint;

export function parse(s: string): Dec {
  const m = /^(-?)(\d+)(?:\.(\d+))?$/.exec(s.trim());
  if (!m) throw new Error("bad decimal");
  const frac = (m[3] ?? "").slice(0, Number(SCALE)).padEnd(Number(SCALE), "0");
  const v = BigInt(m[2]) * ONE + BigInt(frac || "0");
  return m[1] ? -v : v;
}
export const fromInt = (n: number): Dec => BigInt(n) * ONE;
export const mul = (a: Dec, b: Dec): Dec => (a * b) / ONE;
export const div = (a: Dec, b: Dec): Dec => {
  if (b === 0n) throw new Error("div by zero");
  return (a * ONE) / b;
};
export function toString(a: Dec, places = 12): string {
  const neg = a < 0n;
  const x = neg ? -a : a;
  const i = x / ONE;
  const f = (x % ONE).toString().padStart(Number(SCALE), "0").slice(0, places);
  return `${neg ? "-" : ""}${i}.${f}`;
}
