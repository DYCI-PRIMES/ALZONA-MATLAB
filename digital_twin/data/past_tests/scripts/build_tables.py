"""Build the past-test tables for the ALZONA arm twin (manos of 24-26 Nov 2026).

Inputs (read only): alzona-final/static/arduino.log, Desktop/climb-switch-backup/*.ino,
the session transcripts (via the evidence files made by dump_call.py / replay_edits.py),
the replay outputs (byte-exact rebuilds) in <replay dir>.

Outputs (new files only):
  ../mano_runs_24_26nov.csv, ../firmware_windows_24_26nov.csv, ../arm_constants_by_version.csv,
  ../evidence/firmware_versions_24_26nov.csv, and NEW pinned copies
  spec/firmware/wro_puertorico_<sha8>.ino (never overwrites an existing one).

Usage: python -I build_tables.py <replay dir> [--pin]
"""
import csv, hashlib, os, re, shutil, sys
from datetime import datetime, timedelta

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import mano_runs as M

HERE = os.path.dirname(os.path.abspath(__file__))
OUT = os.path.dirname(HERE)                                   # data/past_tests
TWIN = os.path.dirname(os.path.dirname(OUT))                  # digital_twin
PIN = os.path.join(TWIN, 'spec', 'firmware')
BK = r'C:\Users\Robotics\Desktop\climb-switch-backup'
REPLAY = sys.argv[1]
DO_PIN = '--pin' in sys.argv
PRE_EXISTING = {'a028a41b', 'fab7a083', 'dc737298', '4fae5dc7', '19f75294', '70f999cd', '0079d570', '2282fbf3', '7057ae73'}
T = lambda s: datetime.strptime(s, '%Y-%m-%d %H:%M:%S')


def sha(p):
    return hashlib.sha256(open(p, 'rb').read()).hexdigest()


def bk(n):
    return os.path.join(BK, n)


def rep(step):
    import glob
    return glob.glob(os.path.join(REPLAY, f'out_{step}_*.ino'))[0]


