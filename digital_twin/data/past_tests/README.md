# Past real tests for the arm twin: the manos of 24-26 Nov 2026

Made on 28 Nov 2026, from files only. The robot was not used: no MATLAB, no serial port, no upload, no Arduino IDE. All sources were treated as read-only.

## What is in this folder

| File | What it holds |
|---|---|
| `mano_runs_24_26nov.csv` | One row for each of the 102 manos in `alzona-final/static/arduino.log` (24 Nov 21:10 to 26 Nov 15:41): timing, stop, firmware, exactness, whether the run can be used for the fit, evidence, and every Right/Climb/MANO/HEAD line of the run. |
| `firmware_windows_24_26nov.csv` | Every backend reconnect ("Unknown command") on 24-26 Nov, plus the 20:51 upload that happened before the log starts. Each row says whether it was an upload (and of which SHA-256) or a restart, which firmware ran afterwards, and the evidence. |
| `arm_constants_by_version.csv` | For each of the 22 firmware versions that ran a mano: the arm constants and code lines, each with its line number and line text. It has one row per value. |
| `evidence/` | `firmware_versions_24_26nov.csv` (every version: SHA-256, uploads, runs, how its text is known, pinned copy), `edit_commands/` (the edit, compile and upload commands, copied verbatim out of the session transcripts), `replay_results.csv`, `grep_line_checks.csv`, `upload_results.txt`, `compiler_source_copies_26nov.txt`, `direct_traces/`. |
| `scripts/` | The Python that produced all of this (run with `python -I`). `run_all.sh` runs it end to end. |
| `../../spec/firmware/` | 21 new pinned copies `wro_puertorico_<sha8>.ino` were written there, each checked by SHA-256. No existing copy was overwritten. |

## Result

**All 102 manos are on exact firmware. There are no "probable" and no "unknown" runs.**

| Day | Manos | Exact | Probable | Unknown | Ended normally | Stopped |
|---|---|---|---|---|---|---|
| 24 Nov (from 21:10) | 6 | 6 | 0 | 0 | 6 | 0 |
| 25 Nov | 82 | 82 | 0 | 0 | 28 | 54 |
| 26 Nov (to 15:41) | 14 | 14 | 0 | 0 | 6 | 8 |
| **Total** | **102** | **102** | 0 | 0 | **40** | **62** |

The manos ran on 22 different texts, each identified by its SHA-256. On 25 Nov alone the firmware was uploaded 16 times.

### What "exact" means here (read this)

**No SHA-256 of the .ino was printed at upload time for any upload of 24-26 Nov.** The sessions only started printing hashes on 27 Nov. This includes a028a41b and fab7a083, which were already in `fw_versions.m`: their status there came from the backup timeline. So "exact" here means the following three checks all hold:

1. **Upload record.** The session transcript has the upload command and its success output. On 25-26 Nov that is `New upload port: COM5 (serial)`; on 24 Nov it is `upload exit: 0`. In `arduino.log`, the "Unknown command" reconnect follows within 30 s. All 26 uploads were checked; see `evidence/upload_results.txt`.
2. **Byte-exact text.** Every session edited the file the same way: copy the .ino to a backup, apply an exact edit (a python script with exact old/new strings, or a `sed`), then compile. The edit commands were copied verbatim from the transcripts. `scripts/replay_edits.py` re-applied each one to its own backup in a scratch folder and hashed the result. **All 26 steps, from `v12_mano_climb_uploaded` (24 Nov 20:30) to `before_climb_bow` (= fab7a083), give text that is byte-identical to the next copy saved independently at the time** (the next backup). That one chain with no breaks also proves that no edit went unrecorded between those copies. Two uploaded texts never got a backup, because each lived only a few minutes:
   - 5ef88eaf (25 Nov 11:54) is pinned down by the next step: its `sed`, applied to the rebuild, gives the 12:25 backup exactly.
   - 677714fa (12:35) is pinned down by the 7 `grep -n` lines that the session printed right after the edit. All 7 are identical to the rebuild.

   Every `grep -n` line printed after an edit (54 lines in 17 steps) matches the rebuild; see `evidence/grep_line_checks.csv`.
