"""Save the direct serial traces of 25 Nov 2026 (session 05e46c7f ran small scripts on
COM5 with the backend stopped, polling 'status' ~4x/s) as raw text + parsed CSV.

These runs are NOT in arduino.log (the backend was stopped while they ran).
Firmware: from the reconnect windows (the backend restart right after each trace is
the reconnect line in arduino.log).

Usage: python -I extract_direct_traces.py
Writes ../evidence/direct_traces/<name>.txt and <name>.csv (t_s, right_deg, right_out_pct, text)
"""
import os, json, glob, re, csv

ROOT = r'C:\Users\Robotics\.claude\projects\C--Users-Robotics-Documents'
HERE = os.path.dirname(os.path.abspath(__file__))
OUTD = os.path.join(os.path.dirname(HERE), 'evidence', 'direct_traces')
os.makedirs(OUTD, exist_ok=True)

# name, transcript line of the PowerShell call, script, firmware, reconnect after it
TR = [
    ('2026-11-25_1222_climb_elbow_test', 10843, 'climb_elbow_test.py', '0dfe4a3d', 'arduino.log L2553 12:23:31'),
    ('2026-11-25_1409_mano_trace', 11716, 'mano_trace.py', 'b51ca1ef', 'arduino.log L3223 14:09:31'),
    ('2026-11-25_1420_mano_trace', 11821, 'mano_trace.py', '1143d126', 'arduino.log L3329 14:20:15'),
    ('2026-11-25_1425_shoulder_only', 11855, 'shoulder_only.py', '1143d126', 'arduino.log L3402 14:25:51'),
]
f = glob.glob(os.path.join(ROOT, '05e46c7f*.jsonl'))[0]
L = open(f, encoding='utf-8', errors='replace').readlines()
ids = {}
for name, ln, script, fw, rc in TR:
    o = json.loads(L[ln - 1])
    for it in o['message']['content']:
        if it.get('type') == 'tool_use' and it['name'] == 'PowerShell' and script in it['input']['command']:
            ids[it['id']] = (name, ln, script, fw, rc)
res = {}
for line in L:
    if '"tool_result"' not in line or not any(i in line for i in ids):
        continue
    o = json.loads(line)
    for it in o['message']['content']:
        if isinstance(it, dict) and it.get('type') == 'tool_result' and it.get('tool_use_id') in ids:
            cc = it.get('content')
            txt = cc if isinstance(cc, str) else chr(10).join(x.get('text', '') for x in cc if isinstance(x, dict))
            res.setdefault(it['tool_use_id'], (o.get('timestamp', ''), txt))
for tid, (name, ln, script, fw, rc) in ids.items():
    ts, txt = res[tid]
    hdr = (f'# Direct serial trace, 25 Nov 2026, {script} (session 05e46c7f.jsonl L{ln}, result recorded {ts} UTC).\n'
           f'# The backend was stopped; the script opened COM5 itself. Firmware running: {fw} (see firmware_windows_24_26nov.csv;\n'
           f'# the backend restart right after this trace is {rc}). Lines "t R <deg> deg <out> %" = time since the script\n'
           f'# started, right arm angle (encoder) and output (%) from the firmware\'s "status" reply. Raw tool output follows.\n')
    open(os.path.join(OUTD, name + '.txt'), 'w', encoding='utf-8', newline='\n').write(hdr + txt + '\n')
    rows = []
    for l in txt.splitlines():
        m = re.match(r'\s*([\d.]+)\s+R\s+(-?[\d.]+) deg\s+(-?\d+) %', l)
        if m:
            rows.append(dict(t_s=m.group(1), right_deg=m.group(2), right_out_pct=m.group(3), text=''))
            continue
        m = re.match(r'\s*([\d.]+)s?\s+(.*)$', l)
        if m and not m.group(2).startswith(('Motor drivers', 'Speed ', 'Left', 'Limit', 'HEAD', 'Head')):
            rows.append(dict(t_s=m.group(1), right_deg='', right_out_pct='', text=m.group(2).strip()))
    with open(os.path.join(OUTD, name + '.csv'), 'w', newline='', encoding='utf-8') as fh:
        w = csv.DictWriter(fh, fieldnames=['t_s', 'right_deg', 'right_out_pct', 'text'])
        w.writeheader()
        w.writerows(rows)
    print(name, fw, len(txt), 'chars,', sum(1 for r in rows if r['right_deg']), 'R samples; last:', txt.strip().splitlines()[-1][:100])
