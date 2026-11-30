"""Arm-relevant constants of every firmware version that ran a mano (24-26 Nov 2026).

Reads the pinned copies spec/firmware/wro_puertorico_<sha8>.ino (checks their SHA-256
against ../evidence/firmware_versions_24_26nov.csv) and writes ../arm_constants_by_version.csv
in long form: one row per (version, item) with the value, the line number and the line text.

Usage: python -I extract_constants.py
"""
import csv, hashlib, os, re

HERE = os.path.dirname(os.path.abspath(__file__))
OUT = os.path.dirname(HERE)
PIN = os.path.join(os.path.dirname(os.path.dirname(OUT)), 'spec', 'firmware')

vers = [v for v in csv.DictReader(open(os.path.join(OUT, 'evidence', 'firmware_versions_24_26nov.csv'), encoding='utf-8'))
        if int(v['manos']) > 0]

# name, regex (group 1 = value), unit, meaning
CONST = [
 ('MANO_TARGET_DEG', r'^const float MANO_TARGET_DEG\s*=\s*([-\d.]+);', 'deg', 'mano UP target of the right shoulder (ramp end)'),
 ('R_START_DEG', r'^const float R_START_DEG\s*=\s*([-\d.]+);', 'deg', 'rest / start angle (armStartDeg of the right arm = the ramp-down end)'),
 ('R_MIN_DEG', r'^const float R_MIN_DEG = ([-\d.]+),', 'deg', 'soft limit'),
 ('R_MAX_DEG', r'^const float R_MIN_DEG = [-\d.]+, R_MAX_DEG = ([-\d.]+);', 'deg', 'soft limit'),
 ('MANO_ARM_UP_DEG_S', r'^const float MANO_ARM_UP_DEG_S\s*=\s*([-\d.]+);', 'deg/s', 'mano ramp speed UP (moving target)'),
 ('MANO_ARM_DOWN_DEG_S', r'^const float MANO_ARM_DOWN_DEG_S\s*=\s*([-\d.]+);', 'deg/s', 'mano ramp speed DOWN'),
 ('MANO_LEAD_DEG', r'^const float MANO_LEAD_DEG\s*=\s*([-\d.]+);', 'deg', 'the moving target is never more than this ahead of the arm'),
 ('MANO_LAG_MS', r'^const unsigned long MANO_LAG_MS\s*=\s*(\d+);', 'ms', '"mano: the arm is not moving" fires after this long without 1 deg of progress (target > 3 deg away)'),
 ('MANO_ELBOW_FROM_DEG', r'^const float MANO_ELBOW_FROM_DEG\s*=\s*([-\d.]+);', 'deg', 'the elbow starts bending only once the shoulder is this far above its start'),
 ('MANO_ARM_SPEED', r'^const int\s+MANO_ARM_SPEED\s*=\s*(\d+);', '%', 'posMaxSpeed given to goToAngle at the ramp start - printed as "at up to N%"; NOT the real cap (the ramp runs the hold law, capped by MANO_HOLD_MAX)'),
 ('MANO_HOLD_MAX', r'^const int MANO_HOLD_MAX\s*=\s*(\d+);', '%', 'POWER CAP of the right arm while a mano runs (hold law output and holdI limited to +-this)'),
 ('HOLD_MAX_SPEED', r'^const int\s+HOLD_MAX_SPEED\s*=\s*(\d+);', '%', 'cap outside a mano and for holdI before a target is reached (e.g. the return after a stop)'),
 ('returnSpeed', r'^int\s+returnSpeed\s*=\s*(\d+);', '%', 'initial "reverse speed": posMaxSpeed of the return to 0 after a failed mano ("> Right -> 0.0 deg at up to 5%"); settable at run time (rspeed)'),
 ('defaultSpeed', r'^int\s+defaultSpeed\s*=\s*(\d+);', '%', 'initial "speed" (goToAngle outside the mano ramp); settable at run time'),
 ('ENCODER_CPR', r'^const float ENCODER_CPR\s*=\s*([-\d.]+);', 'counts/motor rev', 'HD Hex motor encoder counts per motor revolution as used by the code'),
 ('R_GEAR_RATIO', r'^const float R_GEAR_RATIO\s*=\s*([^;]+);', '', 'right shoulder gearbox ratio (expression; value computed in the next row)'),
 ('R_MOTOR_INVERT', r'^const bool R_MOTOR_INVERT = (\w+),', '', 'right motor direction flip'),
 ('R_ENCODER_INVERT', r'^const bool R_MOTOR_INVERT = \w+, R_ENCODER_INVERT = (\w+);', '', 'right encoder direction flip'),
 ('POS_KP', r'^const float\s+POS_KP\s*=\s*([-\d.]+);', '%/deg', 'position move gain (before a target is reached; not used by the mano ramp)'),
 ('POS_MIN_SPEED', r'^const int\s+POS_MIN_SPEED\s*=\s*(\d+);', '%', 'lowest speed of a position move'),
 ('POS_TOLERANCE', r'^const float\s+POS_TOLERANCE\s*=\s*([-\d.]+);', 'deg', '"close enough"; the mano ramp ends within 2*POS_TOLERANCE of its end'),
 ('HOLD_KP', r'^const float\s+HOLD_KP\s*=\s*([-\d.]+);', '%/deg', 'hold law P gain (the mano ramp runs on the hold law)'),
 ('HOLD_KI', r'^const float\s+HOLD_KI\s*=\s*([-\d.]+);', '%/deg per loop pass', 'hold law I gain: holdI += err*HOLD_KI each pass (comment says every 10 ms)'),
 ('HOLD_I_ZONE', r'^const float\s+HOLD_I_ZONE\s*=\s*([-\d.]+);', 'deg', 'holdI grows before a target is reached only this close (or when stuck)'),
 ('HOLD_STUCK_MS', r'^const uint16_t HOLD_STUCK_MS\s*=\s*(\d+);', 'ms', 'no count this long = stuck (position moves)'),
 ('POS_STALL_MS', r'^const uint16_t POS_STALL_MS\s*=\s*(\d+);', 'ms', '"not moving even at full power" after this long stuck at HOLD_MAX_SPEED (position moves)'),
 ('POS_RUNAWAY_DEG', r'^const float\s+POS_RUNAWAY_DEG\s*=\s*([-\d.]+);', 'deg', '"moving the wrong way" guard'),
 ('ENC_SILENT_OUT', r'^const int\s+ENC_SILENT_OUT\s*=\s*(\d+);', '%', 'encoder-silence guard: output change that must give counts'),
 ('ENC_SILENT_MS', r'^const uint16_t ENC_SILENT_MS\s*=\s*(\d+);', 'ms', 'encoder-silence guard time ("mano: no encoder count" / "no encoder count at all")'),
 ('MANO_TOP_PAUSE_MS', r'^const unsigned long MANO_TOP_PAUSE_MS\s*=\s*(\d+);', 'ms', 'pause at the top (after the elbow/wrist have arrived)'),
 ('RIGHT_ELBOW_ON', r'^const bool RIGHT_ELBOW_ON\s*=\s*(\w+);', '', 'right elbow servo D26 attached'),
 ('RIGHT_SERVO_MIN_US', r'^const int RIGHT_SERVO_MIN_US\s*=\s*(\d+);', 'us', 'elbow D26 pulse at angle 0 (attach(26, MIN, 2400))'),
 ('RIGHT_REST_ANGLE', r'^const int RIGHT_REST_ANGLE\s*=\s*(-?\d+);', 'servo deg', 'elbow D26 rest'),
 ('MANO_ELBOW_ANGLE', r'^const int\s+MANO_ELBOW_ANGLE\s*=\s*(-?\d+);', 'servo deg', 'elbow D26 angle in the mano'),
 ('MANO_WRIST_ANGLE', r'^const int MANO_WRIST_ANGLE\s*=\s*(-?\d+);', 'servo deg', 'wrist D8 angle in the mano (rest 90)'),
 ('MANO_SWEEP_MS', r'^const uint8_t MANO_SWEEP_MS\s*=\s*(\d+);', 'ms/servo deg', 'mano servos step 1 deg per this, going to "up"'),
 ('MANO_SWEEP_BACK_MS', r'^const uint8_t MANO_SWEEP_BACK_MS\s*=\s*(\d+);', 'ms/servo deg', 'mano servos step 1 deg per this, going back to rest'),
]
# code lines (no single value): name, regex, meaning
CODE = [
 ('mano_cap_select', r'int\s+cap\s*=\s*mano \? MANO_HOLD_MAX : HOLD_MAX_SPEED;', 'hold law cap = MANO_HOLD_MAX while a mano runs'),
 ('holdI_limit_hold_law', r'float i = constrain\(m\.holdI \+ err \* HOLD_KI, -cap, cap\);', 'holdI limits in the hold law: [-cap, +cap] (35 % in a mano)'),
 ('holdI_no_learning_at_cap', r'if \(!mano \|\| fabs\(out\) < cap\) m\.holdI = i;', 'in a mano holdI does not grow while the output is at the cap'),
 ('hold_output', r'out = i \+ err \* HOLD_KP;', 'hold law: out = holdI + err*HOLD_KP'),
 ('hold_output_limit', r'm\.target = constrain\(\(int\)out, -cap, cap\);', 'output limited to +-cap'),
 ('holdI_limit_before_reach', r'm\.holdI = constrain\(m\.holdI \+ e \* HOLD_KI, -HOLD_MAX_SPEED, HOLD_MAX_SPEED\);', 'holdI limits before a target is reached (return after a stop): +-HOLD_MAX_SPEED'),
 ('ramp_start', r'goToAngle\(a, motorAngle\(a\), MANO_ARM_SPEED\);', 'ramp start: target = the arm\'s angle now -> this is the "> Right -> X deg at up to N%" line (X = angle at the start / at the top)'),
 ('ramp_hold_law', r'a\.posReached = true;\s+// the hold law tracks the moving target', 'the ramp is tracked by the hold law'),
 ('ramp_lead', r'manoTarget = min\(min\(manoTarget \+ adv, manoRampTo\), here \+ MANO_LEAD_DEG\);', 'target slides at the ramp rate, at most MANO_LEAD_DEG ahead'),
 ('ramp_end', r'if \(end && \(fabs\(manoRampTo - here\) <= 2 \* POS_TOLERANCE \|\| dt > rampMs \+ 3000\)\)', 'ramp over: within 2*POS_TOLERANCE of the end, or 3 s after the nominal ramp time'),
 ('guard_no_encoder_mano', r'if \(labs\(readCount\(a\) - a\.moveStartCount\) <= 1 && abs\(a\.current - a\.moveStartOut\) >= ENC_SILENT_OUT\) \{', '"mano: no encoder count": <= 1 count since the ramp start while the output moved >= ENC_SILENT_OUT, for ENC_SILENT_MS'),
 ('guard_no_encoder_msg', r'abortPosition\(a, F\("mano: no encoder count - encoder cable loose\?"\)\);', 'message'),
 ('guard_progress_1deg', r'if \(fabs\(here - manoLastAngle\) >= 1\.0\) \{ manoLastAngle = here; manoLastMoveMs = now; \}', 'progress = 1 deg of movement'),
 ('guard_not_moving', r'if \(fabs\(target - here\) > 3\.0 && \(long\)\(now - manoLastMoveMs\) > \(long\)MANO_LAG_MS\) \{', '"mano: the arm is not moving": target > 3 deg away and no 1 deg of progress for MANO_LAG_MS'),
 ('guard_not_moving_msg', r'abortPosition\(a, F\("mano: the arm is not moving \(blocked, or encoder loose\)\."\)\);', 'message'),
 ('fail_return_home', r'goToAngle\(\*s\.arm, armStartDeg\(\*s\.arm\), returnSpeed\);\s*$', 'after a stop in the RISE the arm goes back to its start at returnSpeed (a stop in the DESCENT leaves it there)'),
 ('mano_servo_elbow', r'\{ &rightServo,\s+RIGHT_REST_ANGLE, MANO_ELBOW_ANGLE,', 'elbow D26: rest RIGHT_REST_ANGLE -> MANO_ELBOW_ANGLE'),
 ('mano_servo_d27', r'\{ &rightElbowServo,\s+(\d+),\s+(\d+),', 'D27 (below the shoulder): rest -> up (equal = it does not move)'),
 ('mano_servo_wrist', r'\{ &rightWristServo,\s+(\d+),\s+(\w+),', 'wrist D8: rest -> up'),
]


