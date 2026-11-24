#!/usr/bin/env python3
"""Adversarial live checks against the DEV project with two isolated synthetic accounts.
Env: SUPABASE_URL, SUPABASE_PUBLISHABLE_KEY, TEST_A_EMAIL, TEST_B_EMAIL, TEST_PASSWORD_FILE. Prints PASS/FAIL only, never tokens.
The last step DELETES account A (that is the test); account B is left for the caller to delete."""
import json, os, sys, urllib.request, urllib.error, secrets
U = os.environ['SUPABASE_URL']; K = os.environ['SUPABASE_PUBLISHABLE_KEY']
PW = open(os.environ['TEST_PASSWORD_FILE']).read().strip()
def call(method, path, body=None, tok=None, extra=None):
    h = {'apikey': K, 'Content-Type': 'application/json'}
    if tok: h['Authorization'] = 'Bearer ' + tok
    if extra: h.update(extra)
    r = urllib.request.Request(U + path, data=None if body is None else json.dumps(body).encode(), headers=h, method=method)
    try:
        with urllib.request.urlopen(r, timeout=30) as f:
            t = f.read().decode(); return f.status, (json.loads(t) if t else None)
    except urllib.error.HTTPError as e:
        t = e.read().decode()
        try: return e.code, json.loads(t)
        except Exception: return e.code, t
def login(e):
    s, d = call('POST', '/auth/v1/token?grant_type=password', {'email': e, 'password': PW})
    assert s == 200, ('login', e, s); return d['access_token'], d['user']['id']
res = []
def chk(name, ok, detail=''):
    res.append(ok); print(('PASS ' if ok else 'FAIL ') + name + (' | ' + detail if detail and not ok else ''))
ta, ua = login(os.environ['TEST_A_EMAIL']); tb, ub = login(os.environ['TEST_B_EMAIL'])
tokA = 'sectestA' + secrets.token_hex(20); secA = secrets.token_hex(32); secB = secrets.token_hex(32)
S = '/rest/v1/'
# A creates data
s, _ = call('POST', S + 'alerts', {'id': 'sec' + secrets.token_hex(4), 'asset_code': 'GOLD_21', 'kind': 'threshold', 'direction': 'above', 'threshold_egp': 99999}, ta, {'Prefer': 'return=minimal'})
chk('A inserts own alert', s in (200, 201, 204), str(s))
s, d = call('POST', S + 'rpc/register_device_token', {'p_token': tokA, 'p_secret': secA, 'p_platform': 'android'}, ta)
chk('A registers a device', s in (200, 204), f'{s} {d}')
# anon
for t in ('alerts', 'device_tokens', 'bags', 'goals', 'sales', 'zakat_records', 'admin_users', 'sync_tombstones'):
    s, d = call('GET', S + t + '?select=*&limit=5', None, None)
    chk(f'anon cannot read {t}', (s in (401, 403, 404)) or (s == 200 and d == []), f'{s} {str(d)[:80]}')
