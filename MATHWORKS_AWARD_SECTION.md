*This is the long version. The 2-page version for the project report is [report/MATHWORKS_AWARD_2PAGE.md](report/MATHWORKS_AWARD_2PAGE.md) ([PDF](report/MATHWORKS_AWARD_2PAGE.pdf)).*

# MathWorks Modeling Award: ALZONA's in-tune light

DYCI Primes, WRO 2026 Future Innovators. Brackets name the file in `alzona-matlab/` that holds each number.

## Problem & strategy

ALZONA sings recorded harmony parts with a visitor. Her web page listens and lights green when the visitor is in tune. Until 20 November 2026 that light was one line of JavaScript: green when one screen frame was within 15 cents of the nearest piano note (A440). Below, "today" means that light. A cent is 1/100 of a semitone.

We asked: Is our measuring right? Is the page's pitch detector, `pitch.js`, right? What should the light show?

Strategy: MATLAB is a test bench beside the robot, never inside it. It runs the robot's JavaScript unchanged and models the light in Simulink and Stateflow. A change reaches the robot only if it passes a yes/no rule written before the numbers, and it carries test data made by the model.

## Innovation & modeling

- **Model.** A script builds `tuning_feedback.slx` [build_feedback_model.m]. A MATLAB Function block measures the distance to the nearest note in ALZONA's tuning. A Stateflow chart (Figure 1) has five states: Silent, Listening, InTune, Flat, Sharp. It adds hysteresis: one threshold to turn green (TOL_IN), a wider one to leave (TOL_OUT). A hold sets how many frames a new verdict must last. It steps 60 times a second, like the screen.
- **Simulation.** Input: the frames `pitch.js` produces on the singer's track of four recorded takes. Truth: MATLAB's note analysis.
- **Sweep.** 75 settings: TOL_IN 10-30 cents, gap 0-10 cents, hold 0-250 ms [feedback_sweep.csv]. Scores: flicker (changes per second of singing) and discrimination = in-tune notes shown green + out-of-tune notes flagged − 1. Zero means the light tells the singer nothing.
- **The negative result.** Our choice rule, agreed in advance (best agreement, then least flicker), picked 30/40 cents with a 50 ms hold. It was calm (1.42 changes per second) and green on 95.2 % of in-tune notes, but it flagged only 5.8 % of out-of-tune notes: discrimination 0.01, against today's 0.19 [review/before/feedback/feedback_choice.json]. An always-green light, caught in simulation before any singer saw it. On corrected data the rule's pick (now without a hold) scored 0.12 against today's 0.25 [feedback_choice.json]. No setting with a hold of 50 ms or more reaches today's score (Figure 2) [review/results/feedback_green_flicker.csv]. The notes are short (median 0.17-0.22 s), and 57 of 120 out-of-tune notes were clean wrong notes on another semitone, invisible to a nearest-note light [feedback_note_facts.csv].

## Test & verification with data

- **Synthetic ground truth.** 249 sounds of known pitch: bass to soprano, vibrato, noise, echo [make_test_signals.m]. A Node bridge runs `pitch.js` unchanged [tools/run_pitchjs.mjs]. It shows the right note (within 50 cents) on 99.07 % of sung frames (three very low test sounds scored apart), MATLAB's best `pitch()` method on 94.90 %, though that method errs less when it answers (0.10 % against 0.93 %) [metrics_summary.csv]. Two faults were explained from the detector's own correlation curve (Figure 4): octave errors in echo (0.23 % wrong dry, 11.09 % with a 1-second echo) and low pure tones read as 1200 Hz.
- **Alignment self-tests.** ALZONA pauses when the singer does. Two fake takes paused like her player gave each of their 328 notes the right offset, to the sample [player_hold_selftest.csv]. On real takes the match rose from 0.214 / 0.306 / 0.327 to 0.730 / 0.793 / 0.655, and ALZONA's leak in the singer's track fell from 52-66 % to 0.1-1.1 % [takes_summary.csv].
- **Second implementation.** `feedback_reference.m` writes the rules differently and agrees with the chart on all 107,700 frames; all 11 transitions were taken [model_vs_reference.csv, model_transitions.csv].
- **Back-to-back, Simulink → JavaScript.** The model exports 11,276 frames with its states. A JavaScript version written only from the exported rules matches every frame [js_back_to_back_deploy.txt]. The robot's own module, now live, passes the same file, also at 120 frames a second [alzona-final/dycinovus/src/tuneFeedback.test.mjs].
- **The bug the tests found.** `cents_to_note.m` never counted a part's last note: `interp1` 'previous' returns NaN after the last point. Fixed [regeneration_check.csv].
- **Reviews that changed conclusions.** Two reviewers re-ran the work. ALZONA's tuning was re-measured on her solo part files: Lupang Hinirang +4.75 cents, not the song file's −20.9 [part_tuning.json]. The first test sounds sang different notes at each noise level (0 of 24 paired); now 24 of 24 [pitch_verification/work/original_results/review_checks_original_testset.csv, review_checks.csv]. Flicker had been counted differently for today's light; counted alike, 3 of 75 settings beat today on both scores, all without a hold [feedback_green_flicker.csv].

