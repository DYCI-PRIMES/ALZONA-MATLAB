"""Rebuild, byte for byte, the firmware text compiled for every upload of 24-26 Nov 2026.

Each AI session edited alzona-final/arduino/wro_puertorico/wro_puertorico.ino the
same way: copy the file to a backup ("before_X"), apply an exact edit (a python
script with exact old/new strings, or a sed), then compile. The edit commands
were copied VERBATIM out of the session transcripts by dump_call.py into
../evidence/edit_commands/. This script re-applies each recorded edit to its
own backup in a scratch folder (never to the real files), hashes the result
(SHA-256) and compares it with the NEXT independent copy of the file saved at
the time (the next backup, a pinned copy, or the compiler's own copy of the
source in a build folder).

Safety: the recorded commands are NOT run as they are. Only the edit part is
taken (the python code, or the sed expression); every path into
alzona-final is replaced by a scratch folder, and the run is refused if any
path to alzona-final, the Desktop backups or arduino-cli is left in it.

Usage: python -I replay_edits.py <scratch dir>
Writes ../evidence/replay_results.csv and prints a table.
"""
import hashlib, os, re, shutil, subprocess, sys, csv

HERE = os.path.dirname(os.path.abspath(__file__))
EVID = os.path.join(os.path.dirname(HERE), 'evidence')
CMDS = os.path.join(EVID, 'edit_commands')
BK = r'C:\Users\Robotics\Desktop\climb-switch-backup'
PIN = os.path.join(os.path.dirname(os.path.dirname(os.path.dirname(HERE))), 'spec', 'firmware')
LIVE_ROOTS = ['C:/Users/Robotics/Documents/alzona-final/', '/c/Users/Robotics/Documents/alzona-final/']
BASH = r'C:\Program Files\Git\bin\bash.exe'
SCRATCH = sys.argv[1]

def sha(p):
    return hashlib.sha256(open(p, 'rb').read()).hexdigest()

def bk(name):
    return os.path.join(BK, name)

