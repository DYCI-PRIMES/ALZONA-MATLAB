"""Second, independent check of the rebuilt firmware texts: the sessions printed
`grep -n` lines of the edited file right after each edit (in the same command).
Those printed "NNNN:text" lines are compared with line NNNN of the rebuilt text.

Usage: python -I verify_grep_lines.py <replay scratch dir>
Writes ../evidence/grep_line_checks.csv
"""
import sys, os, re, json, glob, csv

HERE = os.path.dirname(os.path.abspath(__file__))
EVID = os.path.join(os.path.dirname(HERE), 'evidence')
ROOT = r'C:\Users\Robotics\.claude\projects\C--Users-Robotics-Documents'
SCR = sys.argv[1]

# step -> (session, tool_use line, which rebuilt text the printed lines belong to)
CHECKS = [
    ('e08', '05e46c7f', 10614, 'e08'), ('e09', '05e46c7f', 10681, 'e09'), ('e10', '05e46c7f', 10734, 'e10'),
    ('e11', '05e46c7f', 10887, 'e11'), ('e12', '05e46c7f', 10923, 'e12'), ('e13', '05e46c7f', 10987, 'e13'),
    ('e14', '05e46c7f', 11033, 'e14'), ('e15', '05e46c7f', 11096, 'e15'), ('e16', '05e46c7f', 11145, 'e16'),
    ('e17', '05e46c7f', 11184, 'e17'), ('e18', '05e46c7f', 11221, 'e18'), ('e19', '05e46c7f', 11260, 'e18'),
    ('e20', '05e46c7f', 11265, 'e20'), ('e21', '05e46c7f', 11310, 'e21'), ('e22', '05e46c7f', 11367, 'e22'),
    ('e23', '05e46c7f', 11742, 'e23'), ('e24', '05e46c7f', 11861, 'e24'),
    ('e26', 'ea423d5e', 244, 'e26'), ('e27', 'ea423d5e', 321, 'e27'),
    ('e03', 'db17c728', 718, 'e03'),
]


def results_for(session, lines):
    """tool_use id(s) on the given lines -> their tool_result text (results can sit before or after the call)."""
    f = glob.glob(os.path.join(ROOT, session + '*.jsonl'))[0]
    ids = {}
    out = {}
    with open(f, encoding='utf-8', errors='replace') as fh:
        all_lines = fh.readlines()
    for ln in lines:
        o = json.loads(all_lines[ln - 1])
        for it in o['message']['content']:
            if it.get('type') == 'tool_use' and it['name'] in ('Bash', 'PowerShell'):
                ids[it['id']] = ln
    for line in all_lines:
        if '"tool_result"' not in line or not any(i in line for i in ids):
            continue
        try:
            o = json.loads(line)
        except ValueError:
            continue
        c = o.get('message', {}).get('content')
        if not isinstance(c, list):
            continue
        for it in c:
            if isinstance(it, dict) and it.get('type') == 'tool_result' and it.get('tool_use_id') in ids:
                cc = it.get('content')
                txt = cc if isinstance(cc, str) else chr(10).join(x.get('text', '') for x in cc if isinstance(x, dict))
                out.setdefault(ids[it['tool_use_id']], txt)
    return out


rows = []
by_session = {}
for step, s, ln, txt in CHECKS:
    by_session.setdefault(s, set()).add(ln)
res = {s: results_for(s, lns) for s, lns in by_session.items()}
for step, s, ln, which in CHECKS:
    outs = glob.glob(os.path.join(SCR, f'out_{which}_*.ino'))
    text = open(outs[0], 'rb').read().decode('utf-8').split('\n')
    r = res[s].get(ln, '')
    pairs = re.findall(r'^(\d{2,4}):(.*)$', r, re.M)
    ok = bad = 0
    badl = []
    for n, t in pairs:
        n = int(n)
        if n <= len(text) and text[n - 1].rstrip('\r') == t.rstrip('\r'):
            ok += 1
        else:
            bad += 1
            badl.append(n)
    rows.append(dict(step=step, transcript=f'{s}:L{ln}', compared_to=os.path.basename(outs[0]),
                     printed_lines=len(pairs), identical=ok, different=bad, different_lines=' '.join(map(str, badl))))
    print(f'{step} {s}:L{ln} vs {os.path.basename(outs[0])}: {len(pairs)} printed lines, {ok} identical, {bad} differ {badl[:6]}')
with open(os.path.join(EVID, 'grep_line_checks.csv'), 'w', newline='', encoding='utf-8') as fh:
    w = csv.DictWriter(fh, fieldnames=list(rows[0].keys()))
    w.writeheader()
    w.writerows(rows)
