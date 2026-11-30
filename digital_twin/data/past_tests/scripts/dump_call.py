"""Dump the exact input of tool calls from a Claude session transcript.

Usage: python -I dump_call.py <session-prefix> <jsonl line> <out file> [--match SUBSTR] [--field command|content|script]
Writes the tool_use input field (verbatim) of the first tool_use on that
transcript line whose input contains SUBSTR. Prints the call's tool name,
its id and the UTC timestamp of the line (or of the nearest earlier line).
"""
import sys, json, glob, os, argparse

ap = argparse.ArgumentParser()
ap.add_argument('session')
ap.add_argument('line', type=int)
ap.add_argument('out')
ap.add_argument('--match', default='')
ap.add_argument('--field', default='')
a = ap.parse_args()

root = r'C:\Users\Robotics\.claude\projects\C--Users-Robotics-Documents'
f = glob.glob(os.path.join(root, a.session + '*.jsonl'))[0]
lastts = ''
with open(f, 'r', encoding='utf-8', errors='strict') as fh:
    for ln, line in enumerate(fh, 1):
        try:
            o = json.loads(line)
        except ValueError:
            if ln == a.line:
                sys.exit(f'line {ln} is not JSON')
            continue
        lastts = o.get('timestamp') or lastts
        if ln != a.line:
            continue
        for it in o['message']['content']:
            if it.get('type') != 'tool_use':
                continue
            inp = it['input']
            fields = [a.field] if a.field else ['command', 'content', 'script']
            for k in fields:
                if k in inp and a.match in inp[k]:
                    with open(a.out, 'w', encoding='utf-8', newline='') as w:
                        w.write(inp[k])
                    print(f'{os.path.basename(f)[:8]}:{ln} {it["name"]} {it["id"]} ts~{lastts} field={k} -> {a.out} ({len(inp[k])} chars)')
                    sys.exit(0)
        sys.exit(f'no matching tool_use on line {ln}')
sys.exit('line not found')
