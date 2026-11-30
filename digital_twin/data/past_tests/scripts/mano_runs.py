"""Parse alzona-final/static/arduino.log into mano runs (24-26 Nov 2026).

Importable: runs = parse_runs(path) -> list of dicts; events(path) -> [(lineno, datetime, text)].
Run as a script: prints one line per run (for checking).

A run starts at "MANO: arm up ..." and covers the log lines up to (not including)
the next "MANO: arm up", the next backend reconnect ("Unknown command") or 150 s,
whichever comes first, and stops early after "MANO DONE".
"""
import re, sys
from datetime import datetime

LOG = r'C:\Users\Robotics\Documents\alzona-final\static\arduino.log'
RX = re.compile(r'^(\d{4}-\d\d-\d\d \d\d:\d\d:\d\d)  (.*)$')
WINDOW_S = 150


def events(path=LOG):
    out = []
    # split on '\n' only (a few lines hold a stray '\r'), so line numbers match grep -n / an editor
    text = open(path, 'rb').read().decode('utf-8', errors='replace')
    for i, l in enumerate(text.split('\n'), 1):
        m = RX.match(l.rstrip('\r'))
        if m:
            out.append((i, datetime.strptime(m.group(1), '%Y-%m-%d %H:%M:%S'), m.group(2)))
    return out


def fnum(s):
    return float(s) if s is not None else None


def parse_runs(path=LOG):
    ev = events(path)
    starts = [k for k, e in enumerate(ev) if e[2].startswith('MANO: arm up')]
    runs = []
    for n, k in enumerate(starts):
        ln0, t0, txt0 = ev[k]
        nxt = starts[n + 1] if n + 1 < len(starts) else len(ev)
        block = []
        for j in range(k, nxt):
            ln, t, x = ev[j]
            if j > k and x.startswith('Unknown command'):
                break
            if (t - t0).total_seconds() > WINDOW_S:
                break
            block.append(ev[j])
            if x.startswith('MANO DONE'):
                break
        r = dict(run_no=n + 1, start_line_no=ln0, start_time=t0, mano_msg=txt0, block=block)
        rel = lambda t, t0=t0: (t - t0).total_seconds()
        # the first "> Right -> X deg at up to N%" of the run = the ramp start (the arm's angle then)
        first_right = None
        stop = None
        top_end = None
        back = None
        descent = None
        returning = None
        reached = None
        operator = []
        right_lines, climb_lines, mano_lines, head_lines = [], [], [], []
        for ln, t, x in block:
            if x.startswith('> Right') or x.startswith('! Right') or x.startswith('Right arm'):
                right_lines.append((ln, t, x))
            if 'Climb' in x or x.startswith('CLIMB') or 'TOP' in x or 'BOTTOM' in x:
                climb_lines.append((ln, t, x))
            if x.startswith('MANO') or x.startswith('! MANO'):
                mano_lines.append((ln, t, x))
            if x.startswith('HEAD'):
                head_lines.append((ln, t, x))
            m = re.match(r'> Right -> (-?[\d.]+) deg at up to (\d+)%', x)
            if m and first_right is None:
                first_right = (ln, t, x, float(m.group(1)), int(m.group(2)))
            elif m and top_end is not None and descent is None and stop is None:
                descent = (ln, t, x, float(m.group(1)), int(m.group(2)))
            elif m and stop is not None and returning is None:
                returning = (ln, t, x, float(m.group(1)), int(m.group(2)))
            m2 = re.match(r'! Right angle move stopped: (.*)$', x)
            if m2 and stop is None:
                stop = (ln, t, m2.group(1).strip())
            if (x.startswith('MANO: wrist back') or x.startswith('MANO: elbow back')) and top_end is None:
                top_end = (ln, t, x)
            if x.startswith('Right arm back at the start') and back is None:
                back = (ln, t, x)
            m3 = re.match(r'> Right reached (-?[\d.]+) deg', x)
            if m3 and reached is None and (stop is not None or back is None):
                reached = (ln, t, float(m3.group(1)))
            if x in ('Stop', 'STOP - arms going back to the start') or x.startswith('!!! EMERGENCY STOP') or x.startswith('HEAD: shake cancelled'):
                operator.append((ln, t, x))
        done = [e for e in block if e[2].startswith('MANO DONE')]
        r.update(first_right=first_right, stop=stop, top_end=top_end, back=back, descent=descent,
                 returning=returning, reached=reached, operator=operator, done=done[0] if done else None,
                 right_lines=right_lines, climb_lines=climb_lines, mano_lines=mano_lines, head_lines=head_lines,
                 rel=rel, end_line_no=block[-1][0], end_time=block[-1][1])
        runs.append(r)
    return runs


if __name__ == '__main__':
    sys.stdout.reconfigure(encoding='utf-8')
    for r in parse_runs():
        rel = r['rel']
        fr = r['first_right']
        s = r['stop']
        print(f"{r['run_no']:3d} L{r['start_line_no']:5d} {r['start_time']} first={fr[3] if fr else None}@{fr[4] if fr else None}% "
              f"stop={(round(rel(s[1])), s[2][:45]) if s else '-'} top_end={rel(r['top_end'][1]) if r['top_end'] else '-'} "
              f"back={rel(r['back'][1]) if r['back'] else '-'} desc={r['descent'][3] if r['descent'] else '-'} "
              f"op={[ (round(rel(o[1])), o[2][:12]) for o in r['operator']][:2]} done={rel(r['done'][1]) if r['done'] else '-'}")
