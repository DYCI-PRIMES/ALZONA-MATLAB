# ALZONA's digital twin: the arm greeting and the head bow

This folder holds a computer copy of two of ALZONA's movements:

- the **mano**, her right-arm greeting: the shoulder motor lifts the arm to about 120 deg, the elbow and wrist servos turn, she holds, and the arm comes back down;
- the **bow** of her head, driven by the motor the firmware calls the **climb** motor, between a BOTTOM and a TOP limit switch.

It was built on 27-28 Nov 2026 for the WRO 2026 MathWorks Modeling Award. **The team no longer has the robot.** Everything here comes from data that was already recorded: the robot's own log of 24-26 Nov, its telemetry and a phone video of 27 Nov, the exact firmware files, motor datasheets, the team's photos and the team's 3D-print files. No robot number was made up. Where the data cannot pin a value down, `plant/plant_params.m` labels it **ESTIMATE**.

File names are relative to this folder (`alzona-matlab/digital_twin/`).

---

## In short

- **What it is.** A *controller* (the robot's Arduino program) and a *plant* (the motors, gears, arm and head), each built twice, in different ways. The controller exists as a line-by-line MATLAB copy of the firmware and as a Stateflow chart. The plant exists as MATLAB equations and as a Simscape Multibody 3D model. `simulink/alzona_twin.slx` joins the Stateflow controller and the Simscape plant in one Simulink model.
- **How we know the controller is right.** Fed the real sensor history of the 14 bows of 27 Nov, the MATLAB copy prints the same lines as the robot did. Every line matches in 11 runs. Two more match once the Arduino's `millis()` clock skips are added. The remaining run (run 3) matches on 100 of 101 lines (`results/telemetry_replay_summary.csv`). The Stateflow chart then matches the MATLAB copy in 30 scenarios: 456,642 loop passes with 0 differences (`results/stateflow_equivalence.csv`).
- **How we know the plant is close.** The arm's weight and friction were fitted to the 102 real manos of 24-26 Nov. The fit had to explain 23 runs. It also explains 20 of 28 other runs that set none of its values (`results/fit_arm_runs.csv`). The head bow was fitted to the 14 bows of 27 Nov and the video (`results/fit_climb_runs.csv`).
- **Tests.** All 124 automatic tests passed in one run after the last fixes (29 Nov 00:30-00:45, fresh MATLAB, 888 s; `results/tests_full_2026-11-28.csv`).
- **What we still do not know.** We do not know the motor's real torque, so we do not know the arm's weight in kg. We also do not know the forearm's share of the weight, the elbow geometry or where the TOP switch sits. And the climb encoder was dead in every bow that has telemetry.
- **A finding for the robot.** Line 827 of the firmware overflows. Because of it, every climb run starts at 5 % power instead of the 35 % that `climbSpeed` asks for. The twin predicts what the one-line fix would do (see the end of this file). The fix has **not** been put on the robot.

---

## What a digital twin is

A digital twin is a model of one real machine that is checked against that machine's own data. It is not a general model of "a robot arm". Ours runs a line-by-line MATLAB copy of ALZONA's real firmware (and a separate Stateflow version of it), one `loop()` pass per millisecond, and drives a model of her real motors and arm. Then it is compared with what the robot really printed and did. Where they agree, the twin can answer "what if" questions without the robot. Where they disagree, the twin shows what we do not understand yet.

---

## The parts

| Part | Files | What it is |
|---|---|---|
| **Firmware replica** (controller, MATLAB) | `fw/AlzonaFirmware.m`, `fw/fw_params.m`, `fw/fw_versions.m`, `spec/firmware/*.ino` | The robot's `wro_puertorico.ino` copied line for line into a MATLAB class, including the Arduino's 16-bit integers and 32-bit floats. `fw_params` reads every constant from a pinned copy of the exact `.ino`. `fw_versions` lists every firmware that ran on the robot and when. The default is **2282fbf3**, the last version uploaded (27 Nov 14:22). The plain-English specification is `spec/firmware_spec.md`. |
| **Plant** (physics, MATLAB) | `plant/AlzonaPlant.m`, `plant/plant_params.m` | The REV HD Hex motors (datasheet), their gearboxes, the battery and drivers, the arm with its elbow and wrist servos, the climb shaft, the encoders and the TOP/BOTTOM switches. It steps every 0.1 ms. Every number in `plant_params.m` says where it comes from: datasheet, photo, **fitted** (with its source runs and range) or **ESTIMATE**. |
| **MATLAB twin** | `sim/run_twin.m`, `sim/plot_twin.m`, `sim/make_twin_results.m` | Replica + plant together, 1 ms at a time. This is the fast twin that the fits and most tests use. |
| **Simscape 3D plant** | `simscape/build_alzona_sm.m` builds `simscape/alzona_arm_sm.slx`; numbers come from `simscape/sm_params.m` | The same robot as a Simscape Multibody model. Gravity, inertia and the elbow's swing come from 3D bodies, not from written formulas. `sm_params.m` only reads `plant_params.m`, so both plants always use the same numbers. |
| **ALZONA's look** | `simscape/render_alzona_sm.m`, `simscape/alzona_look.m`, `cad/parts/`, `data/photos_2026-11-28/` | The 3D pictures. The forearm tube, elbow fork, elbow ball, axle caps, right hand and belt are the team's real STL print files, split into 19 parts (`cad/parts/parts.csv`). The helmet, blouse, sleeves, upper arm and skirt are drawn from the team's photos. The head, upper-body and sleeve STL files have not arrived, and where the two upper-arm shells sit is unclear. The skirt is home-made, not printed: its painted panels are simple made-up scenes, not the team's artwork. The look changes no mass. The renderer moves the parts with the same joint rule as Simscape (checked to 1e-15 m, `results/simscape_check.csv`). |
| **Stateflow controller** | `stateflow/build_alzona_controller.m` builds `stateflow/alzona_controller.slx`; `stateflow/chart_src/*.m` | The firmware written a second, separate way, as one Stateflow chart. It has 4 parallel parts (the `loop()` pass, the arm gesture, the bow, and the mano's arm), 19 states, 36 transitions and 70 small MATLAB functions. One model step is one `loop()` pass. It never calls the replica. It models firmware 2282fbf3 only, without the "u" arm gesture. |
| **Joined model** | `simulink/build_alzona_twin.m` builds `simulink/alzona_twin.slx`; `run_alzona_twin.m` | One Simulink model: the Stateflow controller runs every 1 ms and the Simscape plant runs in 0.1 ms steps. The controller is a copy of the chart, checked pass by pass against the original. The plant reads `sm_params()` every time the model loads, so it always has the current fitted numbers. |
| **Fits** | `sim/fit_arm.m`, `sim/fit_climb.m`, `sim/fit_write_summary.m`, `sim/fit_cad_crosscheck.m` | The arm and bow numbers fitted from the real data, the summary table (`results/fit_summary.csv`) and the cross-check with the 3D-print parts. |
| **Real data** | `data/` | See "Data sources and their limits" below. |
| **Tests** | `tests/` | 9 test classes, 124 tests. |

---

## How to run it

You need MATLAB R2026b with Simulink, Stateflow, Simscape and Simscape Multibody. No robot is needed. From Git Bash or any terminal (put the MATLAB text in single quotes inside the double quotes):

```
"/c/Program Files/MATLAB/R2026b/bin/matlab.exe" -batch "cd('C:/Users/Robotics/Documents/alzona-matlab/digital_twin'); run_alzona_twin"
```

Or type the commands below in the MATLAB Command Window after `cd('C:/Users/Robotics/Documents/alzona-matlab/digital_twin')`. Each MATLAB start takes 1-2 minutes. Run only one MATLAB at a time.

| Command | What it does | Time on the team laptop |
|---|---|---|
| `run_alzona_twin` | Builds the joined model if needed, then runs a full mano ("mano" typed at 1 s, 50 s of robot time). It lists every line the firmware printed and draws the angles, duties and phases. With no screen, it saves the figure to `results/alzona_twin_mano_run.png`. | 45 s of simulation, 62 s in all (29 Nov 00:45, 18 events, the same times as in `results/alzona_twin_compare_events.csv`); 38.8-58 s in earlier runs. Building the first time takes about a minute more. |
| `run_alzona_twin("bow")` | The head bow alone (the Climb button), with the climb encoder dead as in every bow of 27 Nov. Only the dead encoder matches 27 Nov: the twin's head goes on to TOP at -350 deg, while the real head stopped after about 95 deg of shaft, and run 14 on this firmware never left BOTTOM. | 12.9 s (37 s the first time, with compiling). Its figure is `results/alzona_twin_bow_run.png`. |
| `runtests('tests')` | All 124 tests. | 888 s (29 Nov 00:30-00:45, fresh MATLAB) |
| `addpath('sim'); out = run_twin();` | The MATLAB twin (replica + plant), same mano. `plot_twin(out)` saves its picture as `results/twin_<label>.png`. | 23.6 s for 50 s of robot time (with the Simscape numbers, `results/alzona_twin_summary.csv`) |
| `run('sim/make_twin_results.m')` | The scenario figures (`results/twin_*.png`), the real-vs-twin timeline and the arm margin sweep. | 7 min on 29 Nov 00:46 in a fresh MATLAB (1146 s on 28 Nov) |
| `addpath('stateflow'); compare_with_replica` | The Stateflow chart against the replica, 30 scenarios; also writes `results/stateflow_event_coverage.csv`. | 4.4 min on 28 Nov 23:42 (an earlier re-run in a busy session took 83 min; cause not found) |
| `addpath('simscape'); check_alzona_sm` | The Simscape plant against the MATLAB plant. | 61 s (28 Nov 23:46) |
| `addpath('simulink'); compare_alzona_twin` | The joined model against `run_twin`. | not timed end to end; its three joined runs took 58, 43 and 37 s |
| `addpath('sim'); fit_arm` (also `fit_climb`, `fit_cad_crosscheck`) | Repeat the fits and the CAD cross-check. | `fit_arm` 20-30 min (its help text) |

The one-command `run_alzona_twin` has been run in batch mode with `"bow"` and, end to end, with the default `"mano"` (29 Nov 00:45: 18 events, 45 s of simulation, figure results/alzona_twin_mano_run.png; also 28 Nov 21:41 in a check run, 38.8 s). In batch mode, Simscape prints a harmless warning that it cannot open its 3D window without Java.

Pictures to show: `results/alzona_twin_mano.png` (the arm at its highest, t = 5.88 s, 122.5 deg) and `results/alzona_twin_mano.mp4` (the joined model's mano drawn in ALZONA's look). `results/simscape_mano_demo.mp4` (and `simscape_rest.png`, `simscape_arm120_elbow.png`, `alzona_look_front.png`) were made again on 29 Nov from a new demo run with the fitted arm (`make_alzona_sm_visuals`, then `render_demo_from_csv`). The demo has its own small controller, not the firmware: its arm stops at about 113 deg (target 120) and its head bows 17.6 deg because the demo drives the shaft to TOP at -350 deg; the real head stopped at about 4.8 deg (see line 827 below).

---

## What is checked, and how

Each check below compares two things. Read the "what it does not show" part too. A check is only as strong as what it compares.

### 1. Firmware replica against the real robot: telemetry replay

- **How.** On 27 Nov the robot printed a telemetry line every 50 ms during each bow. Each line held what it sensed (encoder counts, the two switches) and what it did (motor duty, `holdI`, targets, phases). `sim/replay_telemetry.m` feeds the robot's sensed values into the replica, pass by pass, and compares what the replica prints with what the robot printed.
- **Result** (`results/telemetry_replay_summary.csv`), 14 bow runs:
  - 11 runs: every line identical.
  - Runs 4 and 13: identical once the Arduino's `millis()` skips are added (one of 10 possible skip phases for run 4, two of 10 for run 13). Without them: 84.2 % and 90.5 %.
  - Run 3: 100 of 101 lines (99 %). The twin ended at 5017 ms; the robot ended after 4965 ms and by 5015 ms.
- **It can tell versions apart.** Replayed with a firmware whose climb code differs, the same runs give only 6.9-24.6 % identical lines (`results/telemetry_replay_versions.csv`).
- **What it does not show.** The replay is open loop: the plant is not used. It checks the controller only. It covers the bow code, not the mano's arm code, because no mano has telemetry.

### 2. Stateflow chart against the replica: equivalence

- **How.** `stateflow/compare_with_replica.m` records every input the replica got, feeds the same inputs to the Stateflow chart, and compares every pass. It checks all outputs exactly, every printed line (same events, same order), the printed numbers, and 67 internal values bit for bit.
- **Result** (`results/stateflow_equivalence.csv`, re-run 28 Nov 23:42): **30 of 30 scenarios, 456,642 loop passes, 0 mismatches** (0 also with floats compared bit for bit), 0 unknown lines; 316 printed events and 104 printed numbers compared.
  - 16 closed-loop scenarios (382,000 passes). They include the full mano, the line-827 fix, a locked climb, a dead encoder, a too-heavy arm, `stop` and `estop` in the middle, and refused commands. Five were added on 28 Nov for paths no other case reached: "mano" while the arms go back (`BUSY_D`) and "estop" ending that return, "mano" during the bow (`BUSY_CLIMB`), "stop" ending the bow, "ch" on BOTTOM (refused), and a held shoulder with the bow taken by "cs" (the side fails to idle).
  - The real sensor histories of the 14 bows of 27 Nov (74,642 passes). The robot ran 70f999cd in runs 1-9, 0079d570 in runs 10-13 and 2282fbf3 in run 14. Here both sides run 2282fbf3. So these runs test chart = replica on real input sequences, not chart = robot.
- **A test that can fail.** `tests/StateflowEquivalenceTest.m` checks that switching the line-827 fix on gives more than 100 mismatches, and that adding 1 to one output gives exactly 1.
- **What it does not show.**
  - Both sides read the same constants from `fw_params`, so a wrong constant there would not be caught.
  - The test runs 11 of the cases live (about 158,000 passes) and checks that each new case really prints what its note says. The other 19 rest on the saved CSV; the test checks that it is not older than the model and that every mismatch column is 0.
  - **Coverage** (`results/stateflow_event_coverage.csv`): 34 of the 45 printed messages occur in at least one case. Never printed, so never compared: the runaway, stall and limit guards (`ABORT_RUNAWAY`, `ABORT_STALL`, `AT_LIMIT`), TOP already pressed (`TOP_REFUSE`, `BOW_TOP_ALREADY`), the 60 s bow and climb time-outs (`BOW_NO_TOP`, `BOW_NO_BOTTOM`, `CLIMB_NO_TOP`, `CLIMB_NO_BOTTOM`), `CH_BOTTOM_AWAY` and the text branch of `BOW_CANNOT_DOWN`. The plant has no option yet that makes these happen.
  - The left motor is not an output of the chart and its encoder reads 0 in every case. The first pass (`setup()`'s boot text) is counted as one SETUP event and its lines are not compared one by one.
  - The `bowAlone` scenario now runs 50 s and its bow comes back to BOTTOM (the test checks this; at 40 s it stopped on the way down).

### 3. The plant against the real robot

The fits are below. Only some of the agreement counts as an independent check:

- **Arm: the 28 secondary manos.** They set none of the fitted values: g, f and c come from the primary runs only. `sim/fit_arm.m` also counts them when it compares φ values, but the primary runs alone pick the same φ (0.234 explains 23 of 23 primary runs, the other values 20-21; `F.secondaryPhi` in `results/fit_arm_result.mat`). With the fitted values, the twin explains **20 of 28** (`results/fit_arm_runs.csv`). The 8 misses are runs 60, 70, 71, 92, 95, 96, 97 and 98, all with the elbow moving during the rise. Six of them (70, 71, 95-98) really stalled, but the twin finishes them. Runs 60 and 92 ended normally, but the twin times them wrongly. The twin's elbow geometry is an ESTIMATE, and in these runs a body contact cannot be excluded (`data/past_tests/README.md`).
- **Arm: the 26 Nov mano at 15:40:57** (run 102, one of the 28 secondary runs above; its climb did not move, so only the arm is compared) (firmware a028a41b), which ended normally. The twin's arm events agree with the log, which has whole seconds: wrist back 8.501 s against 9 s, descent start 12.043 against 12, arm home 32.197 against 33 (`results/mano_timeline_comparison.csv`).
- **The mano at 15:39:17** stopped with "the arm is not moving" at 3 s. The fitted twin does not stop. A twin with the arm twice as heavy stops at 2.987 s (same file). The cause of this real stop is not established (group E in `data/past_tests/README.md`).
- **The bow and the arm's primary runs** are in-sample: the fit was made to explain them. See "What is fitted".

### 4. Simscape 3D plant against the MATLAB plant

`simscape/check_alzona_sm.m` drives both plants with the same fixed inputs (no firmware) and compares them (`results/simscape_check.csv`):

- Shoulder profile: angle 0.10 deg RMS, 0.25 deg at most. Its +45 % step swings the fitted arm over the top (up to 434 deg; no arm end stop is modelled). Both models agree on it, but it is a model check, not a robot motion.
- Climb profile (re-run 28 Nov 23:28 with a longer push: -35 % for 3.1 s, past the TOP switch at -350 deg onto the -360 deg end stop, then +30 % for 2.3 s back down onto the bottom stop): shaft angle 0.11 deg RMS, 0.19 deg at most. TOP closes at 3.101 s against 3.102 s and opens at 4.097 s against 4.095 s. BOTTOM opens at 0.254 s in both and closes again at 6.081 s against 6.080 s. Both end stops are now exercised.
- Palm position: the renderer's kinematics equal Simscape's to about 1e-15 m.
- Servo profile (re-run 28 Nov 23:28): the arm is now held by a steady 22 % (= the fitted g), so it rises to at most 57 deg and stays below the top. Shoulder angle 2.09 deg RMS, 3.96 deg at most; elbow servo within 0.07 deg, wrist within 0.01 deg. (Before, a fixed 30 % chosen for the old placeholder arm swung the fitted arm over the top to 473 deg and the models drifted apart by 107 deg.) The 4 deg is larger than in the other profiles: at 22 % the arm rests inside its friction band, and `results/simscape_check_servo.png` shows the MATLAB arm holding still where the Simscape arm creeps on (the friction difference of section 5).

### 5. Joined Simulink model against the MATLAB twin

`simulink/compare_alzona_twin.m` runs the same commands with identical numbers (`results/alzona_twin_summary.csv`, `results/alzona_twin_compare_events.csv`):

| Scenario | Events | Event time difference | Largest angle difference |
|---|---|---|---|
| Bow, dead climb encoder (as on 27 Nov), 12 s | 11 of 11, same order | at most 10 ms | climb 0.85 deg |
| Bow, working encoder, 30 s | 9 of 9, same order | at most 40 ms | climb 31.1 deg |
| Mano, 50 s | 18 of 18, same order | median 40 ms, at most 1610 ms | arm 3.38 deg, climb 31.2 deg |

- **The copied controller equals the original.** Over 50,000 + 12,000 + 30,000 passes, 0 passes differ in any of 124 columns.
- **Why the mano differs late on: friction at almost zero speed.** Simscape smooths break-away friction, so it creeps slowly where the MATLAB plant's stick-slip holds still. The joined climb creeps about 1.8 deg during the 3 s wait at TOP. The firmware's hold term then pushes harder at the start of the way down. So the joined model reaches BOTTOM, and MANO DONE, 1.61 s earlier.
- The fits were made with the MATLAB plant's stick-slip. No data on disk shows which behaviour the real robot has here, because the climb encoder was dead.

### 6. Automatic tests

`runtests('tests')` after the last fixes (29 Nov 00:30-00:45, fresh MATLAB): **124 of 124 passed, 0 failed, 0 incomplete, in one run (888 s)**; the list is `results/tests_full_2026-11-28.csv`. (The first fully green single run was at 21:10 on 28 Nov, 124 of 124 in 858 s, before the fixes.)

| Test class | Tests | What it checks |
|---|---|---|
| `FirmwareReplicaTest` | 44 | The replica's control law, integers, state machines and messages against the firmware text |
| `ClimbLawTest` | 12 | The climb law of each pinned firmware version |
| `TelemetryTest` | 6 | Reading the robot's telemetry lines |
| `TelemetryReplayTest` | 10 | The replay of the 14 real bows (section 1) |
| `PlantTest` | 15 | The plant's physics (motor, gears, switches, falls) |
| `TwinScenarioTest` | 15 | Whole-mano scenarios: overflow, blocked climb, heavy arm, dead encoder |
| `FitPastTestsTest` | 8 | The fit's real counts: 23/23 primary, 20/28 secondary with the exact miss list, 13/14 bows with run 8 as the miss, runs 1-7 and 14 never leaving BOTTOM |
| `StateflowEquivalenceTest` | 6 | Section 2: 11 cases live, the new cases' paths, every model-workspace constant, an allowlist of what the chart may call, and the saved CSV (not older than the model, all mismatch columns 0) |
| `JoinedModelTest` | 8 | Section 5 |

Four test checks were made weaker on 28 Nov when the fitted arm replaced the placeholder arm. Their old limits did not come from robot data either, but each is now a weaker check:

- `PlantTest`: the braked fall in 0.5 s must stay below 60 deg (was 45; the fitted arm falls 49).
- `TwinScenarioTest`: the top-pause tolerance is now 3 deg (was 2; the fitted twin gives 2.88).
- The heavy-arm test now ignores climb lines when it checks the order of the arm's messages.
- The dead-encoder test accepts two lines printed in the same loop pass in either order.

---

## What is fitted, and what is still an ESTIMATE

Summary table: `results/fit_summary.csv`. Every fitted line of `plant/plant_params.m` names its source runs and range.

### The arm (`sim/fit_arm.m`)

**Data.** 51 of the 102 manos of 24-26 Nov, plus the direct serial trace of 25 Nov 14:25.

- **23 primary runs** set the fit: runs 1, 2, 3, 5-8, 43-54, 62 and 64-66. In these the elbow is straight during the rise. 18 ended normally and 5 stalled near the top: 43, 45, 46, 64 and 65.
- **28 secondary runs** set no fitted value; they are counted afterwards (and in the φ comparison, which they do not change). Run 4 had the elbow switched off. Run 63 had the elbow bent at rest. The other 26 had the elbow moving during the rise.
- **51 runs were left out:** 37 where the arm never moved (hardware), 7 blocked at about 25 deg by the forearm hitting the body, 6 that stopped on the way down, and run 101 (cause not established).

**What the data can and cannot show.**

- The log has no power numbers and whole-second times. So the fit is a *set*: every combination that explains every primary run, with each run allowed its own battery factor.
- Only torques **relative to the motor** can be found. The motor's stall torque at 100 % duty is T100 = 1.849 N·m at the shoulder at 12 V. This value comes from the datasheet (REV-41-1291 with the 18.93:1 gearbox, 0.97 efficiency per stage). It is **not** fitted.

| Value | Fitted | Range | Notes |
|---|---|---|---|
| g, gravity torque of the arm held level, elbow straight | 22 % of T100 | 22-25 % | at φ = 0.234 and the datasheet T100 |
| f, break-away friction at the shoulder | 12 % | 12-14 % | grid steps of 2 % |
| c, sliding friction at the shoulder | 12 % | 10.5-12 % | the model requires c ≤ f, so 12 is also the upper end |
| (g + c) / the 35 % mano cap | 0.97 | 0.97-1.01 | the combination the data pin best |
| battery / torque factor per run | 1 ± 0.04 | | needed because primary runs 45 (stalled, firmware a4007c9e) and 48 (normal, 0dfe4a3d) had the same 0 deg start and 115 deg target (the twin gives both the same rise), but need factors ≤ 0.965 and ≥ 0.990 |
| φ, the forearm and hand's share of g | 0.234 | **ESTIMATE**, not identifiable | see below |

- **φ cannot be found from these data.** 0.234 is the ratio of the old placeholder masses. With g, f and c fixed, φ = 0.05, 0.10, 0.15 and 0.30 each explain 21 of 23 primary and 21 of 28 secondary runs. φ = 0.234 explains 23 + 20. φ = 0.40 is not physical with these lengths: above 0.360 the upper arm's mass would be negative. g, f and c were fitted *at* φ = 0.234, because φ sets the arm's inertia. So they depend on this ESTIMATE.
- **"23 of 23" is in-sample.** The fit keeps only combinations that explain every primary run, so 23 of 23 holds by construction. The independent check is the 20 of 28 secondary runs (section 3).
- **Margin.** The fitted arm peaks at 34 % duty against the 35 % mano cap (`results/arm_margin_sweep.csv`, mass factor 1). With the arm 1.2 times heavier it sits on the cap for 1150 ms but finishes. At 1.6 times it stops at 5.59 s, and at 2 times at 2.99 s. The arm works right at the edge of its power cap, and 11 of the real manos did stall near the top.
- **Values in kg and N·m depend on T100.** The arm's mass times centre-of-mass distance is 0.0415-0.047 kg·m. The upper arm is 0.104 kg (0.104-0.118) and the forearm with hand is 0.062 kg (0.062-0.070). Both frictions are 0.222 N·m. These are the percentages times the datasheet T100, split by the φ ESTIMATE. They are **not measured masses**; see the CAD cross-check.

### The head bow (`sim/fit_climb.m`)

**Data.** The 14 bows of 27 Nov, all with the 54.83:1 climb gearbox. The climb encoder was dead, so the robot never saw the shaft move, but the switches worked. Runs 1-9 pushed up to -60 %, runs 10-14 up to -35 %.

- Runs 8-13 left BOTTOM. The telemetry gives the time BOTTOM opened and, for runs 8-11, the time it closed again after the +5 % push back down.
- Runs 1-7 and 14 never left BOTTOM.
- The phone video of runs 12 and 13 (30 frames per second) shows the head turning 4.85 and 4.66 deg (`results/video_climb_track.csv`).

| Value | Fitted | Range | Notes |
|---|---|---|---|
| G, gravity at the climb shaft | 0.35 N·m | 0.25-0.50 | 6.7 % of the datasheet T100c |
| Tc, sliding friction | 0.45 N·m | 0.20-0.70 | each run within ±0.20 of it |
| Ts, break-away friction | 0.45 N·m | 0.45-0.61 (force balance) | the low end; see below |
| shaft travel to where the head stopped | 95 deg | 80-110 | assumes the head moves rigidly with the shaft |
| switch travel, rest to BOTTOM opening | 2.94 deg | bounded: 0.05-6.74 | **ESTIMATE**, the middle of the video's bound at the fitted 95 deg travel (over 80-110 deg the bound is 0.05-6.74) |
| head turn per shaft degree | 0.0486 | 0.041-0.059 | rigid-linkage assumption |

- **Ts.** The video gives a force-balance band. The head holds still at 0 % and comes back with +5 %, which gives 0.45-0.61 N·m at G = 0.35. The low end comes from the model rule Ts ≥ Tc; the data alone say only Ts ≥ G = 0.35. `fit_climb` tried the whole band in 0.01 steps: strictly, none opens BOTTOM inside the telemetry window of every run that moved. Even 0.45 is 13-36 ms late in runs 9, 11 and 12, which the test's ±50 ms tolerance accepts. So the low end is taken (`fit_climb` reports its own range as 0.45-0.45).
- **Explained: 5 of the 6 runs that moved** (runs 9-13, in-sample). **Run 8 is not explained.** Its return took 0.55-0.60 s, the fastest of all, and no common setting reproduces it together with runs 9-11, even with a ±0.50 N·m friction band.
- **Runs 1-7 and 14 are consistent by construction, not a test.** Each gets its own lower bound of extra sticking on the bottom stop, 1.02-2.32 N·m.
- **Bottom sticking is not one value.**
  - Only runs 8 (1.63-1.85 N·m) and 13 (0.70-0.96) open BOTTOM inside their telemetry window.
  - Runs 9, 11 and 12 open late even with none.
  - Run 10 needs about 1.01.
  - The default in the plant is 0.
- **These N·m are relative to the datasheet climb motor** (T100c = 5.196 N·m), like the arm's. They also rest on ESTIMATE inertia and viscous friction.
- **Only for the 54.83:1 gearbox.** Older firmware with the 27.36:1 gearbox keeps the old placeholders (0.80 / 0.15 / 0.25 N·m), labelled ESTIMATE, because no bow data exist for it.

### Still ESTIMATE (the most important first)

- the motor torques T100 and T100c (datasheet, not measured on the robot);
- φ and the elbow geometry (where the elbow bends, `elbowStraight_us`, `elbowPlane_deg`);
- the TOP switch position (`topSwitch_deg` = -350 deg) and the top end stop (-360). TOP was never reached in any recorded run with telemetry;
- the climb's load inertia, the viscous frictions, the battery's internal resistance, and the servo supply and speed;
- the arm's end stops (none modelled).

---

## The CAD cross-check (`sim/fit_cad_crosscheck.m`, `results/fit_cad_crosscheck.csv`)

The fitted arm weight was compared with the team's real 3D-print parts. Weights come from each closed part's volume, using PLA at 1.24 g/cm³ (a typical value) and three print cases:

- low: 0.8 mm walls, no infill;
- typical: 1.2 mm walls with 20 % infill;
- high: solid.

The distances from the shoulder are estimates from the photo lengths.

- **Counted for one right arm.**
  - Drawn on the 3D arm: the right hand (p10), forearm tube, elbow fork, elbow cover and axle caps.
  - Probable: the upper-arm shells, wrist housing and wrist discs.
  - Servos: the elbow servo D26 is a REV Smart Robot Servo, 58 g (REV datasheet, 2.05 oz). The wrist servo D8 and the servo D27 are unknown models, taken as 40-60 g.
- **Left out.** The left hand (other arm), the belt, the shoulder sleeve (no STL yet), screws and wires.
- **Result, if every counted part was on the arm on 24-26 Nov.**
  - All parts with servos: 391 / 573 / 892 g (low / typical / high), giving a mass × distance of 0.108 / 0.200 / 0.392 kg·m.
  - The drawn parts with servos alone give 0.082 kg·m.
  - The fit gives 0.0415-0.047 kg·m. So the printed parts suggest an arm about 1.7 times (drawn parts, walls only), 4.8 times (typical) and up to 9.5 times heavier.
- **This rests on assumptions we cannot check.**
  - The team said the hands' STL files come later. So we do not know that this solid-model hand was on the arm on 24-26 Nov.
  - Without it, the low case is 0.063 kg·m = 1.33 times the fit. If D8 and D27 were 10 g micro servos as well (D26 stays at its datasheet 58 g), it is 0.049 = 1.04 times (arithmetic on the rows of `results/fit_cad_crosscheck.csv`).
  - The typical 4.8 times stands.
- **What could explain the gap.**
  - A fully charged battery (14.4 V against the fit's 12 V) and a loss-free gearbox (against 0.97²) explain at most 14.4/12 × 1/0.97² ≈ 1.28 times.
  - The arm on 24-26 Nov may have been lighter than the STLs, for example with a hollow hand or parts not mounted yet.
  - Part of the weight may be carried by something else.
  - There may be an extra shoulder reduction.
  - The motor may be stronger than its datasheet: the effective T100 would be about 3.2-17 N·m instead of 1.85.
  - None of this can be checked with the data on disk.
- **What it means.** The percentages g, f and c, and every prediction made in % duty (stalls, margins, timings), stay valid. **The absolute kg, N·m and inertia values are not reliable.** The fitted percentages were not changed.

---

## Data sources and their limits

| Source | What it gives | Limits |
|---|---|---|
| `alzona-final/static/arduino.log`, turned into `data/past_tests/mano_runs_24_26nov.csv` | All 102 manos from 24 Nov 21:10 to 26 Nov 15:41: 40 ended normally, 62 stopped | **Whole-second time stamps** (±1 s). **No motor power numbers.** No arm angle during a run, except at the starts of the ramps. |
| `data/past_tests/evidence/direct_traces/` | 4 direct serial traces of 25 Nov, about 4 readings a second: the only arm power data from before 27 Nov | One clean static hold (14:25). One trace lost about 10-15 s to a cut in the session transcript. |
| `data/telemetry_2026-11-27_snapshot.csv` (runs 1-13) and `tests/data/telemetry_2282fbf3_2026-11-27_142721.csv` (run 14) | 14 bows, one line every 50 ms: duties, `holdI`, switches, phases | **The climb encoder was dead** (count 0), so the climb's angle was never measured. Only the BOTTOM switch times and the video tell how it moved. No mano has telemetry. |
| `data/video/` → `results/video_climb_*` | The head's turn in runs 12 and 13, 30 frames a second | Phone video. The picture angle of the turn is about 4.8 deg. |
| `spec/firmware/*.ino`, `fw/fw_versions.m` | The exact firmware text of every version that ran | See "how exact" below |
| REV datasheets | Motor and servo constants | Not measured on ALZONA |
| `cad/`, `data/photos_2026-11-28/` | Print parts (19, from 3 STL files) and photos | No head, upper-body or hand STL files yet. Photo sizes are approximate. |

**How exact is the firmware matching?** `data/past_tests/README.md` puts every one of the 102 manos on its exact firmware text (22 different texts, each named by its SHA-256). Read its "What exact means here" section. In short:

- **No hash was printed at upload time on 24-26 Nov.** Hashes were only printed from 27 Nov.
- **"Exact" means three checks:**
  - an upload record in the session transcripts, followed in `arduino.log` by the reconnect;
  - the recorded edit commands, replayed on the backups, give text byte-identical to the next copy saved at the time (26 steps, no break);
  - for 26 Nov, the compiler's own copy of the source has the same hash.
- **No unrecorded upload.** Of the 41 reconnects, 25 were uploads and 16 were not.
- **Checked against the log.** Every printed message exists in the assigned text, and the measured descent speeds follow the firmware's value at each switch point.
- **The limit.** An upload from another tool or PC cannot be strictly excluded for 7 reconnects with no recorded cause.

---

## The open finding: line 827 (`spec/finding_climb_speed_overflow.md`)

**What is wrong.** In `updatePosition()`, line 827 converts the position error to a 16-bit `int`:

```
int spd = (int)(aerr * POS_KP);
spd = constrain(spd, POS_MIN_SPEED, m.posMaxSpeed);   // 5 .. climbSpeed (35)
```

A climb run aims 100000 deg away, so `aerr` is about 100000. Only the low 16 bits are kept, which gives -31072. `constrain` then gives the minimum, 5. So every climb run starts at **5 %**, not at `climbSpeed` (35 %). The climb only speeds up because the integral term `holdI` grows while the climb makes no progress. This was confirmed in the compiled machine code. The right arm is not affected, because its errors stay below 150 deg.

**The robot's data agree.** In the 27 Nov telemetry, the robot's printed climb duty shows -3 % (minus = up) in every run's first line (0 ms), -5 % in every line from 50 to 300 ms, and only then grows (-8 % at 350 ms) (`data/telemetry_2026-11-27_snapshot.csv` runs 1-13; run 14 in `tests/data/telemetry_2282fbf3_2026-11-27_142721.csv`). Yet `climbSpeed` is 35 in that firmware. The replica contains the overflow, and it reproduces the robot's printed climb duty exactly in 11 of the 14 runs (`climbOut_exact_pct` = 100 in `results/telemetry_replay_summary.csv`).

**The proposed fix** (one line, not applied):

```
int spd = (int)min(aerr * POS_KP, 100.0f);
```

**What the twin predicts** for a full mano on 2282fbf3 with the fitted plant ("mano" typed at 1 s). The numbers come from `results/twin_mano_runs.mat`; the pictures are `results/twin_nominal.png` and `results/twin_fixClimbOverflow.png`.

| | As on the robot (overflow) | With the fix |
|---|---|---|
| climb duty at the start of the run up | 5 % | 35 % |
| head reaches TOP | 20.38 s | 11.45 s |
| head back on BOTTOM | 41.31 s | 28.78 s |
| arm back at its start | 33.197 s | 33.197 s |
| mano done | 41.31 s (the arm waits 8.1 s for the head) | 33.197 s (the head is already down) |

So the twin predicts that the fix makes the head reach TOP 8.9 s sooner and ends the whole mano 8.1 s sooner. The arm does not change.

**How sure is this?**

- The *direction* comes straight from the firmware logic: a start at 35 % instead of 5 %.
- The *seconds* depend on the climb plant. The TOP switch position is still an ESTIMATE, and the climb's way up with a working encoder was never recorded.
- On 27 Nov the head stopped after about 95 deg of shaft travel with the motor still pushing, and TOP never closed; the twin assumes TOP at -350 deg. If that stop is a real end, neither version reaches TOP and only the direction (35 % instead of 5 %) holds.
- The Stateflow chart with its `FIX_CLIMB_OVERFLOW` switch on matches the replica with the fix (scenario `fixClimbOverflow`, 40,000 passes, 0 mismatches).
- The plan was: record the robot as it is, let the twin predict, deploy the fix, compare. Only the first two steps could be done, because the team no longer has the robot.

---

## Known gaps and cosmetic issues

- On the Stateflow bow chart, a few labels still touch lines; in `results/stateflow_loop_chart.png` two function names are clipped and in `results/stateflow_model.png` the inport labels sit over the chart preview. Fixing them means editing `stateflow/build_alzona_controller.m`, which forces a rebuild of the controller and of the joined model, so it was left for after the award.
- `stateflow/build_alzona_controller.m` says no number is typed in it, which is true of that file. The chart's own functions (`stateflow/chart_src/`) do type Arduino and hardware numbers: the servo's 4 µs steps and 0-180 range, PWM `mod 256`, the ±100 duty clamp and the 16/32-bit integer wraps.
- The joined mano takes 0.8-1.2 times real time (38.8-58 s of wall time for 50 s of robot time).
- The controller inside `alzona_twin.slx` is a copy. It is rebuilt automatically when `stateflow/alzona_controller.slx`, `simscape/alzona_arm_sm.slx`, `simscape/sm_params.m` or its build script is newer.
- The `millis()` skips of the Arduino clock are not modelled in the closed-loop twins.
- The shoulder profile of `check_alzona_sm` swings the fitted arm over the top (no arm end stop is modelled); see section 4.
- **Run the Stateflow comparison and the tests in a fresh MATLAB.** Twice on 28-29 Nov, the Stateflow comparison ran about 20 times slower in a MATLAB session that had already run other twin scripts (`compare_with_replica` took 83 min instead of 4.4; the Stateflow test was stopped after 20 min instead of 1.6). The cause was not found.