def find(lines, rx):
    r = re.compile(rx)
    for i, l in enumerate(lines, 1):
        m = r.search(l)
        if m:
            return i, m, l.rstrip()
    return None, None, ''


def num(s):
    try:
        return float(s)
    except (TypeError, ValueError):
        return None


rows = []
for v in vers:
    s8 = v['sha8']
    p = os.path.join(PIN, f'wro_puertorico_{s8}.ino')
    data = open(p, 'rb').read()
    assert hashlib.sha256(data).hexdigest() == v['sha256'], p
    L = data.decode('utf-8').split('\n')
    vals = {}

    def add(item, value, unit, ln, text, meaning):
        rows.append(dict(firmware_sha8=s8, runs=v['runs'], item=item, value=value, unit=unit,
                         line=ln if ln else '', line_text=text.strip()[:220], meaning=meaning))

    for name, rx, unit, meaning in CONST:
        ln, m, text = find(L, rx)
        val = m.group(1).strip() if m else 'NOT IN THIS VERSION'
        vals[name] = val
        add(name, val, unit, ln, text, meaning)
        if name == 'R_GEAR_RATIO' and m:
            g = eval(val, {'__builtins__': {}})          # e.g. (76.0 / 21.0) * (68.0 / 13.0)
            vals['R_GEAR_RATIO_value'] = g
            add('R_GEAR_RATIO_value', f'{g:.4f}', ':1', ln, text, 'value of the expression above')
    ln, m, text = find(L, r'^Motor rightMotor = .*ENCODER_CPR \* R_GEAR_RATIO / 360\.0')
    cpd = num(vals['ENCODER_CPR']) * vals['R_GEAR_RATIO_value'] / 360.0
    add('right_counts_per_deg', f'{cpd:.4f}', 'counts/deg', ln, text, 'ENCODER_CPR * R_GEAR_RATIO / 360 (rightMotor countsPerDeg); 1 count = %.3f deg' % (1 / cpd))
    for name, rx, meaning in CODE:
        ln, m, text = find(L, rx)
        add(name, ('found' if m else 'NOT IN THIS VERSION') if not (m and m.groups()) else '/'.join(m.groups()), '', ln, text, meaning)
    # rise / descent order of the servos (S_ARM_UP / S_ELBOW_DOWN cases)
    a = next(i for i, l in enumerate(L) if l.strip() == 'case S_ARM_UP:')
    b = next(i for i in range(a + 1, len(L)) if L[i].strip().startswith('case S_TOP_PAUSE'))
    blk = L[a:b]
    def at(sub):
        for k, l in enumerate(blk):
            if sub in l:
                return k
        return None
    k_sweep = at('bool swept = manoSweep(now);')
    k_ramp = at('if (!manoRampService(s, now)) break;')
    k_from = at('MANO_ELBOW_FROM_DEG')
    if k_from is not None and k_sweep is not None and k_sweep < k_ramp:
        order = f'elbow bends DURING the rise, once the shoulder is MANO_ELBOW_FROM_DEG above its start; wrist after the ramp and the elbow (lines {a+1+k_from}, {a+1+k_sweep}, {a+1+k_ramp})'
    elif k_sweep is not None and k_ramp is not None and k_sweep < k_ramp:
        order = f'elbow bends DURING the rise from the start (manoSweep line {a+1+k_sweep} before manoRampService line {a+1+k_ramp}); wrist after both have arrived'
    else:
        order = f'arm FIRST (manoRampService line {a+1+k_ramp}), then the elbow, then the wrist (one manoSweep per pass after the ramp)'
    add('rise_order', order, '', a + 1, L[a], 'what the elbow/wrist servos do during the rise (S_ARM_UP case)')
    c = next(i for i, l in enumerate(L) if l.strip() == 'case S_ELBOW_DOWN:')
    d = next(i for i in range(c + 1, len(L)) if L[i].strip().startswith('case S_ARM_SETTLE'))
    dblk = '\n'.join(L[c:d])
    if 'manoServos[MANO_ELBOW].target = manoServos[MANO_ELBOW].rest;\n      manoRampStart' in dblk:
        dorder = 'MIRRORED: after the wrist is back the ramp down starts at once and the elbow straightens during the descent'
    elif vals.get('MANO_WRIST_ANGLE') == 'NOT IN THIS VERSION':
        dorder = 'no wrist in this version: elbow back (MANO_SWEEP_BACK_MS per deg), THEN the ramp down with a straight elbow'
    else:
        dorder = 'wrist back, then the elbow back (MANO_SWEEP_BACK_MS per deg), THEN the ramp down with a straight elbow'
    add('descent_order', dorder, '', c + 1, L[c], 'S_ELBOW_DOWN case')
    ln, m, text = find(L, r'Serial\.println\(F\("MANO: arm up[^"]*"\)\);')
    add('start_message', m.group(0)[18:-4] if m else '', '', ln, text, 'printed at the mano start (used to check the log against the version)')
    ln, m, text = find(L, r'Serial\.println\(F\("MANO: (?:wrist|elbow) back[^"]*"\)\);')
    add('top_pause_end_message', m.group(0)[18:-4] if m else '', '', ln, text, 'printed when the top pause ends')
    # derived timings (seconds)
    tgt, st = num(vals['MANO_TARGET_DEG']), num(vals['R_START_DEG'])
    upr, dnr = num(vals['MANO_ARM_UP_DEG_S']), num(vals['MANO_ARM_DOWN_DEG_S'])
    add('derived_ramp_up_s', f'{(tgt - st) / upr:.2f}', 's', '', '', '(MANO_TARGET_DEG - R_START_DEG) / MANO_ARM_UP_DEG_S, from rest 0')
    add('derived_ramp_down_s', f'{(tgt - st) / dnr:.2f}', 's', '', '', '(MANO_TARGET_DEG - R_START_DEG) / MANO_ARM_DOWN_DEG_S')
    rest, el = num(vals['RIGHT_REST_ANGLE']), num(vals['MANO_ELBOW_ANGLE'])
    sw, swb = num(vals['MANO_SWEEP_MS']), num(vals['MANO_SWEEP_BACK_MS'])
    add('derived_elbow_sweep_up_s', f'{abs(el - rest) * sw / 1000:.2f}', 's', '', '', '|MANO_ELBOW_ANGLE - RIGHT_REST_ANGLE| * MANO_SWEEP_MS')
    add('derived_elbow_sweep_back_s', f'{abs(el - rest) * swb / 1000:.2f}', 's', '', '', '|MANO_ELBOW_ANGLE - RIGHT_REST_ANGLE| * MANO_SWEEP_BACK_MS')
    wa = num(vals['MANO_WRIST_ANGLE'])
    if wa is not None:
        add('derived_wrist_sweep_up_s', f'{abs(wa - 90) * sw / 1000:.2f}', 's', '', '', '|MANO_WRIST_ANGLE - 90| * MANO_SWEEP_MS')
        add('derived_wrist_sweep_back_s', f'{abs(wa - 90) * swb / 1000:.2f}', 's', '', '', '|MANO_WRIST_ANGLE - 90| * MANO_SWEEP_BACK_MS')

