"""List tool calls (command + result) in Claude session transcripts whose command matches a regex.

Usage: python -I tcalls.py <session-prefix> <regex> [--after ISO] [--before ISO] [--cmax 600] [--rmax 1500] [--res REGEX]
Prints: jsonl line, UTC timestamp (+ local = UTC+8), the command text, then the tool result text.
--res: only show calls whose RESULT matches this regex too.
"""
import sys, re, json, glob, os, argparse
from datetime import datetime, timedelta

ap = argparse.ArgumentParser()
ap.add_argument('session')
ap.add_argument('pattern')
ap.add_argument('--after', default='')
ap.add_argument('--before', default='')
ap.add_argument('--cmax', type=int, default=600)
ap.add_argument('--rmax', type=int, default=1500)
ap.add_argument('--res', default='')
ap.add_argument('--tail', action='store_true', help='show the END of long results instead of the start')
a = ap.parse_args()

root = r'C:\Users\Robotics\.claude\projects\C--Users-Robotics-Documents'
f = glob.glob(os.path.join(root, a.session + '*.jsonl'))[0]
rx = re.compile(a.pattern)
rrx = re.compile(a.res) if a.res else None

def local(ts):
    try:
        t = datetime.strptime(ts[:19], '%Y-%m-%dT%H:%M:%S') + timedelta(hours=8)
        return t.strftime('%m-%d %H:%M:%S')
    except Exception:
        return '?'

def text_of(c):
    if isinstance(c, str):
        return c
    if isinstance(c, list):
        out = []
        for x in c:
            if isinstance(x, dict):
                if x.get('type') == 'text':
                    out.append(x.get('text', ''))
                elif x.get('type') == 'image':
                    out.append('[image]')
                else:
                    out.append(json.dumps(x)[:500])
            else:
                out.append(str(x))
        return '\n'.join(out)
    return json.dumps(c)

calls = {}   # id -> (ln, ts, name, cmd)
order = []
results = {}
lastts = ''
with open(f, 'r', encoding='utf-8', errors='replace') as fh:
    for ln, line in enumerate(fh, 1):
        try:
            o = json.loads(line)
        except Exception:
            continue
        ts = o.get('timestamp', '') or lastts
        lastts = ts
        msg = o.get('message')
        if not isinstance(msg, dict):
            continue
        content = msg.get('content')
        if not isinstance(content, list):
            continue
        for it in content:
            if not isinstance(it, dict):
                continue
            if it.get('type') == 'tool_use':
                inp = it.get('input', {})
                cmd = inp.get('command') or inp.get('script') or json.dumps(inp)
                if rx.search(cmd):
                    calls[it['id']] = (ln, ts, it.get('name'), cmd)
                    order.append(it['id'])
            elif it.get('type') == 'tool_result':
                tid = it.get('tool_use_id')
                if tid in calls and tid not in results:
                    results[tid] = (ln, ts, text_of(it.get('content')))

for tid in order:
    ln, ts, name, cmd = calls[tid]
    if a.after and ts < a.after:
        continue
    if a.before and ts > a.before:
        continue
    r = results.get(tid, (0, '', '<no result>'))
    if rrx and not rrx.search(r[2]):
        continue
    print('=' * 100)
    print(f'L{ln} {ts} (local {local(ts)}) {name}  -> result L{r[0]} {r[1]} (local {local(r[1])})')
    c = cmd if len(cmd) <= a.cmax else cmd[:a.cmax] + f' ...[+{len(cmd) - a.cmax}]'
    print('CMD:', c)
    rt = r[2]
    if len(rt) > a.rmax:
        rt = ('...' + rt[-a.rmax:]) if a.tail else (rt[:a.rmax] + f' ...[+{len(rt) - a.rmax}]')
    print('RES:', rt)