3. **The compiler's own copy (26 Nov builds).** The 26 Nov builds used `--build-path`, and their folders are still on disk under a different temp profile, `C:\Users\Robotics\AppData\Local\Temp\claude\91dd19b24f0fb2bd\ea423d5e-...\scratchpad\`. Each folder's `sketch/wro_puertorico.ino.cpp.merged` is the text the compiler read. With arduino-cli's 2 header lines and its added final newline removed, those copies hash exactly to 1b78fe85, a028a41b and fab7a083 (`evidence/compiler_source_copies_26nov.txt`). The 24-25 Nov builds left no source copy behind.

**No other upload happened between two recorded ones.** An upload needs the backend off COM5, so the firmware can only change at a reconnect. Of the 41 reconnects:
- 25 are session uploads (every upload command in all transcripts was found).
- 16 are not uploads (`firmware_windows_24_26nov.csv` gives the cause where one is known). For each of them there is no upload command in any transcript, and the Arduino IDE (the team's only other way to upload) was not running. `C:\Users\Robotics\.arduinoIDE\logs` shows IDE launches only at 24 Nov 20:48 (gone with the 21:06 reboot) and 22:03. During that 22:03 session COM5 vanished; the AI session then re-uploaded pr_build37 at 22:16:55, before the next mano.

**Independent checks against the log itself:**
- Every MANO message and every printed `up to N%` in every run exists in the assigned text (`log_vs_firmware`). The column `versions_matching_log` lists which of the 25 texts could have printed the run, and the assigned one is always among them. For 7 runs it is the only one.
- The measured descent speed (`descent_rate_deg_s`, from the log's 1 s timestamps) follows `MANO_ARM_DOWN_DEG_S` exactly at each switch point: 30 deg/s until run 44, 15 from run 47 (upload 11:49), 10 from run 66 (13:16) and 6 from run 72 (13:35).

## Firmware timeline (version, then runs)

| sha8 | runs | uploaded | what changed for the arm |
|---|---|---|---|
| 4479b37c | 1 | 24 Nov 20:51 (pr_build32) | target 115, up 30 / down 30 deg/s, arm first then the elbow, no wrist, elbow 344 us range |
| 4b85eec3 | 2 | 21:15 (pr_build33) | + wrist 130 after the elbow |
| 07f6032d | 3 | 21:33 (pr_build34) | second-check fixes (climb) |
| 1949c0e1 | 4 | 21:48 (pr_build36) | elbow normal range 544 us, rest 40, **RIGHT_ELBOW_ON false** |
| a23f64a5 | 5-36 | 21:55, again 22:17 and 25 Nov 00:11 (pr_build37) | elbow ON again |
| 557e0b60 | 37-44 | 25 Nov 11:32 | the climb carries on when the arm fails |
| a4007c9e | 45-46 | 11:49 | down 15 deg/s, elbow back 40 ms/deg |
| 5ef88eaf | 47 | 11:55 | elbow mano angle 80 (wrong way) |
| 0dfe4a3d | 48-53 | 12:00 | elbow back to 0 |
| e1a2ee6b | 54 | 12:26 | climb 35 % (arm unchanged) |
| 9c19c8f1 | 55-56, 59-60 | 12:31 and 12:40 (revert) | **elbow bends during the rise** |
| 677714fa | 57-58 | 12:35 | elbow servo min 500 us, rest 43 |
| a9edc17f | 61 | 12:45 | elbow rest 0, mano 120 |
| b7bd0a9e | 62 | 12:49 | rest 40 / mano 0, arm first again |
| 9c4122e2 | 63 | 13:08 | rest 0 / mano 120, arm first |
| b065bf28 | 64-65 | 13:13 | rest 40 / mano 120, arm first |
| 61e49b7f | 66 | 13:16 | **target 120**, down 10 deg/s, elbow back 60 ms/deg |
| d23ae4f3 | 67-71 | 13:19 | elbow during the rise again |
| b51ca1ef | 72-79 | 13:35 | down 6 deg/s (and the head) |
| 1143d126 | 80-99 | 14:12 | **mirrored return**: the elbow straightens during the descent |
| 1b78fe85 | 100 | 26 Nov 15:24 | wrist 120 + **MANO_ELBOW_FROM_DEG 40** (compiled 25 Nov 14:27, uploaded only now) |
| a028a41b | 101-102 | 15:39 | wrist 150 |

These stayed the same in every version: `MANO_ARM_UP_DEG_S` 30, `MANO_HOLD_MAX` 35 % (the real power cap of the right arm in a mano), `MANO_LAG_MS` 1500, `MANO_LEAD_DEG` 8, `HOLD_KP` 2.0, `HOLD_KI` 0.05, `ENC_SILENT_OUT` 20 %, `ENC_SILENT_MS` 300, `R_GEAR_RATIO` (76/21)(68/13) = 18.93 (1.472 counts/deg), `MANO_TOP_PAUSE_MS` 3000. The line numbers are in `arm_constants_by_version.csv`.

## Which runs can be used to fit the arm's weight and friction

The columns `fit_group`, `usable_for_fit` and `fit_reason` of `mano_runs_24_26nov.csv` give the grouping for every run.

| Group | Runs | Use | Why |
|---|---|---|---|
| **A1** normal | 33 runs: 1-8, 47-52, 54-62, 66-69, 72, 87, 93, 99, 100, 102 | **yes** | Up and down complete, starting at about 0 deg. |
| **A2** normal, start angle off | 44 (-14.9 deg), 63 (10.2), 88 (21.1), 92 and 94 (-10.9) | yes, with care | Use the logged start angle. |
| **B** rise only | 53, 73 | yes, rise only | An operator STOP came during the descent. |
| **C** stall near the top | 43, 45, 46, 64, 65 (elbow still straight); 70, 71, 95-98 (elbow bending) | **yes, as a limit** | Stopped after 5-8 s with "mano: the arm is not moving". |
| **D** blocked at about 25 deg | 80-86 (1143d126, 2-3 s) | no (collision) | Not weight or friction. |
| **E** early stall | 101 (a028a41b, 3 s) | doubtful | Cause not established. |
| **F1** descent stall | 74 | doubtful | Stopped 16 s into the 6 deg/s descent. |
| **F2** descent stall, odd start | 75-79 | no | The encoder read 104-119 deg at the start. |
| **G** no motion | 37 runs: 9-42 (25 Nov 07:50-11:40), 89-91 (26 Nov 10:06-10:58) | no | "mano: no encoder count" after 0-1 s. |

What the groups mean, and the firmware lines that explain each kind of stop (line numbers are in the version named):

- **G, 37 runs: the arm did not move at all.** The guard is in `manoRampService` (a23f64a5 line 1669, 1143d126 line 1674). It aborts when the encoder moved at most 1 count (about 0.7 deg) since the ramp began while the output rose by at least `ENC_SILENT_OUT` = 20 %, held for `ENC_SILENT_MS` = 300 ms. This is the guard working as designed, not a physical arm motion.
  - On 25 Nov morning the arm really was dead. Session 05e46c7f asked "which parts don't move"; the team answered "all" (05e46c7f L10353-54). The memory note records that the right arm "works again after the team fixed R_EN/L_EN (D38)". The first run that moved is run 43 at 11:42:44.
  - 26 Nov 10:06-10:58 (runs 89-91): the cause is not recorded. The same firmware later ran normal manos (runs 92-94, 99), so this was a hardware or power state, not the code.
  - I found no sign of a guard bug in these runs. If the team saw one, it is not in the records.
- **D, 7 runs: blocked at about 25 deg in the rise.** In 1143d126 the elbow starts bending at the start of the rise (S_ARM_UP, line 1889: `manoSweep` is called before `manoRampService`). The direct trace of 25 Nov 14:20 on this firmware (`evidence/direct_traces/2026-11-25_1420_mano_trace.*`) shows the arm stopping at 25.1 deg with the output at 35 % (the `MANO_HOLD_MAX` cap). The guard "the arm is not moving" (line 1696: target more than 3 deg away, and no 1 deg of progress for `MANO_LAG_MS` = 1.5 s) fired at 3.1 s. The next version's own comment says why (1b78fe85/a028a41b lines 1889-1891): "the bending forearm hit the body at ~25 deg". So this is a collision, not weight or friction.
- **C, 11 runs: the arm could not get within 3 deg of the end of the ramp** with at most 35 %, so the "not moving" guard fired after 5-8 s. This is real physics, but the stall angle is not in the log. The column `last_progress_window_s` gives the window in which the arm last moved 1 deg: stop time minus 1.5 s, plus or minus the 1 s log steps. That follows directly from the guard logic.
  - Runs 43, 45, 46, 64, 65 (versions that move the arm first) had the elbow still straight. These are the cleanest limits.
  - Runs 70, 71, 95-98 had the elbow bending during the rise, so the load was different and a body contact cannot be excluded.
- **E, run 101:** stopped at 3 s with `MANO_ELBOW_FROM_DEG` 40, so the 25 deg forearm collision should not apply. The twin reproduced it with an arm about twice as heavy as assumed, but that is a model result, not proof. It was the first mano 6 s after the upload. Use it only as a possible case.
- **F, runs 74-79: stopped during the descent.** These ran b51ca1ef: the wrist and elbow go back first, then the arm comes down straight at 6 deg/s. `sideFailed` does not send the arm home after a stop in S_ARM_DOWN (b51ca1ef line 1859), so it stayed where it was.
  - Run 74 started at 5.4 deg. The cause of its stall is not established.
  - Runs 75-79 started with the encoder at 103.9-118.9 deg, although run 74 ended "reached 0.7 deg" and no zeroing command is in the log. The direct trace at 14:09 on the same firmware also starts at 103.9 deg, holds "119.5 deg" with only 10 % output, then needs more and more downward push (to -30 %) and stops at "68 deg".
  - The memory note reads this as "the arm stuck at ~68 deg, something blocks/rubs". With that start reading, the angles of those runs cannot be trusted. One reading that fits (**unproven**) is that the encoder was about 100 deg off and the descent pushed the arm backwards past hanging.
- **A and B, the 40 normal runs.** At 1 s resolution their timing is set by the firmware ramp: the arm kept up with every ramp, and the descent rates equal the firmware rates. Their physical content is:
  - **inequalities**: 35 % was enough to follow 30 deg/s up and to hold at the top; the arm followed the down ramps;
  - **`descent_start_deg`**: the angle the arm actually held at the top when the descent began. It is 112.7-115.5 for target 115 and 119.5-121.6 for target 120, under the hold law with a 35 % cap.

## Notes on the columns

- **`start_line` / `arm_target_deg` / `arm_cap_pct`** are copied as printed, but the printed X is **not** the target. `manoRampStart` calls `goToAngle(a, motorAngle(a), MANO_ARM_SPEED)` (e.g. a028a41b line 1648), so X is the arm's angle when the ramp starts, and N is `MANO_ARM_SPEED` = 8. The ramp itself runs on the hold law, capped at `MANO_HOLD_MAX` = 35 %.
  - The real target is in `mano_target_deg_fw` (115 or 120) and the real cap in `mano_power_cap_pct_fw`.
  - The `> Right -> X` line printed at the descent start gives `descent_start_deg`.
- **`up_s`** is the start to "wrist back" / "elbow back". It includes the ramp, the elbow and wrist sweeps, and the 3 s pause.
- **`down_s`** is "wrist/elbow back" to "Right arm back at the start". It includes the servo sweeps back. **`descent_ramp_s`** is only the ramp, from the descent start line to "back at the start".
- All times have 1 s steps. A 3.85 s ramp can show as 3 or 4 s, which is why run 1 shows 38.5 deg/s.
- **`back_time`** in a run that stopped during the rise is when the arm got home again after the abort (at `returnSpeed` 5 %).
- **`climb_messages`** lists the climb (bow) events. The climb motor failed in most runs ("no encoder count at all" / "not moving even at full power"). The climb does not change the arm control. The one link is that in versions before 557e0b60, an arm failure also sent the climb straight back down (`sideFailed`).

## Extra real data with exact firmware: the direct serial traces

Session 05e46c7f ran small scripts on COM5 with the backend stopped. These runs are **not in `arduino.log`**. They poll `status` about 4 times a second and record **the arm angle and output %**, which is the only power data from before 27 Nov. They are in `evidence/direct_traces/` (raw text plus a parsed CSV). The firmware is known from the reconnect right after each trace.

- `2026-11-25_1425_shoulder_only` (1143d126): `ra 30` brought the arm to 49.6 deg and it **held there at 9 % output** for 5 s. On `rh` it went back down with -2 to -17 %. This is a clean static hold, outside the mano (cap 60 %).
- `2026-11-25_1420_mano_trace` (1143d126): the group D collision trace.
- `2026-11-25_1409_mano_trace` (b51ca1ef): the group F2 trace with the odd start angle. **The transcript itself cut out 2335 characters** of it (about 10 to 15 s); that part is lost.
- `2026-11-25_1222_climb_elbow_test` (0dfe4a3d): climb and elbow only, no arm data.

## Things that were surprising

1. **The 26 Nov manos before 15:24 ran 1143d126**, the 25 Nov 14:12 upload. The 25 Nov 14:27 compile of `MANO_ELBOW_FROM_DEG 40` was never uploaded on its own. It first reached the robot inside 1b78fe85 at 15:24.
   - The 26 Nov 09:58:57 and 14:14:32 reconnects were **not** uploads.
   - `fw/fw_versions.m` says those two, and 15:24:13, are "versions the twin has no copy of". They are in fact 1143d126, 1143d126 and 1b78fe85, all now pinned.
   - I did not edit `fw_versions.m`.
2. **a028a41b and fab7a083 are now independently confirmed** by the compiler's own source copies in the 26 Nov build folders. Before, they rested on the backup timeline only.
3. The printed "`> Right -> 0.0 deg at up to 8%`" looks like a target and a power cap, but it is neither: it is the start angle and an unused speed (see the column notes).
4. Several manos started away from 0 deg (-14.9 to +21.1). Runs 75-79 started at 104-119 deg with no zeroing command logged.
5. 16 of the 41 reconnects were backend restarts, direct-serial tests or USB reconnects, not uploads. "Unknown command" is the firmware's reply to the backend's connect probe, so it is not proof of an upload.
6. On 24 Nov 22:03-22:19 the team had the Arduino IDE open and COM5 disappeared. The session re-uploaded the same pr_build37 at 22:16:55 and again at 00:11:08, so no mano depended on what the IDE did.
7. The two shortest-lived uploads (5ef88eaf, about 5 minutes, 1 mano; 677714fa, about 4 minutes, 2 manos) had no backup. They now exist only as rebuilds, pinned under their hashes.

## Doubts and limits (please read)

- **The definition of exact.** If you require a SHA-256 printed at upload time, no upload of 24-26 Nov has one, not even a028a41b or fab7a083. By that rule all 102 runs would be "probable". By the rule of "byte-exact rebuild checked against an independent copy, plus an upload record", all 102 are exact. I used the second rule and give the basis per run in `exactness_basis`.
- **The 16 non-upload reconnects.** 7 of them have no recorded cause: 24 Nov 21:31:44 and 21:43:10; 25 Nov 08:49:26, 09:55:01 and 11:06:05; 26 Nov 09:58:57 and 14:14:32. For an eighth, 25 Nov 07:42:55, the only cause on record is a memory note about a PC reboot. I ruled out uploads there because no transcript has an upload and the IDE was not launched. An upload from some other tool or PC cannot be strictly excluded, but the log-text and descent-speed checks agree with the assigned version for every run.
- **The 25 Nov uploads** ran `arduino-cli upload` without `--input-dir`, which uploads the last compile of that sketch folder. That compile was in the same command as the edit, 20-80 s earlier. No other session compiled the sketch in between (only 05e46c7f was active).
- **Angle reference.** The log gives no arm angle during a run except at the ramp starts. The odd start angles of runs 44, 63, 75-79, 88, 92 and 94 are unexplained.
- **Where the 0-1 s "no encoder count" stops come from.** On 25 Nov the records point to hardware (the arm not moving, the D38 enable fix). On 26 Nov morning the cause is not recorded.
- `defaultSpeed`, `returnSpeed` and the climb speeds can be changed at run time. No such command appears in the log, and none was sent by the direct scripts, so the initial values were used.
- The memory note times for the 25 Nov uploads are 20-70 min late. The transcripts and the backup file times are what was used here.

## How to rebuild

```bash
bash scripts/run_all.sh <empty scratch folder>
```

This dumps the commands from the transcripts, replays the edits on the Desktop backups, runs the checks, and writes the tables, new pinned copies, constants and direct traces. Only files in `data/past_tests` and new `spec/firmware/wro_puertorico_<sha8>.ino` files are written. The compiler-copy check is `scripts/check_inocpp.py` plus the hash shown in `evidence/compiler_source_copies_26nov.txt`.