# ---------------------------------------------------------------------------
# Every firmware text uploaded 24 Nov 20:51 - 26 Nov 15:58, how it is known.
# copy = a file holding exactly that text (checked by SHA-256 below).
# ---------------------------------------------------------------------------
V = [
 # sha8, name, copy, rebuild step, how the text is known
 ('4479b37c', 'pr_build32 (mano climb review fixes)', bk('wro_puertorico_v13_before_wrist.ino'), 'e01',
  'rebuild: backup v12_mano_climb_uploaded (cp in the same command, 3af6a22f L30891) + edit_mano_climb_fix.py (recorded verbatim, 3af6a22f L30891) = backup v13_before_wrist (cp 21:13:19, db17c728 L504), byte for byte'),
 ('4b85eec3', 'pr_build33 (mano wrist 130)', os.path.join(BK, 'before_second_check_fixes', 'wro_puertorico.ino'), 'e02',
  'rebuild: backup v13_before_wrist + edit_mano_wrist.py (db17c728 L505/L517) = backup before_second_check_fixes/wro_puertorico.ino (cp 21:28:15, db17c728 L699)'),
 ('07f6032d', 'pr_build34 (second check fixes)', bk('wro_puertorico_v14_before_normal_range.ino'), 'e03',
  'rebuild: before_second_check_fixes/wro_puertorico.ino + edit_second_check.py (db17c728 L718) = backup v14_before_normal_range (cp 21:44:17, db17c728 L835); printed grep line 998 identical'),
 ('da83f79d', 'pr_build35 (elbow normal range) - compiled, never uploaded', bk('wro_puertorico_v15_before_left_pins.ino'), 'e04',
  'rebuild: v14 + edit_normal_range.py (db17c728 L835) = backup v15_before_left_pins'),
 ('1949c0e1', 'pr_build36 (left pins, right elbow OFF)', bk('wro_puertorico_v16_elbow_off.ino'), 'e05',
  'rebuild: v15 + edit_left_pins.py (db17c728 L889) + help-text edit (db17c728 L902) = backup v16_elbow_off (cp 21:54:05, db17c728 L967)'),
 ('a23f64a5', 'pr_build37 (right elbow ON, normal range)', bk('wro_puertorico_before_climb_continues.ino'), 'e06',
  'rebuild: v16_elbow_off + RIGHT_ELBOW_ON edit (db17c728 L967) = backup before_climb_continues (cp 25 Nov 11:30:41, 05e46c7f L10514)'),
 ('557e0b60', 'climb carries on when the arm fails', bk('wro_puertorico_before_gentle_return.ino'), 'e07',
  'rebuild: before_climb_continues + python edit (05e46c7f L10514) = backup before_gentle_return (cp 11:46, 05e46c7f L10614)'),
 ('a4007c9e', 'gentle return (down 15 deg/s, sweep back 40 ms)', bk('wro_puertorico_before_elbow80_cenc.ino'), 'e08',
  'rebuild: before_gentle_return + sed (05e46c7f L10614) = backup before_elbow80_cenc (cp 11:53, 05e46c7f L10681); 2 printed grep lines identical'),
 ('5ef88eaf', 'C_ENCODER_INVERT false + MANO_ELBOW_ANGLE 80', None, 'e09',
  'rebuild ONLY (no backup of this text was made): before_elbow80_cenc + sed (05e46c7f L10681); confirmed by the next step: the 11:59 sed (05e46c7f L10734) applied to it changes line 1569 and gives exactly backup before_climb35_svpins (cp 12:25); 2 printed grep lines identical'),
 ('0dfe4a3d', 'MANO_ELBOW_ANGLE back to 0', bk('wro_puertorico_before_climb35_svpins.ino'), 'e10',
  'rebuild: 5ef88eaf + sed (05e46c7f L10734, no backup made) = backup before_climb35_svpins (cp 12:25, 05e46c7f L10887); 1 printed grep line identical'),
 ('e1a2ee6b', 'climb speeds 35 + sv pin table', bk('wro_puertorico_before_elbow_during_rise.ino'), 'e11',
  'rebuild: before_climb35_svpins + python edit (05e46c7f L10887) = backup before_elbow_during_rise (cp 12:30, 05e46c7f L10923); 3 printed grep lines identical'),
 ('9c19c8f1', 'elbow bends during the rise (rest 40 -> 0)', bk('wro_puertorico_before_elbow500.ino'), 'e12',
  'rebuild: before_elbow_during_rise + python edit (05e46c7f L10923) = backup before_elbow500 (cp 12:33, 05e46c7f L10987). Uploaded twice: 12:31 and 12:39 (the 12:38 revert copies before_elbow500 back, 05e46c7f L11033)'),
 ('677714fa', 'elbow servo min 500 us (rest 43)', None, 'e13',
  'rebuild ONLY (reverted 4 min later, no backup of it): before_elbow500 (cp in the same command) + sed (05e46c7f L10987); all 7 grep lines printed right after the edit are identical'),
 ('a9edc17f', 'elbow rest 0 / mano 120 (during rise)', bk('wro_puertorico_before_elbow_after_arm.ino'), 'e15',
  'rebuild: before_elbow_rest0_120 (= 9c19c8f1) + sed (05e46c7f L11096) = backup before_elbow_after_arm (cp 12:48, 05e46c7f L11145); 4 printed grep lines identical'),
 ('b7bd0a9e', 'rest 40 / mano 0, arm FIRST then elbow', bk('wro_puertorico_before_elbow_rest0_120_v2.ino'), 'e16',
  'rebuild: before_elbow_after_arm + python edit (05e46c7f L11145) = backup before_elbow_rest0_120_v2 (cp 13:07, 05e46c7f L11184); 2 printed grep lines identical'),
 ('9c4122e2', 'rest 0 / mano 120, arm first', bk('wro_puertorico_before_rest40_mano120.ino'), 'e17',
  'rebuild: before_elbow_rest0_120_v2 + sed (05e46c7f L11184) = backup before_rest40_mano120 (cp 13:12, 05e46c7f L11221); 3 printed grep lines identical'),
 ('b065bf28', 'rest 40 / mano 120, arm first', bk('wro_puertorico_before_mano120_slower.ino'), 'e18',
  'rebuild: before_rest40_mano120 + sed (05e46c7f L11221) = backup before_mano120_slower (cp 13:14:48, 05e46c7f L11260); 2+5 printed grep lines identical'),
 ('61e49b7f', 'MANO_TARGET 120, down 10 deg/s, sweep back 60 ms', bk('wro_puertorico_before_elbow_during_rise_v2.ino'), 'e20',
  'rebuild: before_mano120_slower + sed (05e46c7f L11265) = backup before_elbow_during_rise_v2 (cp 13:18, 05e46c7f L11310); 3 printed grep lines identical'),
 ('d23ae4f3', 'elbow bends during the rise again (team-confirmed angles)', bk('wro_puertorico_before_head_front_slower_arm.ino'), 'e21',
  'rebuild: before_elbow_during_rise_v2 + python edit (05e46c7f L11310) = backup before_head_front_slower_arm (cp 13:34, 05e46c7f L11367); 5 printed grep lines identical'),
 ('b51ca1ef', 'head front-left-front-right-front + down 6 deg/s', bk('wro_puertorico_before_mirrored_return.ino'), 'e22',
  'rebuild: before_head_front_slower_arm + python edit (05e46c7f L11367) = backup before_mirrored_return (cp 14:11, 05e46c7f L11742); 6 printed grep lines identical'),
 ('1143d126', 'mirrored return (elbow straightens during the descent)', bk('wro_puertorico_before_elbow_from40.ino'), 'e23',
  'rebuild: before_mirrored_return + python edit (05e46c7f L11742) = backup before_elbow_from40 (cp 14:27:11, 05e46c7f L11861)'),
 ('51c9ed96', 'MANO_ELBOW_FROM_DEG 40 - compiled 25 Nov 14:27, never uploaded on its own', bk('wro_puertorico_before_wrist120.ino'), 'e24',
  'rebuild: before_elbow_from40 + python edit (05e46c7f L11861) = backup before_wrist120 (cp 26 Nov 15:21:36, ea423d5e L154)'),
 ('1b78fe85', 'wrist 120 (build_wrist120)', bk('wro_puertorico_before_wrist150.ino'), 'e25',
  'rebuild: before_wrist120 + sed (ea423d5e L154) = backup before_wrist150 (cp 15:37:05, ea423d5e L244) = the compiler\'s own copy build_wrist120/sketch/wro_puertorico.ino.cpp.merged (header + added final newline removed)'),
 ('a028a41b', 'wrist 150 (build_wrist150)', bk('wro_puertorico_before_climb_5x5.ino'), 'e26',
  'rebuild: before_wrist150 + sed (ea423d5e L244) = backup before_climb_5x5 (cp 15:57:40, ea423d5e L321) = pinned a028a41b = the compiler\'s own copy build_wrist150/sketch/wro_puertorico.ino.cpp.merged'),
 ('fab7a083', 'climb 5:1+5:1 (build_climb5x5)', bk('wro_puertorico_before_climb_bow.ino'), 'e27',
  'rebuild: before_climb_5x5 + sed (ea423d5e L321) = backup before_climb_bow (cp 27 Nov 13:05) = pinned fab7a083 = the compiler\'s own copy build_climb5x5/sketch/wro_puertorico.ino.cpp.merged'),
]

