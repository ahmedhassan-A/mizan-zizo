#!/usr/bin/env python3
"""Concurrency check on DEV with synthetic A: N parallel sync_push of the same insert and the same compare-and-swap update. Env as f14_live.py (TEST_A_EMAIL). Self-cleaning (leaves tombstones for its ids)."""
import json, os, sys, urllib.request, urllib.error, threading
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
s, d = call('POST', '/auth/v1/token?grant_type=password', {'email': os.environ['TEST_A_EMAIL'], 'password': PW}); ta = d['access_token']
A = {'asset_code': 'GOLD_21', 'kind': 'threshold', 'direction': 'above', 'threshold_egp': '100000'}
def par(n, fn):
    out = [None] * n
    def w(i): out[i] = fn(i)
    th = [threading.Thread(target=w, args=(i,)) for i in range(n)]
    [t.start() for t in th]; [t.join() for t in th]; return out
res = []
def chk(n, ok, det=''):
    res.append(ok); print(('PASS ' if ok else 'FAIL ') + n + ('' if ok else ' | ' + str(det)[:300]))
ins = par(8, lambda i: call('POST', '/rest/v1/rpc/sync_push', {'changes': [{'tbl': 'alerts', 'op': 'insert', 'id': 'conc1', 'row': A}]}, ta))
oks = [d for s, d in ins if s == 200 and d.get('ok') is True]; cf = [d for s, d in ins if s == 200 and d.get('ok') is False]
chk('8 parallel identical inserts: exactly one wins, others report conflict (no error)', len(oks) == 1 and len(cf) == 7, [(s, d) for s, d in ins])
rev = oks[0]['revs'][0]['rev']
ups = par(8, lambda i: call('POST', '/rest/v1/rpc/sync_push', {'changes': [{'tbl': 'alerts', 'op': 'update', 'id': 'conc1', 'base_rev': rev, 'row': {'threshold_egp': str(200000 + i)}}]}, ta))
w = [d for s, d in ups if s == 200 and d.get('ok') is True]
chk('8 parallel updates on one base_rev: exactly one wins', len(w) == 1 and sum(1 for s, d in ups if s == 200 and d.get('ok') is False) == 7, ups)
s, d = call('GET', '/rest/v1/alerts?select=id,threshold_egp&id=eq.conc1', None, ta); chk('single row remains', s == 200 and len(d) == 1, d)
s, d = call('DELETE', '/rest/v1/alerts?id=eq.conc1', None, ta, {'Prefer': 'return=minimal'}); chk('cleanup', s in (200, 204), (s, d))
print(f'{sum(res)}/{len(res)} passed'); sys.exit(0 if all(res) else 1)
