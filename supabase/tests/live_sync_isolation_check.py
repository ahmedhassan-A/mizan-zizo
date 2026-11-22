#!/usr/bin/env python3
"""Live isolation check for the sync layer (migrations 0003/0004): RPC permissions, forged owner input,
tombstones and revision columns. Two real sessions. Env: SUPABASE_URL, SUPABASE_PUBLISHABLE_KEY,
TEST_A_EMAIL, TEST_B_EMAIL, TEST_PASSWORD_FILE. Reserved-domain test users only; all rows are removed at the end."""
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
def push(tok, changes): return call('POST', '/rest/v1/rpc/sync_push', tok, {'changes': changes})
def pull(tok): return call('POST', '/rest/v1/rpc/sync_pull', tok, {})
bagrow = lambda **k: dict(asset_code='GOLD_21', weight_grams='10', paid_egp_per_gram='3000', bought_at='2026-01-01T00:00:00Z', **k)

try:
    # RPC permissions
    s, _ = call('POST', '/rest/v1/rpc/sync_pull', None, {}); check('rpc sync_pull: anon denied', s >= 400)
    s, _ = call('POST', '/rest/v1/rpc/sync_push', None, {'changes': []}); check('rpc sync_push: anon denied', s >= 400)
    for fn in ('sync_record_tombstone', 'sync_clear_tombstone', 'forbid_owner_change'):
        for who, tok in (('anon', None), ('A', ta)):
            s, _ = call('POST', f'/rest/v1/rpc/{fn}', tok, {}); check(f'rpc {fn}: {who} cannot call trigger function', s >= 400)
    s, j = pull(ta); check('rpc sync_pull: A allowed', s == 200)
    s, j = push(ta, []); check('rpc sync_push: A empty push ok (sequence usable)', s == 200 and j.get('ok') is True)

    # forged owner input inside RPC rows
    s, j = push(ta, [{'tbl': 'bags', 'op': 'insert', 'id': 'iso1', 'row': bagrow(owner_id=ub, rev=1)}])
    check('sync_push: forged owner_id/rev in row ignored, insert ok', s == 200 and j.get('ok') is True)
    s, j = call('GET', '/rest/v1/bags?id=eq.iso1', ta); check('sync_push: row belongs to A, not B', s == 200 and len(j) == 1 and j[0]['owner_id'] == ua)
    arev = j[0]['rev'] if isinstance(j, list) and j else None
    s, j = call('GET', '/rest/v1/bags?id=eq.iso1', tb); check('sync_push: B cannot read it', s == 200 and j == [])
    s, j = push(ta, [{'tbl': 'bags', 'op': 'insert', 'id': 'iso2', 'owner_id': ub, 'row': bagrow()}])
    s2, j2 = call('GET', '/rest/v1/bags?id=eq.iso2', tb); check('sync_push: forged top-level owner_id ignored', s2 == 200 and j2 == [])

    # cross-user write attempts through the RPC
    s, j = push(tb, [{'tbl': 'bags', 'op': 'update', 'id': 'iso1', 'base_rev': arev, 'row': {'note': 'hijack'}}])
    check('sync_push: B update of A row reports conflict, no change', s == 200 and j.get('ok') is False)
    s, j = push(tb, [{'tbl': 'bags', 'op': 'delete', 'id': 'iso1', 'base_rev': arev}])
    s, j = call('GET', '/rest/v1/bags?id=eq.iso1', ta); check('sync_push: B delete of A row has no effect', s == 200 and len(j) == 1 and j[0].get('note') in (None, ''))
    s, j = push(tb, [{'tbl': 'bags', 'op': 'insert', 'id': 'iso1', 'row': bagrow()}])
    check('sync_push: B same-id insert is B own row', s == 200 and j.get('ok') is True)
    s, j = call('GET', '/rest/v1/bags?id=eq.iso1', ta); check('sync_push: A row still A after B same-id insert', len(j) == 1 and j[0]['owner_id'] == ua)
    s, j = pull(tb); txt = json.dumps(j)
    check('sync_pull: B result holds no A-owned row', ua not in txt)
    s, j = push(ta, [{'tbl': 'sales', 'op': 'update', 'id': 'x', 'base_rev': 1, 'row': {}}]); check('sync_push: snapshot tables update rejected', s >= 400)
    s, j = push(ta, [{'tbl': 'pg_catalog.pg_user', 'op': 'insert', 'id': 'x', 'row': {}}]); check('sync_push: unknown table rejected', s >= 400)
    s, j = push(ta, [{'tbl': 'bags', 'op': 'update', 'id': 'iso1', 'row': {'note': 'n'}}]); check('sync_push: update without base_rev rejected', s >= 400)
    s, j = push(ta, [{'tbl': 'bags', 'op': 'update', 'id': 'iso1', 'base_rev': -1, 'row': {'note': 'n'}}])
    check('sync_push: stale base_rev is a conflict, not a write', s == 200 and j.get('ok') is False)

    # tombstones
    s, j = push(ta, [{'tbl': 'bags', 'op': 'delete', 'id': 'iso1', 'base_rev': arev}]); check('sync_push: A delete with current rev ok', s == 200 and j.get('ok') is True)
    s, j = call('GET', '/rest/v1/sync_tombstones?row_id=eq.iso1', ta); check('tombstone recorded for A', s == 200 and len(j) == 1 and j[0]['owner_id'] == ua)
    s, j = call('GET', '/rest/v1/sync_tombstones?row_id=eq.iso1', tb); check('B cannot read A tombstone', s == 200 and j == [])
    s, j = call('GET', '/rest/v1/sync_tombstones?row_id=eq.iso1', None); check('anon cannot read tombstones', s >= 400 or j == [])
    for m, body in (('POST', {'owner_id': ua, 'tbl': 'bags', 'row_id': 'forged'}), ):
        s, _ = call(m, '/rest/v1/sync_tombstones', ta, body, 'return=minimal'); check('A cannot insert tombstones directly', s >= 400)
    s, _ = call('PATCH', '/rest/v1/sync_tombstones?row_id=eq.iso1', ta, {'row_id': 'zz'}, 'return=representation'); check('A cannot update tombstones directly', s >= 400)
    s, _ = call('DELETE', '/rest/v1/sync_tombstones?row_id=eq.iso1', ta, None, 'return=representation'); check('A cannot delete tombstones directly', s >= 400)
    s, j = call('GET', '/rest/v1/sync_tombstones?row_id=eq.iso1', ta); check('tombstone still present after attempts', len(j) == 1)
    # re-insert clears tombstone
    s, j = push(ta, [{'tbl': 'bags', 'op': 'insert', 'id': 'iso1', 'row': bagrow()}])
    s, j = call('GET', '/rest/v1/sync_tombstones?row_id=eq.iso1', ta); check('re-insert clears tombstone', j == [])
    # revisions and sequence: clients must not forge revisions or touch the sequence
    for tbl, row in (('bags', bagrow(id='rv1')), ('goals', {'id': 'rv1', 'metal': 'GOLD', 'target_grams': 5}),
                     ('alerts', {'id': 'rv1', 'asset_code': 'GOLD_21', 'kind': 'threshold', 'direction': 'above', 'threshold_egp': 100})):
        s, _ = call('POST', f'/rest/v1/{tbl}', ta, dict(row, rev=1), 'return=minimal')
        s, j = call('GET', f'/rest/v1/{tbl}?id=eq.rv1', ta)
        check(f'{tbl}: direct insert cannot choose rev', s == 200 and len(j) == 1 and j[0]['rev'] != 1)
        r0 = j[0]['rev'] if j else None
        s, _ = call('PATCH', f'/rest/v1/{tbl}?id=eq.rv1', ta, {'rev': 1}, 'return=minimal')
        s, j = call('GET', f'/rest/v1/{tbl}?id=eq.rv1', ta)
        check(f'{tbl}: direct update cannot set rev (bumped instead)', s == 200 and len(j) == 1 and j[0]['rev'] not in (1, r0))
        call('DELETE', f'/rest/v1/{tbl}?id=eq.rv1', ta)
    for fn in ('nextval', 'setval', 'currval'):
        for who, tok in (('anon', None), ('A', ta)):
            s, _ = call('POST', f'/rest/v1/rpc/{fn}', tok, {'regclass': 'public.sync_rev_seq'}); check(f'rpc {fn}: {who} cannot reach the sequence', s >= 400)
    s, _ = call('GET', '/rest/v1/sync_rev_seq', ta); check('sequence not readable as a REST resource', s >= 400)
finally:
    for tok in (ta, tb):
        for t in ('bags', 'goals', 'alerts'):
            call('DELETE', f'/rest/v1/{t}?id=eq.rv1', tok)
    for tok in (ta, tb):
        for t in ('bags',):
            call('DELETE', f'/rest/v1/{t}?id=in.(iso1,iso2)', tok)
    left = 0
    for tok in (ta, tb):
        s, j = call('GET', '/rest/v1/bags?select=id', tok); left += len(j) if isinstance(j, list) else 99
    print('bag rows left after cleanup:', left)
bad = [n for n, ok in res if not ok]
print(f'{len(res) - len(bad)}/{len(res)} passed'); print('FAILED:', bad)
sys.exit(1 if bad or left else 0)