VER = {}
for sha8, name, copy, step, how in V:
    r = rep(step)
    h = sha(r)
    assert h[:8] == sha8, (sha8, h)
    if copy:
        assert sha(copy) == h, (sha8, copy)
    VER[sha8] = dict(sha256=h, name=name, copy=copy or r, step=step, how=how, rebuild=r)

# ---------------------------------------------------------------------------
# Uploads recorded in the transcripts (local time = UTC+8).
# ---------------------------------------------------------------------------
UP = [
 # local command time, sha8, session:line of the upload call, what the result says, build
 ('2026-11-24 20:51:06', '4479b37c', '3af6a22f L31069 (ran in the background; its output file 3af6a22f.../tasks/bz8e0n0lt.output)',
  '"20:51:06 Mega found on COM5 / upload exit: 0 / backend up: True at 20:51:41 / said: Unknown command"', 'pr_build32 (compiled 20:31:03-20:31:17 right after the edit, 3af6a22f L30895: "Sketch uses 40904 bytes")'),
 ('2026-11-24 21:14:50', '4b85eec3', 'db17c728 L547', '"21:14:50 Mega found on COM5 / upload exit: 0 / backend up: True at 21:15:21"', 'pr_build33 (compiled 21:13:46, db17c728 L518: "Sketch uses 41016 bytes")'),
 ('2026-11-24 21:32:40', '07f6032d', 'db17c728 L765', '"21:32:40 Mega found on COM5 / New upload port: COM5 (serial) / upload exit: 0 / backend up: True at 21:33:09"', 'pr_build34 (compiled 21:28:57, db17c728 L722: "Sketch uses 41248 bytes")'),
 ('2026-11-24 21:47:38', '1949c0e1', 'db17c728 L910', '"21:47:38 Mega found on COM5 / upload exit: 0 / backend up: True at 21:48:06"', 'pr_build36 (compiled 21:46:58, db17c728 L903: "Sketch uses 41246 bytes")'),
 ('2026-11-24 21:55:00', 'a23f64a5', 'db17c728 L989', '"21:55:00 Mega found on COM5 / upload exit: 0 / backend up: True at 21:55:29"', 'pr_build37 (compiled 21:54:09, db17c728 L968: "Sketch uses 41118 bytes")'),
 ('2026-11-24 22:16:55', 'a23f64a5', 'db17c728 L1118 (background; output file db17c728.../tasks/bfqzvu5aq.output)',
  '"22:16:55 Mega found on COM5 / upload exit: 0 / backend up: True at 22:17:24" (re-upload of the same build after the team had the Arduino IDE open, COM5 had vanished at 22:12, db17c728 L1113)', 'pr_build37 again'),
 ('2026-11-25 00:11:08', 'a23f64a5', 'db17c728 L1202', '"Arduino IDE processes: 0 / 00:11:08 Mega found on COM5 / upload exit: 0 / backend up: True at 00:11:43"', 'pr_build37 again'),
 ('2026-11-25 11:31:49', '557e0b60', '05e46c7f L10536', '"New upload port: COM5 (serial)"', 'default build folder, compiled 11:30:41 in the same command as the edit (05e46c7f L10514: "Sketch uses 41074 bytes")'),
 ('2026-11-25 11:49:01', 'a4007c9e', '05e46c7f L10631', '"New upload port: COM5 (serial)"', 'compiled with the edit (05e46c7f L10614: "Sketch uses 41118 bytes")'),
 ('2026-11-25 11:54:44', '5ef88eaf', '05e46c7f L10698', '"New upload port: COM5 (serial)"', 'compiled with the edit (05e46c7f L10681)'),
 ('2026-11-25 11:59:53', '0dfe4a3d', '05e46c7f L10750', '"New upload port: COM5 (serial)"', 'compiled with the edit (05e46c7f L10734)'),
 ('2026-11-25 12:26:15', 'e1a2ee6b', '05e46c7f L10891', '"New upload port: COM5 (serial)"', 'compiled with the edit (05e46c7f L10887: "Sketch uses 41086 bytes")'),
 ('2026-11-25 12:31:18', '9c19c8f1', '05e46c7f L10952', '"New upload port: COM5 (serial)"', 'compiled with the edit (05e46c7f L10923: "Sketch uses 41100 bytes")'),
 ('2026-11-25 12:35:17', '677714fa', '05e46c7f L11004', '"New upload port: COM5 (serial)"', 'compiled with the edit (05e46c7f L10987)'),
 ('2026-11-25 12:39:33', '9c19c8f1', '05e46c7f L11050', '"New upload port: COM5 (serial)"', 'revert: before_elbow500 copied back and compiled (05e46c7f L11033)'),
 ('2026-11-25 12:45:01', 'a9edc17f', '05e46c7f L11112', '"New upload port: COM5 (serial)"', 'compiled with the edit (05e46c7f L11096)'),
 ('2026-11-25 12:49:05', 'b7bd0a9e', '05e46c7f L11161', '"New upload port: COM5 (serial)"', 'compiled with the edit (05e46c7f L11145: "Sketch uses 41086 bytes")'),
 ('2026-11-25 13:08:11', '9c4122e2', '05e46c7f L11200', '"New upload port: COM5 (serial)"', 'compiled with the edit (05e46c7f L11184: "Sketch uses 41066 bytes")'),
 ('2026-11-25 13:12:48', 'b065bf28', '05e46c7f L11237', '"New upload port: COM5 (serial)"', 'compiled with the edit (05e46c7f L11221)'),
 ('2026-11-25 13:15:38', '61e49b7f', '05e46c7f L11282', '"New upload port: COM5 (serial)"', 'compiled with the edit (05e46c7f L11265: "Sketch uses 41074 bytes")'),
 ('2026-11-25 13:18:48', 'd23ae4f3', '05e46c7f L11327', '"New upload port: COM5 (serial)"', 'compiled with the edit (05e46c7f L11310)'),
 ('2026-11-25 13:35:17', 'b51ca1ef', '05e46c7f L11384', '"New upload port: COM5 (serial)"', 'compiled with the edit (05e46c7f L11367)'),
 ('2026-11-25 14:12:27', '1143d126', '05e46c7f L11745', '"New upload port: COM5 (serial)"', 'compiled with the edit (05e46c7f L11742: "Sketch uses 41080 bytes")'),
 ('2026-11-26 15:23:54', '1b78fe85', 'ea423d5e L203', '"New upload port: COM5 (serial) / exit 0"', 'build_wrist120 (compiled 15:21:58, ea423d5e L167: "Sketch uses 41138 bytes"); its sketch/wro_puertorico.ino.cpp.merged hashes to 1b78fe85'),
 ('2026-11-26 15:38:45', 'a028a41b', 'ea423d5e L264', '"New upload port: COM5 (serial) / exit 0"', 'build_wrist150 (compiled 15:37:05 in the same command as the sed, ea423d5e L244); its sketch/wro_puertorico.ino.cpp.merged hashes to a028a41b'),
 ('2026-11-26 15:58:19', 'fab7a083', 'ea423d5e L346', '"New upload port: COM5 (serial) / exit 0"', 'build_climb5x5 (compiled 15:57:40, ea423d5e L321); its sketch/wro_puertorico.ino.cpp.merged hashes to fab7a083'),
]

