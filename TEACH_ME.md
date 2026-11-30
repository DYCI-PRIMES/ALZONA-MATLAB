# TEACH_ME: ALZONA x MATLAB, step by step

This guide is for the team's student programmer. You know how to code. You may be new to MATLAB, Simulink and sound. When you finish it, you should be able to run everything yourself and explain it to the judges in your own words.

Written on 20 Nov 2026. The final is in Puerto Rico on 8-10 Dec 2026.

Two rules for the whole guide:

- Every number comes from a file in this folder. The file is named next to it. If you quote a number to a judge, you should be able to open that file and show it. A few exceptions are marked where they appear: the agents' run reports (`wf_final.json`, the run logs `session1.log` / `session2.log` / `delay_build.log`) and the staging review of the robot page. Those files sit in a temporary folder outside this project, so do not rely on them being there later.
- Some early numbers were later corrected by a reviewer. This guide uses only the corrected numbers, as they are in the result files today.

How to use it: read section 1. Then sit at the laptop and do section 3, reading the matching part of section 4 as you go.

**Contents**

1. The story in 6 sentences
2. Map of the folder
3. Hands-on, in order
4. The four parts, explained like lessons
5. The numbers to remember
6. 20 practice questions with model answers
7. Glossary
8. If something breaks
9. What to do next with MATLAB, ranked
10. The digital twin (added 28 Nov 2026)

---

## 1. The story in 6 sentences

