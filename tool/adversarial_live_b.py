#!/usr/bin/env python3
"""Second adversarial pass (migration 0019) using ONE synthetic account (B). Env as adversarial_live.py. Leaves no rows (cleans up)."""
import json, os, sys, urllib.request, urllib.error, secrets
U = os.environ['SUPABASE_URL']; K = os.environ['SUPABASE_PUBLISHABLE_KEY']; PW = open(os.environ['TEST_PASSWORD_FILE']).read().strip()
def call(method, path, body=None, tok=None, extra=None):
    h = {'apikey': K, 'Content-Type': 'application/json'}
    if tok: h['Authorization'] = 'Bearer ' + tok
    if extra: h.update(extra)
    r = urllib.request.Request(U + path, data=None if body is None else json.dumps(body).encode(), headers=h, method=method)
    try:
        with urllib.request.urlopen(r, timeout=60) as f:
            t = f.read().decode(); return f.status, (json.loads(t) if t else None)
    except urllib.error.HTTPError as e:
        t = e.read().decode()
        try: return e.code, json.loads(t)
        except Exception: return e.code, t
s, d = call('POST', '/auth/v1/token?grant_type=password', {'email': os.environ['TEST_B_EMAIL'], 'password': PW}); tb = d['access_token']
res = []
def chk(n, ok, det=''):
    res.append(ok); print(('PASS ' if ok else 'FAIL ') + n + ('' if ok else ' | ' + str(det)[:160]))
S = '/rest/v1/'; M = {'Prefer': 'return=minimal'}
sid = 'sale' + secrets.token_hex(3)
s, d = call('POST', S + 'sales', {'id': sid, 'bag_id': 'b', 'asset_code': 'GOLD_21', 'sold_grams': 1, 'gross_egp': 100, 'cost_basis_egp': 90, 'realized_profit_egp': 10, 'sold_at': '2026-09-01T00:00:00Z'}, tb, M)
chk('owner can insert a sale', s in (200, 201, 204), (s, d))
s, d = call('PATCH', S + f'sales?id=eq.{sid}', {'gross_egp': 999999}, tb, {'Prefer': 'return=representation'})
chk('owner PATCH on sales is refused', s >= 400 or d == [], (s, d))
s, d = call('GET', S + f'sales?id=eq.{sid}&select=gross_egp', None, tb)
chk('sale figures unchanged', s == 200 and len(d) == 1 and float(d[0]['gross_egp']) == 100.0, (s, d))
s, d = call('DELETE', S + f'sales?id=eq.{sid}', None, tb, M); chk('owner can still delete own sale (sync delete path)', s in (200, 204), (s, d))
rows = [{'id': f'cap{i}', 'asset_code': 'GOLD_21', 'kind': 'threshold', 'direction': 'above', 'threshold_egp': 100000 + i} for i in range(200)]
s, d = call('POST', S + 'alerts', rows, tb, M); chk('200 alerts accepted (cap boundary)', s in (200, 201, 204), (s, d))
s, d = call('POST', S + 'alerts', {'id': 'cap200', 'asset_code': 'GOLD_21', 'kind': 'threshold', 'direction': 'above', 'threshold_egp': 1}, tb, M)
chk('201st alert refused by server cap', s >= 400, (s, d))
s, d = call('DELETE', S + 'alerts?id=like.cap*', None, tb, M); chk('cleanup alerts', s in (200, 204), (s, d))
s, d = call('GET', S + 'alerts?select=id', None, tb); chk('no rows left', s == 200 and d == [], (s, d))
print(f'{sum(res)}/{len(res)} passed'); sys.exit(0 if all(res) else 1)