NOIDE = ('no upload: no upload command in any session transcript, and the Arduino IDE (the only other upload route) '
         'was not started - .arduinoIDE/logs has launches only at 24 Nov 20:48:38 and 22:03:54 (none on 25-26 Nov)')
NOUP = {
 '2026-11-24 21:09:56': 'backend started with start.bat by session db17c728 (L453) after the PC rebooted at 21:06:45 (LastBootUpTime printed, db17c728 L448); ' + NOIDE.replace('was not started', 'was not running (the 20:48 instance ended with the 21:06 reboot; next launch 22:03:54)'),
 '2026-11-24 21:31:44': 'backend reconnect, cause not recorded (at 21:32:26 the backend held COM5: "Access to the port COM5 is denied", db17c728 L761); ' + NOIDE.replace('was not started', 'was not running (PC rebooted 21:06:45; next launch 22:03:54)'),
 '2026-11-24 21:43:10': 'backend reconnect, cause not recorded, 5.5 min after the Arduino rebooted by itself at 21:37:43 (log L348: its banner shows the same firmware - "Right servo at initial: 54", "wrist = left wrist (D26)" are pr_build34 texts); ' + NOIDE.replace('was not started', 'was not running (next launch 22:03:54)'),
 '2026-11-25 07:42:55': 'backend start after the PC rebooted at 07:37 (memory note alzona-robot-layout 25 Nov); no session was active; ' + NOIDE,
 '2026-11-25 08:49:26': 'backend reconnect/restart, cause not recorded, no session active; ' + NOIDE,
 '2026-11-25 09:55:01': 'backend reconnect/restart, cause not recorded, no session active; ' + NOIDE,
 '2026-11-25 10:28:29': 'backend restart by session 05e46c7f (L10330: Stop-Process main.py + start.bat), COM5 had been missing at 10:08:44 (L10283); ' + NOIDE,
 '2026-11-25 11:06:05': 'backend reconnect on the next command (robot_link reconnects when a command arrives), cause not recorded; ' + NOIDE,
 '2026-11-25 12:23:31': 'backend restart after a direct serial test by 05e46c7f (L10843: climb_elbow_test.py with the backend stopped, then start.bat); ' + NOIDE,
 '2026-11-25 13:53:45': 'backend restart by 05e46c7f for a main.py change (L11596: Stop-Process + start.bat); ' + NOIDE,
 '2026-11-25 14:06:13': 'backend restart by 05e46c7f (L11685: Stop-Process + start.bat); ' + NOIDE,
 '2026-11-25 14:09:31': 'backend restart after the direct serial trace mano_trace.py by 05e46c7f (L11716); ' + NOIDE,
 '2026-11-25 14:20:15': 'backend restart after the direct serial trace mano_trace.py by 05e46c7f (L11821); ' + NOIDE,
 '2026-11-25 14:25:51': 'backend restart after the direct serial test shoulder_only.py by 05e46c7f (L11855); the 14:27 compile of MANO_ELBOW_FROM_DEG (05e46c7f L11861) was NOT uploaded; ' + NOIDE,
 '2026-11-26 09:58:57': 'first line of 26 Nov: backend start, cause not recorded, no session active; ' + NOIDE,
 '2026-11-26 14:14:32': 'backend reconnect/restart, cause not recorded; session ea423d5e was open but only read files (L98-L113, 14:21); ' + NOIDE,
}