# step: id, transcript, what, input file (None = previous step's output), edits [(kind, cmdfile)],
#       compare (list of (label, path)), extra files {rel: source}
STEPS = [
 dict(id='e01', tr='3af6a22f:L30891', what='mano climb review fixes -> pr_build32 (uploaded 24 Nov 20:51)',
      inp=bk('wro_puertorico_v12_mano_climb_uploaded.ino'), edits=[('pyfile', 'e01a_3af6a22f_L30891_edit_mano_climb_fix.py')],
      cmp=[('next backup v13_before_wrist (21:13:19)', bk('wro_puertorico_v13_before_wrist.ino'))]),
 dict(id='e02', tr='db17c728:L505/L517', what='mano wrist -> pr_build33 (uploaded 21:15)',
      inp=bk('wro_puertorico_v13_before_wrist.ino'), edits=[('pyfile', 'e02a_db17c728_L505_edit_mano_wrist.py')],
      cmp=[('next backup before_second_check_fixes/wro_puertorico.ino (21:28:15)', os.path.join(BK, 'before_second_check_fixes', 'wro_puertorico.ino'))]),
 dict(id='e03', tr='db17c728:L718', what='second check fixes -> pr_build34 (uploaded 21:33)',
      inp=os.path.join(BK, 'before_second_check_fixes', 'wro_puertorico.ino'),
      edits=[('pyfile', 'e03b_db17c728_L718_edit_second_check.py')],
      extra={f: os.path.join(BK, 'before_second_check_fixes', f) for f in
             ['robot_link.py', 'main.py', 'face_greet.py', 'test_voice_drive.py', 'test_face_greet.py']},
      cmp=[('next backup v14_before_normal_range (21:44:17)', bk('wro_puertorico_v14_before_normal_range.ino'))]),
 dict(id='e04', tr='db17c728:L835', what='normal servo range -> pr_build35 (compiled, NOT uploaded)',
      inp=bk('wro_puertorico_v14_before_normal_range.ino'), edits=[('pyheredoc_file', 'e04a_db17c728_L835_edit_normal_range.sh')],
      extra={'arduino/servo_check/servo_check.ino': bk('servo_check_before_normal_range.ino')},
      cmp=[('next backup v15_before_left_pins (21:46:45)', bk('wro_puertorico_v15_before_left_pins.ino'))]),
 dict(id='e05', tr='db17c728:L889+L902', what='left pins + help text -> pr_build36 (uploaded 21:48)',
      inp=bk('wro_puertorico_v15_before_left_pins.ino'),
      edits=[('pyheredoc_file', 'e05a_db17c728_L889_edit_left_pins.sh'), ('pyheredoc', 'e05b_db17c728_L902_robotjsx.sh')],
      extra={'dycinovus/src/Robot.jsx': bk('Robot.jsx.before_left_pins')},
      cmp=[('next backup v16_elbow_off (21:54:05)', bk('wro_puertorico_v16_elbow_off.ino'))]),
 dict(id='e06', tr='db17c728:L967', what='RIGHT_ELBOW_ON true -> pr_build37 (uploaded 21:55, again 22:17 and 25 Nov 00:11)',
      inp=bk('wro_puertorico_v16_elbow_off.ino'), edits=[('pyheredoc', 'e06a_db17c728_L967_elbow_on.sh')],
      cmp=[('next backup before_climb_continues (25 Nov 11:30:41)', bk('wro_puertorico_before_climb_continues.ino'))]),
 dict(id='e07', tr='05e46c7f:L10514', what='climb continues when the arm fails (uploaded 25 Nov 11:31:49)',
      inp=bk('wro_puertorico_before_climb_continues.ino'), edits=[('pyheredoc', 'e07_05e46c7f_L10514.sh')],
      cmp=[('next backup before_gentle_return (11:46)', bk('wro_puertorico_before_gentle_return.ino'))]),
 dict(id='e08', tr='05e46c7f:L10614', what='gentle return: down 15 deg/s, sweep back 40 ms (uploaded 11:49:01)',
      inp=bk('wro_puertorico_before_gentle_return.ino'), edits=[('sed', 'e08_05e46c7f_L10614.sh')],
      cmp=[('next backup before_elbow80_cenc (11:53)', bk('wro_puertorico_before_elbow80_cenc.ino'))]),
 dict(id='e09', tr='05e46c7f:L10681', what='C_ENCODER_INVERT false + MANO_ELBOW_ANGLE 80 (uploaded 11:54:44)',
      inp=bk('wro_puertorico_before_elbow80_cenc.ino'), edits=[('sed', 'e09_05e46c7f_L10681.sh')], cmp=[]),
 dict(id='e10', tr='05e46c7f:L10734', what='MANO_ELBOW_ANGLE back to 0, no backup made (uploaded 11:59:53)',
      inp=None, edits=[('sed', 'e10_05e46c7f_L10734.sh')],
      cmp=[('next backup before_climb35_svpins (12:25)', bk('wro_puertorico_before_climb35_svpins.ino'))]),
 dict(id='e11', tr='05e46c7f:L10887', what='climb speeds 35 + sv pin table (uploaded 12:26:15)',
      inp=bk('wro_puertorico_before_climb35_svpins.ino'), edits=[('pyheredoc', 'e11_05e46c7f_L10887.sh')],
      cmp=[('next backup before_elbow_during_rise (12:30)', bk('wro_puertorico_before_elbow_during_rise.ino'))]),
 dict(id='e12', tr='05e46c7f:L10923', what='elbow bends during the rise (uploaded 12:31:18)',
      inp=bk('wro_puertorico_before_elbow_during_rise.ino'), edits=[('pyheredoc', 'e12_05e46c7f_L10923.sh')],
      cmp=[('next backup before_elbow500 (12:33)', bk('wro_puertorico_before_elbow500.ino'))]),
 dict(id='e13', tr='05e46c7f:L10987', what='elbow servo min 500 us (uploaded 12:35:17)',
      inp=bk('wro_puertorico_before_elbow500.ino'), edits=[('sed', 'e13_05e46c7f_L10987.sh')], cmp=[]),
 dict(id='e14', tr='05e46c7f:L11033', what='REVERT: cp before_elbow500 back (uploaded 12:39:33)',
      inp=bk('wro_puertorico_before_elbow500.ino'), edits=[('none', 'e14_05e46c7f_L11033.sh')],
      cmp=[('next backup before_elbow_rest0_120 (12:43)', bk('wro_puertorico_before_elbow_rest0_120.ino'))]),
 dict(id='e15', tr='05e46c7f:L11096', what='elbow rest 0 / mano 120 (uploaded 12:45:01)',
      inp=bk('wro_puertorico_before_elbow_rest0_120.ino'), edits=[('sed', 'e15_05e46c7f_L11096.sh')],
      cmp=[('next backup before_elbow_after_arm (12:48)', bk('wro_puertorico_before_elbow_after_arm.ino'))]),
 dict(id='e16', tr='05e46c7f:L11145', what='rest 40 / mano 0, arm first then elbow (uploaded 12:49:05)',
      inp=bk('wro_puertorico_before_elbow_after_arm.ino'), edits=[('pyheredoc', 'e16_05e46c7f_L11145.sh')],
      cmp=[('next backup before_elbow_rest0_120_v2 (13:07)', bk('wro_puertorico_before_elbow_rest0_120_v2.ino'))]),
 dict(id='e17', tr='05e46c7f:L11184', what='rest 0 / mano 120 again (uploaded 13:08:11)',
      inp=bk('wro_puertorico_before_elbow_rest0_120_v2.ino'), edits=[('sed', 'e17_05e46c7f_L11184.sh')],
      cmp=[('next backup before_rest40_mano120 (13:12)', bk('wro_puertorico_before_rest40_mano120.ino'))]),
 dict(id='e18', tr='05e46c7f:L11221', what='rest 40 / mano 120 (uploaded 13:12:48)',
      inp=bk('wro_puertorico_before_rest40_mano120.ino'), edits=[('sed', 'e18_05e46c7f_L11221.sh')],
      cmp=[('next backup before_mano120_slower (13:14:48)', bk('wro_puertorico_before_mano120_slower.ino'))]),
 dict(id='e20', tr='05e46c7f:L11265', what='MANO_TARGET 120, down 10 deg/s, sweep back 60 ms (uploaded 13:15:38)',
      inp=bk('wro_puertorico_before_mano120_slower.ino'), edits=[('sed', 'e20_05e46c7f_L11265.sh')],
      cmp=[('next backup before_elbow_during_rise_v2 (13:18)', bk('wro_puertorico_before_elbow_during_rise_v2.ino'))]),
 dict(id='e21', tr='05e46c7f:L11310', what='elbow bends during the rise again (uploaded 13:18:48)',
      inp=bk('wro_puertorico_before_elbow_during_rise_v2.ino'), edits=[('pyheredoc', 'e21_05e46c7f_L11310.sh')],
      cmp=[('next backup before_head_front_slower_arm (13:34)', bk('wro_puertorico_before_head_front_slower_arm.ino'))]),
 dict(id='e22', tr='05e46c7f:L11367', what='head front-left-front-right-front + down 6 deg/s (uploaded 13:35:17)',
      inp=bk('wro_puertorico_before_head_front_slower_arm.ino'), edits=[('pyheredoc', 'e22_05e46c7f_L11367.sh')],
      cmp=[('next backup before_mirrored_return (14:11)', bk('wro_puertorico_before_mirrored_return.ino'))]),
 dict(id='e23', tr='05e46c7f:L11742', what='mirrored return (uploaded 14:12:27)',
      inp=bk('wro_puertorico_before_mirrored_return.ino'), edits=[('pyheredoc', 'e23_05e46c7f_L11742.sh')],
      cmp=[('next backup before_elbow_from40 (14:27:11)', bk('wro_puertorico_before_elbow_from40.ino'))]),
 dict(id='e24', tr='05e46c7f:L11861', what='MANO_ELBOW_FROM_DEG 40 (compiled 25 Nov 14:27, uploaded only inside the 26 Nov builds)',
      inp=bk('wro_puertorico_before_elbow_from40.ino'), edits=[('pyheredoc', 'e24_05e46c7f_L11861.sh')],
      cmp=[('next backup before_wrist120 (26 Nov 15:21:36)', bk('wro_puertorico_before_wrist120.ino'))]),
 dict(id='e25', tr='ea423d5e:L154', what='wrist 120 (build_wrist120, uploaded 26 Nov 15:23:54)',
      inp=bk('wro_puertorico_before_wrist120.ino'), edits=[('sed', 'e25_ea423d5e_L154_wrist120.sh')],
      cmp=[('next backup before_wrist150 (15:37:05)', bk('wro_puertorico_before_wrist150.ino'))]),
 dict(id='e26', tr='ea423d5e:L244', what='wrist 150 (build_wrist150, uploaded 15:38:45)',
      inp=bk('wro_puertorico_before_wrist150.ino'), edits=[('sed', 'e26_ea423d5e_L244_wrist150_compile.sh')],
      cmp=[('next backup before_climb_5x5 (15:57:40)', bk('wro_puertorico_before_climb_5x5.ino')),
           ('pinned a028a41b', os.path.join(PIN, 'wro_puertorico_a028a41b.ino'))]),
 dict(id='e27', tr='ea423d5e:L321', what='climb 5:1+5:1 (build_climb5x5, uploaded 15:58:19)',
      inp=bk('wro_puertorico_before_climb_5x5.ino'), edits=[('sed', 'e27_ea423d5e_L321_climb5x5_compile.sh')],
      cmp=[('next backup before_climb_bow (27 Nov 13:05)', bk('wro_puertorico_before_climb_bow.ino')),
           ('pinned fab7a083', os.path.join(PIN, 'wro_puertorico_fab7a083.ino'))]),
]