with open(os.path.join(OUT, 'arm_constants_by_version.csv'), 'w', newline='', encoding='utf-8') as fh:
    w = csv.DictWriter(fh, fieldnames=list(rows[0].keys()))
    w.writeheader()
    w.writerows(rows)
print(len(vers), 'versions,', len(rows), 'rows')
# a compact view of what changes between versions
keys = ['MANO_TARGET_DEG', 'MANO_ARM_UP_DEG_S', 'MANO_ARM_DOWN_DEG_S', 'MANO_HOLD_MAX', 'MANO_LAG_MS', 'ENC_SILENT_OUT', 'ENC_SILENT_MS',
        'RIGHT_SERVO_MIN_US', 'RIGHT_REST_ANGLE', 'MANO_ELBOW_ANGLE', 'MANO_WRIST_ANGLE', 'MANO_SWEEP_MS', 'MANO_SWEEP_BACK_MS', 'MANO_ELBOW_FROM_DEG', 'RIGHT_ELBOW_ON']
for v in vers:
    d = {r['item']: r['value'] for r in rows if r['firmware_sha8'] == v['sha8']}
    print(v['sha8'], v['runs'].ljust(7), ' '.join(f'{k.replace("MANO_", "")}={d[k]}' for k in keys if d[k] != 'NOT IN THIS VERSION'),
          '|', d['rise_order'][:28], '|', d['descent_order'][:9])