ev = M.events()
recon = [(ln, t) for ln, t, x in ev if x.startswith('Unknown command') and t < T('2026-11-26 16:30:00')]

# match each reconnect to an upload (reconnect within 75 s after the upload command)
windows = []
up_used = set()
for ln, t in recon:
    u = [i for i, x in enumerate(UP) if 0 <= (t - T(x[0])).total_seconds() <= 75 and i not in up_used]
    if u:
        i = u[0]
        up_used.add(i)
        tu, s8, call, quote, build = UP[i]
        windows.append(dict(t=t, ln=ln, kind='upload', sha8=s8, upload=UP[i]))
    else:
        key = t.strftime('%Y-%m-%d %H:%M:%S')
        windows.append(dict(t=t, ln=ln, kind='no upload', sha8=None, cause=NOUP.get(key, 'UNCLASSIFIED')))
assert len(up_used) == len(UP) - 1, 'every upload except the 20:51 one (before the log) has its reconnect'
# firmware running after each reconnect
cur = '4479b37c'      # uploaded 24 Nov 20:51:06 (before the log starts at 21:09:56)
for w in windows:
    if w['kind'] == 'upload':
        cur = w['sha8']
    w['running'] = cur

runs = M.parse_runs()


def running_at(t):
    fw, win = '4479b37c', None
    for w in windows:
        if w['t'] <= t:
            fw, win = w['running'], w
    return fw, win


def ranges(ns):
    out, i = [], 0
    while i < len(ns):
        j = i
        while j + 1 < len(ns) and ns[j + 1] == ns[j] + 1:
            j += 1
        out.append(str(ns[i]) if i == j else f'{ns[i]}-{ns[j]}')
        i = j + 1
    return ' '.join(out)


def pinned_name(s8):
    return f'wro_puertorico_{s8}.ino'


# ---------------------------------------------------------------------------
# A) runs
# ---------------------------------------------------------------------------
def climb_summary(r):
    out = []
    rel = r['rel']
    for ln, t, x in r['climb_lines']:
        s = None
        if x.startswith('> Climb ->'):
            m = re.search(r'-> (-?[\d.]+) deg at up to (\d+)%', x)
            s = ('up' if float(m.group(1)) < 0 else 'down') + f' {m.group(2)}%'
        elif 'Climb angle move stopped' in x:
            s = 'stopped: ' + x.split('stopped: ')[1].split(' - ')[0].split(' (')[0]
        elif x.startswith('CLIMB DONE - at the TOP'):
            m = re.search(r'at (-?[\d.]+) deg', x)
            s = f'TOP switch at {m.group(1)} deg' if m else 'TOP switch'
        elif x.startswith('CLIMB DONE - at the BOTTOM'):
            s = 'BOTTOM switch'
        elif 'BOTTOM limit switch (D14) is pressed' in x:
            s = 'BOTTOM already pressed'
        elif x.startswith('! TOP') or x.startswith('! BOTTOM'):
            continue
        if s:
            out.append(f'{rel(t):.0f}s {s}')
    return '; '.join(out)


fwcache = {}


def fwtext(s8):
    if s8 not in fwcache:
        fwcache[s8] = open(VER[s8]['copy'], 'rb').read().decode('utf-8')
    return fwcache[s8]


def const_val(text, name):
    m = re.search(r'^\s*(?:const\s+)?[\w ]*?\b' + name + r'\s*=\s*([^;]+);', text, re.M)
    return m.group(1).strip() if m else None


