# ALZONA's digital twin: the arm greeting and the head bow

This folder holds a computer copy of two of ALZONA's movements:

- the **mano**, her right-arm greeting: the shoulder motor lifts the arm forward (120 deg by the firmware's encoder, about 92 deg in reality), the elbow servo bends the forearm up so the hand comes to her visor, the wrist servo turns, she holds, and the arm comes back down;
- the **bow** of her head, driven by the motor the firmware calls the **climb** motor, between a BOTTOM and a TOP limit switch.

It was **built** on 27-29 Nov 2026 for the WRO 2026 MathWorks Modeling Award, while the robot was away, from its past records only: the robot's own log of 24-26 Nov, its telemetry and a phone video of 27 Nov, the exact firmware files, motor datasheets, the team's photos and the team's 3D-print files. On 30 Nov - 1 Dec it was **checked against the real robot**: the team's phone video of a real mano (30 Nov) and the robot's own log of 1 Dec (`alzona-final/static/arduino.log`, read only). MATLAB never ran on the robot, and nothing from the twin was uploaded to it. No robot number was made up. Where the data cannot pin a value down, `plant/plant_params.m` labels it **ESTIMATE**.

File names are relative to this folder (`alzona-matlab/digital_twin/`).

---

## In short

- **What it is.** A *controller* (the robot's Arduino program) and a *plant* (the motors, gears, arm and head), each built twice, in different ways. The controller exists as a line-by-line MATLAB copy of the firmware and as a Stateflow chart. The plant exists as MATLAB equations and as a Simscape Multibody 3D model. `simulink/alzona_twin.slx` joins the Stateflow controller and the Simscape plant in one Simulink model.
- **How we know the controller is right.** Fed the real sensor history of the 14 bows of 27 Nov, the MATLAB copy prints the same lines as the robot did. Every line matches in 11 runs. Two more match once the Arduino's `millis()` clock skips are added. The remaining run (run 3) matches on 100 of 101 lines (`results/telemetry_replay_summary.csv`). The Stateflow chart then matches the MATLAB copy in 30 scenarios: 456,642 loop passes with 0 differences (`results/stateflow_equivalence.csv`).
- **How we know the plant is close.** The arm's weight and friction were fitted to the 102 real manos of 24-26 Nov. The fit had to explain 23 runs. It also explains 21 of 28 other runs that set none of its values (`results/fit_arm_runs.csv`; 20 of 28 before the arm-angle scale of 1 Dec). The head bow was fitted to the 14 bows of 27 Nov and the video (`results/fit_climb_runs.csv`).
- **Tests.** 132 automatic tests in 10 classes. In one full run on the final code of 1 Dec (19:21-19:43, fresh MATLAB, nothing else running) 131 passed. The one failure is expected and documented: a tripwire that fails while the robot's live firmware file on this PC is a team version the twin does not model (fd455f35, saved 1 Dec 17:13; section 6) (`results/tests_full_2026-12-01.csv`; 124 of 124 on 29 Nov, `results/tests_full_2026-11-28.csv`).
- **The mano pose (fixed 30 Nov - 1 Dec).** Until 30 Nov the 3D clone bent the elbow the wrong way and the hand ended at chest height. The team's phone video of a real mano shows the forearm pointing UP and the hand resting at her visor, palm toward her, with the upper arm at about 92 deg, while the robot's own log of 1 Dec says its encoder reached 120.9 deg. The plant now turns the firmware's arm angle into the real one (`R.armAngleScale` = 0.76, ESTIMATE), the elbow bends forward/up 80 deg, and the twin with the firmware as written puts the hand at the visor (see "30 Nov - 1 Dec 2026" below).
- **The head bow on 30 Nov and 1 Dec: not connected, on purpose.** The team says the climb (the motor that bows the head) was not connected for the mano video of 30 Nov and the manos of 1 Dec: "the climb is ok now, it's not put purposely". The firmware still runs its climb logic, so the log prints "no encoder count at all" because nothing is plugged in. This is not a robot fault. The twin's runs and pictures "as on 30 Nov / 1 Dec" use the same setting (`climbConnected = false`: no climb motor torque, no climb counts), so the head stays still, as in the video.
- **What we still do not know.** We do not know the motor's real torque, so we do not know the arm's weight in kg. We also do not know the forearm's share of the weight, how far the elbow really bends (the video gives its direction, not a firm size), why the arm turns only about 0.76 of the encoder's degrees, or where the TOP switch sits. The climb's encoder never counted in a bow that has telemetry (the 14 bows of 27 Nov), so the head's way up with a working encoder has not been recorded.
- **A finding for the robot.** Line 827 of the firmware overflows. Because of it, every climb run starts at 5 % power instead of the 35 % that `climbSpeed` asks for. The twin predicts what the one-line fix would do (see the end of this file). The fix has **not** been put on the robot.

---

## 30 Nov - 1 Dec 2026: mano pose corrected from the team video

The team looked at the twin's 3D mano and said: "that is not mano, why is the hand like that". On 30 Nov they sent a phone video of a real mano: `data/video/Video_20261130_151010_675.mp4` (25 s, 30 frames a second; it shows a teammate's arm and a face, so it must stay out of any public copy: there is no `.gitignore` here, so the GitHub snapshot has to leave `data/video/` out by hand). It was read as pixels only. The measurements are in `results/video_mano_2026-11-30.csv`, the frames in `results/video_mano_2026-11-30_frames.png` and the frame at the top of the mano in `results/video_mano_top_real.png` (cropped to the robot; a teammate's arm is masked grey; no people).

**What the video shows.** One close, hand-held view from her right front, mirrored by the phone, so every angle is a rough range:

- The upper arm reaches forward, in front of her, about level: 75-110 deg from hanging, best about 92.
- The elbow bends the human way, about 90 deg (75-105). The forearm stands about vertical and points UP. Its top leans about 20 deg (13-29) toward her face.
- The curled fingers rest on the visor glass, 3-5 cm below the brim's front tip, with the palm toward her.
- The arm rises in about 3.05 s, holds 8.0 s with no visible motion and no wrist turn, then the forearm drops in about 0.5 s and the arm comes down slowly.
- No head bow is seen (0 ± 3 deg). The hand comes to the head; the head does not come down to the hand. Two things explain or weaken this: the team says the climb (the head bow) was **not connected, on purpose**, for this video; and a teammate's hand rests on the back of her neck/helmet the whole time (0-19.5 s, `results/video_mano_2026-11-30.csv`), so it could have held the head anyway.

**What the robot's own log shows (1 Dec 2026).** Which firmware ran that day is **not pinned**: the log prints no firmware hash, and `fw/fw_versions.m` has no upload record after 27 Nov 14:22 (so it still lists 7057ae73 as "on disk, not uploaded" and keeps 2282fbf3 as the twin's default). The team says the robot ran this PC's firmware, `alzona-final/arduino/wro_puertorico/wro_puertorico.ino`: 7057ae73, then 6e83347e (uploaded 1 Dec 10:47: a 3-s top wait and an eased elbow/wrist return; the rise is the same as in 2282fbf3 and 7057ae73, so the arm's rise below does not depend on which), and later versions during 1 Dec: the live file is now fd455f35 (saved 17:13: the wheel enable pins combined, full wheel speed, a timed high five, `MANO_RETURN_MS` 3000). No upload record pins any of them, and `fw/fw_versions.m` does not know 6e83347e or the later ones. `alzona-final/static/arduino.log` (read only) has 11 manos that day, from 10:17:30 to 16:05:30. The first four are compared here (firmware as the team says):

| Mano (1 Dec) | Firmware (team) | What the log says |
|---|---|---|
| 10:17:30, from 10.2 deg | 7057ae73 | stopped after 3 s: "mano: the arm is not moving" (the lag guard), back to the start |
| 10:18:33, from 16.3 deg | 7057ae73 | wrist back +8 s, "> Right -> 120.9 deg" (the arm starts down) +11 s, back at the start +32 s |
| 10:32:07, from 0.0 deg | 7057ae73 | wrist back +10 s, "> Right -> 120.9 deg" +14 s, back at the start +34 s |
| 10:49:14, from 0.0 deg | 6e83347e | "the arm down, elbow and wrist easing back" and "> Right -> 120.9 deg" +8 s, back at the start +28 s |

The stamps are whole seconds (±1 s). The other seven manos of 1 Dec were not analysed (that afternoon the team was changing the firmware, and the log also has many "! Left angle move stopped: no encoder count at all" lines): 14:21:41 and 14:45:39 are complete ("> Right -> 120.9 deg" and "-> 119.5 deg" when the arm starts down); 14:35:17 (+6 s) and 14:45:22 (+3 s) stopped with the lag guard, like 10:17:30; 12:07:53, 14:21:12 and 16:05:30 stopped at once with "mano: no encoder count" on the arm. Two things follow:

