# MathWorks Modeling Award: ALZONA's in-tune light, plus a digital twin

**DYCI Primes, WRO 2026 Future Innovators.** Models: [tuning_feedback.slx](https://github.com/DYCI-PRIMES/ALZONA-MATLAB/blob/main/feedback_model/tuning_feedback.slx) (light), [alzona_twin.slx](https://github.com/DYCI-PRIMES/ALZONA-MATLAB/blob/main/digital_twin/simulink/alzona_twin.slx) (twin). All MATLAB files: [github.com/DYCI-PRIMES/ALZONA-MATLAB](https://github.com/DYCI-PRIMES/ALZONA-MATLAB). Robot code: [github.com/DYCI-PRIMES/ALZONA](https://github.com/DYCI-PRIMES/ALZONA).

## 1. Problem context and strategy

**Main project: the in-tune light.** ALZONA, our humanoid guide to Filipino culture, talks, reads and writes Baybayin, greets visitors with the *mano* and sings with them: she plays recorded harmony parts while her web page listens to the singer's microphone and lights green when the singer is in tune. Its `pitch.js` gives one pitch per screen frame (60 a second). Until 20 Nov 2026 the light was one line of JavaScript: green when a frame is within 15 cents (0.15 semitone) of the nearest piano note. It switched 15.58 times per second of singing, yet was green on only 54.9 % of notes really in tune. **Goal:** a calmer light that still tells good notes from bad, proven before it reaches the robot.

**Second model: the mano greeting.** A shoulder motor with an encoder lifts her right arm, servos turn elbow and wrist, and a second motor bows her head between TOP and BOTTOM limit switches; an Arduino `loop()` runs about every millisecond. **Goal:** the team no longer has the robot, so check its firmware and predict fixes from past records alone.

**Strategy and why MathWorks tools.** MATLAB is a test bench beside the robot, never on it; a change reaches the robot only as JavaScript, after a yes/no rule written before the numbers and an exact back-to-back test. A light with memory (hysteresis, hold, silence) is a state machine: **Stateflow** draws it, **Simulink** steps it at 60 frames per second. **Audio Toolbox** `pitch()` checks `pitch.js`; **Signal Processing Toolbox** `xcorr` aligns takes with the song. In the twin, **Simscape Multibody** gives gravity and inertia from 3D bodies; Simulink joins a 1 ms Stateflow controller to a 0.1 ms plant. Products (R2026b): MATLAB, Simulink, Stateflow, Simscape, Simscape Multibody; Audio, Signal Processing, Statistics and Machine Learning Toolboxes.

## 2. The in-tune light: model and simulation

**Inputs.** On 249 synthetic sounds of known pitch (3 very low ones scored apart), `pitch.js` (run unchanged) gives the right note on 99.07 % of sung frames, MATLAB's best `pitch()` on 94.90 %, which errs less when it answers (0.10 % against 0.93 %). **The model** (Figure 1). A script builds `tuning_feedback.slx`: a MATLAB Function block gives the cents from ALZONA's nearest note, and a Stateflow chart with five states adds hysteresis (green within TOL_IN, until the wider TOL_OUT) and a hold (minimum verdict time). On four real takes (262 notes judged in three) we swept 75 settings of TOL_IN, gap and hold on a plain-MATLAB copy proven equal to the chart. *Discrimination* = in-tune notes green + out-of-tune notes flagged − 1; 0 = useless.

**Iteration 1: a negative result.** Our pick rule, agreed in advance, chose 30/40 cents: green on 97.9 % of in-tune notes but only 14.2 % of out-of-tune ones flagged (discrimination 0.12; old light 0.25). An almost always-green light, caught in simulation. Notes are short (median 0.17-0.22 s), and 57 of 120 out-of-tune notes were clean wrong notes, invisible to a nearest-note light. **Iteration 2.** Counting only green on/off, 3 of 75 settings beat the old light on both scores, all with hysteresis and no hold. We took 15/20 cents.

## 3. The light: test, deployment and results

1. **Chart = specification.** A plain-MATLAB rewrite agrees on all 107,700 frames; all 11 transitions fire.
2. **Deploy rule, written first** (`deploy_check.m`): calmer, at least as discriminating, at most 0.10 worse on any take. All held: green on/off 15.58 → 14.09 per second; discrimination 0.249 → 0.300 against the part's note, 0.445 → 0.488 on intonation only (a clean wrong note counts as in tune). Only take 18:05 fell (0.663 → 0.600 on intonation, inside the 0.10; 0.305 → 0.249 against the note). Trade: more in-tune notes green (54.9 → 72.5 %), fewer out-of-tune flagged (70.0 → 57.5 %).
3. **Simulink → JavaScript.** A port written only from the model's exported rules matched its states on all 11,276 test frames; so does the robot's `tuneFeedback.js`.
4. **Deployed 20 Nov 2026** as JavaScript in three robot pages, after two reviews of a staging copy.

**Limits.** Same takes, so not an independent test. "Calmer" is green only: counting Flat and Sharp too, the display changes 21.8 times a second (old light 15.6). Shown one frame (17 ms) late, the discrimination gain can vanish (old 0.187, new 0.188), so we claim only the calmer green light.

![**Figure 1.** The light's Stateflow chart: Silent, Listening, then InTune, Flat or Sharp.](../feedback_model/results/tuning_feedback_chart.png){width=37%}
![**Figure 2.** Twin against robot, 27 Nov. Dots: robot telemetry every 50 ms. Line: MATLAB firmware copy, fed only the robot's sensor readings. Rings: differences. Bottom: identical lines per run.](../digital_twin/results/telemetry_replay_bow.png){width=40%}
![**Figure 3.** The real ALZONA and her Simscape 3D clone.](figures/alzona_real_and_clone.png){width=19%}

## 4. The digital twin: model and verification

Built **without the robot**, from past test records: a log of 102 manos, each matched to its exact firmware; telemetry of 14 bows (27 Nov); datasheets and 3D-print files. Controller twice: a line-by-line MATLAB copy of the firmware and an independent Stateflow chart (19 states, 36 transitions). Plant twice: MATLAB equations and Simscape Multibody, a 3D clone of her body (Figure 3). `alzona_twin.slx` joins chart and Simscape plant.

- **MATLAB copy = robot** (bow code only). Fed the robot's sensor log, it printed its exact telemetry in 11 of 14 bows, 13 of 14 with clock skips added (Figure 2); other climb code matches only 6.9-24.6 %.
- **Chart = MATLAB copy** (not = robot): 30 scenarios, 456,642 loop passes, 0 mismatches.
- **Simscape ≈ MATLAB plant:** shoulder 0.25 deg, head shaft 0.19 deg, 3.96 deg at worst (arm held by friction). **Joined model ≈ MATLAB twin:** same 18 events in order; smoothed stiction ends it 1.61 s early.
- **Plant ≈ robot.** With 1 s log times and no power data, we fitted percentages of motor torque: arm gravity 22-25 % of stall torque, friction about 12 %. Fitted to 23 runs, it also explains 20 of 28 held-out runs. A CAD check says its kilograms are not reliable (printed parts suggest an arm typically 4.8 times heavier).

**A bug found by modelling.** Firmware line 827 stores about 100000 in a 16-bit integer, so every head bow starts at 5 % power, not 35 %; the robot's telemetry shows a 5 % push from 50 to 300 ms in every run (Figure 2). The twin *predicts* the one-line fix brings the head to TOP 8.9 s sooner, resting on ESTIMATE values (TOP switch position: on 27 Nov the head stopped before TOP; if that is a real end, only the direction holds). The twin is a test bench: **nothing from it was uploaded to the robot**, so the fix is untested.

## 5. Code and model quality

Scripts build both models; every `.m` file has help text; each twin plant number names its source (datasheet, photo, fitted, ESTIMATE); the twin chart has 4 parallel parts (loop pass, arm gesture, bow, mano arm). Code Analyzer: 0 messages in the light project's 67 `.m` files (21 Nov, before the twin). 50 unit tests pass (coverage: 93.3 % of the 23 files tested, 23.7 % of all code) and caught a real bug: `interp1` 'previous' gives NaN after the last point. Re-running stages 1-3 gave 574 of 589 result files identical. The twin passes 124 tests.

## 6. Achievements, lessons, reflections and product feedback

**Achievements.** A model changed the robot: the light went live after a rule fixed in advance, with 0 of 11,276 test frames different between Simulink and JavaScript; without the robot, the twin found a firmware bug the telemetry confirms. **Lessons.** Simulate before shipping; fix the rule before the numbers; build everything twice and say which comparison proves what; on short notes, timing matters more than thresholds; next we will judge against the note the singer should sing. **Reflection.** Stateflow made the light's memory visible and testable, and Simulink's exported test frames became the robot's acceptance test. **For MathWorks:**

1. Figures come out in the dark theme; our scripts call `theme(fig,"light")` 33 times. Offer a print default.
2. `matlab -batch` takes about 1.5 min to start; the first run waited silently for a licence sign-in. Say so.
3. `sfprint` drew our chart's MATLAB function as its signature only (Figure 1, top right); print its code too.
4. Simscape's smoothed stiction let a held shaft creep 1.8 deg in 3 s; add an exact stick-slip option.
5. A direct way to call JavaScript from MATLAB would have spared us a Node bridge.