## Code & model quality

- `buildtool` [buildfile.m]: Code Analyzer on all 67 .m files fails on any message; there are none [code_issues.sarif]. Then 50 unit tests in 14 classes; all pass [test_results.xml].
- Coverage, honestly: 93.3 % of the lines of the 23 files the tests exercise, but 23.7 % of all code. The long study scripts are checked by `run_all` and their self-tests instead [coverage.xml].
- Reproducibility: `run_all` remade the results of its first three stages; 574 of 589 files were identical to the copy before. The 15 others: 11 from the bug fix, 1 time stamp, 3 pictures drawn narrower [regeneration_check.csv].

## Results & what changed on the robot

- **Deploy rule, written first** [deploy_check.m]. The new light: green within 15 cents of ALZONA's nearest note, green until 20 cents off, no hold. It had to be calmer, at least as discriminating overall, and at most 0.10 worse on any take. All held [deploy_decision.json, Figure 3]. Green on/off per second: 15.58 → 14.09. Discrimination against the part's note 0.249 → 0.300; on intonation alone 0.445 → 0.488. One take (18:05) is worse: 0.663 → 0.600 on intonation, inside the limit, and 0.305 → 0.249 against the part's note.
- **A modest trade.** Green on more in-tune notes (54.9 → 72.5 %), fewer out-of-tune notes flagged (70.0 → 57.5 %) [deploy_check.csv]. The setting was found on these takes, so this is a check, not an independent test. A reviewer asked: what if the screen is late? [display_delay_check.csv, Figure 5] One frame (17 ms) erases the discrimination gain on the leak-cancelled frames (today 0.187, new 0.188; today 0.324, new 0.319), so we claim only the calmer light, which holds at every delay. 50 ms late, both lights lose much of their discrimination (intonation-only: 0.445 → 0.161 and 0.488 → 0.142): on notes this short, timing matters more than thresholds.
- **On the robot (20 Nov 2026).** `tuneFeedback.js` and ALZONA's tunings now run in the singing panel, the phones' mirror and the older Lupang panel. Two reviewers checked a staging copy first; their fixes include not judging ALZONA's own starting tone.

## A second model: a digital twin of the greeting and the bow

From 27 November we also modelled ALZONA's right-arm greeting (the "mano") and the head bow that goes with it. By then the team no longer had the robot. So the twin is built and checked only on recorded data:

- the robot's log of 102 manos (24-26 Nov), each matched to its exact firmware text;
- the telemetry of 14 bows (27 Nov) and a phone video of two of them;
- datasheets and the team's 3D-print files.

Unlike the light, nothing from the twin has reached the robot yet. Unless named otherwise, files are in `digital_twin/results/` [digital_twin/README.md].