- **The arm's encoder reaches the target.** "> Right -> 120.9 deg" is printed when the arm starts down, with the angle the arm is at (`goToAngle(here)`). So by its encoder the arm stood at 120.9 deg at the top, while the video shows the real upper arm at about 92.
- **The climb was not connected, on purpose.** Every mano that day (all 11) printed "! Climb angle move stopped: no encoder count at all" 2-3 s after the start (whole seconds), and 3 s later "! BOTTOM limit switch (D14) is pressed" when the mano sent the climb down. The team says the climb (the head bow) was **not connected on purpose** for these manos, as for the 30 Nov video ("the climb is ok now, it's not put purposely"): the firmware still runs its climb logic, and with nothing plugged in it sees no count. **This is not a robot fault.** Around 10:50-10:52 the team plugged it in briefly: the three bows at 10:52 counted (the climb reached -223, -286 and -351 deg). That the climb "never left BOTTOM" in the manos rests on one sensor: D14 still read pressed when the way down was refused. D14 is not proof on its own: at 10:52:41 and 10:52:43, during the bows with the climb plugged in, the log prints "! CLIMB: BOTTOM switch (D14) reads pressed away from the bottom - holding, check D14". The better reason is the team's: with the climb not connected, nothing could move the head. The twin has this setting since the evening of 1 Dec: `climbConnected = false` (option of `sim/run_twin.m` and `simulink/sim_alzona_twin.m`, scenario "climbUnplugged", run `manoClimbUnplugged` of `simulink/compare_alzona_twin.m`): no climb motor torque and no climb encoder counts, so the twin prints the same two lines and its head stays still.

**The encoder and the real arm do not agree, so the plant now converts.** Real arm angle = `R.armAngleScale` x the firmware's (encoder) angle, with `R.armAngleScale = 0.76` = 92 / 120.9 (**ESTIMATE**; the video's 75-110 deg gives 0.62-0.91). The plant treats it as one more rigid reduction after the gearbox: the arm's weight reaches the gearbox output x 0.76 and its inertia x 0.76². That is the same physics as a real gearbox of 18.93 / 0.76 = 24.9:1 that the firmware calls 18.93:1. The climb's gearbox, too, turned out different from the firmware's constant on 26-27 Nov. Why the arm turns less is **not known** (another cartridge, e.g. 5:1 + 5:1 = 27.4:1, would give 0.69; a gear or belt stage after the gearbox would do it too). The firmware, its replica and the Stateflow chart keep their own numbers: target 120, encoder degrees. So the twin with firmware 2282fbf3 (or 7057ae73) as written now puts the hand at the visor by itself. The plant also assumes the same scale on 24-26 Nov, when the arm data of the fit were taken.

**What the twin did before.** On 29 Nov, `R.elbowBendSign = -1` bent the forearm 111 deg BACK. The forearm hung straight down from an elbow raised to visor height, and the hand ended at chest height. On 30 Nov the bend was turned the right way, but the arm still really went to 120 deg, so the forearm leaned back over the helmet and the hand rested on top of the helmet.

**What changed** (the old values and sources are in the comments of each file):

| Number | 29 Nov | Now | Source |
|---|---|---|---|
| `R.elbowBendSign` (`plant/plant_params.m`) | -1 (forearm bends back) | **+1** (forward/up), since 30 Nov | the video: the forearm points up (the direction is clear) |
| `R.elbowPlane_deg` | 0 | **-20** (the bending plane turned 20 deg inward), since 30 Nov | the video: the forearm leans about 20 deg (13-29) toward her face (rough) |
| D26 pulse scale (`S.scale.d26`) | REV 270-deg servo, 500-2500 µs (bend 111.4 deg) | **180-deg hobby servo, 544-2400 µs** (bend 80.0 deg) | the 180-deg span is chosen from the video's 75-105-deg bend; the pulse range 544-2400 µs is the firmware's `attach(26, 544, 2400)` (2282fbf3 line 2629), but that call alone does not decide the span: the wrist D8 has the same library range (`attach(pin)`, line 2636) and stays on the REV 270-deg scale (its turn is 83.4 deg there, 60 deg on a 180-deg scale). Which servo replaced the D26 that broke on 24 Nov, and which servo D8 is, are not known (**ESTIMATE**). D8 and D27 stay on the REV scale. |
| `R.armAngleScale` | (1: arm angle = encoder angle) | **0.76** | the video (92 deg) and the log of 1 Dec (120.9 deg); **ESTIMATE** |
| shoulder axle depth in the sleeve (`sm_params` `coverTopAboveAxle_m`) and `R.upperLength_m` | 5 cm (ASSUMPTION), 0.28 m | **13.4 cm, 0.196 m** | fitted (rough) so the fingertips reach the visor at the helmet centre's height; team photo 5 of 28 Nov agrees roughly. Changes only the arm's inertia (the gravity torque is fitted). |
| shoulder axle sideways (`G.shoulder_m(2)`) | -0.26 m | **-0.19 m** | team photo 5 of 28 Nov, with the printed belt ring (24-25 cm) as the scale. Pictures only. |
| head in front of the shoulder axles (`G.bowPivot_m(1)`) | 0 | **+0.085 m** | fitted so the fingertips touch the visor glass; the video's rest frame suggests 6-9 cm. Pictures only. |
| the hand on the wrist (`alzona_look.m`) | palm back at rest | **palm toward her body, thumb forward** (turned -90 deg about the arm) | team photos 5/6 of 28 Nov (medium confidence). Pictures only. |
| arm fit g / f / c (`FIT_*_PCT`) | 22 / 12 / 12 % of T100 | **26 / 12 / 9 % (one grid point)** | re-fitted with the scale (`sim/fit_arm.m`, see "What is fitted") |

**A first try that was removed.** From 09:30 to 10:50 on 1 Dec the twin instead lowered the mano target to 92 deg in a "30-Nov video" setting. The robot's log then showed that the encoder does reach 120.9, so the setting was taken out the same day: `sim/video_30nov_setting.m`, `tests/VideoSettingTest.m` and the `manoVideo30Nov` run of `compare_alzona_twin` are gone. 92 was never a firmware number.

**Code that changed with it.** `plant/AlzonaPlant.m` (gravity at the real angle, the scale, `truth().right.armAngle_deg`; a per-servo pulse scale; a `frozen` switch for what-ifs, used by no scenario), `sim/fit_mano_reduced.m`, `sim/fit_arm.m` (the direct-trace holds at the real angle), `sim/fit_plant_from_par.m`, `sim/fit_write_summary.m`, `sim/fit_cad_crosscheck.m`, `sim/run_twin.m` (new column `armReal_deg`), `sim/plot_twin.m` (the real arm angle as a dotted line), `simscape/build_alzona_sm.m` (the shoulder joint is the real arm angle; its torque and angle pass through the scale; per-servo scales), `simscape/sm_geometry.m` (the rotor inertia seen by the arm), `simscape/sm_params.m`, the pictures (`simscape/make_alzona_sm_visuals.m`, `render_demo_from_csv.m`, `sm_demo_numbers.m`, `simulink/make_alzona_twin_visuals.m`: every pose uses the real angle), `simulink/compare_alzona_twin.m` (a mano run "as on 1 Dec"), `sim/video_mano_timeline.m`, and the tests (below).

**The climb not connected (evening of 1 Dec).** Until 17:42 the runs and pictures "as on 30 Nov / 1 Dec" used a *dead climb encoder*: the twin's climb motor was still driven, so its climb rose for 2 s until the firmware's encoder guard stopped the rise at 3.01 s; the climb then held there until the way down at 6.01 s and was back on BOTTOM at 7.46 s, so the head was bowed about 8.4 deg from about 3.0 to 6.5 s, with the visor overlapping the hand. The team then said the climb was not connected on purpose, so these runs now use a **climb not connected** setting: no climb motor torque and no climb encoder counts, and the head stays still. Code: `plant/plant_params.m` (`climb.connected`, default true), `plant/AlzonaPlant.m` (no climb current, climb count 0), `simscape/sm_params.m` (`smx.climb.enabled` 0, no battery current), `sim/run_twin.m` (option `climbConnected`, scenario "climbUnplugged"), `simulink/sim_alzona_twin.m` (option `climbConnected`: the plant's numbers with the motor unplugged, the climb count held at 0 at the Arduino's pins), `simulink/compare_alzona_twin.m` (run `manoClimbUnplugged` replaces `manoEncoderDead`, whose rows were dropped), `simulink/make_alzona_twin_visuals.m`, `sim/video_mano_timeline.m`, the Simscape demo captions (`simscape/render_demo_from_csv.m`, `make_alzona_sm_visuals.m`) and a new test, `TwinScenarioTest/climbNotConnectedManoLikeOn1Dec`. The firmware, its replica and the Stateflow chart are unchanged: they still run the climb logic, as the robot did.