rows = []
for r in runs:
    rel = r['rel']
    s8, win = running_at(r['start_time'])
    fr, st, te, bk_, ds = r['first_right'], r['stop'], r['top_end'], r['back'], r['descent']
    outcome = 'stopped' if st else 'normal'
    up_s = rel(te[1]) if te else None
    down_s = (bk_[1] - te[1]).total_seconds() if (te and bk_ and (not st or st[1] > bk_[1])) else None
    ramp_down_s = (bk_[1] - ds[1]).total_seconds() if (ds and bk_ and down_s is not None) else None
    notes = []
    ops = [(t, x) for ln, t, x in r['operator'] if not x.startswith('HEAD')]
    if ops:
        kinds = sorted({('E-STOP' if 'EMERGENCY' in x else 'STOP') for t, x in ops})
        notes.append(f'operator {"/".join(kinds)} at {rel(ops[0][0]):.0f} s' + (f' ({len(ops)} stop lines)' if len(ops) > 1 else '')
                     + (' - after the arm was back' if (bk_ and ops[0][0] >= bk_[1]) else ''))
    if te and not bk_ and not st:
        notes.append('descent not finished in the log (operator STOP before "back at the start")')
    if st and te:
        notes.append('stopped DURING THE DESCENT (after the top pause)')
    if fr and abs(fr[3]) > 5:
        notes.append(f'arm angle at the start {fr[3]} deg (not ~0: encoder zero or arm position off)')
    # log vs firmware text: every MANO text and the climb/arm caps printed must be in the assigned firmware
    text = fwtext(s8)
    bad = []
    for ln, t, x in r['mano_lines']:
        core = re.sub(r'-?\d+(\.\d+)?', '#', x)
        pat = re.escape(core).replace('\\#', r'-?\d+(?:\.\d+)?')
        if not re.search(pat.replace(r'\ ', ' '), re.sub(r'\s+', ' ', ' '.join(re.findall(r'F\("([^"]*)"\)', text)))) and \
           not re.search(pat.replace(r'\ ', ' '), text):
            bad.append(x[:40])
    cs = const_val(text, 'climbSpeed')
    for ln, t, x in r['climb_lines']:
        m = re.search(r'> Climb -> (-?[\d.]+) deg at up to (\d+)%', x)
        if m and float(m.group(1)) < 0 and cs and m.group(2) != cs.split()[0]:
            bad.append(f'climb up {m.group(2)}% vs climbSpeed {cs}')
    if fr and str(fr[4]) != const_val(text, 'MANO_ARM_SPEED'):
        bad.append(f'arm {fr[4]}% vs MANO_ARM_SPEED {const_val(text, "MANO_ARM_SPEED")}')
    consistency = 'OK' if not bad else 'MISMATCH: ' + ' | '.join(bad)
    # which versions could have printed this run? (messages, climb %, arm %, descent speed)
    fwdown = const_val(text, 'MANO_ARM_DOWN_DEG_S')
    lag = float(const_val(text, 'MANO_LAG_MS').split()[0]) / 1000.0
    rate = (ds[3] / ramp_down_s) if (ds and ramp_down_s) else None
    cands = []
    for c8 in VER:
        tx = fwtext(c8)
        ok = all(re.search(re.escape(re.sub(r'-?\d+(\.\d+)?', '#', x)).replace('\\#', r'-?\d+(?:\.\d+)?'), tx)
                 for ln, t, x in r['mano_lines'])
        csc = const_val(tx, 'climbSpeed')
        for ln, t, x in r['climb_lines']:
            m = re.search(r'> Climb -> (-?[\d.]+) deg at up to (\d+)%', x)
            if m and float(m.group(1)) < 0 and csc and m.group(2) != csc.split()[0]:
                ok = False
        if ok and ramp_down_s:
            exp = ds[3] / float(const_val(tx, 'MANO_ARM_DOWN_DEG_S'))
            ok = abs(exp - ramp_down_s) <= 1.5          # log times have 1 s steps
        if ok:
            cands.append(c8)
    if win is None:
        ev_txt = (f'fw {s8} uploaded 24 Nov 20:51:06 ({UP[0][2]}: {UP[0][3]}), before the log starts; '
                  f'reconnect 21:09:56 (log L1) = backend start, no upload. ')
    else:
        last_up = None
        for w in windows:
            if w['kind'] == 'upload' and w['t'] <= r['start_time']:
                last_up = w
        if last_up is None:
            ev_txt = f'fw {s8} uploaded 24 Nov 20:51:06 ({UP[0][2]}: {UP[0][3]}). '
        else:
            u = last_up['upload']
            ev_txt = f'fw {s8} uploaded {u[0]} ({u[2]}: {u[3]}; build {u[4]}), reconnect log L{last_up["ln"]} {last_up["t"]:%H:%M:%S}. '
        between = [w for w in windows if (last_up is None or w['t'] > last_up['t']) and w['t'] <= r['start_time'] and w['kind'] != 'upload']
        if between:
            ev_txt += 'Later reconnects before this run were not uploads: ' + ', '.join(f'L{w["ln"]} {w["t"]:%d %b %H:%M:%S}' for w in between) + ' (see firmware_windows csv). '
    ev_txt += f'Text: {VER[s8]["how"]}. sha256 {VER[s8]["sha256"]}.'
    rows.append(dict(
        run_no=r['run_no'], start_time=r['start_time'].strftime('%Y-%m-%d %H:%M:%S'), log_line=r['start_line_no'],
        mano_message=r['mano_msg'],
        start_line=fr[2] if fr else '', arm_target_deg=fr[3] if fr else '', arm_cap_pct=fr[4] if fr else '',
        outcome=outcome, stop_time=st[1].strftime('%Y-%m-%d %H:%M:%S') if st else '',
        stop_after_s=rel(st[1]) if st else '', stop_message=st[2] if st else '',
        top_pause_end_time=te[1].strftime('%Y-%m-%d %H:%M:%S') if te else '', up_s=up_s if up_s is not None else '',
        back_time=bk_[1].strftime('%Y-%m-%d %H:%M:%S') if bk_ else '', down_s=down_s if down_s is not None else '',
        descent_start_deg=ds[3] if ds else '', descent_ramp_s=ramp_down_s if ramp_down_s is not None else '',
        descent_rate_deg_s=f'{rate:.1f}' if rate else '', fw_down_deg_s=fwdown,
        mano_target_deg_fw=const_val(text, 'MANO_TARGET_DEG'), mano_power_cap_pct_fw=const_val(text, 'MANO_HOLD_MAX'),
        last_progress_window_s=(f'{max(0.0, rel(st[1]) - 1 - lag):.1f}..{rel(st[1]) + 1 - lag:.1f}'
                                if (st and 'not moving' in st[2]) else ''),
        return_after_stop=(r['returning'][2] if r['returning'] else '') + ((' / reached ' + str(r['reached'][2]) + ' deg') if (st and r['reached']) else ''),
        climb_messages=climb_summary(r),
        firmware_sha8=s8, firmware_file='spec/firmware/' + pinned_name(s8), exactness='exact',
        exactness_basis=('compiler source copy + rebuild + backup' if s8 in ('1b78fe85', 'a028a41b', 'fab7a083')
                         else ('rebuild + printed grep lines (no later backup)' if s8 in ('5ef88eaf', '677714fa') else 'rebuild + independent backup')),
        log_vs_firmware=consistency,
        versions_matching_log=(f'{len(cands)} of {len(VER)}: ' + ' '.join(cands)) if s8 in cands else f'ASSIGNED VERSION NOT AMONG {cands}',
        notes='; '.join(notes), evidence=ev_txt,
        all_lines=' || '.join(f'{rel(t):.0f}s {x}' for ln, t, x in r['block'] if x.startswith(('> Right', '! Right', 'Right arm', '> Climb', '! Climb', 'CLIMB', 'MANO', '! MANO', 'HEAD', 'Stop', 'STOP', '!!!')))))

