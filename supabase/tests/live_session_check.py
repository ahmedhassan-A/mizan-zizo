#!/usr/bin/env python3
"""Live check through the real HTTP API (GoTrue + PostgREST) with two real sessions.
Env: SUPABASE_URL, SUPABASE_PUBLISHABLE_KEY, TEST_A_EMAIL, TEST_B_EMAIL, TEST_PASSWORD_FILE.
Test users must use a reserved non-deliverable domain (example.invalid) and are deleted afterwards.
Every row this script writes is deleted at the end (also on failure)."""
import json, os, sys, urllib.request, urllib.error

URL = os.environ['SUPABASE_URL'].rstrip('/')
KEY = os.environ['SUPABASE_PUBLISHABLE_KEY']
PW = open(os.environ['TEST_PASSWORD_FILE']).read().strip()

def call(method, path, token=None, body=None, prefer=None):
    h = {'apikey': KEY, 'Content-Type': 'application/json'}
    if token: h['Authorization'] = 'Bearer ' + token
    if prefer: h['Prefer'] = prefer
    req = urllib.request.Request(URL + path, method=method, headers=h,
                                 data=json.dumps(body).encode() if body is not None else None)
    try:
        with urllib.request.urlopen(req, timeout=30) as r:
            t = r.read().decode(); return r.status, (json.loads(t) if t else None)
    except urllib.error.HTTPError as e:
        t = e.read().decode()
        try: return e.code, json.loads(t)
        except Exception: return e.code, t

def login(email):
    s, j = call('POST', '/auth/v1/token?grant_type=password', body={'email': email, 'password': PW})
    assert s == 200, ('login failed', s)
    return j['access_token'], j['user']['id']

ta, ua = login(os.environ['TEST_A_EMAIL'])
tb, ub = login(os.environ['TEST_B_EMAIL'])
res = []
def check(name, ok): res.append((name, bool(ok))); print(('PASS ' if ok else 'FAIL ') + name)

bag = lambda i, **k: dict(id=i, asset_code='GOLD_21', weight_grams=10, paid_egp_per_gram=3000, bought_at='2026-01-01T00:00:00Z', **k)
rows = {
 'bags': (bag('live1'), {'note': 'x'}),
 'goals': ({'id': 'live1', 'metal': 'GOLD', 'target_grams': 50}, {'name': 'x'}),
 'sales': ({'id': 'live1', 'bag_id': 'b', 'asset_code': 'GOLD_21', 'sold_grams': 1, 'gross_egp': 10, 'cost_basis_egp': 5, 'realized_profit_egp': 5, 'sold_at': '2026-01-01T00:00:00Z'}, {'gross_egp': 11}),
 'alerts': ({'id': 'live1', 'asset_code': 'GOLD_21', 'kind': 'threshold', 'direction': 'above', 'threshold_egp': 100}, {'active': False}),
 'zakat_records': ({'id': 'live1', 'saved_at': '2026-01-01T00:00:00Z', 'due_text': 'x', 'reached': True, 'report_json': {'v': 1}}, {'due_text': 'y'}),
}
try:
    for t, (row, patch) in rows.items():
        q = f'/rest/v1/{t}?id=eq.live1'
        s, _ = call('POST', f'/rest/v1/{t}', ta, row, 'return=minimal'); check(f'{t}: A insert own', s in (200, 201))
        s, j = call('GET', q, ta); check(f'{t}: A reads own', s == 200 and len(j) == 1 and j[0]['owner_id'] == ua)
        s, _ = call('POST', f'/rest/v1/{t}', ta, dict(row, id='x1', owner_id=ub), 'return=minimal'); check(f'{t}: A insert as B rejected', s in (401, 403))
        s, j = call('GET', q, tb); check(f'{t}: B cannot read A row', s == 200 and j == [])
        s, j = call('PATCH', q, tb, patch, 'return=representation'); check(f'{t}: B cannot update A row', (s == 200 and j == []) or s >= 400)
        s, j = call('DELETE', q, tb, None, 'return=representation'); check(f'{t}: B cannot delete A row', (s in (200, 204) and not j) or s >= 400)
        s, j = call('GET', q, ta); check(f'{t}: A row intact after B attempts', s == 200 and len(j) == 1)
        s, _ = call('POST', f'/rest/v1/{t}', tb, row, 'return=minimal'); check(f'{t}: B same-id insert is B own row (no collision)', s in (200, 201))
        s, j = call('GET', q, tb); check(f'{t}: B sees only own', s == 200 and len(j) == 1 and j[0]['owner_id'] == ub)
        s, j = call('GET', q, ta); check(f'{t}: A still sees own', s == 200 and len(j) == 1 and j[0]['owner_id'] == ua)
        s, j = call('PATCH', q, ta, {'owner_id': ub}, 'return=representation'); check(f'{t}: A cannot reassign owner', s >= 400)
        s, j = call('PATCH', q, ta, patch, 'return=representation')
        if t == 'zakat_records': check(f'{t}: A cannot edit own snapshot', s >= 400)
        else: check(f'{t}: A can update own', s == 200 and len(j) == 1)
        s, j = call('GET', f'/rest/v1/{t}?id=eq.live1', None); check(f'{t}: anon cannot read', s >= 400 or j == [])
        s, _ = call('POST', f'/rest/v1/{t}', None, dict(row, id='anon1'), 'return=minimal'); check(f'{t}: anon cannot insert', s >= 400)
finally:
    for t in rows:
        for tok in (ta, tb):
            call('DELETE', f'/rest/v1/{t}?id=in.(live1,x1,anon1)', tok)
    left = 0
    for t in rows:
        for tok in (ta, tb):
            s, j = call('GET', f'/rest/v1/{t}?select=id', tok); left += len(j) if isinstance(j, list) else 99
    print('rows left after cleanup:', left)
bad = [n for n, ok in res if not ok]
print(f'{len(res) - len(bad)}/{len(res)} passed'); print('FAILED:', bad)
sys.exit(1 if bad or left else 0)