**What stayed the same.** The firmware files and the replica: 2282fbf3 by default, arm target 120 deg, elbow write 40 → 120, wrist 90 → 150, D27 still. The Stateflow chart. The wrist sign, the straight pulse (956 µs), the forearm and hand lengths, φ = 0.234 (ESTIMATE). The climb, the bow fit and the telemetry replay. The line-827 finding and its proof in the robot's telemetry (the printed -3 % / -5 % climb duty at the start of every bow of 27 Nov): see the end of this file.

**What still does not match, or is not known** (look at `results/alzona_clone_mano_top.png` next to `results/video_mano_top_real.png`):

- **Which firmware the robot ran on 30 Nov is not pinned by any record;** the team says it was this PC's 7057ae73 until the 1 Dec 10:47 upload. The video and the log of 1 Dec agree with each other on the head (no bow: the climb was not connected on both days, the team says) and roughly on the timing (the log's whole seconds), but they are a day apart.
- **Why the arm turns 0.76 of the encoder's degrees is not known**, nor whether it was so on 24-26 Nov. A protractor or a side photo of the arm at the top, with the serial monitor printing "> Right -> 120.9 deg", would settle it.
- **The timing.** On the video's clock the twin's hand reaches the top 0.8 s later (4.0 s against 3.25: the firmware's ramp needs 4 s to reach 120 firmware deg), its "wrist back" line comes at 8.5 s while the video's hand leaves the visor at 11.3 s (the twin's hand itself stays at the visor until about 12.2-12.4 s, so it rests there about 8.3-8.5 s against the video's 8.0), and its way down starts at 12.0 s against 14.5 s (the video's earliest frame of the slow way down; its forearm already drops at 11.3-11.8 s). On the way down the twin's arm is 20-30 deg higher than the video's (74 against 35-55 deg at 16 s, 40 against 15-25 deg at 23.5 s). Against the log of 1 Dec (whole seconds) the twin's 8.5 / 12.0 / 32.2 s sit between the 10:18 mano (8 / 11 / 32 s, from 16.3 deg) and the 10:32 mano (10 / 14 / 34 s): the real arm sometimes needs about 2 s more to finish its rise. One reading that fits the video better: the hand meets the visor at about 3.3 s and the arm stops there while the encoder still counts up to 120.9 (contact plus slip or give between the motor and the arm). Nothing on disk shows such a slip, so it is not modelled.
- **The wrist turns in the twin, not in the video.** The firmware turns D8 90 → 150 (83 deg on the REV 270-deg scale the twin uses for D8, ESTIMATE; 60 deg if D8 were a 180-deg servo like the twin's D26: its `attach(pin)` gives the same library pulse range) after the arm arrives and back after the pause; the video shows no wrist turn during the 8 s hold. Not explained (a D8 that did not move, or a turn too small to see). So the stills at 8.0 s (`results/alzona_clone_mano_top.png`, `alzona_twin_mano.png`, `alzona_twin_mano_closeup.png`), taken after the turn, show the hand from its thumb side (the thumb toward the camera, the other fingers behind the index finger), where the real frame shows the back of the hand with four fingers side by side. In `results/alzona_twin_mano.mp4` (times as printed in its caption, robot time) the hand reaches the visor at about 4.9 s; just before the turn (about 4.9-5.2 s) and near the end of the wrist's way back (about 12.5-13.1 s) it shows its back with the fingers side by side, like the real frame. In between it turns about 80 deg while at the visor (5.0-6.5 s) and back (9.5-13.0 s), where the video's hand stays still from 3.3 to 11.3 s. The head stays still in the whole mp4 (the climb not connected); at 4.5 s the arm is still rising (79.7 real deg).
- **The fingers.** The twin's printed hand is rigid and flat; the real fingers curl into the glass. At the twin's hold angle (91.9 real deg) its fingertips are about 3-4 cm in front of the visor glass; in the video they are on it (0-8 cm, rough). The palm's direction rests on the rest photos and the wrist model (ESTIMATE).
- **The brim.** The twin's helmet has a thin fin high on top; the real helmet has a deep brim just above the fingertips.
- **The forearm** looks about 25 % longer in the video than the twin's 20 cm tube (not changed).
- **Side-to-side.** Seen from the front (`results/alzona_look_front.png`, the demo pose) the hand sits at the visor's outer right edge, mostly beside it; the video puts it in front of the right half of the visor, toward the centre. From the 30 Nov camera angle (`alzona_clone_mano_top.png`) it looks right, so the hand is probably a few cm too far out (the video's side-to-side position is rough).
- **The hanging arm and the skirt.** With the shoulder axle moved in to 0.19 m from the body axis, the hanging arm nearly touches the drawn skirt: the forearm tube's inner edge is about 0.143 m from the axis where the skirt is 0.140-0.148 m, so it can graze or sink a few mm into it, depending on where the skirt panels sit (pictures only; no contact is modelled).
- **Contact is not modelled.** In the top pause, with the wrist turned, one side of the twin's hand reaches about 1 cm past the visor glass line (the fingertips stay in front of it). With the climb connected and its encoder working (the firmware's design, `make_alzona_twin_visuals(struct('run', "mano"))`) the head bows during the whole hold and the visor moves up to about 3 cm into the hand; on the real robot the hand would be pushed. With the climb not connected, as on 30 Nov and 1 Dec (the pictures and `results/alzona_twin_mano.mp4`), the head stays still and there is no such overlap. (Until the evening of 1 Dec the pictures used a dead-encoder run whose head bowed 8.4 deg from about 3.0 to 6.5 s, after the firmware's encoder guard had already stopped the climb's rise at 3.01 s: the climb held there and came back down from 6.01 s, reaching BOTTOM at 7.46 s. Retired.)

### The twin's mano against the video and the log

`sim/video_mano_timeline.m` writes `results/video_mano_timeline_compare.csv`: a plain comparison, not a fit. Video times are on the video's clock (the arm starts rising at 0.2 s; each twin is lined up there); log times are seconds after the "MANO: arm up" line (whole seconds, ±1 s).

| Quantity | Time base | Video 30 Nov | Log 1 Dec 10:18 / 10:32 / 10:49 (firmware not pinned; the team says 7057ae73 / 7057ae73 / 6e83347e) | Twin 2282fbf3, climb connected | Twin 2282fbf3, climb not connected | Twin 7057ae73, climb not connected | Joined model, climb not connected |
|---|---|---|---|---|---|---|---|
| arm starts rising | video clock | 0.20 (0.10-0.30) |  | 0.20 | 0.20 | 0.20 | 0.20 |
| hand at the top (video: fingertips reach the visor, arm and elbow stop; twin: real arm within 1 deg of its top and the elbow fully bent) | video clock | 3.25 (3.20-3.30) |  | 4.01 | 4.01 | 4.01 | 4.02 |
| arm reaches its top (twin: real arm within 1 deg of its highest) | video clock | 3.25 (3.20-3.30) |  | 4.01 | 4.01 | 4.01 | 4.02 |
| hold ends (video: hand leaves the visor; twin: the 'MANO: wrist back' line) | video clock | 11.30 (11.27-11.33) |  | 8.45 | 8.45 | 8.45 | 8.46 |
| hold (hand at the top -> hold ends) | video clock | 8.00 (7.97-8.13) |  | 4.44 | 4.44 | 4.44 | 4.44 |
| arm starts down (video: the earliest frame of 'arm coming down slowly'; twin: '> Right -> X deg') | video clock | 14.50 |  | 11.99 | 11.99 | 11.99 | 12.00 |
| REAL arm angle at video time 16.0 s | video clock | 45.00 (35.00-55.00) |  | 74.00 | 74.00 | 74.00 | 72.11 |
| REAL arm angle at video time 23.5 s | video clock | 20.00 (15.00-25.00) |  | 39.80 | 39.80 | 39.80 | 39.08 |
| arm back at its start | video clock | later than 24.05 |  | 32.15 | 32.15 | 32.15 | 31.93 |
| REAL upper arm angle during the hold | pose | 92.00 (75.00-110.00) |  | 91.94 | 91.94 | 91.94 | 91.81 |
| FIRMWARE (encoder) arm angle at the top | pose |  | 120.9 / 120.9 / 120.9 | 120.90 | 120.90 | 120.90 |  |
| elbow bend at the top (+ = forearm up) | pose | 90.00 (75.00-105.00) |  | 80.01 | 80.01 | 80.01 | 80.01 |
| wrist turn during the hold | pose | 0.00 |  | 83.43 | 83.43 | 83.43 | 83.43 |
| head bow during the hold | pose | 0.00 (-3.00-3.00) |  |  |  |  | 0.00 |
| 'MANO: wrist back, then the arm down with the elbow' | s after mano |  | 8.0 / 10.0 / - | 8.50 | 8.50 | 8.50 | 8.50 |
| arm starts down ('> Right -> X deg') | s after mano |  | 11.0 / 14.0 / 8.0 | 12.04 | 12.04 | 12.04 | 12.04 |
| 'Right arm back at the start' | s after mano |  | 32.0 / 34.0 / 28.0 | 32.20 | 32.20 | 32.20 | 31.97 |
| '! Climb angle move stopped: no encoder count at all' | s after mano |  | 2.0 / 2.0 / 2.0 |  | 2.01 | 2.01 | 2.01 |
| '! BOTTOM limit switch (D14) is pressed' | s after mano |  | 5.0 / 5.0 / 5.0 | 40.31 | 5.01 | 5.01 | 5.01 |

Notes: with the climb not connected (the team's setting for the 30 Nov video and the 1 Dec manos) the twins print the log's two climb lines at +2.01 and +5.01 s (log: +2 and +5 s, whole seconds), and the joined model's head bow stays within 0.0012 deg (its climb shaft rests 0.024 deg into Simscape's springy bottom stop). The video shows no bow, but a teammate's hand rests on the back of her neck/helmet the whole time (0-19.5 s). "Never left BOTTOM" rests on D14 still reading pressed (see above). In the first twin column (climb connected) the last row's 40.31 s is a different line, "! BOTTOM limit switch (D14) - stopped going down": its climb arriving back at BOTTOM. The climb setting does not change the arm: the arm times of all three MATLAB twins are identical (2282fbf3 and 7057ae73 share their mano code). The twin has no copy of 6e83347e. The log columns use the first three complete manos of 1 Dec; the other manos of that day (see above) were not used. The "hold ends" and "hold" rows compare different things: the twin's "MANO: wrist back" line against the video's hand leaving the visor. In `results/alzona_twin_mano.mp4` the twin's hand rests at the visor from about 3.9 to about 12.2-12.4 s on the video clock (robot time about 4.9 to 13.2-13.4 s: it leaves when the arm and the elbow start down at 12.0 s on the video clock and the forearm swings off), about 8.3-8.5 s against the video's 8.0 s; it arrives about 0.6-0.8 s and leaves about 0.9-1.1 s later than in the video.

---

## What a digital twin is

A digital twin is a model of one real machine that is checked against that machine's own data. It is not a general model of "a robot arm". Ours runs a line-by-line MATLAB copy of ALZONA's real firmware (and a separate Stateflow version of it), one `loop()` pass per millisecond, and drives a model of her real motors and arm. Then it is compared with what the robot really printed and did. Where they agree, the twin can answer "what if" questions on the computer, without trying them on the robot. Where they disagree, the twin shows what we do not understand yet.

---

## The parts

| Part | Files | What it is |
|---|---|---|
| **Firmware replica** (controller, MATLAB) | `fw/AlzonaFirmware.m`, `fw/fw_params.m`, `fw/fw_versions.m`, `spec/firmware/*.ino` | The robot's `wro_puertorico.ino` copied line for line into a MATLAB class, including the Arduino's 16-bit integers and 32-bit floats. `fw_params` reads every constant from a pinned copy of the exact `.ino`. `fw_versions` lists every pinned firmware and, where an upload record exists, when it went on the robot. The default is **2282fbf3**, the last upload with a record (27 Nov 14:22; the team says newer versions ran on 1 Dec, see "30 Nov - 1 Dec 2026" above). The plain-English specification is `spec/firmware_spec.md`. |
| **Plant** (physics, MATLAB) | `plant/AlzonaPlant.m`, `plant/plant_params.m` | The REV HD Hex motors (datasheet), their gearboxes, the battery and drivers, the arm with its elbow and wrist servos, the climb shaft, the encoders and the TOP/BOTTOM switches. It steps every 0.1 ms. Its arm joint is the gearbox output (the firmware's degrees); the real arm turns `armAngleScale` = 0.76 (ESTIMATE) of that. Every number in `plant_params.m` says where it comes from: datasheet, photo, **fitted** (with its source runs and range) or **ESTIMATE**. |
| **MATLAB twin** | `sim/run_twin.m`, `sim/plot_twin.m`, `sim/make_twin_results.m` | Replica + plant together, 1 ms at a time. This is the fast twin that the fits and most tests use. |
| **Simscape 3D plant** | `simscape/build_alzona_sm.m` builds `simscape/alzona_arm_sm.slx`; numbers come from `simscape/sm_params.m` | The same robot as a Simscape Multibody model. Gravity, inertia and the elbow's swing come from 3D bodies, not from written formulas. `sm_params.m` only reads `plant_params.m`, so both plants always use the same numbers. |
| **ALZONA's look** | `simscape/render_alzona_sm.m`, `simscape/alzona_look.m`, `cad/parts/`, `data/photos_2026-11-28/` | The 3D pictures. The forearm tube, elbow fork, elbow ball, axle caps, right hand and belt are the team's real STL print files, split into 19 parts (`cad/parts/parts.csv`). The helmet, blouse, sleeves, upper arm and skirt are drawn from the team's photos. The head, upper-body and sleeve STL files have not arrived, and where the two upper-arm shells sit is unclear. The skirt is home-made, not printed: its painted panels are simple made-up scenes, not the team's artwork. The look changes no mass. The renderer moves the parts with the same joint rule as Simscape (checked to 1e-15 m, `results/simscape_check.csv`). |
| **Stateflow controller** | `stateflow/build_alzona_controller.m` builds `stateflow/alzona_controller.slx`; `stateflow/chart_src/*.m` | The firmware written a second, separate way, as one Stateflow chart. It has 4 parallel parts (the `loop()` pass, the arm gesture, the bow, and the mano's arm), 19 states, 36 transitions and 70 small MATLAB functions. One model step is one `loop()` pass. It never calls the replica. It models firmware 2282fbf3 only, without the "u" arm gesture. |
| **Joined model** | `simulink/build_alzona_twin.m` builds `simulink/alzona_twin.slx`; `run_alzona_twin.m` | One Simulink model: the Stateflow controller runs every 1 ms and the Simscape plant runs in 0.1 ms steps. The controller is a copy of the chart, checked pass by pass against the original. The plant reads `sm_params()` every time the model loads, so it always has the current fitted numbers. |
| **Fits** | `sim/fit_arm.m`, `sim/fit_climb.m`, `sim/fit_write_summary.m`, `sim/fit_cad_crosscheck.m` | The arm and bow numbers fitted from the real data, the summary table (`results/fit_summary.csv`) and the cross-check with the 3D-print parts. |
| **Real data** | `data/` | See "Data sources and their limits" below. |
| **Tests** | `tests/` | 10 test classes, 132 tests. |

---

## How to run it

You need MATLAB R2026b with Simulink, Stateflow, Simscape and Simscape Multibody. No robot is needed. From Git Bash or any terminal (put the MATLAB text in single quotes inside the double quotes):

```
"/c/Program Files/MATLAB/R2026b/bin/matlab.exe" -batch "cd('C:/Users/Robotics/Documents/alzona-matlab/digital_twin'); run_alzona_twin"
```

Or type the commands below in the MATLAB Command Window after `cd('C:/Users/Robotics/Documents/alzona-matlab/digital_twin')`. Each MATLAB start takes 1-2 minutes. Run only one MATLAB at a time.

| Command | What it does | Time on the team laptop |
|---|---|---|
| `run_alzona_twin` | Builds the joined model if needed, then runs a full mano ("mano" typed at 1 s, 50 s of robot time). It lists every line the firmware printed and draws the angles, duties and phases. With no screen, it saves the figure to `results/alzona_twin_mano_run.png` (the arm as the encoder's firmware degrees, the firmware target, and the real arm = `armAngleScale` x encoder as a dotted line). | 57.5 s of simulation, 69 s in all (1 Dec 17:44, no rebuild, alone); 114 s / 219 s with the model rebuilt and a second MATLAB running (1 Dec 15:49); 45 s / 62 s on 29 Nov. Building the first time takes about a minute more. |
| `run_alzona_twin("bow")` | The head bow alone (the Climb button), with the climb encoder dead as in every bow of 27 Nov. Only the dead encoder matches 27 Nov: the twin's head goes on to TOP at -350 deg, while the real head stopped after about 95 deg of shaft, and run 14 on this firmware never left BOTTOM. | 12.9 s (37 s the first time, with compiling). Its figure is `results/alzona_twin_bow_run.png`. |
| `runtests('tests')` | All 132 tests. | 1278 s wall, 1265 s summed (1 Dec 19:21-19:43, fresh MATLAB, alone; 888 s on 29 Nov) |
| `addpath('sim'); out = run_twin();` | The MATLAB twin (replica + plant), same mano. `plot_twin(out)` saves its picture as `results/twin_<label>.png`. | 66.7 s (1 Dec, a second MATLAB running) for 50 s of robot time (with the Simscape numbers, `results/alzona_twin_summary.csv`; 23.6 s on 29 Nov) |
| `run('sim/make_twin_results.m')` | The scenario figures (`results/twin_*.png`), the real-vs-twin timeline and the arm margin sweep. | 10.5 min on 1 Dec 16:09 (a second MATLAB running) (7 min on 29 Nov in a fresh MATLAB) |
| `addpath('stateflow'); compare_with_replica` | The Stateflow chart against the replica, 30 scenarios; also writes `results/stateflow_event_coverage.csv`. | 5.3 min on 1 Dec 16:59 (fresh MATLAB, alone; 13.3 min at 16:20 next to a second MATLAB) (4.4 min on 28 Nov 23:42 fresh; an earlier re-run in a busy session took 83 min; cause not found) |
| `addpath('simscape'); check_alzona_sm` | The Simscape plant against the MATLAB plant. | 415 s with the model rebuilt (1 Dec, a second MATLAB running) (61 s on 28 Nov) |
| `addpath('simulink'); compare_alzona_twin` | The joined model against `run_twin` (4 runs: mano, bow, bow with a working encoder, mano with the climb not connected: `compare_alzona_twin("manoClimbUnplugged")`). | not timed end to end; on 1 Dec its mano run took 110.6 s (joined) and 66.7 s (run_twin) with a second MATLAB running; the mano with the climb not connected at 18:46, alone: 54.0 s joined, 77.9 s run_twin, 262 s in all with the joined model rebuilt |
| `addpath('sim'); fit_arm` (also `fit_climb`, `fit_cad_crosscheck`) | Repeat the fits and the CAD cross-check. | `fit_arm` 24-27 min (1 Dec: 1463 and 1615 s, a second MATLAB running) |

The one-command `run_alzona_twin` has been run in batch mode with `"bow"` and, end to end, with the default `"mano"` (1 Dec 17:44: 18 events, 57.5 s for 50 s of robot time, figure `results/alzona_twin_mano_run.png`; 1 Dec 15:49: 114 s with a second MATLAB running; 29 Nov 00:45: 45 s). In batch mode, Simscape prints a harmless warning that it cannot open its 3D window without Java.

Pictures to show (made again on 1 Dec 2026 with `armAngleScale` 0.76 and the refitted arm; the joined-model pictures and the Simscape demo again at 18:50-18:58 with the climb not connected; every caption says which run it is):

- `results/alzona_clone_mano_top.png`: the clone at the top of the mano (the run with the climb not connected, t = 8.00 s, head not bowed), seen like the team's phone at 8.0 s of the 30 Nov video, no text (1120 x 2220 px, light background, the same framing as before); put it next to `results/video_mano_top_real.png` (that frame, people-free). Say with it that the twin's wrist has turned by then (the firmware's D8 90 → 150), so its hand is seen from the thumb side, while the real hand shows its back (see "What still does not match").
- `results/alzona_twin_mano.png` (the middle of the top pause, t = 8.00 s: arm 120.8 firmware deg = 91.8 real deg, elbow bend 80.0 deg, no head bow), `results/alzona_twin_mano_closeup.png` (the same moment from her right front) and `results/alzona_twin_mano.mp4` (990 frames, 20 a second): the joined model's mano with firmware 2282fbf3 as written and the **climb not connected (team, on purpose)**, as for the 30 Nov video and the 1 Dec manos (`compare_alzona_twin("manoClimbUnplugged")`, then `make_alzona_twin_visuals`). The head stays still in every frame (bow within 0.0012 deg); the caption's climb duty is marked "(sent)": what the firmware sends to a climb that is not plugged in. With the climb connected and its encoder working (`make_alzona_twin_visuals(struct('run', "mano"))`) the head bows 7.3 deg by the middle of the pause and the visor moves into the hand (contact is not modelled).
- `results/simscape_mano_demo.mp4` (and `simscape_rest.png`, `simscape_arm120_elbow.png`, `alzona_look_front.png`): the Simscape plant with a small demo controller, not the firmware (`make_alzona_sm_visuals`, then `render_demo_from_csv`). Its arm aims at 120 firmware deg and stops at about 115 (= 87 real deg); since 1 Dec it does not bow the head, and its captions say "no head bow: climb not connected (team, on purpose)" (`make_alzona_sm_visuals(struct('bow', true))` brings the bow back). Re-drawn from `results/simscape_mano_demo.csv` on 1 Dec 18:57 with the new captions (`render_demo_from_csv`); in the two-view mp4 the caption no longer runs over the view labels.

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
- **Result** (`results/stateflow_equivalence.csv`, re-run 1 Dec 2026 16:59-17:04, with the new plant and the `busyWhileReturning` case's "estop" at 3.6 s): **30 of 30 scenarios, 456,642 loop passes, 0 mismatches** (0 also with floats compared bit for bit), 0 unknown lines; 317 printed events and 105 printed numbers compared. (28 Nov: 30 of 30, 456,642 passes, 0 mismatches, 316 events, 104 numbers.)
  - 16 closed-loop scenarios (382,000 passes). They include the full mano, the line-827 fix, a locked climb, a dead encoder, a too-heavy arm, `stop` and `estop` in the middle, and refused commands. Five were added on 28 Nov for paths no other case reached: "mano" while the arms go back (`BUSY_D`) and "estop" ending that return, "mano" during the bow (`BUSY_CLIMB`), "stop" ending the bow, "ch" on BOTTOM (refused), and a held shoulder with the bow taken by "cs" (the side fails to idle).
  - The climb not connected (added to the twin on the evening of 1 Dec) needs no new case: the firmware then sees what it sees with a locked climb (no climb count, BOTTOM pressed), and the `climbBlocked` case prints the same events in the same order ("no encoder count at all", "the climb stopped before the TOP switch", the refused way down). The joined run `manoClimbUnplugged` (section 5) checks the chart against the replica on it too: 11 of 11 events, and its copied controller equals the original in all 50,000 passes.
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

- **Arm: the 28 secondary manos.** They set none of the fitted values: g, f and c come from the primary runs only. `sim/fit_arm.m` counts them for every φ it tries, but only the primary runs pick φ (since 1 Dec only the primary runs choose φ, ties going to the ESTIMATE 0.234; with the scale every φ up to 0.30 explains 23 of 23 primary runs; `F.secondaryPhi` in `results/fit_arm_result.mat`). With the fitted values, the twin explains **21 of 28** (`results/fit_arm_runs.csv`; 20 of 28 on 29 Nov, 21 with the 30 Nov elbow). The 7 misses are runs 70, 71, 92, 95, 96, 97 and 98, all with the elbow moving during the rise. Six of them (70, 71, 95-98) really stalled, but the twin finishes them. Run 92 ended normally, but the twin times it wrongly. The elbow's direction now comes from the team video; its size, the arm-angle scale and the arm layout are ESTIMATES, and in these runs a body contact cannot be excluded (`data/past_tests/README.md`).
- **Arm: the 26 Nov mano at 15:40:57** (run 102, one of the 28 secondary runs above; its climb did not move, so only the arm is compared) (firmware a028a41b), which ended normally. The twin's arm events agree with the log, which has whole seconds: wrist back 8.501 s against 9 s, descent start 12.043 against 12, arm home 32.197 against 33 (the same as on 29 Nov; the descent starts at 120.9 firmware deg, as printed) (`results/mano_timeline_comparison.csv`; 29 Nov: 8.501 / 12.043 / 32.197 s).
- **The mano at 15:39:17** stopped with "the arm is not moving" at 3 s. The fitted twin does not stop. A twin with the arm twice as heavy stops at 3.211 s (same file; 2.987 s on 29 Nov). It stalls at 41.9 firmware deg (31.8 real), just past the 40-deg elbow latch, so its elbow starts to bend before the abort (on 29 Nov it stalled below the latch); the log prints no angle and no elbow line, so it cannot show where the real arm stalled. Going back, the twin prints "reached 0.0 deg" where the robot printed 0.7: the firmware samples the falling arm every 10 ms, and after its 22 mano lag-guard aborts in `arduino.log` the robot itself printed 0.0 (11 times), 0.7 (7) and -0.7 (4). The cause of this real stop is not established (group E in `data/past_tests/README.md`).
- **The bow and the arm's primary runs** are in-sample: the fit was made to explain them. See "What is fitted".
- **The manos of 1 Dec 2026 and the video of 30 Nov** are compared in "The twin's mano against the video and the log" above. They set nothing except `armAngleScale` (92 / 120.9).

### 4. Simscape 3D plant against the MATLAB plant

`simscape/check_alzona_sm.m` drives both plants with the same fixed inputs (no firmware) and compares them (`results/simscape_check.csv`):

- Shoulder profile: angle 0.10 deg RMS, 0.28 deg at most (28 Nov: 0.10 / 0.25). Its +45 % step swings the fitted arm over the top (up to 538 deg; no arm end stop is modelled). Both models agree on it, but it is a model check, not a robot motion. (All shoulder angles here are the gearbox output, the firmware's degrees; the Simscape joint itself turns `armAngleScale` times as far.)
- Climb profile (re-run 28 Nov 23:28 with a longer push: -35 % for 3.1 s, past the TOP switch at -350 deg onto the -360 deg end stop, then +30 % for 2.3 s back down onto the bottom stop): shaft angle 0.11 deg RMS, 0.19 deg at most. TOP closes at 3.101 s against 3.102 s and opens at 4.097 s against 4.095 s. BOTTOM opens at 0.254 s in both and closes again at 6.081 s against 6.080 s. Both end stops are now exercised.
- Palm position: the renderer's kinematics (with the real arm angle, `armAngleScale` x the gearbox angle) equal Simscape's to about 1e-15 m.
- Servo profile: the arm is held by a steady 22 % (the fitted g of 28 Nov; kept as the input), so it rises to at most 45 deg and stays below the top. Shoulder angle 6.19 deg RMS, 11.9 deg at most; elbow servo within about 0.05 deg (0.052), wrist within 0.01 deg (28 Nov: 57 deg, 2.09 RMS / 3.96 max). (Before, a fixed 30 % chosen for the old placeholder arm swung the fitted arm over the top to 473 deg and the models drifted apart by 107 deg.) The 12 deg is larger than in the other profiles: at 22 % the arm rests inside its friction band, and `results/simscape_check_servo.png` shows the MATLAB arm holding still where the Simscape arm creeps on (the friction difference of section 5).

### 5. Joined Simulink model against the MATLAB twin

`simulink/compare_alzona_twin.m` runs the same commands with identical numbers (`results/alzona_twin_summary.csv`, `results/alzona_twin_compare_events.csv`):

| Scenario | Events | Event time difference | Largest angle difference |
|---|---|---|---|
| Bow, dead climb encoder (as on 27 Nov), 12 s | 11 of 11, same order | at most 10 ms | climb 0.85 deg |
| Bow, working encoder, 30 s | 9 of 9, same order | at most 40 ms | climb 31.1 deg |
| Mano, 50 s | 18 of 18, same order | median 40 ms, at most 1610 ms | arm 3.48 deg (firmware degrees), climb 31.2 deg |
| Mano with the climb not connected (team, on purpose, as on 30 Nov / 1 Dec), 50 s | 11 of 11, same order | median 0 ms, at most 226 ms | arm 3.48 deg, climb 0.024 deg |

- **The copied controller equals the original.** Over 50,000 + 12,000 + 30,000 + 50,000 passes, 0 passes differ in any of 124 columns.
- The mano row was made again on 1 Dec 2026 (`armAngleScale`, refitted arm). The row with the climb not connected (run `manoClimbUnplugged`, 1 Dec 18:46-18:50, the joined model rebuilt first because `simscape/sm_params.m` changed) replaces the dead-encoder mano of 17:40 (`manoEncoderDead`: the climb's encoder dead but its motor driven, 15 of 15 events, the head bowed 8.4 deg at 3.0-6.5 s; its rows were dropped from the result files). In both twins the climb now never moves: the joined model's climb shaft rests 0.024 deg into its bottom end stop (Simscape's stops are stiff springs) and the head bow stays within 0.0012 deg; the firmware prints "no encoder count at all" at +2.01 s and "BOTTOM ... is pressed" at +5.01 s in both. The one late event is the arm back at its start, 226 ms earlier in the joined model (32.971 against 33.197 s; the arm's friction difference below). The bow rows were last run on 1 Dec 10:14 (the arm stays idle in them; the same numbers as on 29 Nov). (29 Nov mano: 18 of 18, median 40 ms, at most 1610 ms, arm 3.38 deg.)
- **Why the mano differs late on: friction at almost zero speed.** Simscape smooths break-away friction, so it creeps slowly where the MATLAB plant's stick-slip holds still. The joined climb creeps about 1.8 deg during the 3 s wait at TOP. The firmware's hold term then pushes harder at the start of the way down. So the joined model reaches BOTTOM, and MANO DONE, 1.61 s earlier.
- The fits were made with the MATLAB plant's stick-slip. No data on disk shows which behaviour the real robot has here: the climb's encoder never counted in a bow with telemetry (27 Nov), and the climb was not connected on 30 Nov and in the manos of 1 Dec.

### 6. Automatic tests

`runtests('tests')` on 1 Dec 2026 19:21-19:43 (fresh MATLAB with nothing else running, on the final code of 1 Dec, after every change listed below, the climb-not-connected setting included): **131 of 132 passed, 1 failed (and incomplete), in one run (1278 s wall, 1265 s summed)**; the list is `results/tests_full_2026-12-01.csv` (it replaces the run of 17:46-18:09, 130 of 131). The failure is the tripwire `FirmwareReplicaTest/liveInoIsTheTwinVersion`, an **expected, documented failure** (below). (An earlier full run at 16:35-16:57, before four test changes, got 127 of 131. 29 Nov: 124 of 124 in 888 s, `results/tests_full_2026-11-28.csv`.)

| Test class | Tests | What it checks |
|---|---|---|
| `FirmwareReplicaTest` | 44 | The replica's control law, integers, state machines and messages against the firmware text |
| `ClimbLawTest` | 12 | The climb law of each pinned firmware version |
| `TelemetryTest` | 6 | Reading the robot's telemetry lines |
| `TelemetryReplayTest` | 10 | The replay of the 14 real bows (section 1) |
| `PlantTest` | 16 | The plant's physics (motor, gears, switches, falls, each servo's pulse scale, a frozen servo) |
| `TwinScenarioTest` | 16 | Whole-mano scenarios: overflow, blocked climb, heavy arm, the dead climb encoder of the 27 Nov bows, the climb not connected (30 Nov / 1 Dec) |
| `FitPastTestsTest` | 8 | The fit's real counts: 23/23 primary, 21/28 secondary with the exact miss list, 13/14 bows with run 8 as the miss, runs 1-7 and 14 never leaving BOTTOM |
| `StateflowEquivalenceTest` | 6 | Section 2: 11 cases live, the new cases' paths, every model-workspace constant, an allowlist of what the chart may call, and the saved CSV (not older than the model, all mismatch columns 0) |
| `JoinedModelTest` | 8 | Section 5 |
| `ArmAngleScaleTest` | 6 | New 1 Dec: the firmware keeps its numbers (target 120); gravity acts at the real angle; the encoder counts the gearbox angle; the default twin holds ~120 firmware deg = ~91 real; the hand is at the visor glass, not inside the helmet (and would be inside at a real 120 deg); the joined model's palm = `sm_fk` at the real angle |

**1 Dec 2026.** Tests changed with the arm-angle scale (they encoded the old geometry or the old fit):

- `VideoSettingTest` was removed with the 30-Nov video setting; `ArmAngleScaleTest` (6 tests) is new.
- Evening of 1 Dec: `TwinScenarioTest/climbNotConnectedManoLikeOn1Dec` is new (16 tests). With the climb not connected (scenario "climbUnplugged") the climb gets no current, never moves and never counts, BOTTOM stays pressed, and the firmware prints "no encoder count at all" 2.0 s after the start (±0.05 s) and "BOTTOM ... is pressed" 3.0 s later (±0.05 s), as the robot's log of 1 Dec does in whole seconds (+2 s and +5 s). `FirmwareReplicaTest/liveInoIsTheTwinVersion` got a clearer message (below); its checks are unchanged. Two test comments were corrected, with no check changed: the abort time of `heavierArmStallsUnderTheManoCap` (below) and the frozen-servo test of `PlantTest` (no scenario uses `frozen`).
- `PlantTest`: the servo pulse checks use each servo's own scale (D26: 180 deg); two gravity formulas use the real angle (`armAngleScale`); a frozen-servo test was added (16 tests).
- `FitPastTestsTest`: g is computed back at the gearbox output (x `armAngleScale`); 21 of 28 secondary runs with the misses 70, 71, 92, 95-98 (the new fit's own result).
- `TwinScenarioTest`: the servo checks use each servo's own scale; the nominal arm may now touch the 35 % cap (for less than 1 s, no guard firing) instead of staying under it, because the new fit has g + c = 35 %.
- `TwinScenarioTest/heavierArmStallsUnderTheManoCap` (the twice-heavy what-if against the real mano of 26 Nov 15:39:17): two of its checks were not robot data and are now **weaker**. (1) "reached 0.7 deg" exactly became: any value within one encoder count (0.68 deg) of the start. The firmware looks at the arm every 10 ms (`RAMP_INTERVAL_MS`) while it falls back at about 200 deg/s, so which count it prints is the luck of that phase: after the 22 mano lag-guard aborts in `arduino.log` the robot printed 0.0 (11 times), 0.7 (7, 15:39:20 among them) and -0.7 (4); the twin's doubled arm prints 0.0. (2) "stalls below the 40-deg elbow latch" became: it stalls below 75 firmware deg, the highest the log allows (the guard fired 3 s after the start, so the arm last moved within 0.5-2.5 s, `data/past_tests`, when the 30 deg/s ramp was at most at 75 deg); if it passes the latch the elbow must start, and the abort must put the elbow back at rest (956 µs). The doubled arm now stalls at 41.9 firmware deg, just past the latch (below it with the fit of 28 Nov). The abort time (3.211 s against 3.158 ± 0.2) and the order of the arm's lines are checked as before. The abort-time check is not robot data either: 3.158 s is the old placeholder-arm twin's own value (`results/arm_margin_sweep_dc737298.csv`, mass factor 2); the robot's log says 3 s, in whole seconds (±1 s). It was left unchanged (the test's comment says so).
- `StateflowEquivalenceTest`: in the `busyWhileReturning` case (`stateflow/sf_record_cases.m`) "estop" now comes at 3.6 s instead of 4 s, because the arms are back at 3.89 s with the new arm; the check is unchanged and the Stateflow comparison was run again.
- `ArmAngleScaleTest/handIsAtTheVisorNotInTheHelmet`: its first fingertip bound (written the same morning) was replaced by the video's own range: fingertips 0-8 cm in front of the shell (the twin: about 3.4 cm).

**The one failure is EXPECTED and documented: `FirmwareReplicaTest/liveInoIsTheTwinVersion`** (a tripwire; it stops at its first check, so it is also "incomplete"). It checks that the robot's live `alzona-final/arduino/wro_puertorico/wro_puertorico.ino` is a firmware the twin models. It is not, because the live file moved on to team versions the twin does not model: the team says the robot ran this PC's 7057ae73, then 6e83347e (uploaded 1 Dec 10:47: a 3-s top wait, an eased elbow/wrist return), then later versions of 1 Dec; the live file is now fd455f35 (saved 17:13: the wheel enable pins combined, full wheel speed, a timed high five, `MANO_RETURN_MS` 3000). No upload record pins them, and `fw/fw_versions.m` does not list them. Of the versions since 27 Nov 14:22 the twin models 2282fbf3 (default) and 7057ae73. Since the evening of 1 Dec the test's message says all this when it fails (which file, its hash and save time, the team's versions, what the twin models, how to clear it); its checks are unchanged. It is not cleared here, because the firmware files are not edited in the twin's work and the team's file may still change: once the team's firmware is final, pin a copy in `spec/firmware/`, port its changes to `fw/AlzonaFirmware.m` (and the Stateflow chart) and add it to `fw/fw_versions.m`.

The earlier full run of 16:35-16:57 had 4 failures: this tripwire; `StateflowEquivalenceTest/casesCoverTheMachines` and `ArmAngleScaleTest/handIsAtTheVisorNotInTheHelmet` (stale checks, changed as listed above); and `TwinScenarioTest/heavierArmStallsUnderTheManoCap` (changed as listed above).

Four test checks were made weaker on 28 Nov when the fitted arm replaced the placeholder arm. Their old limits did not come from robot data either, but each is now a weaker check:

- `PlantTest`: the braked fall in 0.5 s must stay below 60 deg (was 45; the fitted arm falls 49).
- `TwinScenarioTest`: the top-pause tolerance is now 3 deg (was 2; the fitted twin gave 2.88 on 28 Nov).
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
- Only torques **relative to the motor** can be found. The motor's stall torque at 100 % duty is T100 = 1.849 N·m at the shoulder's gearbox output at 12 V. This value comes from the datasheet (REV-41-1291 with the 18.93:1 gearbox, 0.97 efficiency per stage). It is **not** fitted.

| Value | Fitted | Range | Notes |
|---|---|---|---|
| g, gravity torque of the arm held level, elbow straight (at the gearbox output; the arm is level at 90 / 0.76 = 118 firmware deg) | 26 % of T100 | 26-26 % (one grid point) | at φ = 0.234, the datasheet T100 and `armAngleScale` 0.76 (28 Nov: 22 %, 22-25 %) |
| f, break-away friction at the shoulder | 12 % | 12-12 % | grid steps of 2 % (28 Nov: 12 %, 12-14 %) |
| c, sliding friction at the shoulder | 9 % | 9-9 % | the model requires c ≤ f (28 Nov: 12 %, 10.5-12 %) |
| (g + c) / the 35 % mano cap | 1.00 | | the arm needs its whole cap as it passes level (28 Nov: 0.97, 0.97-1.01) |
| battery / torque factor per run | 1 ± 0.04 | | needed because primary runs 45 (stalled, firmware a4007c9e) and 48 (normal, 0dfe4a3d) had the same 0 deg start and 115 deg target (the twin gives both the same rise), but need factors ≤ 0.98 and ≥ 1.005 (fit of 1 Dec; ≤ 0.965 and ≥ 0.990 on 28 Nov) |
| φ, the forearm and hand's share of g | 0.234 | **ESTIMATE**, not identifiable | see below |

- **φ cannot be found from these data.** 0.234 is the ratio of the old placeholder masses. With g, f and c fixed (fit of 1 Dec), φ = 0.05, 0.10, 0.15, 0.234 and 0.30 all explain 23 of 23 primary runs, and 25, 22, 21, 21 and 20 of 28 secondary runs; φ = 0.40 explains 22 + 20. Since 1 Dec the secondary runs do not choose φ: they would pick 0.05, which means about 20 g for the forearm, the D8 servo and the hand. So 0.234 stays. Above 0.446 (with the 0.196 m upper arm) the upper arm's mass would be negative. (28 Nov: 0.234 explained 23 + 20, 0.05-0.30 explained 21 + 21 and 0.40 20 + 20.) g, f and c were fitted *at* φ = 0.234, because φ sets the arm's inertia. So they depend on this ESTIMATE.
- **"23 of 23" is in-sample.** The fit keeps only combinations that explain every primary run, so 23 of 23 holds by construction. The independent check is the 21 of 28 secondary runs (section 3).
- **The fast model the fit uses was checked at the fitted point.** `sim/fit_arm.m` screens the candidates with a reduced mano model (`sim/fit_mano_reduced.m`). `sim/fit_validate_reduced.m` runs it next to the full twin (`run_twin`) for 3 firmware versions (a028a41b, fab7a083, 2282fbf3) and 8 candidate arms, now including the fitted point 26 / 12 / 9 % at battery factors 0.96, 1.00 and 1.04 (re-run 1 Dec 18:58-19:18; until then the file had no row at the new fit, the nearest being 26 / 14 / 7): **24 of 24** comparisons give the same outcome (rise, stall, way down), 9 of 9 at the fitted point, where the arm angles of the rise agree within 0.48 deg and the "wrist back" time within 1 ms (`results/fit_reduced_validation.csv`; `results/fit_summary.csv` now says so).
- **The scale.** Since 1 Dec the fit is made with `armAngleScale` = 0.76: gravity acts at 0.76 x the logged angles, and g is the gravity torque at the gearbox output with the arm really level (at 118 firmware deg). With it the feasible set moved from g 22-25 / f 12-14 / c 10.5-12 % to one grid point, 26 / 12 / 9 %; stage 1 kept 33 of 1495 candidates (38 on 28 Nov). The secondary runs explained went from 20 (21 with the 30 Nov elbow) to 21 of 28, and the 26 Nov run 102 is reproduced as before. That the scale was the same on 24-26 Nov is an ASSUMPTION.
- **Margin.** The fitted arm reaches the 35 % mano cap for 320 ms while it passes level and still finishes (`results/arm_margin_sweep.csv`, mass factor 1; it holds the top with 13 %). With the arm 1.2 times heavier it stops at 8.60 s at 92.8 firmware deg (70.5 real), at 1.3 times at 3.72 s (61.4 firmware deg), at 1.6 times at 3.37 s (48.7) and at 2 times at 3.21 s (41.9) (29 Nov: 34 % peak; 1.2 x 1150 ms on the cap; 1.6 x stop at 5.59 s; 2 x at 2.99 s). The arm works right at the edge of its power cap: 11 of the real manos of 24-26 Nov stalled near the top. On 1 Dec three manos stopped with the same "arm is not moving" guard (10:17:30 and 14:45:22 at +3 s, 14:35:17 at +6 s); the log prints no angle, so where they stalled is not known. A stop 3 s after the start, as at 10:17:30, is the early pattern of 26 Nov 15:39:17, whose cause is not established (section 3).
- **Values in kg and N·m depend on T100.** The arm's mass times centre-of-mass distance is 0.0645 kg·m (0.0415-0.047 on 28 Nov: with the scale the shaft feels the weight x 0.76, so the same torque means 1/0.76 more kg·m). The upper arm (0.196 m) is 0.313 kg and the forearm with hand is 0.096 kg. The frictions are 0.222 N·m (break-away) and 0.166 N·m (sliding). These are the percentages times the datasheet T100, split by the φ ESTIMATE. They are **not measured masses**; see the CAD cross-check.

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
- `armAngleScale` (0.76: real arm degrees per firmware degree, from one video and one log line; the cause is not known);
- φ and the elbow geometry: the bend's direction and the inward plane come from the team video (rough); its size (the D26 servo's scale), `elbowStraight_us`, and the arm layout fitted to that video (axle 13.4 cm inside the sleeve, head 8.5 cm forward) are ESTIMATES;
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
  - Servos: the elbow servo D26 broke on 24 Nov and its replacement is not known: 55-58 g (an MG996R-class hobby servo to the REV Smart Robot Servo, 58 g, that it was before). The wrist servo D8 and the servo D27 are unknown models, taken as 40-60 g.
- **Left out.** The left hand (other arm), the belt, the shoulder sleeve (no STL yet), screws and wires.
- **Result, if every counted part was on the arm on 24-26 Nov.**
  - All parts with servos: 388 / 570 / 892 g (low / typical / high), giving a mass × distance of 0.083 / 0.161 / 0.325 kg·m (with the 0.196 m upper arm of 1 Dec; 0.108 / 0.200 / 0.392 with 0.28 m).
  - The drawn parts with servos alone give 0.061 kg·m (0.082 before).
  - The fit gives 0.0645 kg·m (with `armAngleScale` 0.76; 0.0415-0.047 before). So the printed parts suggest an arm about 0.95 times (drawn parts, walls only), 2.5 times (typical) and up to 5.0 times the fitted one (1.7 / 4.8 / 9.5 times before 1 Dec).
- **This rests on assumptions we cannot check.**
  - The team said the hands' STL files come later. So we do not know that this solid-model hand was on the arm on 24-26 Nov.
  - Without it, the low case (drawn parts with servos, walls only) is 0.045 kg·m = 0.70 times the fit. If D8 and D27 were 10 g micro servos as well (D26 at its low 55 g), it is 0.034 kg·m = 0.53 times (the `VARIANT LOW` and `RATIO VARIANT LOW` rows of `results/fit_cad_crosscheck.csv`). So, since the fit of 1 Dec, the low case without the hand is **lighter** than the fitted arm. (28 Nov, with the 0.28 m upper arm and no scale: 1.33 and 1.04 times.)
  - The typical case is 2.5 times (4.8 before 1 Dec). So the CAD parts now bracket the fit: from about half of it (no hand, micro servos, walls only) to 5 times (all parts solid).
- **What could explain the gap.**
  - A fully charged battery (14.4 V against the fit's 12 V) and a loss-free gearbox (against 0.97²) explain at most 14.4/12 × 1/0.97² ≈ 1.28 times.
  - The arm on 24-26 Nov may have been lighter than the STLs, for example with a hollow hand or parts not mounted yet.
  - Part of the weight may be carried by something else.
  - There may be an extra shoulder reduction. Since 1 Dec the plant has one: `armAngleScale` 0.76 (from the video and the log), which already makes the fitted kg 1/0.76 = 1.32 times larger.
  - The motor may differ from its datasheet: the effective T100 would be about 1.76-9.3 N·m instead of 1.85 (3.2-17 before 1 Dec), slightly weaker than the datasheet at the low end and up to 5 times stronger at the high end. Or, at the low end (no hand), the arm may be lighter than the fit says, i.e. the motor weaker than its datasheet.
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
| `data/video/Video_20261130_151010_675.mp4` → `results/video_mano_2026-11-30.csv`, `video_mano_2026-11-30_frames.png`, `video_mano_top_real.png` | A real mano of 30 Nov: the pose at the top (upper arm ~92 deg, elbow ~90, hand at the visor, no wrist turn, no head bow) and its timing | One hand-held, mirrored phone view: every angle is a rough range. The firmware the robot ran that day is not known. Shows teammates, so the video must stay out of any public copy (no `.gitignore` here: leave `data/video/` out of the GitHub snapshot). |
| `alzona-final/static/arduino.log`, 1 Dec 2026 (read only) | 11 manos (10:17:30-16:05:30); the first four are used: "> Right -> 120.9 deg" at the top, the climb's "no encoder count at all" and refused way down (in all 11: the climb was not connected, on purpose, the team says), the event times; three bows at 10:52 with the climb plugged in | Whole-second stamps, no power numbers, no firmware hash (the team says 7057ae73, then 6e83347e from 10:47, then later versions; not pinned by a record); typed into `sim/video_mano_timeline.m`. |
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

**What the twin predicts** for a full mano on 2282fbf3 with the fitted plant ("mano" typed at 1 s, climb encoder working). The numbers come from `results/twin_mano_runs.mat` (made again on 1 Dec with `armAngleScale` and the refitted arm); the pictures are `results/twin_nominal.png` and `results/twin_fixClimbOverflow.png`.

| | As on the robot (overflow) | With the fix |
|---|---|---|
| climb duty at the start of the run up | 5 % | 35 % |
| head reaches TOP | 20.38 s | 11.45 s |
| head back on BOTTOM | 41.31 s | 28.78 s |
| arm back at its start | 33.197 s | 33.197 s |
| mano done | 41.31 s (the arm waits 8.1 s for the head) | 33.197 s (the head is already down; the firmware then goes idle without a "MANO DONE" line, 2282fbf3 lines 2096-2102) |

So the twin predicts that the fix makes the head reach TOP 8.9 s sooner and ends the whole mano 8.1 s sooner. These are the same numbers as on 29 Nov: the climb part does not depend on the arm, and the arm's own times did not change with `armAngleScale` and the new fit (back at its start at 33.197 s in both). The prediction needs the climb connected with a working encoder; in the manos of 1 Dec (and the video of 30 Nov) the climb was not connected, on purpose (the team).

**How sure is this?**

- The *direction* comes straight from the firmware logic: a start at 35 % instead of 5 %.
- The *seconds* depend on the climb plant. The TOP switch position is still an ESTIMATE, and the climb's way up with a working encoder was never recorded.
- On 27 Nov the head stopped after about 95 deg of shaft travel with the motor still pushing, and TOP never closed; the twin assumes TOP at -350 deg. If that stop is a real end, neither version reaches TOP and only the direction (35 % instead of 5 %) holds.
- The Stateflow chart with its `FIX_CLIMB_OVERFLOW` switch on matches the replica with the fix (scenario `fixClimbOverflow`, 40,000 passes, 0 mismatches).
- The plan was: record the robot as it is, let the twin predict, deploy the fix, compare. Only the first two steps were done. The twin was built from the robot's past records while the robot was away (27-29 Nov); on 30 Nov - 1 Dec it was checked against the real robot through the team's video and the robot's own log (read only). MATLAB never ran on the robot, nothing from the twin was uploaded, and the fix was not deployed. With the climb not connected (as on 30 Nov and 1 Dec) the fix could not have been seen anyway.

---

## Known gaps and cosmetic issues

- On the Stateflow bow chart, a few labels still touch lines; in `results/stateflow_loop_chart.png` two function names are clipped and in `results/stateflow_model.png` the inport labels sit over the chart preview. Fixing them means editing `stateflow/build_alzona_controller.m`, which forces a rebuild of the controller and of the joined model, so it was left for after the award.
- `stateflow/build_alzona_controller.m` says no number is typed in it, which is true of that file. The chart's own functions (`stateflow/chart_src/`) do type Arduino and hardware numbers: the servo's 4 µs steps and 0-180 range, PWM `mod 256`, the ±100 duty clamp and the 16/32-bit integer wraps.
- The joined mano takes about 0.8-2.2 times real time (38.8-58 s of wall time for 50 s of robot time on 28-29 Nov; 54 s on 1 Dec 18:47 alone; 98-111 s on 1 Dec with a second MATLAB running, i.e. 2.0-2.2 times).
- The hand and the helmet do not touch in the model (no contact). With the climb connected and its encoder working (the firmware's design) the firmware bows the head while the hand is at the visor, and in the twin the visor then moves into the hand. With the climb not connected (as on 30 Nov and 1 Dec) the head stays still and there is no overlap.
- The clone's printed hand is rigid: its fingers cannot curl onto the visor as the real ones do.
- The controller inside `alzona_twin.slx` is a copy. It is rebuilt automatically when `stateflow/alzona_controller.slx`, `simscape/alzona_arm_sm.slx`, `simscape/sm_params.m` or its build script is newer.
- The `millis()` skips of the Arduino clock are not modelled in the closed-loop twins.
- The shoulder profile of `check_alzona_sm` swings the fitted arm over the top (no arm end stop is modelled); see section 4.
- **Run the Stateflow comparison and the tests in a fresh MATLAB.** Twice on 28-29 Nov, the Stateflow comparison ran about 20 times slower in a MATLAB session that had already run other twin scripts (`compare_with_replica` took 83 min instead of 4.4; the Stateflow test was stopped after 20 min instead of 1.6). The cause was not found.
