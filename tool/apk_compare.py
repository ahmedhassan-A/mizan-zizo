import zipfile, sys, collections, re
def load(p):
    z = zipfile.ZipFile(p)
    return {i.filename: (i.compress_size, i.file_size) for i in z.infolist()}
def group(n):
    if n.startswith('lib/'): return n.split('/')[0] + '/' + n.split('/')[1]
    if n.startswith('assets/'):
        parts = n.split('/')
        return '/'.join(parts[:3]) if len(parts) > 3 else 'assets/(root)'
    if n.startswith('res/'): return 'res'
    if re.match(r'classes\d*\.dex', n): return 'dex'
    if n.startswith('META-INF/'): return 'META-INF'
    return n
a = load(sys.argv[1]); b = load(sys.argv[2])
import os
print('FILE SIZES', sys.argv[1], os.path.getsize(sys.argv[1]), sys.argv[2], os.path.getsize(sys.argv[2]))
def agg(d):
    g = collections.defaultdict(lambda: [0, 0, 0])
    for n, (c, u) in d.items():
        x = g[group(n)]; x[0] += 1; x[1] += c; x[2] += u
    return g
ga, gb = agg(a), agg(b)
print('GROUP (files, compressed, uncompressed): DEBUG | PROFILE')
for k in sorted(set(ga) | set(gb), key=lambda k: -(ga.get(k, [0, 0, 0])[1])):
    print(k, tuple(ga.get(k, [0, 0, 0])), '|', tuple(gb.get(k, [0, 0, 0])))
print('ONLY IN DEBUG:')
for n in sorted(set(a) - set(b)): print(' ', n, a[n])
print('ONLY IN PROFILE:')
for n in sorted(set(b) - set(a)): print(' ', n, b[n])
print('SIZE DIFFERS (same name):')
for n in sorted(set(a) & set(b)):
    if a[n][1] != b[n][1]: print(' ', n, 'debug', a[n], 'profile', b[n])
print('COMMON same-size files:', sum(1 for n in set(a) & set(b) if a[n][1] == b[n][1]))