FORBID = ['alzona-final', 'Desktop', 'climb-switch-backup', 'arduino-cli', 'COM5']

def guard(code):
    for w in FORBID:
        if w in code:
            raise SystemExit(f'REFUSED: "{w}" left in the code to run')

def subst(code, root):
    r = root.replace('\\', '/') + '/'
    for lr in LIVE_ROOTS:
        code = code.replace(lr, r)
    return code

def heredoc(cmd, tag):
    m = re.search(r"<<'" + tag + r"'\n(.*?)\n" + tag + r"\n", cmd + '\n', re.S)
    if not m:
        raise SystemExit('no heredoc ' + tag)
    return m.group(1) + '\n'

def run_py(code, cwd):
    guard(code)
    r = subprocess.run([sys.executable, '-I', '-'], input=code.encode('utf-8'), cwd=cwd,
                       capture_output=True, env={**os.environ, 'PYTHONUTF8': '1'})
    return r.returncode, (r.stdout + r.stderr).decode('utf-8', 'replace').strip()

rows = []
prev_out = None
for st in STEPS:
    w = os.path.join(SCRATCH, st['id'])
    root = os.path.join(w, 'root')
    if os.path.exists(w):
        shutil.rmtree(w)
    sk = os.path.join(root, 'arduino', 'wro_puertorico')
    os.makedirs(sk)
    ino = os.path.join(sk, 'wro_puertorico.ino')
    src = st['inp'] if st['inp'] else prev_out
    shutil.copyfile(src, ino)
    for rel, s in st.get('extra', {}).items():
        d = os.path.join(root, rel)
        os.makedirs(os.path.dirname(d), exist_ok=True)
        shutil.copyfile(s, d)
    in_sha = sha(ino)
    log = []
    ok = True
    for kind, cf in st['edits']:
        cmd = open(os.path.join(CMDS, cf), encoding='utf-8', newline='').read()
        if kind == 'pyfile':
            code = subst(cmd, root)
            rc, out = run_py(code, sk)
        elif kind == 'pyheredoc_file':        # cat > edit_x.py <<'PYEOF' ... PYEOF ; python -I edit_x.py
            code = subst(heredoc(cmd, 'PYEOF'), root)
            rc, out = run_py(code, sk)
        elif kind == 'pyheredoc':             # python - <<'EOF' ... EOF (relative path or A = alzona-final)
            code = subst(heredoc(cmd, 'EOF'), root)
            cwd = root if re.match(r'cd "?(C:|/c)/Users/Robotics/Documents/alzona-final"? &&', cmd) else sk
            rc, out = run_py(code, cwd)
        elif kind == 'sed':
            # the single-quoted sed program, as written (may contain '"'"' for an apostrophe)
            exprs = re.findall(r"sed -i ('(?:[^']|'\"'\"')*') wro_puertorico\.ino", cmd)
            if len(exprs) != 1:
                raise SystemExit(f'{cf}: {len(exprs)} sed -i expressions')
            guard(exprs[0])
            r = subprocess.run([BASH, '-c', 'sed -i ' + exprs[0] + ' wro_puertorico.ino'], cwd=sk, capture_output=True)
            rc, out = r.returncode, (r.stdout + r.stderr).decode('utf-8', 'replace').strip()
        elif kind == 'none':
            rc, out = 0, 'no edit (the command copies the backup back over the file)'
        log.append(f'{cf}: rc={rc} {out[:200]!r}')
        ok = ok and rc == 0
    out_sha = sha(ino)
    changed = out_sha != in_sha
    res = []
    for label, p in st['cmp']:
        if os.path.exists(p):
            res.append((label, sha(p), sha(p) == out_sha))
        else:
            res.append((label, 'missing', False))
    keep = os.path.join(SCRATCH, 'out_' + st['id'] + '_' + out_sha[:8] + '.ino')
    shutil.copyfile(ino, keep)
    prev_out = keep
    rows.append(dict(step=st['id'], transcript=st['tr'], what=st['what'], input=os.path.basename(src) if st['inp'] else 'previous step output',
                     input_sha8=in_sha[:8], edit_rc_ok=ok, text_changed=changed, output_sha256=out_sha,
                     compare=' | '.join(f'{l}: {h[:8]} {"MATCH" if m else "differs"}' for l, h, m in res),
                     all_match=all(m for _, _, m in res) if res else '', log=' ; '.join(log)))
    print(f"{st['id']} in {in_sha[:8]} -> out {out_sha[:8]} ok={ok} changed={changed} | " +
          ' | '.join(f'{l[:40]}: {h[:8]} {"MATCH" if m else "DIFFERS"}' for l, h, m in res))
    if not ok:
        print('   ', log)

with open(os.path.join(EVID, 'replay_results.csv'), 'w', newline='', encoding='utf-8') as fh:
    wr = csv.DictWriter(fh, fieldnames=list(rows[0].keys()))
    wr.writeheader()
    wr.writerows(rows)
print('wrote', os.path.join(EVID, 'replay_results.csv'))