1. ALZONA plays recorded soprano, alto, tenor and bass parts while a person sings with her, and her web page coloured the singer's note green when it was "in tune": within 15 cents of the nearest piano note tuned to A440, judged afresh on every screen frame, about 60 times a second (until 20 Nov 2026; the old `Leader.jsx`, line 851, is kept in `Desktop/tune-light-backup`).
2. We used MATLAB on a laptop beside the robot, never inside it, to test that green light on four recorded takes and on 249 computer-made sounds whose pitch we knew exactly (`pitch_verification/test_signals/clips.csv`).
3. MATLAB showed that the page's pitch detector, `pitch.js`, is accurate (the right note on 99.07% of sung frames, `pitch_verification/results/metrics_summary.csv`), but that the green light went on or off 15.58 times per second of singing and was green on only 54.9% of the notes that really were in tune (`feedback_model/results/deploy_check.csv`).
4. On the way, MATLAB found traps in our own measuring and we fixed them first: ALZONA's voice leaking into the singer's microphone (52-66% of that channel, `results/takes_summary.csv`), the song shifting after each pause, and Lupang Hinirang's song tuning of -20.9 cents, which is wrong for her recordings: her four Lupang parts measure -1.97 to +9.10 cents, +4.75 all together (`results/part_tuning.json`).
5. We modelled the light as a Stateflow state machine in Simulink, simulated 75 settings on the real takes, learned that "calm" settings with a hold become an almost always-green light, and then checked one candidate (green within 15 cents of ALZONA's own tuning, stays green until 20 cents off, no hold) with a yes/no rule written before any number was computed: it passed, a little calmer (14.09 against 15.58 changes per second) and a little better at telling good notes from bad (0.300 against 0.249) (`feedback_model/results/deploy_decision.json`).
6. That one rule is now written once in JavaScript on the robot page (since 20 Nov 2026), where it gives exactly the Simulink model's answer on all 11,276 test frames (`feedback_model/results/js_back_to_back_deploy.txt`); it went on after two reviews of a staging copy.

Say it honestly: the gain is real but modest, and it was checked on the same four takes that suggested it. The "better at telling notes apart" part is also fragile: shown one frame earlier or later, it can disappear (`feedback_model/results/display_delay_check.csv`). Section 4.3 explains both.

---

## 2. Map of the folder

The project is `C:/Users/Robotics/Documents/alzona-matlab`. It reads (never writes) the robot project next to it, `C:/Users/Robotics/Documents/alzona-final`: the recorded takes, the songs and the browser's own `pitch.js`.

### Top level

| File | One line |
|---|---|
| `README.md` | The full reference: every file, how to run, key results, limits |
| `TEACH_ME.md` | This guide |
| `run_all.m` | Makes every result again in four stages (takes, pitch, feedback, deploy) and times each step |
| `buildfile.m` | The plan for `buildtool`: "check" the code, then "test" it |
| `singing_check.m` | Checks one take: where the song is, ALZONA's tuning, which part the singer sang, how close each note was |
| `analyze_all_takes.m` | Runs `singing_check` on all four takes and writes `results/takes_summary.csv` and `.png` |
| `digital_twin/` | The digital twin of ALZONA's arm greeting and head bow (added 27-28 Nov). Section 10 and `digital_twin/README.md` |

### `takecheck/`: building blocks of the take analysis

| File | One line |
|---|---|
| `align_take.m` | Finds where the song sits in a take, to the sample, even after ALZONA paused and resumed |
| `load_parts.m` | Reads a song's part files the way the browser plays them, and measures ALZONA's pitch on every note |
| `track_pitch.m` | One pitch every 10 ms with MATLAB's `pitch()`, refined to a fraction of a cent, plus which frames are clearly sung |
| `cancel_leak.m` | Removes ALZONA's voice from the singer's microphone channel |
| `cents_to_note.m`, `note_cents.m`, `sung_note.m` | The cents maths: how far a pitch is from a note |
| `offset_at.m` | The take's time offset at a point in the song (it jumps after each pause) |
| `measure_part_tuning.m` | ALZONA's tuning per part for every song -> `results/part_tuning.json` |
| `reference_tone_check.m` | Is the starting tone the page plays in tune with ALZONA? -> `results/reference_tone.csv` |
| `pitch_resolution_check.m`, `alignment_selftest.m`, `player_hold_selftest.m`, `leak_selftest.m` | Self-tests on fake data with known answers; they stop `run_all` with an error if they fail |

### `pitch_verification/`: is the browser's pitch detector right?

| File | One line |
|---|---|
| `make_test_signals.m` | Makes the 249 test sounds with a known pitch for every sample -> `test_signals/` |
| `verify_pitch_detector.m` | Scores `pitch.js` and five MATLAB `pitch()` methods on them, frame by frame |
| `explain_pitchjs_failures.m` | Shows why `pitch.js` went wrong on real failing frames |
| `clarity_roc.m` | Tests `pitch.js`'s clarity cut-off of 0.5 against other values |
| `compare_real_takes.m` | `pitch.js` against MATLAB on the real takes |
| `review_checks.m` | The reviewer's independent checks of all of the above |
| `live_config.m`, `pitchjs_track.m`, `matlab_pitch_track.m`, `pitch_metrics.m` | Live page settings, running both detectors on the same frames, the scores |
| `run_all.m` | This folder's own steps (a different file from the top `run_all.m`) |
| `tools/run_pitchjs_many.mjs` | Runs several copies of `pitch.js` at once in Node |
| `test_signals/` | The test sounds (`.wav`) and `clips.csv`, what each one contains |
| `results/` | Scores, mistakes, clarity sweep, real-take comparison, `fig_*.png` |
| `work/` | Cached `pitch.js` answers; `work/original_results/` keeps the results from before the review |

### `feedback_model/`: the singer's "in tune" display

| File | One line |
|---|---|
| `build_feedback_model.m` | Builds `tuning_feedback.slx` from scratch. This script is the model's source |
| `tuning_feedback.slx` | The Simulink model with the Stateflow chart inside (made by the script above) |
| `feedback_reference.m` | The same display rules in plain MATLAB, written a different way: the specification |
| `feedback_params.m` | The display's settings, with times turned into frames (60 per second) |
| `run_feedback_model.m` | Runs the Simulink model on any input |
| `check_model_vs_reference.m` | Proves the model and `feedback_reference.m` agree on every frame |
| `stress_input.m` | Made-up singing that drives the display through every rule |
| `live_rule.m` | What "today's page" showed until 20 Nov 2026, copied from the page's old code |
| `load_takes.m`, `singer_frames.m`, `take_truth.m` | The takes as `pitch.js` frames, and the truth for every note |
| `feedback_metrics.m`, `pool_metrics.m` | The scores: flicker, agreement, discrimination |
| `simulate_feedback.m` | Today's page and 75 settings of the model on the real takes |
| `try_alternatives.m` | Three other fixes that were tried (smoothing, counting down, stricter clarity) |
| `export_feedback_vectors.m` | Writes test data ("vectors") for a JavaScript version of the display |
| `feedback_vectors.json` | Vectors for the setting the first rule chose (30/40 cents) |
| `deploy_check.m` | The yes/no rule, fixed before the numbers, for putting 15/20 cents on the robot page |
| `export_deploy_vectors.m` | If the answer was yes: writes `feedback_vectors_deploy.json` from Simulink and runs the JavaScript test |
| `display_delay_check.m` | The deploy check again with the screen a few frames early or late (added after the review) |
| `feedback_vectors_deploy.json` | The test data the robot page's display must pass, frame for frame |
| `js/tuning_feedback.mjs` | A JavaScript version written only from the rules |
| `js/check_vectors.mjs` | The back-to-back test: runs any JavaScript version over a vectors file |
| `results/` | Sweep, comparison, model checks, deploy check, pictures of the model and chart |
| `work/` | Cached `pitch.js` runs on the takes (with and without the noise gate) |
| `slprj/`, `tuning_feedback.slxc` | Simulink's caches; safe to delete, made again |

### `review/`: the reviewer's extra checks

| File | One line |
|---|---|
| `leak_gain_check.m` | How loud the leak really was |
| `review_feedback_checks.m` | Flicker counted like for like, the second truth, the random threshold test |
| `compare_before_after.mjs`, `same_note_check.mjs`, `hold_gap_notes.mjs` | Small Node checks of the take analysis |
| `before/` | Results from before the review, for comparison |
| `results/` | The reviewer's tables (`feedback_green_flicker.csv`, `feedback_intonation_truth.csv`, ...) |

### `tools/`, `tests/`, `results/`, `.buildtool/`

| Path | One line |
|---|---|
| `tools/run_pitchjs.mjs` | Runs the robot's own `pitch.js` over a recording, exactly as the page does (`--no-gate` = like `Leader.jsx`) |
| `tools/compare_results.m` | Compares two copies of the results, file by file |
| `tools/export_tuning_json.mjs` | Writes the small tuning table the robot page reads (`songs/alzonaTuning.json`) from `results/part_tuning.json`: `node tools/export_tuning_json.mjs <part_tuning.json> <out.json>` |
| `tests/` | 14 unit-test classes (`*Test.m`) plus helpers `AlzonaTestCase.m`, `synthetic_song.m`, `display_cases.m` |
| `results/` | Take analysis: `takes_summary.csv/.png`, per take `<take>_check.json` and 3 pictures, self-test CSVs, `part_tuning.json`, `reference_tone.csv` (`takes_summary_v1.csv` is the old, wrong version) |
| `results/quality/` | `code_issues.sarif`, `test_results.xml`, `coverage/index.html`, `coverage.xml`, `run_all_timing.csv`, `regeneration_check.csv` |
| `.buildtool/` | Where `buildtool` remembers what is up to date; safe to delete |

---

## 3. Hands-on, in order

Before you start:

- The robot's backend and its web dev server run on this same laptop. MATLAB will be slower while they run. Never run long MATLAB jobs during a demo.
- Run only **one MATLAB at a time**. Two sessions fight over the processor and over the same files.
- Nothing here writes to `alzona-final`. You can run everything safely.
- Times below are from the team laptop (`results/quality/run_all_timing.csv`, and the run logs of 20 Nov). Add 1-2 minutes each time MATLAB starts (`README.md`).

### 3.1 Open MATLAB (1-2 min)

Start menu > MATLAB R2026b. Or from Git Bash:

```
"/c/Program Files/MATLAB/R2026b/bin/matlab.exe"
```

The first time on a laptop, MATLAB may ask you to sign in to your licence. Do it in this window. The command-line mode used later (`-batch`) cannot ask you, and just waits.

### 3.2 Go to the project folder (seconds)

Type in the Command Window:

```matlab
cd('C:/Users/Robotics/Documents/alzona-matlab')
pwd                 % prints the folder you are in
help singing_check  % every .m file starts with a comment that explains it
```

The "Current Folder" panel on the left now shows the project.

### 3.3 Check and test the code: `buildtool` (about 4 min)

```matlab
buildtool           % "check", then "test"
```

What the two words mean:

- **check**: MATLAB's Code Analyzer reads every `.m` file (67 of them) without running it, and lists possible mistakes: unused variables, code that is slow, and so on. Our build fails on **any** message. Today there are 0 (`results/quality/code_issues.sarif`).
- **test**: runs the unit tests in `tests/`. A unit test feeds one function an input whose right answer we know (a hand-worked number, or a fake take with a known delay) and fails if the answer is wrong. Today: 50 tests in 14 classes, 50 pass (`results/quality/test_results.xml`). It also measures **coverage**: which lines of code the tests ran.

On 20 Nov the whole build took 248.13 s, of which 176.7 s were tests (`test_results.xml`; the display-delay run's log `delay_build.log`, outside this folder). At the end you should see:

```
Build Successful:
    2 Tasks: 0 Failed, 0 Skipped
```

A long yellow warning about a "decision node" in `pitchjs_track.m` may appear. It comes from the coverage tool, not from a test. The build still passes.

To look at coverage in a browser:

```matlab
winopen(fullfile(pwd, 'results', 'quality', 'coverage', 'index.html'))
```

`buildtool check` runs only the check. `runtests('tests')` runs only the tests, without coverage.

### 3.4 Stage 1, the take analysis: `run_all('takes')` (about 7.6 min)

```matlab
run_all('takes')
```

It runs four self-tests, the reviewer's leak check, then `analyze_all_takes` (318 s of the 458 s), then three small Node checks (`run_all_timing.csv`). Each step prints `===== takes, step k of 9: ... =====`. At the end it prints a table of step times.

Look at the result:

```matlab
T = readtable('results/takes_summary.csv');
T(:, {'take', 'alignment_before', 'alignment', 'leak_share_before', ...
      'leak_share_after', 'alzona_tuning_cents', 'singer_sang', 'within_15_nearest_a440'})
```

Lesson 4.1 explains every column you just printed.

### 3.5 Stage 2, the pitch detector: `run_all('pitch')` (about 18 min)

```matlab
run_all('pitch')
```

Most of the 1076 s is `verify_pitch_detector` (839 s), because it runs the robot's `pitch.js` in Node on every test sound (`run_all_timing.csv`). Look at the headline:

```matlab
M = readtable('pitch_verification/results/metrics_summary.csv');
M(strcmp(M.factor, 'overall'), {'detector', 'correct_pct', 'gross_pct', 'fine_median_c'})
```

Lesson 4.2 explains it.

### 3.6 Stage 3, the display model: `run_all('feedback')` (about 3.4 min)

Close the Simulink model first if it is open (`close_system('tuning_feedback', 0)`), because this stage rebuilds it.

```matlab
run_all('feedback')
```

It builds `tuning_feedback.slx` (72 s), simulates today's page and 75 settings (87 s), proves the model equals the plain-MATLAB rules (12 s), writes the vectors, tries three alternatives, runs the JavaScript test, and runs the reviewer's checks (`run_all_timing.csv`). Look at the settings that beat today's page:

```matlab
G = readtable('review/results/feedback_green_flicker.csv');
G(G.calmer_and_as_discriminating == 1, :)
```

You should see three rows: 15/20, 10/20 and 15/25 cents, all with no hold.

### 3.7 Stage 4, the deploy checks (optional): `run_all('deploy')` (about 6 min now)

```matlab
run_all('deploy')
D = jsondecode(fileread('feedback_model/results/deploy_decision.json'));
D.deploy                    % 1 = yes
struct2table(D.criteria)    % the three criteria and their numbers
```

Be aware: this stage has not yet been run from start to end by `run_all`. Each of its five steps was run on its own and worked (deploy_check 403.5 s the first time and 58.9 s after; measure_part_tuning 86.7 s; reference_tone_check 27.5 s when given measure_part_tuning's answer; export_deploy_vectors 49.8 s; display_delay_check 58.5 s; logs `session1.log`, `session2.log` and `delay_build.log`, outside this folder). The slow first run (it makes `pitch.js` runs without a gate) is already done and cached in `feedback_model/work/`. Inside `run_all`, `reference_tone_check` gets no answer handed to it and measures the songs again, about 115 s (`run_all.m` header), so expect about 6 min in all. Running it once end to end is on the to-do list (section 9).

**From Git Bash instead of the desktop.** The same commands work with `-batch`. Git Bash removes double quotes inside the command, so write MATLAB text in single quotes:

```
"/c/Program Files/MATLAB/R2026b/bin/matlab.exe" -batch "cd('C:/Users/Robotics/Documents/alzona-matlab'); buildtool"
"/c/Program Files/MATLAB/R2026b/bin/matlab.exe" -batch "cd('C:/Users/Robotics/Documents/alzona-matlab'); run_all('takes')"
```

`run_all` with no argument runs every stage, about 29 min for the first three (`run_all.m` header) plus the deploy stage.

### 3.8 Open the model in Simulink

```matlab
cd('C:/Users/Robotics/Documents/alzona-matlab/feedback_model')
open_system('tuning_feedback')
```

A Simulink window opens. Read it left to right:

- Two inputs: `hz` (the singer's pitch in this frame, -1 = no pitch) and `ref_cents` (ALZONA's tuning in cents from A440).
- **Deviation**: a MATLAB Function block. Double-click it to see its 11 lines of code. It turns the pitch into `dev`, cents from the nearest note of ALZONA's tuning.
- **Feedback**: the Stateflow chart.
- Three outputs: `state` (0 Silent, 1 Listening, 2 InTune, 3 Flat, 4 Sharp), `dev`, and `hz_seen` (used only by the checks).
- One step of the model is one frame, 1/60 s (the note at the bottom says so).

Important: this file is made by `build_feedback_model.m`. Do not save changes to it. If you save by mistake, run `build_feedback_model` to make it fresh.

### 3.9 Open the Stateflow chart

Double-click the **Feedback** block. The chart opens (the same picture is saved as `feedback_model/results/tuning_feedback_chart.png`). You see:

- A big state **Display**. Its `du:` text ("during") runs every frame, before any arrow is tested. It updates the counters: for how many voiced frames in a row each condition has held.
- Inside it, **Silent** (top right) and a big state **Voice**.
- Inside Voice: **Listening** (top), and **Flat**, **InTune**, **Sharp** in a row.
- Arrows with conditions in square brackets, for example `[voiced && nIn > HOLD_FRAMES]`. The small numbers on arrows are the order in which they are tested.
- Top right: a small MATLAB function `held(count, yes)`: one more frame if the condition holds, else back to 0.

### 3.10 Run it and watch the states

The model needs input. Make the made-up "stress" singing and hand it to the model:

```matlab
[hz, ref] = stress_input;                 % 3807 frames of made-up singing
t = (0:numel(hz)-1)' / 60;                % frame k is at (k-1)/60 s
ds = Simulink.SimulationData.Dataset;
ds = ds.addElement(timeseries(hz(:), t), 'hz');
ds = ds.addElement(timeseries(ref(:), t), 'ref_cents');
set_param('tuning_feedback', 'LoadExternalInput', 'on', 'ExternalInput', 'ds', ...
    'StopTime', sprintf('%.17g', t(end)))
ws = get_param('tuning_feedback', 'ModelWorkspace');
assignin(ws, 'TOL_IN', 15);  assignin(ws, 'TOL_OUT', 20);        % the deployed setting
assignin(ws, 'HOLD_FRAMES', 0);  assignin(ws, 'SILENCE_FRAMES', 18);
```

(The model is built with today's numbers, 15/15 cents. The last two lines switch it to the deployed 15/20 cents for this session only.)

Now slow it down so you can see it. The input is 3807 frames, about 63 seconds (`js_back_to_back_deploy.txt`); without slowing, it finishes in a blink.

- In the chart window, open the **DEBUG** tab and set the animation speed to **Slow**.
- Or in the model window, click the small arrow under **Run** (SIMULATION tab) > **Simulation Pacing**, tick it, and set it below 1 (0.25 means four times slower than real time).
- Or by command: `set_param('tuning_feedback', 'EnablePacing', 'on', 'PacingRate', 0.25)`. If this line gives an error on your version, use the menu.

Then click **Run** (SIMULATION tab). In the chart, the active state is outlined in blue as the frames go by. Watch: Silent -> Listening -> InTune when singing starts; InTune <-> Flat/Sharp; back to Silent after 18 frames without a pitch.

To go one frame at a time, use **Step Forward** next to Run. Each click is 1/60 s.

After the run, a variable `out` appears in the workspace. Plot the states:

```matlab
st = out.yout.get('state').Values;
fig = figure; theme(fig, 'light');
stairs(st.Time, squeeze(st.Data)); yticks(0:4);
yticklabels({'Silent', 'Listening', 'InTune', 'Flat', 'Sharp'}); xlabel('time (s)');
```

Try it yourself: set `HOLD_FRAMES` to 6 (100 ms) with `assignin`, run again, and see how the state changes much less often.

When done, close **without saving**:

```matlab
close_system('tuning_feedback', 0)
```

### 3.11 Prove the chart equals the plain-MATLAB rules (under a minute)

This is what `check_model_vs_reference.m` does on 107,700 frames. Do it once by hand on the stress input:

```matlab
P = feedback_params(15, 20, 0, 300);                    % TOL_IN, TOL_OUT, hold ms, silence ms
R = run_feedback_model(struct('hz', hz, 'ref', ref, 'P', P));   % Simulink
s = feedback_reference(hz, ref, P);                    % plain MATLAB
isequal(R.state(:), s(:))                              % 1 = equal on every frame
```

### 3.12 Open a figure and read it

Our figures are saved as PNG pictures. Open one with Windows' picture viewer:

```matlab
cd('C:/Users/Robotics/Documents/alzona-matlab')
winopen('feedback_model/results/deploy_check.png')
```

How to read `deploy_check.png`:

- The text at the top has six lines: C1, C2 under each of the two truths, and C3 for each of the three judged takes, each with "today" and "candidate" numbers and ending in "yes".
- Orange bars are today's page. Blue bars are the candidate (15/20 cents, no hold).
- Top left: green on/off changes per second, for the three judged takes and pooled. Lower is calmer. Blue is lower on every take.
- Top middle and top right: discrimination under the two truths (lesson 4.3). Higher is better. On 18:05 blue is lower; the short black lines on the right panel are the lowest value the rule allowed (today minus 0.10). Blue stays above them.
- Bottom row: the same three scores, pooled, for the main case and the four "what if" cases (leak in, live panel, no gate, mean reference). The answer does not change.

Two more worth reading:

- `pitch_verification/results/fig_pitchjs_failures.png`: the NSDF curve on two frames where `pitch.js` was wrong. The red circle is the peak it chose; the green line is the true period (lesson 4.2).
- `feedback_model/results/feedback_timeline.png`: 12 seconds (60-72 s) of the 18:05 take. Top: each frame's pitch (dots) against the in-tune band. Below: the true verdict per note, today's page (green/amber stripes, flickering) and the model. Note: this picture shows the model at 30/40 cents (the first rule's pick), not the deployed 15/20.

Now make a live figure yourself, from the deploy test data. You can zoom and pan it:

```matlab
J = jsondecode(fileread('feedback_model/feedback_vectors_deploy.json'));
v = J.vectors(1);                          % the whole 18:05 take
t = (0:v.frames-1)' / 60;
fig = figure; theme(fig, 'light');
tiledlayout(fig, 2, 1);
nexttile; on = v.hz > 0;
plot(t(on), v.dev(on), '.'); yline([-15 15], '--'); yline([-20 20], ':');
ylabel('cents from her nearest note'); title(v.name);
nexttile; stairs(t, v.state); yticks(0:4);
yticklabels({'Silent', 'Listening', 'InTune', 'Flat', 'Sharp'}); xlabel('time (s)');
linkaxes(findall(fig, 'Type', 'axes'), 'x'); xlim([60 72]);
```

`theme(fig, 'light')` matters: without it, our figures came out in MATLAB R2026b's dark theme, and saved pictures look wrong in a report.

### 3.13 The JavaScript back-to-back test with Node (under a second)

From Git Bash:

```
cd /c/Users/Robotics/Documents/alzona-matlab
node --version
node feedback_model/js/check_vectors.mjs
node feedback_model/js/check_vectors.mjs feedback_model/feedback_vectors_deploy.json
```

The last command should print (`feedback_model/results/js_back_to_back_deploy.txt`):

```
PASS  18:05 Isang Mundo, whole take: 4469 frames, 0 states differ; dev differs by at most 4.99e-7 cents
PASS  18:10 Lupang Hinirang, frames 187-3186: 3000 frames, 0 states differ; dev differs by at most 5.00e-7 cents
PASS  stress: made-up singing that takes every transition: 3807 frames, 0 states differ; dev differs by at most 5.00e-7 cents
back-to-back test passed: every frame matches the model
```

From inside MATLAB the same works with `system('node feedback_model/js/check_vectors.mjs feedback_model/feedback_vectors_deploy.json')`.

**Exercise: break it on purpose.** Copy the JavaScript to your home folder, so the project file stays untouched:

```
cp feedback_model/js/tuning_feedback.mjs ~/broken.mjs
```

Open `~/broken.mjs` and change `const tol = shown === IN_TUNE ? TOL_OUT : TOL_IN` to `const tol = TOL_IN` (this removes the hysteresis). Run:

```
node feedback_model/js/check_vectors.mjs feedback_model/feedback_vectors_deploy.json ~/broken.mjs
```

You will see FAIL and the first frame that differs (when we tried it: 222, 80 and 143 states differ, first at frames 30, 56 and 76). That is exactly how the test protects the robot. Delete `~/broken.mjs` afterwards.

---

## 4. The four parts, explained like lessons

### 4.1 Lesson 1: the take analysis

**Goal.** Before we judge a light that says "in tune", we need our own ruler: for each note the singer sang, how far off was it really? That is what `singing_check.m` measures, take by take.

**Pitch and hertz.** A sung note is a vibration. Its pitch is how many times per second it repeats, in hertz (Hz).

**A440 and semitones.** Musicians agree that the A above middle C is 440 Hz. That is "A440", or concert pitch. A piano's other notes are spaced by **semitones**: each one is the previous times 2^(1/12). Twelve semitones make an **octave**, which doubles the frequency.

**Cents.** A **cent** is 1/100 of a semitone, so an octave has 1200 cents. The distance between two pitches f and g is 1200 x log2(f/g) cents. Differences of a few cents are hard for most listeners to hear (general music knowledge, not something we measured); a quarter-tone is 50 cents. Example from our data: Lupang Hinirang's starting tone is 385.4 Hz, which is 29.4 cents below G4 at A440 (`results/reference_tone.csv`). The page calls a note "in tune" when it is within 15 cents of the nearest A440 note.

**The stereo take.** Each recording (in `alzona-final/recordings/analysis/`) is a stereo WAV file with two channels (`singing_check.m` header):

- **Left (L)**: the singer's microphone. The backend has already tried to take ALZONA's voice out of it.
- **Right (R)**: ALZONA's harmony exactly as it went to the speaker.

There are four takes: 16:00 (18 Nov) and 18:05, 18:08, 18:10 (19 Nov). Three are "Isang Mundo, Isang Awit"; 18:10 is "Lupang Hinirang" (`results/takes_summary.csv`).

**Step 1: where is the song in the take? (alignment)** We know the notes of the song from `contours.json`. We must find at what time each note happens in the recording.

- **Cross-correlation** is the tool. Slide one signal past the other. At each shift, multiply them sample by sample and add up. Where they line up, the sum is largest. That shift is the delay.
- The right channel IS ALZONA's part files, sample for sample. So we line up the right channel with the parts she played.
- **Holds.** When the singer pauses, the robot's player holds the music and then resumes (`align_take.m` header). So after every hold, the song sits later in the take. One delay cannot fit the whole take.
- `align_take.m` does it in four steps: (1) coarse: compare "loudness rises" (the envelope) in 6-second windows; (2) path: find the chain of delays that fits best, where the delay may only stay or jump later, using dynamic programming (the Viterbi method); (3) fine: cross-correlate the waveforms of each stretch to the exact sample; (4) place each hold in 20 ms steps.
- Results: the match score went from 0.214 / 0.306 / 0.327 to 0.730 / 0.793 / 0.655 for 18:05 / 18:08 / 18:10 (16:00 had no hold and stayed at 0.886) (`results/takes_summary.csv`). In 18:05 the one hold moved the song 249 ms later (from -0.1154 s to +0.1339 s; `results/2026-11-19_18-05-36_Isang-Mundo-Isang-Awit_alto_check.json`, segments). The waveforms then match with a correlation of 0.994 to 1.000 (the segments of all four `_check.json` files).
- Proof on fake data: a fake take with a 0.137 s delay and a hold is recovered with 0 ms error; the old one-delay method was 353 ms wrong (`results/alignment_selftest.csv`). Fake takes made exactly like the robot's player give all 328 notes the right offset (`results/player_hold_selftest.csv`). The found delay also matches what the player's own timing predicts, within 11.6-12.8 ms (`review/results/offset_vs_player.csv`).
- Picture: `results/<take>_align.png`. Top: the delay found in each window, and the segments. Bottom: ALZONA's own pitch lands on her notes best at a shift of 0 ms (+10 ms in 18:08), which confirms the alignment.

**Two small timing fixes.** `contours.json` marks each note 12 ms (Isang Mundo) or 26 ms (Lupang) before it is heard; the code now moves every note window by that lag (`results/part_tuning.json`, `song_lag_ms`). And MATLAB reads Lupang's `alto.mp3` one MP3 frame later than the browser does, so `load_parts` cuts that one frame (`part_tuning.json`, `cut_frames` 1).

**Step 2: ALZONA's own tuning.** "In tune" for a duet means in tune with ALZONA, not with a piano. So we measure ALZONA's tuning: the median, over all her notes, of how many cents each note sits from A440.

- It is measured on her **part files**, each part alone. In a mix of parts, the pitch tracker is pulled by the other voices: the same notes read 0.97 cents apart with one part, 5.93 with two and 21.01 with four (`review/results/same_note_check.csv`).
- Her tuning: Isang Mundo soprano -1.83, alto +1.58 cents (both together -0.90); Lupang Hinirang soprano -1.97, alto +2.85, tenor +5.74, bass +9.10 (all four +4.75) (`results/part_tuning.json`).
- Lupang's `manifest.json` says -20.9 cents. That figure only describes the parts' first notes. It is 25.7 cents below her four-part tuning (`results/reference_tone.csv`).
- A surprise: even ALZONA's own recorded notes are within 15 cents of her own tuning only 48-54% of the time (`results/<take>_check.json`, `alzona.within_15_of_tuning`: 54.3% Isang Mundo both parts, 53.2% alto, 48.2% Lupang). A 15-cent window is strict.

**Step 3: take ALZONA's leak out of the singer's channel.** ALZONA's speaker is heard by the singer's microphone. That copy of her voice is the **leak**.

- The backend removes it with one volume number. A room does more than change the volume: it delays the sound and changes its colour (echo, walls). So one number cannot cancel it.
- After the backend, 52-66% of the left channel was still ALZONA (`results/takes_summary.csv`, `leak_share_before`). In the 16:00 take the backend's line-up was 19 ms off and it removed nothing at all (`review/results/leak_gain_check.csv`).
- `cancel_leak.m` estimates the room's **filter** from speaker to microphone over the whole take (MATLAB's `tfestimate`: how the right channel turns into the left, at every frequency), passes the right channel through it, and subtracts. Left: 0.13-1.1% (`leak_share_after`).
- Proof on fake data: a fake singer exactly doubling ALZONA. With the leak left in, her notes read 18.5 cents wrong (median); after `cancel_leak`, 0.96 cents. Singing a different part (harmony): 221.3 cents wrong before, 0.87 after (`results/leak_selftest.csv`).
- Why it matters: the old results said the singer matched ALZONA within 2.5 cents. That was mostly the leak matching itself.

**Step 4: track the singer's pitch.** `track_pitch.m` uses MATLAB's `pitch()` (the NCF method, 40 ms windows, one every 10 ms). `pitch()` alone answers in steps of a whole sample per period: 9 cents at middle C, 19 cents at C5 (`track_pitch.m` header). So each frame is refined with a parabola through the peak, like `pitch.js` does. On 60 known notes (53 measured; the 7 lowest, below about 103 Hz, never pass the "clearly sung" test) the error fell from a median of 3.04 cents (worst 16.43) to 0.009 (worst 0.10) (`results/pitch_resolution.csv`). Only "clearly sung" frames count: strongly harmonic and loud.

**Step 5: judge each note.** For every note of each part: the singer's median pitch over the middle 20-85% of the note, in cents from that note. Octaves are folded away (a man singing an octave below counts). The part with the smallest spread is the part they sang.

**What the takes say** (`results/takes_summary.csv`):

| Take | Part sung | Notes green by the page's rule (nearest A440 note, 15 c) | Within 15 / 25 / 50 c of ALZONA |
|---|---|---|---|
| 16:00 Isang Mundo | no verdict: too little clear singing once the leak is removed | - | - |
| 18:05 Isang Mundo | alto, clearly | 47.6% | 40.0 / 61.0 / 79.0% |
| 18:08 Isang Mundo | alto, but soprano almost as close (29.7 vs 32.4 c): undecided | 42.9% | 30.5 / 49.5 / 59.0% |
| 18:10 Lupang Hinirang | soprano, loosely (81.8 c spread) | 32.6% | 15.8 / 27.4 / 42.1% |

**Limits to say out loud.** Four takes from two days (18-19 Nov), three with a verdict, all from one session. 18:08's part is undecided; 18:10 is a weak measurement.

### 4.2 Lesson 2: the pitch-detector test bench

**Goal.** The page's in-tune light is only as good as its pitch detector, `pitch.js`. Is it right? We cannot ask a real singer for the true pitch. So we made voices ourselves.

**Synthetic voices with a known pitch.** `make_test_signals.m` builds 249 sounds at 48,000 samples per second (`test_signals/clips.csv`; `make_test_signals.m` header):

- Four voice ranges: bass 82-330 Hz, tenor 130-440, alto 175-700, soprano 260-1050.
- Six sounds: a pure sine; the vowels /a/ /i/ /u/, made from glottal pulses (the buzz of the vocal folds) through formant filters (the mouth's resonances); /a/ with vibrato (5.5 Hz, plus or minus 40 cents); /a/ gliding.
- Noise at different **SNR** (signal-to-noise ratio, in decibels): clean, then 30, 20 and 10 dB. 10 dB means the voice has 10 times the power of the noise. **White noise** is a hiss, equal at all frequencies. **Pink noise** is a rumble, stronger at low frequencies, like a hall.
- Loudness from -40 to -6 **dBFS** (decibels below the loudest possible sample).
- Room echo with **RT60** 0.4 s and 1.0 s (the time for an echo to die away by 60 dB).
- Silence and noise-only bursts, to test false alarms. And a "low edge" set from 65 to 100 Hz, scored on its own.

Because we built every sound, we know its true pitch at every sample.

**Frames.** `pitch.js` is run unchanged in Node (`tools/run_pitchjs.mjs`), exactly as the page runs it: a 2048-sample window, a new frame every sampleRate/60 samples (800 at 48 kHz). MATLAB's `pitch()` gets the very same frames.

**Scores** (per frame):

- **Correct**: the shown pitch is within 50 cents of the truth (the right note).
- **Gross error**: more than 50 cents off. An **octave error** is a gross error of about 1200 cents (double or half the pitch).
- **Fine error**: on correct frames, how many cents off.
- **Recall**: share of sung frames that got a pitch at all.
- **False alarm**: share of unsung frames (silence, noise) that got a pitch anyway.

**A design bug the reviewer found.** At first each sound had its own random seed, so the clean and the noisy versions of "alto /a/" sang different notes. Any difference between them mixed the effect of noise with the choice of notes. Now the notes depend only on voice range and sound; noise has its own seed. Before: 0 of 24 core sounds paired (`pitch_verification/work/original_results/review_checks_original_testset.csv`); after: 24 of 24 (`pitch_verification/results/review_checks.csv`). Everything was re-run.

**Results** (`pitch_verification/results/metrics_summary.csv`, row "overall": all tone clips except the low-edge set):

| | pitch.js | MATLAB NCF (best MATLAB method) |
|---|---|---|
| Correct, of sung frames | 99.07% | 94.90% |
| Fine error, median | 0.31 c | 3.93 c |
| Gross errors among pitches shown | 0.93% | 0.10% |

So `pitch.js` is right on more frames and about ten times finer. NCF is wrong less often when it does answer. Three other MATLAB methods (PEF, LHS, SRH) were right on 77-87% and CEP on 64.6%.

**Its weak spots:**

- **Echo**: wrong on 0.23% / 6.48% / 11.09% of frames at RT60 0 / 0.4 / 1.0 s, almost all octave-up errors (NCF: 0 / 0.33 / 2.76%) (`metrics_summary.csv`, room rows).
- **Pink noise**: false alarms on 0 / 3.77 / 13.51% of the gaps between notes at 30 / 20 / 10 dB SNR; white noise 0% (`metrics_summary.csv`, noise rows).
- **Very low pure tones**: a clean sine at 80 Hz or below is reported as about 1200 Hz on every frame (82.1% at 85 Hz). Sung vowels get no wrong pitch down to 65 Hz, though at 65 Hz 14-18% of their frames get no pitch at all (`metrics_summary.csv`, low-edge rows).
- Mistake count over all tone clips: 388 wrong frames, of which 365 octave up, 0 octave down, 22 at the search edge, 1 other (`pitchjs_mistakes.csv`).

**The NSDF, and why the "earliest peak" rule fails.** `pitch.js` uses the **NSDF** (normalised square difference function, a form of autocorrelation). For each **lag** (a shift of k samples) it compares the sound with a copy of itself shifted by k. If k is exactly one period, the copy lines up and the NSDF is close to 1. Rules in `pitch.js`:

- It only searches lags that mean 65-1200 Hz: lag 40 to 739 at 48 kHz.
- In each stretch where the NSDF is positive, it takes the highest point as a "peak".
- It picks the **earliest** peak that reaches 90% of the highest one (`OCTAVE_TOLERANCE = 0.9`). Why earliest: the true period's peak repeats at 2, 3, 4 periods; taking the first good one avoids reporting an octave too low.

The two failures, shown in `fig_pitchjs_failures.png` (`pitchjs_failure_frames.csv`):

1. **Search edge.** A pure 85 Hz sine has its true peak at lag 565. But at lag 40, where the search starts, the NSDF is still sliding down from 1 at lag 0. It is 0.90 there: more than 90% of the best, and earliest. So `pitch.js` says 48000/40 = 1200 Hz. That "peak" is just a slope. Fix: accept only a true local maximum (or start after the NSDF first crosses zero, as McLeod's original method does).
2. **Octave up in a room.** True 381.4 Hz (lag 126). Echo weakens the true peak, so the peak at half the period (lag 63) reaches 0.897, inside the 90% rule. `pitch.js` says 764.8 Hz. Fix: make a half-period peak harder to win (a stricter tolerance there), or prefer the octave of the last frames.

These fixes were not tested yet: `pitch.js` belongs to the robot and was not changed. The bench is ready to measure them.

**Clarity threshold and the ROC.** **Clarity** is the NSDF value at the chosen peak, from 0 to 1. `pitch.js` refuses a frame whose clarity is below 0.5 ("no pitch"). Is 0.5 a good **threshold** (cut-off)?

- Sweep the cut-off from 0 to 1. At each value, count recall (sung frames kept) and false alarms (unsung frames given a pitch). A plot of one against the other is an **ROC** curve (`fig_clarity_roc.png`).
- Numbers (`clarity_sweep.csv`): at 0.5, false alarms 2.24%, recall 100%. At 0.65, 0.27% and 99.98%. At 0.7, 0.06% and 99.95%. The best balance by Youden's index (recall minus false alarms) is at 0.70.
- But our voices are made by computer. Real voices are less clear. On the real takes, of the frames both detectors agree are sung, 98.27% survive 0.65, 97.58% survive 0.7, and only 85.18% survive 0.8 (`real_takes_clarity.csv`).
- So: raise the cut-off to about 0.65-0.7. Do not go to 0.8.
- Know its limit: the cut-off does not reduce wrong pitches (0.93% at every cut-off from 0.5 to 0.8, `clarity_sweep.csv`). Octave and edge errors have clarity around 0.9. Only better peak picking fixes those.

**Is the ground truth right?** The reviewer measured it back from the audio: SNR within 0.37 dB of the target, level within 0.03 dB, the true pitch of 608 clean sine frames within 0.00002 cents of a fitted sine, timing within 1.44 ms. `pitch.js` was re-run from scratch on 30 clips: byte-identical (`review_checks.csv`).

**A side finding.** MATLAB's "clearly sung" rule (harmonicRatio of at least 0.75) heard 0% of frames below 100 Hz, even clean vowels (`metrics_summary.csv`, low-edge rows). It is too strict for a real bass voice.

### 4.3 Lesson 3: the Stateflow display

**What a state machine is.** A **state** is what the screen shows right now. A **transition** is an arrow to another state, taken when its condition is true. The machine remembers where it is, so the same input can give a different answer depending on the past. That memory is what lets a display be calm.

**Stateflow and Simulink.** **Simulink** is MATLAB's tool for models that run step by step in time, drawn as blocks and wires. **Stateflow** draws state machines inside Simulink. Our model `tuning_feedback.slx` steps once per frame, every 1/60 s, like the page.

**The Deviation block.** With `ref_cents` = ALZONA's tuning:

```
semis = 12 * log2(hz / 440) - ref_cents / 100;   % semitones from A4, on HER grid
dev   = 100 * (semis - floor(semis + 0.5));      % cents from her nearest note, -50 <= dev < 50
```

If ALZONA sits 4.75 cents sharp, a singer exactly on her notes reads dev = 0. Today's page would read +4.75 cents.

**The states.** 0 Silent, 1 Listening (a voice is heard, no verdict yet), 2 InTune, 3 Flat (sing higher), 4 Sharp (sing lower). Four settings (`feedback_params.m`):

- **TOL_IN**: enter InTune when |dev| <= TOL_IN cents.
- **TOL_OUT**: leave InTune only when |dev| > TOL_OUT. This is **hysteresis**: it is easier to stay than to enter. A note hovering at 16 cents will not flip the light every frame.
- **HOLD_FRAMES**: a new verdict must be seen on more than this many voiced frames in a row before the screen changes. 3 frames = 50 ms. This is a **hold** (also called dwell time).
- **SILENCE_FRAMES**: this many frames with no pitch -> Silent. 18 frames = 300 ms. A breath or one lost frame changes nothing.

**Two versions, written differently.** The chart counts with five counters (in tune, flat, sharp, and the two TOL_OUT ones). `feedback_reference.m` does the same with one "pending verdict". If two different designs agree on every frame, a mistake would have to be in both at once. They agree on 107,700 frames from 25 runs, with 0 mismatches, and every one of the 11 arrows was taken (`feedback_model/results/model_vs_reference.csv`, `model_transitions.csv`). A random test with many frames right on the thresholds adds 36,000 frames, 0 mismatches (`review/results/feedback_equivalence_random.csv`).

**Feeding it the real takes.** `pitch.js` runs on the singer's channel (leak removed), giving one pitch per frame at 60 per second. Today's page rule is copied into `live_rule.m`.

**Two "truths" per note.** We need to know which notes were really in tune:

- **Note-target truth** (`take_truth.m`): the singer's median pitch on the note they should sing, against that note at ALZONA's tuning. In tune within 25 cents; flat or sharp beyond 50; in between is left out.
- **Intonation-only truth** (`review_feedback_checks.m`): the same median pitch against the **nearest** note of ALZONA's tuning. In tune within 15; out beyond 25. A wrong note sung cleanly counts as in tune here. This is what a nearest-note display can possibly see.

Judged notes: 262 under the first truth (142 in tune, 120 out) and 232 under the second (126 in, 106 out) (`deploy_check.csv`).

**The scores.**

- **Green flicker**: how many times per second of singing the green light goes on or off.
- **In-tune green**: share of in-tune notes on which green is shown most during the middle of the note.
- **Out flagged**: share of out-of-tune notes on which green is NOT shown most.
- **Discrimination** = in-tune green + out flagged - 1. A light that is always green scores 1 + 0 - 1 = 0: it tells the singer nothing. A perfect light scores 1. We use this instead of plain "accuracy" because 54% of the notes were in tune (142 of 262): an always-green light would look 54% "accurate" while being useless.
- **Pooled**: add up the counts of all takes, then divide. Flicker is pooled over all four takes; notes over the three takes with a verdict.

**Today's page** (pooled, `deploy_check.csv`): 15.58 green changes per second, in-tune green 54.9%, out flagged 70.0%, discrimination 0.249 (note-target) and 0.445 (intonation-only).

**The sweep, and the always-green trap.** We simulated 75 settings: TOL_IN 10-30, three hysteresis gaps, five holds from 0 to 250 ms (`feedback_model/results/feedback_sweep.csv`). A rule agreed before the results said: take the best agreement, then the least flicker. It picked 30/40 cents with no hold: green on 97.9% of in-tune notes, but only 14.2% of out-of-tune notes flagged, discrimination 0.12 (`feedback_choice.json`). Almost always green. We did not ship it.

**Why a hold made an always-green light.** The notes are short: median 0.17 / 0.17 / 0.22 s, only 7-9 frames in the judged middle (`feedback_note_facts.csv`). And frame-to-frame the pitch wobbles (median spread inside in-tune notes 6.7 / 7.8 / 22.1 cents, same file). With a hold, an "out" verdict must last several frames in a row before it is shown. On short, wobbly notes it rarely does, so the screen keeps showing what it showed before, and with a wide window that is green. Numbers (`review/results/feedback_green_flicker.csv`): 30/40 cents with a 50 ms hold flags 1.7% of out-of-tune notes, discrimination -0.03; with 250 ms it falls to -0.37. The best of all settings with a hold of 50 ms or more is 20/20 cents, 50 ms: 0.14. Calm, but nearly blind.

**Counting flicker like for like.** The model has five states; today's page has two (green or not). The first comparison counted every state change of the model, which is unfair. The reviewer counted only green on/off for both. Then 3 of the 75 settings are calmer than today AND at least as discriminating, all without a hold: 15/20 (14.09 changes/s, 0.300), 10/20 (11.28, 0.274), 15/25 (12.65, 0.262) (`feedback_green_flicker.csv`). 15/20 is the one we checked for the robot.

**The deploy check, rule first.** `deploy_check.m` wrote its yes/no rule in its header before any number was computed. Deploy only if all three hold:

- **C1**: pooled green flicker lower than today. 14.087 vs 15.583. Met.
- **C2**: pooled discrimination at least today's, under both truths. 0.300 vs 0.249 and 0.488 vs 0.445. Met.
- **C3**: on each take alone (intonation-only truth), no more than 0.10 below today. 18:05: 0.600 vs 0.663, so 0.0625 lower, inside the limit. 18:08: 0.399 vs 0.305. 18:10: 0.406 vs 0.320. Met.

Answer: deploy = true (`feedback_model/results/deploy_decision.json`). Its numbers for today and for 15/20 equal the reviewer's tables exactly, which proves the same frames and truths were used.

**Sensitivity rows** ("what if" checks, not part of the rule, `deploy_check.csv`): with ALZONA's leak left in, the live panel's frames (leak in, no noise gate), the leak-cancelled frames without the gate, or the reference taken as a mean instead of a median, the candidate still wins pooled. The noise gate turned out to change no frame's pitch at all.

**What it trades** (note-target truth, pooled): more in-tune notes shown green (72.5% vs 54.9%), fewer out-of-tune notes flagged (57.5% vs 70.0%). On 18:05 it is worse under both truths (0.249 vs 0.305, and 0.600 vs 0.663).

**Be honest about it.** 15/20 was found by the reviewer looking at these same takes. The rule was fixed before the deploy check, but the data was not new. So this is a pre-registered check, not an independent test. Only new takes can be that.

**A second weak point (found later, now `display_delay_check.m`).** A reviewer of the staged robot page shifted the light by whole frames against the notes, as if the screen showed it a little earlier or later. `display_delay_check.m` does the same in MATLAB (one extra input to `feedback_metrics.m`: how much later each frame reaches the screen; `tests/FeedbackMetricsTest.m` checks that this equals moving the display by whole frames). On the leak-cancelled frames, one frame (17 ms) late erases the discrimination gain: 0.187 against 0.188 (note-target), 0.324 against 0.319 (intonation-only), and the deploy rule would say no. On the live panel's frames the gain survives one and two frames late, not three. The lower flicker does not depend on timing at all. And both lights get much worse when the screen is late (0.445 and 0.488 become 0.161 and 0.142 at 50 ms). So tell judges: the new light is calmer and judges against ALZONA's tuning; its better discrimination is small and fragile; and on notes this short, timing matters more than thresholds (`feedback_model/results/display_delay_check.csv` and `.png`). Run it: `cd('feedback_model'); R = display_delay_check; R.rule`.

**Why no setting is much better.** Two reasons. The notes are too short to judge calmly. And 57 of the 120 out-of-tune notes were clean wrong notes on another semitone (`feedback_note_facts.csv`): any display that only asks "how close to the nearest note?" shows those as green. Smoothing the pitch, a count-down hold and a stricter clarity of 0.75 were all tried; none beat today's 0.249 discrimination (best 0.24, `feedback_alternatives.csv`). The real next step is to judge against the note the singer should sing (section 9).

### 4.4 Lesson 4: the deploy

**One rule, written once.** Until 20 Nov 2026 the same in-tune line was copied in three live files: `src/songs/Leader.jsx` line 851 (the live singing panel), `src/songs/SingMirror.jsx` line 127 (phones) and `src/Sing.jsx` line 688 (the older panel); those line numbers are in the old files kept in `Desktop/tune-light-backup`. The rule was `Math.abs(info.cents) <= 15 && pitch.hz > 0` (`&& hz > 0` in `SingMirror.jsx`), against A440, every frame, no memory. Three more copies sit in other apps (`leader/Leader.jsx`, `lab/leader/Leader.jsx`, `lab/src/Sing.jsx`); the change leaves them on the old rule.

The new rule is written once, in a new module. Its exact text is in `feedback_model/feedback_vectors_deploy.json` ("rules"):

1. Frames in order, 60 per second. Start: state Silent, pending 0, seen 0, quiet 0.
2. voiced = hz > 0.
3. Not voiced: quiet + 1. If not Silent and quiet >= SILENCE_FRAMES: Silent, pending 0, seen 0.
4. Voiced: quiet = 0; compute dev from ALZONA's tuning (the two lines in lesson 4.3).
5. tol = TOL_OUT if the state is InTune, else TOL_IN. Verdict: InTune if |dev| <= tol, else Flat if dev < 0, else Sharp.
6. If the verdict equals pending, seen + 1; else pending = verdict, seen = 1.
7. If Silent: go to Listening. Else if the verdict differs from the state and seen > HOLD_FRAMES (strictly greater): go to the verdict.
8. Settings: TOL_IN 15, TOL_OUT 20, HOLD_FRAMES 0, SILENCE_FRAMES 18.

**What went onto the robot** (20 Nov 2026, after two reviews of a staging copy; the old files are kept in `Desktop/tune-light-backup`, whose README says how to undo it):

- `src/tuneFeedback.js`: the rules above in JavaScript.
- `src/tuneFeedback.test.mjs`: replays `src/tuneFeedback.vectors.json` (a byte-identical copy of `feedback_vectors_deploy.json`) frame by frame; every state must equal the Simulink model's. Run it like the robot's other tests, from the `dycinovus` folder: `node src/tuneFeedback.test.mjs` (its header says so). In the robot's folder on 20 Nov it passes all 76 checks, and `tuneFeedback.js` also passes this project's `check_vectors.mjs` on all 3 vectors.
- `src/songs/alzonaTuning.json`: ALZONA's measured tuning per song and part, made by `tools/export_tuning_json.mjs`.
- Wired into `Leader.jsx`, `SingMirror.jsx` and `Sing.jsx`.

It is on the robot page now. Reload the robot page and every phone or laptop page once, so they run the new code. It has been tested frame by frame but not yet watched with a real singer: do that before the final (section 9, idea 1).

**The reference per song.** The test vectors and `deploy_check.m` use ALZONA's tuning as the median over every note of the parts she plays: `all_parts_cents` in `results/part_tuning.json` when she plays every part (Lupang +4.75, Isang Mundo -0.90, Silent Night +6.01, Bahay Kubo +0.36), or one part's own value when she plays one part (Isang Mundo alto +1.58). The robot page does something slightly different: it takes the mean of the per-part values in `alzonaTuning.json`. For one part the two are the same. For Lupang's four parts the mean is +3.93 instead of +4.75; for Isang Mundo's two parts -0.125 instead of -0.90; Silent Night and Bahay Kubo differ by up to 1 cent. The "reference = mean" sensitivity row in `deploy_check.csv` gave the same yes on the takes. The team should agree to this difference, or change one of the two.

**Frame rate.** The counts are in frames at 60 per second. On a 120 Hz screen, code that simply counted screen frames would wait 150 ms instead of 300 ms. `tuneFeedback.js` avoids that: each step adds the time since the last step, counted in 60ths of a second. At 60 and 120 steps a second it gives the model's states; at other rates the first verdict after Listening can come up to one 60 Hz frame (17 ms) early (comments in `tuneFeedback.js`).

**Phones.** `SingMirror.jsx` gets the leader's data only about 8 times a second. The recommendation was that phones show the leader's state rather than recompute it. The page does not do that yet: each phone runs its own copy of the light, one step per report, and a report whose pitch has not changed counts as no pitch. In a simulation by the staging review, the phone went dark 0.54 s after the singer stopped, against 0.28 s on the robot (outside this folder). Sharing the robot's own light state would need a change in the backend (`main.py`).

**The starting tone.** The page plays a tone before each song. Two are far from ALZONA (`results/reference_tone.csv`): Lupang Hinirang 385.4 Hz is 27.4 cents below her G4, and Isang Mundo 255.0 Hz is 42.6 cents below her C4. Matching tones would be 391.5 Hz and 261.3 Hz. Silent Night (351.2 Hz) and Bahay Kubo (523.6 Hz) are within 2.2 cents. `Leader.jsx` now feeds the light "no pitch" until the harmony starts, so the tone and count-in themselves are not judged. But with the new display judging against ALZONA, a singer who copies a low tone starts Flat. Changing a manifest is the team's decision; MATLAB did not change it.

**The vectors test.** A **test vector** is an input with its known right output. `feedback_vectors_deploy.json` holds three: the whole 18:05 take (4469 frames), 3000 frames of 18:10, and the stress input (3807 frames). For every frame: hz, ref_cents, and the state the **Simulink model** gave. `check_vectors.mjs` feeds any JavaScript version the same frames and compares. Result for the reference port: 0 states differ on 11,276 frames; dev within 5.0e-7 cents (`js_back_to_back_deploy.txt`). This is called a **back-to-back test**: two implementations, same input, outputs compared.

**Why "exactly equal" matters.**

- A state is a category, not a number. "Nearly InTune" means nothing. Either the screen shows the same thing or it does not.
- A state machine has memory. One wrong frame changes its counters, and then later frames can differ too. A small slip grows.
- The classic porting mistakes (`>=` instead of `>`, forgetting that hysteresis depends on the current state, resetting on a short gap, counting at 120 Hz) each change some frames. Only an exact comparison catches all of them. Your exercise in 3.13 showed one.
- Exact equality is also easy to explain to a judge: 0 of 11,276 frames differ.
- Only `dev` is a real number. It may differ in the last digits between MATLAB and JavaScript, so it gets a tolerance (1e-5 cents). The stress input keeps its values a little away from the thresholds, so last-digit differences cannot flip a decision (`stress_input.m` header).

---

## 5. The numbers to remember

| What | Number | File |
|---|---|---|
| Today's light: green on/off per second of singing | 15.58 | `feedback_model/results/deploy_check.csv` |
| New light (15/20 c, no hold): green on/off per second | 14.09 | same |
| Discrimination, note-target truth: today -> new | 0.249 -> 0.300 | same |
| Discrimination, intonation-only truth: today -> new | 0.445 -> 0.488 | same |
| In-tune notes shown green / out-of-tune notes flagged | 54.9% -> 72.5% / 70.0% -> 57.5% | same |
| 18:05 alone, intonation-only: today -> new (allowed drop 0.10) | 0.663 -> 0.600 | `feedback_model/results/deploy_decision.json` |
| Judged notes; clean wrong notes among the out-of-tune | 262 (142 in, 120 out); 57 of 120 | `feedback_model/results/feedback_note_facts.csv` |
| The always-green trap (30/40 c pick) | 97.9% in-tune green, 14.2% out flagged, 0.12 | `feedback_model/results/feedback_choice.json` |
| pitch.js vs MATLAB NCF: correct frames | 99.07% vs 94.90% | `pitch_verification/results/metrics_summary.csv` |
| pitch.js vs NCF: median fine error / gross errors shown | 0.31 vs 3.93 c / 0.93% vs 0.10% | same |
| pitch.js wrong with echo, RT60 0 / 0.4 / 1.0 s | 0.23 / 6.48 / 11.09% | same |
| Clarity 0.5 -> 0.65: false alarms; real singing kept | 2.24% -> 0.27%; 98.27% | `clarity_sweep.csv`, `real_takes_clarity.csv` |
| Leak in the singer's channel, before -> after | 52-66% -> 0.13-1.1% | `results/takes_summary.csv` |
| Alignment match 18:05 / 18:08 / 18:10, before -> after | 0.214 / 0.306 / 0.327 -> 0.730 / 0.793 / 0.655 | same |
| ALZONA's tuning (part files) vs Lupang manifest | Isang Mundo both parts -0.90, alto +1.58; Lupang four parts +4.75 c; manifest -20.9 c | `results/part_tuning.json`, `results/reference_tone.csv` |
| Starting tone vs ALZONA: Lupang / Isang Mundo | -27.4 c / -42.6 c | `results/reference_tone.csv` |
| Model = plain-MATLAB rules | 107,700 frames, 0 mismatches | `feedback_model/results/model_vs_reference.csv` |
| JavaScript = Simulink model | 11,276 frames, 0 differ | `feedback_model/results/js_back_to_back_deploy.txt` |
| Tests and Code Analyzer | 50 of 50 pass; 0 messages in 67 files | `results/quality/test_results.xml`, `code_issues.sarif` |
| Coverage | 93.3% of the 23 tested files (880 of 943 lines); 23.7% of all code (880 of 3708) | `results/quality/coverage.xml`, `README.md` |
| Re-making everything | 574 of 589 files identical; the 15 others explained | `results/quality/regeneration_check.csv`, `README.md` |

---

## 6. 20 practice questions with model answers

Keep answers short. Point at a figure or a file when you can.

**1. What problem did you work on?**
ALZONA's page tells a singer if they are in tune. It judged every frame against a piano (A440) with a 15-cent window. We tested whether that light is right and calm. It flickered about 15.6 times a second and was green on only about half the notes that were really in tune (`deploy_check.csv`).

**2. Why not just run MATLAB on the robot?**
The robot's page runs in a web browser in JavaScript, 60 times a second, next to a Python backend. MATLAB is our design and test bench: we use it where it is strong (signal processing, simulation, state machines, testing). The robot only needs a small rule. We give it that rule plus test data that proves the JavaScript does exactly what the Simulink model does. No MATLAB licence or extra software is needed on the robot, and there are fewer moving parts before the final.

**3. What is a cent, and why 15 cents?**
A cent is 1/100 of a semitone. 15 cents was the page's choice. It is strict: even ALZONA's own recorded notes are within 15 cents of her own tuning only 48-54% of the time (`<take>_check.json`).

**4. How do you know your ground truth is right?**
Two cases. For the test voices, we built the sound, so we know the pitch of every sample, and the reviewer measured it back: SNR within 0.37 dB, pitch within 0.00002 cents on clean sines, timing within 1.44 ms (`review_checks.csv`). For the real takes there is no perfect truth. Our truth is a different method (MATLAB `pitch()`, refined) on the whole note, after alignment and leak removal. Each step was tested on fake takes with known answers: 0 ms alignment error, 328 of 328 notes right after holds, leak removal moving notes less than 1 cent (`alignment_selftest.csv`, `player_hold_selftest.csv`, `leak_selftest.csv`). We also use two different truths and report both. The limit: one session, 262 judged notes.

**5. How did you line up the recording with the song?**
The right channel is exactly ALZONA's part files, so we cross-correlated them. The robot pauses when the singer pauses, so we split each take at the pauses, found the delay of each stretch to the sample, and checked it with her own pitch. The match rose from 0.214 to 0.730 on 18:05 (`takes_summary.csv`).

**6. ALZONA's voice leaks into the singer's microphone. What did you do?**
The backend removed it with one volume number. A room also delays and colours the sound, so 52-66% of the singer's channel was still ALZONA. We estimated the room's filter and subtracted it: 0.13-1.1% left (`takes_summary.csv`). Without that, our old result "the singer matched ALZONA within 2.5 cents" was really the leak matching itself.

**7. How good is the robot's pitch detector?**
On 249 test sounds (the three very low "low-edge" sounds scored on their own) it shows the right note on 99.07% of sung frames, with a median error of 0.31 cents. MATLAB's best method got 94.90% and 3.93 cents (`metrics_summary.csv`).

**8. What are its weaknesses, and why?**
Echo causes octave-up errors (11.09% wrong at RT60 1.0 s), pink noise causes false alarms (13.51% at 10 dB), and very low pure tones are read as 1200 Hz. We showed why on the actual failing frames: its "earliest good peak" rule accepts a slope at the edge of its search, and in a room it accepts the half-period peak (`fig_pitchjs_failures.png`).

**9. Why a clarity cut-off of about 0.65, not 0.8?**
From the ROC: at 0.65 false alarms fall from 2.24% to 0.27% while 99.98% of test singing is kept. Real voices are less clear: at 0.8 only 85.18% of real singing survives, at 0.65 98.27% (`clarity_sweep.csv`, `real_takes_clarity.csv`).

**10. Why a Stateflow model and not just code?**
The display is a state machine with memory: hysteresis, hold and silence. In Stateflow we can see the states and arrows, simulate 75 settings on real data, watch it run, and check that every arrow was taken. Then a second version in plain MATLAB, written differently, must agree on every frame: 107,700 frames, 0 mismatches (`model_vs_reference.csv`).

**11. What is hysteresis, and why not a hold?**
Hysteresis means it is easier to stay green than to become green (enter within 15 cents, leave beyond 20). It stops a note at the edge from flipping the light. A hold waits several frames before changing. Our notes last only 7-9 frames in the judged middle, so a hold mostly shows the previous note. With a hold of 50 ms or more the best discrimination was 0.14, and some settings went negative (`feedback_green_flicker.csv`).

**12. How did you choose 15/20 cents? Isn't that overfitting to four takes?**
The first agreed rule picked 30/40 cents, which was nearly always green, so we rejected it. Counting flicker fairly, 3 of 75 settings beat today; 15/20 was the best. Then we wrote a yes/no rule before computing anything and it passed (`deploy_decision.json`). But yes, the setting was found on these same takes. So we call it a check, not an independent test, and the next step is new takes.

**13. What is discrimination, and why not accuracy?**
In-tune notes shown green plus out-of-tune notes flagged, minus 1. An always-green light scores 0. Plain accuracy would reward always-green, because 54% of the notes were in tune anyway.

**14. How do you know your MATLAB code and model are right?**
50 unit tests with known answers, all passing; 0 Code Analyzer messages in 67 files (`test_results.xml`, `code_issues.sarif`). The tests found a real bug: the last note of every part was never counted. We fixed it and re-made everything: 574 of 589 files identical, and every difference explained (`regeneration_check.csv`, `README.md`). The model equals a second, independent version on 107,700 frames.

**15. How do you know the JavaScript does what the model does?**
The Simulink model wrote test vectors: 11,276 frames of inputs and its own outputs. The JavaScript runs the same frames: 0 states differ (`js_back_to_back_deploy.txt`). The robot's version passes the same file.

**16. Why must it be exactly equal, not just close?**
States are categories, and a state machine has memory, so one different frame can change everything after it. Exact equality catches every typical porting mistake, and it is easy to check and to explain.

**17. What did not work?**
The first choice rule picked an almost always-green light. Holds, smoothing the pitch, a count-down hold and a stricter clarity all failed to beat today (`feedback_alternatives.csv`). Several of our own first measurements were wrong and were corrected by review: ALZONA's tuning measured on the mixed channel, a test set with unpaired notes, an overstated leak size. And the final gain is modest: on 18:05 the new display is worse.

**18. Is the new display really better?**
A little. Calmer (14.09 vs 15.58 changes per second) and better at telling notes apart (0.300 vs 0.249, and 0.488 vs 0.445). It shows green on more good notes but flags fewer bad ones (`deploy_check.csv`). It is calmer, not calm. The discrimination gain is also fragile: `display_delay_check.m` found that showing the light one frame (17 ms) late can erase it, while the lower flicker stays. The big remaining problem is that 57 of 120 out-of-tune notes were clean wrong notes, which no nearest-note light can see.

**19. What feedback do you have for MathWorks?**
Real friction we met: figures came out in the dark theme unless we called `theme(fig,'light')` (16 calls in our scripts); `matlab -batch` takes 1-2 minutes to start; the licence needed an interactive sign-in before `-batch` worked, and the first batch run waited about 240 s with no message; there is no direct way to run and check a JavaScript module, so we wrote a small Node bridge; in R2026b a Stateflow transition-order option we expected had been removed; batch-made PNGs came out a different width; the coverage tool printed a "decision node" warning about an anonymous function in `pitchjs_track.m`. (Sources: the workflow's reports in `wf_final.json` and the deploy run's log, both outside this folder; see section 8.)

**20. What would you do next?**
Record new takes with the new display and run the same check on them: that turns our check into a real test. Then judge against the note the singer should sing, which targets the 57 wrong notes. Then fix the two starting tones, and test a peak-picking fix and a clarity of about 0.65 in `pitch.js` on the same bench (section 9).

---

## 7. Glossary

- **A440**: the agreed standard that the A above middle C is 440 Hz. All other notes follow from it.
- **Alignment**: finding at what time each note of the song happens in a recording.
- **Autocorrelation**: comparing a sound with a shifted copy of itself. It peaks when the shift is one period.
- **Back-to-back test**: two implementations get the same input; their outputs must match.
- **buildtool**: MATLAB's build runner. It runs the tasks in `buildfile.m`.
- **Today's page**: in the MATLAB files, the in-tune rule the robot page used until 20 Nov 2026 (green within 15 c of the nearest A440 note, judged afresh every frame). The new light replaced it that day (section 4.4).
- **Cent**: 1/100 of a semitone; 1200 per octave.
- **Channel**: one of the two sides of a stereo recording (left, right).
- **Clarity**: in `pitch.js`, how strongly the sound repeats at the chosen period, 0 to 1.
- **Code Analyzer**: MATLAB's tool that reads code without running it and reports likely mistakes.
- **Coverage**: the share of code lines the tests ran.
- **Cross-correlation**: sliding one signal past another and measuring how well they match at each shift.
- **dB (decibel)**: a log scale for power ratios. +10 dB = 10 times the power.
- **dBFS**: decibels below the largest possible sample value (0 dBFS).
- **dev**: cents from the nearest note of ALZONA's tuning, -50 to +50.
- **Discrimination**: in-tune notes shown green + out-of-tune notes flagged - 1. 0 = useless, 1 = perfect.
- **During action (`du:`)**: Stateflow code that runs every step while a state is active.
- **Entry action (`en:`)**: Stateflow code that runs once when a state is entered.
- **Envelope**: how the loudness of a sound rises and falls over time.
- **False alarm**: a pitch reported where nobody sang.
- **Fine error**: how many cents off a correct pitch is.
- **Flicker**: how often the display changes per second of singing.
- **Frame**: one analysis step. The page analyses 60 per second on the last 2048 samples.
- **Gross error**: more than 50 cents off; the wrong note.
- **Ground truth**: the right answer we score against.
- **harmonicRatio**: a MATLAB measure of how harmonic (voice-like) a frame is.
- **Hertz (Hz)**: vibrations per second.
- **Hold (dwell)**: a new verdict must last some frames before the screen changes.
- **Hysteresis**: different thresholds to enter and to leave a state.
- **Intonation-only truth**: a note is in tune if it is near ANY note of ALZONA's tuning.
- **JUnit XML, SARIF, Cobertura**: standard file formats for test results, code-check results and coverage.
- **Lag**: a shift of a signal, in samples.
- **Leak**: ALZONA's voice picked up by the singer's microphone.
- **MATLAB Function block**: a Simulink block whose behaviour is MATLAB code.
- **Median**: the middle value when sorted; not pulled by a few wild values.
- **NCF, PEF, CEP, LHS, SRH**: the five methods of MATLAB's `pitch()` function.
- **Node.js**: runs JavaScript outside a browser. We use it to run the robot's `pitch.js` and the vectors test.
- **Note-target truth**: a note is in tune if it is near the note the singer should sing.
- **NSDF**: normalised square difference function, the autocorrelation form `pitch.js` uses.
- **Octave error**: reporting double or half the true pitch.
- **Offset**: how much later the song sits in the take than in the song file.
- **Pink / white noise**: rumble (strong at low frequencies) / hiss (even at all frequencies).
- **Pooled**: counts added over takes before dividing.
- **Pre-registered rule**: a decision rule written down before seeing the results.
- **Recall**: the share of sung frames that got a pitch.
- **Reference tuning (`ref_cents`)**: ALZONA's measured tuning, in cents from A440.
- **ROC curve**: recall plotted against false alarms for every threshold.
- **RT60**: time for a room's echo to fade by 60 dB.
- **Sample rate**: samples per second; ours is 48,000.
- **Semitone**: the step between neighbouring piano keys.
- **Sensitivity row**: the same check under a changed assumption, to see if the answer holds.
- **Simulink**: MATLAB's tool for step-by-step models drawn as blocks.
- **SNR**: signal-to-noise ratio, in dB.
- **State / transition**: what the machine shows now / an arrow to another state, with a condition.
- **Stateflow**: the tool for drawing state machines inside Simulink.
- **Superstate**: a state that contains other states (Display, Voice).
- **Test vector**: an input with its known right output.
- **tfestimate**: MATLAB's estimate of the filter that turns one signal into another.
- **Threshold (cut-off)**: the value where a decision flips.
- **Unit test**: a small automatic test of one function with a known answer.
- **Viterbi / dynamic programming**: finding the best chain of choices over time without trying every chain.
- **Youden's index**: recall minus false-alarm rate; picks a balanced threshold.

---

## 8. If something breaks

| What you see | Why | Fix |
|---|---|---|
| `matlab -batch` waits for minutes and prints nothing | The licence wants an interactive sign-in. In our first run it waited about 240 s with no message (the workflow's ideas report, `wf_final.json`, outside this folder) | Open the MATLAB desktop once, sign in, close it, try again |
| `run_all("takes")` fails from Git Bash, or `Unrecognized function or variable 'takes'` | Git Bash removes double quotes inside `-batch "..."` | Use single quotes inside: `-batch "cd('C:/Users/Robotics/Documents/alzona-matlab'); run_all('takes')"` |
| Saved figures are dark, or black text on dark | Our figures came out in R2026b's dark theme | Call `theme(fig, 'light')` before saving or reading a figure |
| It takes forever | The pitch stage is about 18 min, everything about 29 min plus start-up; the robot's backend also uses the laptop | Run one stage at a time; keep the `work/` folders (they cache `pitch.js` runs); run long jobs when the robot is not demoing |
| Two MATLABs open; random file errors, slow runs | Two sessions share the processor and write the same files (`slprj/`, results) | Close one. Check Task Manager for `MATLAB.exe`. One MATLAB at a time |
| `Unrecognized function` for a project function | Wrong current folder | `cd('C:/Users/Robotics/Documents/alzona-matlab')`, or the step's own folder (e.g. `feedback_model`) |
| The wrong `run_all` runs | There are two: the top one (a function with stages) and `pitch_verification/run_all.m` (a script) | Run the top one from the project root |
| `'node' is not recognized` | Node.js is not on the PATH | Install Node.js, open a new terminal, check `node --version` |
| `pitch()` or `harmonicRatio` is unknown | Audio Toolbox missing or not licensed | Install the products listed in `README.md` ("What you need") |
| `buildtool` fails at "check" | Code Analyzer found a message; our build fails on any | Read `results/quality/code_issues.sarif`, or run `codeIssues` in MATLAB; fix the line |
| A long warning about a "decision node" in `pitchjs_track.m` | A quirk of the coverage tool with an anonymous function (line 23) | Ignore it; the build still passes |
| Simulink model behaves oddly after you edited it | `tuning_feedback.slx` is generated | `close_system('tuning_feedback', 0)`, then `build_feedback_model` |
| Simulation ends after 1 second | The model's default stop time is 1 s | Set `StopTime` as in 3.10, or use `run_feedback_model` |
| Strange Simulink build errors | Old cache | Delete `feedback_model/slprj/` and `tuning_feedback.slxc`; they are made again |
| Pictures come out narrower than before | MATLAB sized hidden figures differently in a batch session (3 pictures in the regeneration run, `regeneration_check.csv`) | Set the figure size explicitly before saving, or save from the desktop |
| `check_vectors.mjs` prints FAIL | The JavaScript breaks a rule | Look at the first frame that differs; check `>` vs `>=`, hysteresis using the current state, the silence reset, and 60 frames per second |

---

## 9. What to do next with MATLAB, ranked

There are 18 days to the final. Hours are estimates (from the ideas report in `wf_final.json`, outside this folder, where marked; otherwise our own guess). "Points" means which lines of the MathWorks rubric it strengthens: problem & strategy 5, innovation & modeling 5, test & verification 5, code/model quality 3, report & product feedback 2.

| Rank | Idea | Why now (data) | Hours | Points it supports |
|---|---|---|---|---|
| 1 | **New takes with the new display**, then run `deploy_check` on them | 15/20 was chosen on the same takes it was checked on. New takes make it a real test. Record with ALZONA on another part and the singer close to the microphone | 3-4 (1 h recording, the rest running and reading) | Test & verification (5) |
| 2 | **Judge against the note the singer should sing** (a second Stateflow chart with a "WrongNote" state, fed by the part's contour at the playhead) | 57 of 120 out-of-tune notes were clean wrong notes, invisible to any nearest-note light (`feedback_note_facts.csv`) | 8-12 (our guess; idea 1 in `wf_final.json` estimated the same steps for the first light at chart 5, sweep 4, vectors and JavaScript 3) | Innovation & modeling (5), Test & verification (5) |
| 3 | **Fix the two starting tones** (team decision on the manifests), then re-run `reference_tone_check` | Lupang 385.4 -> 391.5 Hz, Isang Mundo 255.0 -> 261.3 Hz (`reference_tone.csv`) | 1 | Problem & strategy, product feedback |
| 4 | **`pitch.js` peak fix and clarity about 0.65**, measured on the same bench before and after | 365 octave-up and 22 edge errors (`pitchjs_mistakes.csv`); false alarms 2.24% -> 0.27% at 0.65 (`clarity_sweep.csv`). Changing `pitch.js` changes every frame, so the deploy check and vectors must be re-run too | 4-6 | Test & verification (5) |
| 5 | **Report quick wins**: run `run_all('deploy')` end to end, a short requirements table (each requirement tied to a test), a product-feedback log | `run_all('deploy')` has never run end to end; feedback items are in Q19. (The delay check is done: `display_delay_check.m`) | 3-6 (our guess; the feedback log alone 2-4, idea 5 in `wf_final.json`) | Code/model quality (3), Report & feedback (2) |
| 6 | **Judge over a longer stretch** (a phrase, or only notes longer than about 0.3 s) | Notes last a median 0.17-0.22 s (`feedback_note_facts.csv`), too short for a calm per-frame light | 6-10 | Innovation & modeling |
| 7 | **Harmony interval accuracy**: how far apart the singer and ALZONA are, interval by interval | What a listener hears is the two voices together; alignment and part files are ready | 4-6 (idea 6 in `wf_final.json`) | Problem & strategy, Test & verification |
| 8 | **Better leak removal in the backend** (a room filter, like `cancel_leak.m`) | One volume number left 52-66% of ALZONA in (`takes_summary.csv`). Matters for recordings, not for the live light | 4-6 | Problem & strategy |
| 9 | Only if time: key-finding simulation (5-7 h), live-harmony timing model (10-14 h), arm safety supervisor in Stateflow (16-24 h, needs robot time) | Ideas 7, 8 and 10 in `wf_final.json` | as listed | Innovation & modeling |
| - | **Do not start**: tuning the age greeting with visitors' faces, or a MATLAB-trained Baybayin network | Privacy (many visitors are minors) and a late change to the live robot (idea 14 in `wf_final.json`) | - | - |

If you only have one week: do 1, 3 and 5. They make the story honest and complete. Do 2 if a second person can help with the page.

---

## 10. The digital twin

Added on 28 Nov 2026. The full reference, with every number and its file, is `digital_twin/README.md`. File names below are inside `digital_twin/`.

### 10.1 What a digital twin is

A **model** describes how a kind of thing behaves: "a motor lifts an arm". A **digital twin** is a model of *one real machine*, checked against that machine's own recorded data. Ours is a twin of two of ALZONA's movements:

- the **mano**, her right-arm greeting: the shoulder lifts the arm to about 120 deg, the elbow and wrist servos turn, she holds, and the arm comes back down;
- the **bow** of her head, which the firmware drives with its **climb** motor between a BOTTOM and a TOP switch.

Every robot program has two halves, and the twin copies both:

- **The controller** is the brain: the Arduino program `wro_puertorico.ino`. It runs `loop()` about once every millisecond. Each pass reads the sensors (encoder counts, limit switches) and sets the motors (a duty in %, from -100 to 100).
- **The plant** is the body: battery, motor drivers, motors, gearboxes, the arm with its weight and friction, the head, the switches. Given the duties, it works out how everything moves.

The twin runs both, one millisecond at a time. The controller's outputs go into the plant, and the plant's sensor readings go back into the controller. This is called a **closed loop**.

Why bother? Once the twin behaves like the robot, it can answer "what if" questions without the robot: what if the arm were heavier, what if we fix this line of code. That matters now, because **the team no longer has the robot.** Everything in the twin comes from data recorded before.

### 10.2 The parts, each built twice

We built each half twice, in two different ways. If two different designs give the same answer, a mistake would have to be in both at once. It is the same trick as lesson 4.3, where the Stateflow display was checked against `feedback_reference.m`.

| Half | First version | Second version |
|---|---|---|
| Controller | `fw/AlzonaFirmware.m`: the `.ino` copied line for line into MATLAB, even the Arduino's 16-bit integers | `stateflow/alzona_controller.slx`: the same program drawn as a **Stateflow** chart (19 states, 36 transitions), written separately |
| Plant | `plant/AlzonaPlant.m`: the physics written as equations | `simscape/alzona_arm_sm.slx`: **Simscape Multibody**, where you join 3D bodies with joints and Simscape works out gravity and inertia itself |

- **The MATLAB twin.** `sim/run_twin.m` joins the two MATLAB versions. It is fast, so the fits and most tests use it.
- **The joined model.** `simulink/alzona_twin.slx` joins the Stateflow controller and the Simscape plant in one Simulink model. This is the one to show judges.
- **Pictures.** These use ALZONA's look. The forearm, elbow, hand and belt are the team's real 3D-print files. The rest is drawn from the team's photos (`results/alzona_twin_mano.png`, `results/alzona_twin_mano.mp4`).

### 10.3 How we check it against the real robot

There are four checks. Learn what each one compares; that is the question a judge will ask.

**Check 1: the controller against the robot (telemetry replay).**

- On 27 Nov the robot printed a line every 50 ms during 14 head bows: what it sensed and what it did.
- `sim/replay_telemetry.m` feeds what the robot *sensed* into the MATLAB copy of the firmware. Then it checks whether the copy *does* the same.
- Result:
  - In 11 runs every printed line is identical.
  - Runs 4 and 13 become identical once we copy a quirk of the Arduino clock (`millis()` sometimes skips a millisecond).
  - Run 3 matches on 100 of 101 lines (`results/telemetry_replay_summary.csv`).
- Replayed with a version whose climb code differs, the same runs match on only 6.9-24.6 % of lines (`results/telemetry_replay_versions.csv`). A version with the same climb code (19f75294 for runs 1-9, 7057ae73 for run 14) matches as well as the real one, so the replay tells climb codes apart, not every version.

**Check 2: the Stateflow chart against the MATLAB copy (back-to-back).**

- Both get exactly the same inputs, pass by pass, and every output is compared.
- Result: 30 scenarios, 456,642 loop passes, **0 mismatches** (`results/stateflow_equivalence.csv`). 34 of the firmware's 45 messages occur in these scenarios; `results/stateflow_event_coverage.csv` lists the 11 that never do.
- Be precise when you say this. It shows the chart equals the MATLAB copy in every pass of these scenarios (paths no scenario reaches are not checked), not that it equals the robot. Check 1 is what links the copy to the robot.

**Check 3: the plant against the robot (fitting).**

- **The data.** The robot's log of 24-26 Nov holds 102 manos. Each was matched to the exact firmware text that ran it (`data/past_tests/README.md`). The log has whole-second times and no power numbers.
- **The method.** So we did not "measure" the arm. We searched for every weight and friction that makes the twin repeat what the robot did, run by run.
- **What came out** (`results/fit_summary.csv`):
  - the arm's gravity pull, held level, is 22-25 % of the motor's full-power pull;
  - its friction is about 12 %;
  - the arm needs almost all of the 35 % power cap the mano allows. It peaks at 34 % (`results/arm_margin_sweep.csv`).
- **The fit was made to explain 23 runs, so it does.** That part is not a test.
- **The real test** is 28 other runs that set none of the fitted values: it explains 20 of them (`results/fit_arm_runs.csv`). The 8 misses all had the elbow bending during the rise. Our elbow geometry is a guess.
- **The head bow** was fitted the same way, to the 14 bows of 27 Nov and a phone video. It explains 5 of the 6 runs where the head moved; run 8 stays unexplained (`results/fit_climb_runs.csv`).

**Check 4: the two plants and the two twins against each other.**

- The Simscape plant agrees with the MATLAB plant to 0.25 deg on the shoulder, 0.19 deg on the climb (now driven past TOP onto its end stop) and 4 deg on the shoulder while the elbow sweeps (`results/simscape_check.csv`).
- The joined model prints the same events in the same order as the MATLAB twin (`results/alzona_twin_summary.csv`).
- Its head comes down 1.61 s earlier at the end of the mano. Simscape lets friction "creep" at almost zero speed, where the MATLAB plant holds still. We do not know which one the real robot does, because the climb encoder was broken.

### 10.4 What we do not know (say this before a judge asks)

- **The motor's real strength.** We can only measure the arm *relative to* the motor. Using the datasheet motor, the upper arm would weigh about 0.10 kg and the forearm with the hand about 0.06 kg. But if all the team's 3D-print parts we counted were on the arm, it would be several times heavier: typically 4.8 times (`results/fit_cad_crosscheck.csv`). Maybe the motor is stronger than its datasheet. Maybe the arm was lighter on 24-26 Nov, or something else carried some of its weight. The data cannot tell. So trust the percentages, not the kilograms.
- **The forearm's share** of the weight and **the elbow geometry**: labelled ESTIMATE in `plant/plant_params.m`.
- **The head's climb with a working encoder.** It was never recorded: the climb encoder was dead in every bow with telemetry.

### 10.5 The finding: line 827

This is the best story the twin tells. While copying the firmware we found that line 827 squeezes a number of about 100000 into a 16-bit integer. That turns it into -31072. So every climb run starts at the minimum, **5 %**, instead of the 35 % the team set (`spec/finding_climb_speed_overflow.md`). The robot's own telemetry of 27 Nov shows this: in every run the printed climb duty stays at -5 % from 50 to 300 ms (the very first line shows -3 %) and never starts near 35 % (`data/telemetry_2026-11-27_snapshot.csv`).

We then asked the twin what the one-line fix would do (`results/twin_nominal.png` against `results/twin_fixClimbOverflow.png`):

- the head would reach TOP at 11.45 s instead of 20.38 s;
- the whole mano would end at 33.2 s instead of 41.3 s.

The seconds depend on parts of the plant that are still estimates, such as where the TOP switch is. On 27 Nov the head stopped after about 95 deg of shaft travel with the motor still pushing, and TOP never closed; the twin assumes TOP at -350 deg. If that stop is a real end, neither version reaches TOP and only the direction (35 % instead of 5 %) holds. The fix has not been put on the robot.

### 10.6 Run it yourself

Open MATLAB, then:

```matlab
cd('C:/Users/Robotics/Documents/alzona-matlab/digital_twin')
run_alzona_twin            % a full mano in the joined Simulink model (about a minute)
run_alzona_twin("bow")     % only the head bow, encoder dead, like on 27 Nov (about 13 s)
runtests('tests')          % all 124 tests (about 15 min)
```

- **What you see.** `run_alzona_twin` builds the model if needed (about a minute the first time). It opens it, runs it, and lists every line the firmware "printed", with its time. Then it draws four panels: the arm angle, the climb angle, the motor duties and the firmware's phases.
- **Read the figure from top to bottom.** The arm rises to about 120 deg and holds. The wrist and elbow turn. Then the arm comes down slowly. Meanwhile the head climbs slowly to TOP (about 20 s after the start), waits 3 s and comes back down.
- **On 28-29 Nov**, after the last fixes, all 124 tests passed in one run of 888 s (`results/tests_full_2026-11-28.csv`). The full mano in the joined model took 45 s of simulation for 50 s of robot time (62 s with loading).
- **If it breaks:**
  - Close other MATLABs first: run only one at a time.
  - In `-batch` mode, the warning that Simscape "cannot open its 3D window" is harmless.
  - `addpath` the subfolder (`sim`, `stateflow`, `simscape`, `simulink`) before running a script in it.

### 10.7 Practice questions

1. **What is the difference between a model and a digital twin?** A twin is a model of one real machine, checked against that machine's own data.
2. **The Stateflow chart matches the MATLAB copy on 456,642 passes. Does that prove it matches the robot?** No. It shows the two copies agree on every pass of those scenarios. The telemetry replay is what links the copy to the robot: 11 of 14 bows identical line for line, and 2 more with the clock quirk.
3. **Why do you give the arm's weight as "22-25 % of the motor" and not in kg?** The log has no power numbers, so only the ratio to the motor can be found. The kg depend on the datasheet motor, and the 3D-print parts suggest that number is off.
4. **Which arm result is a real test and which is not?** The 23 primary runs are what the fit was made to explain. The 20 of 28 secondary runs, which set none of the fitted values, are the test.
5. **What did the twin find in the firmware, and what does it predict for the fix?** Line 827 makes every climb start at 5 % instead of 35 %. With the fix, the twin predicts TOP 8.9 s sooner and the mano 8.1 s shorter. Those seconds depend on estimated parts of the plant, and the fix is not on the robot.