s, d = call('POST', S + 'alerts', {'id': 'x', 'asset_code': 'GOLD_21', 'kind': 'threshold', 'direction': 'above', 'threshold_egp': 1}, None)
chk('anon cannot insert alert', s in (401, 403), str(s))
# B cross-uid
s, d = call('GET', S + 'alerts?select=id', None, tb); chk('B sees none of A alerts', s == 200 and d == [], f'{s} {d}')
s, d = call('GET', S + 'device_tokens?select=token', None, tb); chk('B sees none of A devices', s == 200 and d == [], f'{s} {d}')
s, d = call('GET', S + f'alerts?select=id&owner_id=eq.{ua}', None, tb); chk('B filter by A uid returns none', s == 200 and d == [])
s, d = call('PATCH', S + f'alerts?owner_id=eq.{ua}', {'active': False}, tb, {'Prefer': 'return=representation'}); chk("B cannot update A alert", s in (200, 204, 401, 403) and not d)
s, d = call('DELETE', S + f'alerts?owner_id=eq.{ua}', None, tb, {'Prefer': 'return=representation'}); chk("B cannot delete A alert", s in (200, 204, 401, 403) and not d)
s, d = call('POST', S + 'alerts', {'owner_id': ua, 'id': 'sec_forged', 'asset_code': 'GOLD_21', 'kind': 'threshold', 'direction': 'above', 'threshold_egp': 1}, tb)
chk('B cannot insert alert owned by A', s in (400, 401, 403), f'{s} {str(d)[:80]}')
s, d = call('POST', S + 'rpc/register_device_token', {'p_token': tokA, 'p_secret': secB, 'p_platform': 'android'}, tb)
chk("B cannot hijack A's device token with its own secret", s >= 400, f'{s}')
s, d = call('POST', S + 'rpc/unregister_device_token', {'p_token': tokA}, tb)
s2, d2 = call('GET', S + 'device_tokens?select=token', None, ta)
chk("B cannot unregister A's token (row still present)", s2 == 200 and len(d2) >= 1, f'{s} {s2} {d2}')
s, d = call('POST', S + 'rpc/release_device', {'p_secret': secB}, tb)
s2, d2 = call('GET', S + 'device_tokens?select=token', None, ta)
chk("B release_device with wrong secret leaves A's row", s2 == 200 and len(d2) >= 1)
s, d = call('POST', S + 'rpc/is_admin', {}, ta); chk('A is_admin false', s == 200 and d is False, f'{s} {d}')
s, d = call('POST', S + 'rpc/is_admin', {}, tb); chk('B is_admin false', s == 200 and d is False)
s, d = call('POST', S + 'admin_users', {'user_id': ub}, tb); chk('B cannot self-grant admin', s in (401, 403, 404), f'{s} {str(d)[:80]}')
s, d = call('POST', S + 'rpc/push_cron_ok', {'p': 'x' * 40}, tb); chk('authenticated cannot call push_cron_ok', s in (401, 403, 404), f'{s} {str(d)[:80]}')
s, d = call('POST', S + 'rpc/push_cron_ok', {'p': 'x' * 40}, None); chk('anon cannot call push_cron_ok', s in (401, 403, 404), f'{s}')
s, d = call('POST', S + 'rpc/device_purge_stale', {}, tb); chk('authenticated cannot call device_purge_stale', s in (401, 403, 404), f'{s} {str(d)[:80]}')
for m in ('', 'evaluate'):
    s, d = call('POST', '/functions/v1/push-alerts', {'mode': m or 'confirm'}, None, {'x-push-secret': 'x' * 40})
    chk(f'push-alerts mode={m or "confirm"} with wrong secret is refused (401/403/400)', s in (400, 401, 403), f'{s}')
# deletion + queued
s, d = call('POST', S + 'rpc/delete_my_account', {}, ta); chk('A deletes own account', s in (200, 204), f'{s} {d}')
s, d = call('GET', S + 'alerts?select=id', None, tb); chk('B data unaffected by A deletion', s == 200)
s, d = call('POST', S + 'rpc/register_device_token', {'p_token': tokA, 'p_secret': secA, 'p_platform': 'android'}, ta)
chk('deleted A (old JWT) cannot register a device', s >= 400, f'{s} {str(d)[:80]}')
s, d = call('POST', S + 'alerts', {'id': 'post' + secrets.token_hex(4), 'asset_code': 'GOLD_21', 'kind': 'threshold', 'direction': 'above', 'threshold_egp': 1}, ta)
chk('deleted A (old JWT) cannot create an alert', s >= 400, f'{s} {str(d)[:80]}')
s, d = call('GET', S + 'alerts?select=id', None, ta); chk('deleted A (old JWT) reads nothing', (s >= 400) or d == [], f'{s} {d}')
s, d = call('POST', '/auth/v1/token?grant_type=password', {'email': os.environ['TEST_A_EMAIL'], 'password': PW}); chk('deleted A cannot sign in again', s >= 400, str(s))
print(f'{sum(res)}/{len(res)} passed'); sys.exit(0 if all(res) else 1)