ARM_FIRST = {'4479b37c', '4b85eec3', '07f6032d', '1949c0e1', 'a23f64a5', '557e0b60', 'a4007c9e', '5ef88eaf', '0dfe4a3d',
             'e1a2ee6b', 'b7bd0a9e', '9c4122e2', 'b065bf28', '61e49b7f'}      # elbow still straight during the rise


def fit_class(x):
    st = float(x['arm_target_deg']) if x['arm_target_deg'] != '' else 0.0
    if x['outcome'] == 'normal':
        if 'descent not finished' in x['notes']:
            return ('B', 'yes - rise only', 'operator STOP during the descent: rise + top usable, descent not')
        if abs(st) > 5:
            return ('A2', 'yes - with care', f'complete up and down, but the arm angle at the start was {st} deg (encoder zero / arm position)')
        return ('A1', 'yes', 'complete up and down from ~0 deg; timing follows the ramp, descent_start_deg = angle reached at the top')
    m, sa = x['stop_message'], float(x['stop_after_s'])
    if 'no encoder count' in m:
        return ('G', 'no', 'arm did not move at all (<= 1 encoder count in 0.3 s at >= 20 % more output): hardware/no drive, not arm physics')
    if x['top_pause_end_time']:
        if st > 50:
            return ('F2', 'no', f'stopped in the DESCENT; the run started with the encoder at {st} deg, so the angle reference is unknown')
        return ('F1', 'doubtful', 'stopped in the DESCENT (straight elbow, 6 deg/s); something held the arm - cause not established')
    if sa <= 3.5 and x['firmware_sha8'] == '1143d126':
        return ('D', 'no (collision)', 'blocked at ~25 deg in the rise while the elbow bent from the start: forearm against the body (firmware comment + direct trace 25 Nov 14:20, arm 25.1 deg at the 35 % cap)')
    if sa <= 3.5:
        return ('E', 'doubtful', 'stalled ~1.5 s into the rise (elbow waits until 40 deg in this version); cause not established (twin: arm heavier than assumed)')
    posture = 'elbow straight (arm-first version)' if x['firmware_sha8'] in ARM_FIRST else 'elbow bending during the rise'
    return ('C', 'yes - as a limit', f'stalled near the top: never within 3 deg of the ramp end at the 35 % cap; {posture}; stall angle not logged')


