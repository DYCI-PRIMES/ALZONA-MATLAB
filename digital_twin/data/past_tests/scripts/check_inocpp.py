"""Check a compiler's own copy of the sketch against a candidate .ino, line by line.

arduino-cli writes <build>/sketch/<name>.ino.cpp at compile time: the .ino text
with '#include <Arduino.h>', function prototypes and '#line N "file"' markers
added. Reading the '#line' markers gives back, for every line number of the
.ino, the text the compiler saw (prototypes are written before the real lines,
so the real line overwrites them).

Usage: python -I check_inocpp.py <build dir> <candidate.ino> [...more candidates]
Prints: lines in the .ino.cpp map, lines in each candidate, and whether every
line is identical (exact text, line endings ignored) - and the first differences.
"""
import sys, os, re, hashlib

build = sys.argv[1]
cpp = os.path.join(build, 'sketch', 'wro_puertorico.ino.cpp')
txt = open(cpp, 'rb').read().decode('utf-8')
lines = txt.split('\n')
rx = re.compile(r'^#line (\d+) "(.*)"\r?$')
m = {}
cur = None
for ln in lines:
    g = rx.match(ln)
    if g:
        cur = int(g.group(1)) if g.group(2).endswith('wro_puertorico.ino') else None
        continue
    if cur is None:
        continue
    m[cur] = ln.rstrip('\r')
    cur += 1
n = max(m)
print(f'{cpp}: {len(lines)} lines, maps {len(m)} .ino lines (max {n}); mtime {os.path.getmtime(cpp):.0f}')
for cand in sys.argv[2:]:
    data = open(cand, 'rb').read()
    cl = data.decode('utf-8').split('\n')
    if cl and cl[-1] == '':
        cl = cl[:-1]
    cl = [c.rstrip('\r') for c in cl]
    # arduino-cli ends the .ino.cpp with one extra newline: an empty mapped line after the last one
    top = len(cl) if all(m.get(i) == '' for i in range(len(cl) + 1, n + 1)) else n
    diffs = [i for i in range(1, max(top, len(cl)) + 1) if m.get(i) != (cl[i - 1] if i <= len(cl) else None)]
    print(f'  {os.path.basename(cand)} sha256 {hashlib.sha256(data).hexdigest()[:8]}: {len(cl)} lines -> '
          + ('IDENTICAL, every line' if not diffs else f'{len(diffs)} lines differ, first {diffs[:5]}'))
    for i in diffs[:3]:
        print(f'     line {i}: cpp={m.get(i)!r:.120}  ino={(cl[i-1] if i <= len(cl) else None)!r:.120}')
