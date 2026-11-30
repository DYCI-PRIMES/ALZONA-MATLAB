"""Print the recorded result of every upload call of 24-26 Nov 2026 (and the two
background upload outputs), so each 'upload' row of the tables can be checked.

Usage: python -I verify_uploads.py > ../evidence/upload_results.txt
"""
import os, sys, json, glob, re

sys.stdout.reconfigure(encoding='utf-8')
ROOT = r'C:\Users\Robotics\.claude\projects\C--Users-Robotics-Documents'
TMP = r'C:\Users\Robotics\AppData\Local\Temp\claude\dc308e83ea14fccc'
CALLS = {
    'db17c728': [547, 765, 910, 989, 1118, 1202],
    '05e46c7f': [10536, 10631, 10698, 10750, 10891, 10952, 11004, 11050, 11112, 11161, 11200, 11237, 11282, 11327, 11384, 11745],
    'ea423d5e': [203, 264, 346],
    '3af6a22f': [31069],
}
BG = [os.path.join(TMP, '3af6a22f-901e-4be7-83f4-1528ebb48ca2', 'tasks', 'bz8e0n0lt.output'),
      os.path.join(TMP, 'db17c728-f6ee-4b7f-a468-ce072b2b0842', 'tasks', 'bfqzvu5aq.output')]

for s, lines in CALLS.items():
    f = glob.glob(os.path.join(ROOT, s + '*.jsonl'))[0]
    with open(f, encoding='utf-8', errors='replace') as fh:
        L = fh.readlines()
    ids = {}
    for ln in lines:
        o = json.loads(L[ln - 1])
        ts = o.get('timestamp', '')
        for it in o['message']['content']:
            if it.get('type') == 'tool_use' and it['name'] in ('Bash', 'PowerShell'):
                ids[it['id']] = (ln, it['input']['command'])
    found = {}
    for line in L:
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
                found.setdefault(it['tool_use_id'], (o.get('timestamp', ''), txt))
    for tid, (ln, cmd) in sorted(ids.items(), key=lambda kv: kv[1][0]):
        ts, txt = found.get(tid, ('', '<no result>'))
        key = [l for l in txt.splitlines() if re.search(r'upload|Mega found|exit|backend up|said|IDE|stopped backend|running in background', l, re.I)]
        build = re.findall(r'(pr_build\d+|build_[a-z0-9]+|--input-dir \S+|wro_puertorico")', cmd)
        print(f'{s} L{ln} result ts {ts} (UTC) build={sorted(set(build))}')
        for k in key[:8]:
            print('    ' + k.strip()[:200])
for p in BG:
    print(p)
    print('    ' + open(p, encoding='utf-8', errors='replace').read().strip().replace('\n', '\n    '))
