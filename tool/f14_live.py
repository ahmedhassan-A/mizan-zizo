#!/usr/bin/env python3
"""F14 live checks (migration 0021) through the real PostgREST API with ONE synthetic account (B), on the DEV project.
Env: SUPABASE_URL, SUPABASE_PUBLISHABLE_KEY, TEST_B_EMAIL, TEST_PASSWORD_FILE. Prints PASS/FAIL and the exact HTTP error shape; cleans up its rows."""
import json, os, sys, urllib.request, urllib.error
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
    res.append(ok); print(('PASS ' if ok else 'FAIL ') + n + ('' if ok else ' | ' + str(det)[:200]))
def push(changes): return call('POST', '/rest/v1/rpc/sync_push', {'changes': changes}, tb)
A = {'asset_code': 'GOLD_21', 'kind': 'threshold', 'direction': 'above', 'threshold_egp': '100000'}
dele = lambda i, pad=0: {'tbl': 'alerts', 'op': 'delete', 'id': i, 'base_rev': 1, **({'row': {'p': 'a' * pad}} if pad else {})}
s, d = push([{'tbl': 'alerts', 'op': 'insert', 'id': 'f14live', 'row': A}]); chk('normal push ok', s == 200 and d.get('ok') is True, (s, d))
s, d = push([dele('x%d' % i) for i in range(500)]); chk('500 changes ok', s == 200 and d.get('ok') is True, (s, d))
s, d = push([dele('x%d' % i) for i in range(501)])
print('SHAPE 501 ->', s, json.dumps(d, ensure_ascii=False)[:300])
chk('501 changes: HTTP 4xx, code 54000, message starts sync_cap_changes', s >= 400 and isinstance(d, dict) and d.get('code') == '54000' and str(d.get('message', '')).startswith('sync_cap_changes'), (s, d))
s, d = push([dele('p', 140000)])
print('SHAPE big change ->', s, json.dumps(d, ensure_ascii=False)[:300])
chk('oversize change: 54000 sync_cap_change', s >= 400 and d.get('code') == '54000' and 'sync_cap_change' in d.get('message', ''), (s, d))
s, d = push([dele('q%d' % i, 120000) for i in range(9)])
print('SHAPE big payload ->', s, json.dumps(d, ensure_ascii=False)[:300])
chk('oversize payload: 54000 sync_cap_payload', s >= 400 and d.get('code') == '54000' and 'sync_cap_payload' in d.get('message', ''), (s, d))
rep = {'saved_at': '2026-11-01T00:00:00Z', 'due_text': 'x', 'reached': True, 'report_json': {'v': 1, 'm': 1, 'pad': 'a' * 70000}}
s, d = push([{'tbl': 'alerts', 'op': 'insert', 'id': 'f14live2', 'row': A}, {'tbl': 'zakat_records', 'op': 'insert', 'id': 'zbig', 'row': rep}])
print('SHAPE big report ->', s, json.dumps(d, ensure_ascii=False)[:300])
chk('oversize report: error 23514 and whole push rolled back', s >= 400 and d.get('code') == '23514', (s, d))
s, d = call('GET', '/rest/v1/alerts?select=id&id=like.f14live*', None, tb); ids = sorted(x['id'] for x in d) if s == 200 else d
chk('only the first normal alert exists (rollback proven)', ids == ['f14live'], ids)
s, d = call('DELETE', '/rest/v1/alerts?id=like.f14live*', None, tb, {'Prefer': 'return=minimal'}); chk('cleanup alerts', s in (200, 204), (s, d))
s, d = call('GET', '/rest/v1/alerts?select=id', None, tb); chk('no alerts left', s == 200 and d == [], (s, d))
s, d = call('GET', '/rest/v1/zakat_records?select=id', None, tb); chk('no zakat rows left', s == 200 and d == [], (s, d))
print(f'{sum(res)}/{len(res)} passed'); sys.exit(0 if all(res) else 1)