- **Model.** The firmware is copied line for line into MATLAB, and again, written separately, as a Stateflow chart (19 states, 36 transitions). The motors, arm and head are MATLAB equations, and again a Simscape Multibody 3D model. One Simulink model joins the chart (one `loop()` pass per millisecond) and the 3D plant [digital_twin/simulink/alzona_twin.slx].
- **Controller against the robot.** Fed the robot's recorded sensors, the MATLAB firmware printed exactly what the robot printed in 11 of 14 bows. Two more match once the Arduino clock's skips are modelled, and the remaining one (run 3) matches on 100 of 101 lines [telemetry_replay_summary.csv]. The chart against the MATLAB copy: 30 scenarios, 456,642 passes, 0 mismatches; 34 of the 45 firmware messages occur in them [stateflow_equivalence.csv, stateflow_event_coverage.csv].
- **Plant against the robot.** The log has 1-second times and no power numbers, so the arm was fitted as a set: gravity 26 % of the motor's stall torque, friction 12 % to start moving and 9 % while sliding. The fit had to explain 23 runs. It also explains 21 of the 28 runs that set none of its values [fit_summary.csv, fit_arm_runs.csv]. We report percentages, because kilograms cannot be identified: the printed parts suggest an arm typically 2.5 times heavier than the fit implies (0.95-5.0 times) [fit_cad_crosscheck.csv].
- **Checked against the real robot (30 Nov - 1 Dec).** The twin was built 27-29 Nov while the robot was away. Then a team video of a real mano showed the upper arm at about 92 deg while the robot's own log (1 Dec, read only) says its encoder reached 120.9 deg. The plant now turns firmware degrees into real ones (x 0.76, ESTIMATE), and the elbow bends forward/up 80 deg (from the video). With the unchanged firmware, the clone now rests its hand on the visor like the real robot; with the head bow unplugged, as the team had it on purpose, the joined model prints the same lines as the robot's log [results/video_mano_timeline_compare.csv, digital_twin/README.md].
- **A bug found by modelling.** Line 827 stores about 100000 in a 16-bit integer, so every head-bow run starts at 5 % power instead of the 35 % set. The robot's own telemetry shows the 5 % start [digital_twin/spec/finding_climb_speed_overflow.md, digital_twin/data/telemetry_2026-11-27_snapshot.csv]. The twin predicts that the one-line fix brings the head to TOP 8.9 s sooner and ends the greeting 8.1 s sooner [twin_mano_runs.mat]. Those seconds rest on estimated parts of the plant: on 27 Nov the head stopped after about 95 deg of shaft travel and TOP never closed, while the twin assumes TOP at -350 deg; if that stop is a real end, only the direction (35 % instead of 5 %) holds. The fix is untested on the robot.
- **Tests.** 132 automatic tests; in one run on 1 Dec (1278 s) 131 pass. The one failure is a tripwire on purpose: it flags that the robot's live firmware file changed after the twin was pinned [tests_full_2026-12-01.csv].

## Product feedback to MathWorks

1. Figures came out in the dark theme; our scripts call `theme(fig,"light")` 16 times.
2. Each `matlab -batch` took about 1.5 minutes to start.
3. The first `-batch` hung about 240 s with no message: online licensing needed an interactive sign-in. Say so in the log.
4. R2026b dropped `UserSpecifiedStateTransitionExecutionOrder`, and explicit arrow end points worked only on default transitions.
5. `sfprint` shows a MATLAB Function's signature, not its body (Figure 1, top right).
6. No direct way to call a JavaScript module, so we wrote a Node bridge.
7. From Git Bash, double quotes inside `-batch "..."` vanish; `run_all("takes")` failed.
8. Exported figure width depended on the batch session: 3 pictures came out narrower.

## Figures

- **Figure 1.** `feedback_model/results/tuning_feedback_chart.png`: the Stateflow chart, with the frame counters in the parent state.
- **Figure 2.** `feedback_model/results/feedback_pareto.png`: 75 settings; right panel, the calmest settings fall to zero discrimination or below. Its flicker axis counts every state change, not only green on/off.
- **Figure 3.** `feedback_model/results/deploy_check.png`: the deploy rule, today against 15/20 cents, per take, pooled and in four sensitivity cases.
- **Figure 4.** `pitch_verification/results/fig_pitchjs_failures.png`: why `pitch.js` failed on two test frames, read from its own curve.
- **Figure 5.** `feedback_model/results/display_delay_check.png`: discrimination of today's light and the new one when the screen is 33 ms early to 67 ms late.