for x in rows:
    g, use, why = fit_class(x)
    x['fit_group'], x['usable_for_fit'], x['fit_reason'] = g, use, why
cols = list(rows[0].keys())
for c in ('fit_group', 'usable_for_fit', 'fit_reason'):         # put them after exactness_basis
    cols.remove(c)
k = cols.index('exactness_basis') + 1
cols[k:k] = ['fit_group', 'usable_for_fit', 'fit_reason']
with open(os.path.join(OUT, 'mano_runs_24_26nov.csv'), 'w', newline='', encoding='utf-8') as fh:
    w = csv.DictWriter(fh, fieldnames=cols)
    w.writeheader()
    w.writerows(rows)
print('runs', len(rows), 'normal', sum(r['outcome'] == 'normal' for r in rows), 'stopped', sum(r['outcome'] == 'stopped' for r in rows))
print('log/firmware mismatches:', [(r['run_no'], r['log_vs_firmware']) for r in rows if r['log_vs_firmware'] != 'OK'])

# ---------------------------------------------------------------------------
# B) windows
# ---------------------------------------------------------------------------
brows = [dict(reconnect_time='2026-11-24 20:51:41 (before the log starts)', log_line='', event='upload',
              firmware_after=UP[0][1], firmware_file='spec/firmware/' + pinned_name(UP[0][1]), exactness='exact',
              upload_command_time=UP[0][0], build=UP[0][4],
              manos_in_window='', evidence=f'{UP[0][2]}: {UP[0][3]}. Text: {VER[UP[0][1]]["how"]}')]
for i, w in enumerate(windows):
    nxt = windows[i + 1]['t'] if i + 1 < len(windows) else T('2026-11-27 00:00:00')
    rn = [r['run_no'] for r in rows if w['t'] <= T(r['start_time']) < nxt]
    if w['kind'] == 'upload':
        u = w['upload']
        evd = f'{u[2]}: {u[3]}. Text: {VER[w["sha8"]]["how"]}'
        event = f'upload of {w["sha8"]}'
        build, ut = u[4], u[0]
    else:
        evd = w['cause']
        event = 'backend restart / reconnect (no upload)'
        build, ut = '', ''
    brows.append(dict(reconnect_time=w['t'].strftime('%Y-%m-%d %H:%M:%S'), log_line=w['ln'], event=event,
                      firmware_after=w['running'], firmware_file='spec/firmware/' + pinned_name(w['running']), exactness='exact',
                      upload_command_time=ut, build=build,
                      manos_in_window=(f'{len(rn)} (runs {ranges(rn)})' if len(rn) > 1 else (f'1 (run {rn[0]})' if rn else '0')),
                      evidence=evd))
with open(os.path.join(OUT, 'firmware_windows_24_26nov.csv'), 'w', newline='', encoding='utf-8') as fh:
    w_ = csv.DictWriter(fh, fieldnames=list(brows[0].keys()))
    w_.writeheader()
    w_.writerows(brows)
print('windows', len(brows), 'unclassified', [b['reconnect_time'] for b in brows if 'UNCLASSIFIED' in b['evidence']])

# ---------------------------------------------------------------------------
# versions list (evidence) + pinned copies
# ---------------------------------------------------------------------------
vrows = []
used = sorted({r['firmware_sha8'] for r in rows}, key=lambda s: [v[0] for v in V].index(s))
for sha8, name, copy, step, how in V:
    ups = [u[0] for u in UP if u[1] == sha8]
    nruns = [r['run_no'] for r in rows if r['firmware_sha8'] == sha8]
    p = os.path.join(PIN, pinned_name(sha8))
    status = ''
    if sha8 in used:
        if os.path.exists(p):
            ok = ' (sha256 matches)' if sha(p) == VER[sha8]['sha256'] else ' (SHA MISMATCH!)'
            status = ('pinned before this job (26-27 Nov)' if sha8 in PRE_EXISTING else
                      'NEW pinned copy written 28 Nov by this job from ' + os.path.basename(VER[sha8]['copy'])) + ok
        elif DO_PIN:
            shutil.copyfile(VER[sha8]['copy'], p)
            assert sha(p) == VER[sha8]['sha256']
            status = 'NEW pinned copy written (from ' + os.path.basename(VER[sha8]['copy']) + ', sha256 checked)'
        else:
            status = 'to pin (run with --pin)'
    vrows.append(dict(sha8=sha8, sha256=VER[sha8]['sha256'], what=name, uploads=' / '.join(ups) if ups else 'never uploaded',
                      manos=len(nruns), runs=ranges(nruns), source_copy=VER[sha8]['copy'],
                      pinned=status, how_the_text_is_known=how))
with open(os.path.join(OUT, 'evidence', 'firmware_versions_24_26nov.csv'), 'w', newline='', encoding='utf-8') as fh:
    w_ = csv.DictWriter(fh, fieldnames=list(vrows[0].keys()))
    w_.writeheader()
    w_.writerows(vrows)
for v in vrows:
    print(v['sha8'], v['manos'], v['runs'], v['pinned'])
