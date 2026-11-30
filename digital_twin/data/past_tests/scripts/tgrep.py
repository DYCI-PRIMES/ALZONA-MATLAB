"""Search Claude session transcripts (.jsonl) for a regex, print short snippets.

Usage: python -I tgrep.py <regex> [--files a,b] [--ctx 160] [--max 200] [--after 2026-11-24T12:00] [--before ...]
Each hit: <session8>:<jsonl line no> <timestamp> <role/type> ...snippet...
Text is taken from the raw JSON line (escaped), so \\n appear as literal \\n.
"""
import sys, re, json, glob, os, argparse

ap = argparse.ArgumentParser()
ap.add_argument('pattern')
ap.add_argument('--files', default='')
ap.add_argument('--ctx', type=int, default=160)
ap.add_argument('--max', type=int, default=300)
ap.add_argument('--after', default='')
ap.add_argument('--before', default='')
ap.add_argument('--perline', type=int, default=3)
a = ap.parse_args()

root = r'C:\Users\Robotics\.claude\projects\C--Users-Robotics-Documents'
files = sorted(glob.glob(os.path.join(root, '*.jsonl')))
if a.files:
    keys = a.files.split(',')
    files = [f for f in files if any(os.path.basename(f).startswith(k) for k in keys)]
rx = re.compile(a.pattern)
tsrx = re.compile(r'"timestamp":"([^"]+)"')
n = 0
for f in files:
    s8 = os.path.basename(f)[:8]
    with open(f, 'r', encoding='utf-8', errors='replace') as fh:
        for ln, line in enumerate(fh, 1):
            ms = list(rx.finditer(line))
            if not ms:
                continue
            t = tsrx.search(line)
            ts = t.group(1) if t else '?'
            if a.after and ts < a.after:
                continue
            if a.before and ts > a.before:
                continue
            typ = re.search(r'"type":"([a-z_]+)"', line)
            typ = typ.group(1) if typ else '?'
            for m in ms[:a.perline]:
                lo = max(0, m.start() - a.ctx)
                hi = min(len(line), m.end() + a.ctx)
                print(f'{s8}:{ln} {ts} {typ} ...{line[lo:hi]}...')
                n += 1
            if n >= a.max:
                print('MAX REACHED'); sys.exit()
