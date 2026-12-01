# alzona-matlab: MATLAB beside ALZONA

## For the judges

This repository is the MATLAB, Simulink, Stateflow and Simscape work done beside ALZONA, the DYCI Primes humanoid robot (WRO 2026 Future Innovators); the robot's own code is [DYCI-PRIMES/ALZONA](https://github.com/DYCI-PRIMES/ALZONA), and MATLAB never runs on the robot.

**The award section:** [2-page version for the report](report/MATHWORKS_AWARD_2PAGE.md) ([PDF](report/MATHWORKS_AWARD_2PAGE.pdf)); [long version](MATHWORKS_AWARD_SECTION.md). The in-tune light's rules reached the robot as JavaScript (`tuneFeedback.js`, 20 Nov 2026), after a rule fixed in advance and a back-to-back test. The digital twin was built from records of past tests while the robot was away (27-29 Nov), then checked against the real robot (a team video of a real mano, 30 Nov, and the robot's own log, 1 Dec); nothing from it was uploaded to the robot.

| Rubric line | Where to look |
|---|---|
| Problem context & strategy (5) | [2-page §1](report/MATHWORKS_AWARD_2PAGE.md#1-problem-context-and-strategy); [TEACH_ME §1](TEACH_ME.md#1-the-story-in-6-sentences); [twin: In short](digital_twin/README.md#in-short) |
| Innovation & modeling (5) | [build_feedback_model.m](feedback_model/build_feedback_model.m) (Simulink + Stateflow light); [2-page §2](report/MATHWORKS_AWARD_2PAGE.md#2-the-in-tune-light-model-and-simulation) (sweep, negative result); [twin: The parts](digital_twin/README.md#the-parts) |
| Test & verification (5) | [findings_feedback.md](feedback_model/results/findings_feedback.md); [deploy_decision.json](feedback_model/results/deploy_decision.json) (the rule fixed first); [twin: What is checked](digital_twin/README.md#what-is-checked-and-how) |
| Code quality & readability (3) | [buildfile.m](buildfile.m) + [tests/](tests) (50 tests); [results/quality/](results/quality) (Code Analyzer, test results); [digital_twin/tests/](digital_twin/tests) (132 tests: 131 pass; 1 tripwire flags that the robot's firmware changed after the twin was pinned) |
| Report quality & product feedback (2) | [2-page §6](report/MATHWORKS_AWARD_2PAGE.md#6-achievements-lessons-reflections-and-product-feedback); [long version: product feedback](MATHWORKS_AWARD_SECTION.md#product-feedback-to-mathworks); [Limits](#limits) |

| Required item | Where |
|---|---|
| Introduction to the problem | [2-page §1](report/MATHWORKS_AWARD_2PAGE.md#1-problem-context-and-strategy) |
| Solution, and how MATLAB/Simulink were used | 2-page [§1](report/MATHWORKS_AWARD_2PAGE.md#1-problem-context-and-strategy) (why each product), [§2](report/MATHWORKS_AWARD_2PAGE.md#2-the-in-tune-light-model-and-simulation) (light), [§4](report/MATHWORKS_AWARD_2PAGE.md#4-the-digital-twin-model-and-verification) (twin) |
| Simulink models and files | [feedback_model/tuning_feedback.slx](feedback_model/tuning_feedback.slx), [digital_twin/simulink/alzona_twin.slx](digital_twin/simulink/alzona_twin.slx); built by [build_feedback_model.m](feedback_model/build_feedback_model.m) and [build_alzona_twin.m](digital_twin/simulink/build_alzona_twin.m) |
| Testing, deployment, evaluation | 2-page [§3](report/MATHWORKS_AWARD_2PAGE.md#3-the-light-test-deployment-and-results) and [§4](report/MATHWORKS_AWARD_2PAGE.md#4-the-digital-twin-model-and-verification) |
| Achievements, lessons, reflections, product feedback | [2-page §6](report/MATHWORKS_AWARD_2PAGE.md#6-achievements-lessons-reflections-and-product-feedback) |

**How to run.** MATLAB R2026b with Simulink, Stateflow, Simscape, Simscape Multibody, Audio Toolbox, Signal Processing Toolbox and Statistics and Machine Learning Toolbox; Node.js for the JavaScript parts.

- `buildtool` (this folder): Code Analyzer, then the 50 unit tests; about 4 min.
- `run_all` (this folder): makes every result again; about 35-41 min. It needs the robot repository cloned next to this one as `alzona-final`. The singers' recorded takes are not public (their analysis is in `results/`), so the steps that read them run only on the team laptop.
- `run_alzona_twin` (in `digital_twin/`): a full mano in the joined model, 62 s; `run_alzona_twin("bow")` for the bow alone. `runtests('tests')` there runs the twin's 132 tests (about 21 min; 131 pass, the tripwire is expected).
- Without MATLAB: `node feedback_model/js/check_vectors.mjs feedback_model/feedback_vectors_deploy.json`, the Simulink-to-JavaScript back-to-back test.

Details: [What you need](#what-you-need), [How to run it](#how-to-run-it), [the twin's How to run it](digital_twin/README.md#how-to-run-it).

---

ALZONA is a humanoid robot made by the DYCI Primes team for the WRO 2026
International Final (Future Innovators). She sings in harmony with a person:
she plays recorded soprano, alto, tenor and bass parts of a song, and a web
page listens to the singer through a microphone and shows, note by note,
whether they are in tune.

This folder is where we use MATLAB to **design and test** that singing
feature. MATLAB never runs on the robot while it sings. It runs on a laptop
beside it, on recordings and on test sounds we make ourselves, and tells us
what works, what does not, and what to change in the robot's code.

It answers four questions:

1. **Did the singer stay in tune with ALZONA?** We analyse four recorded takes
   (the take analysis: `singing_check.m`, `takecheck/`).
2. **Can we trust the page's pitch detector?** We test the browser's own
   detector, `pitch.js`, on sounds whose pitch we know exactly
   (`pitch_verification/`).
3. **What should the screen show the singer?** We model the "in tune" display
   in Simulink and Stateflow, and simulate it on the real takes
   (`feedback_model/`).
4. **Should the new display go onto the robot page, and how?** A yes/no rule
   fixed before the numbers were computed, ALZONA's tuning for every part of
   every song, and the test data the robot page's JavaScript must pass
   (`feedback_model/deploy_check.m`, `takecheck/measure_part_tuning.m`).

## Start here

| Read | What it is |
|---|---|
| [`TEACH_ME.md`](TEACH_ME.md) | A step-by-step guide for the team: what each part does, and how to run and explain it yourself |
| [`results/findings_takes.md`](results/findings_takes.md) | The take analysis: the eight measurement mistakes found and fixed, ALZONA's tuning, the starting tones, the singer take by take |
| [`pitch_verification/results/findings_pitch.md`](pitch_verification/results/findings_pitch.md) | The pitch detector test bench: how right `pitch.js` is, its two failure mechanisms, the clarity cut-off |
| [`feedback_model/results/findings_feedback.md`](feedback_model/results/findings_feedback.md) | The Stateflow display model: the chart, its proofs, the sweep, the deploy check and what goes onto the robot page |
| [`digital_twin/README.md`](digital_twin/README.md) | A separate project (27-28 Nov 2026): the digital twin of ALZONA's arm greeting and head bow (firmware copy, Stateflow, Simscape 3D, fits to the real tests), how to run it and what is checked |
| This README | How to run everything, what each file is, and the key numbers |

## What you need

- MATLAB R2026b with Signal Processing Toolbox and Audio Toolbox (every part),
  Statistics and Machine Learning Toolbox (the pitch verification), and
  Simulink and Stateflow (the display model). This list comes from
  `matlab.codetools.requiredFilesAndProducts`, plus Stateflow, which the
  model needs for its chart.
- Node.js (`node` on the PATH): it runs the browser's `pitch.js` for MATLAB,
  and the JavaScript version of the display for its test.
- The robot project in the folder next to this one, `../alzona-final`. MATLAB
  only reads it (the recorded takes, the songs and `pitch.js`). Nothing here
  ever writes to it.

## How to run it

Open Git Bash (or any terminal). Each MATLAB command below first moves MATLAB
into this folder with `cd(...)`, as `buildfile.m` and `run_all.m` show, so it
works wherever MATLAB starts:

```
cd C:/Users/Robotics/Documents/alzona-matlab
"/c/Program Files/MATLAB/R2026b/bin/matlab.exe" -batch "cd('C:/Users/Robotics/Documents/alzona-matlab'); buildtool"
"/c/Program Files/MATLAB/R2026b/bin/matlab.exe" -batch "cd('C:/Users/Robotics/Documents/alzona-matlab'); run_all"
```

| Command | What it does | Time on the team laptop |
|---|---|---|
| `buildtool` | Code Analyzer over every `.m` file, then the unit tests in `tests/` with code coverage (see `buildfile.m`) | about 4 min (248 s on 20 Nov 2026, 177 s of it the tests), plus about 1.5 min for MATLAB to start |
| `buildtool check` | Code Analyzer only. It fails on any message at all | part of the build above |
| `runtests('tests')` | The unit tests only, without coverage | |
| `run_all` | Makes **every** result in this folder again, all four stages in order, and times each step | about 35-41 min: stages 1-3 took 1735 s, stage 4 adds 6-12 min |
| `run_all("takes")` | Only stage 1, the take analysis | 7.6 min |
| `run_all("pitch")` | Only stage 2, the pitch detector checks | 18 min (most of it `pitch.js` in Node) |
| `run_all("feedback")` | Only stage 3, the display model. It needs stage 1's results | 3.4 min |
| `run_all("deploy")` | Only stage 4: the checks before the display goes onto the robot page (the yes/no rule, ALZONA's tuning per part and song, the starting tone, the deploy test data, the display-delay check). It needs stages 1 and 3 | about 12 min the first time, 6 min after (`pitch.js` without a gate is kept in `feedback_model/work/`); each step was timed on its own, `run_all("deploy")` not yet end to end |

The time of every step run by `run_all` is in `results/quality/run_all_timing.csv`.
On a shared laptop the times can be longer. The commands in the table are
written as you type them inside MATLAB. From Git Bash, write the MATLAB text in
single quotes, because the double quotes around it belong to the shell:
`matlab -batch "cd('C:/Users/Robotics/Documents/alzona-matlab'); run_all('takes')"`.

The JavaScript test of the display (Node, no MATLAB; run it from this folder).
Add the path of any other JavaScript version of the display to test that one
instead; the robot page's version must pass it on every frame:

```
node feedback_model/js/check_vectors.mjs feedback_model/feedback_vectors_deploy.json
```

To check a single take (from this folder, in MATLAB):

```matlab
alz = 'C:/Users/Robotics/Documents/alzona-final';
S = singing_check([alz '/recordings/analysis/2026-11-19_18-05-36_Isang-Mundo-Isang-Awit_alto.wav'], ...
    [alz '/source/harmony/isang-mundo'], 'results', {'alto'});
```

## What each folder and file is

Every `.m` file starts with a comment that says what it is for and how to run
it. Type `help singing_check` (or any other name) in MATLAB to read it.

### At the top

| File | What it is |
|---|---|
| `singing_check.m` | Checks one take: where the song is in the recording, ALZONA's tuning, which part the singer sang and how close each note was |
| `analyze_all_takes.m` | Runs `singing_check` on all four takes and writes `results/takes_summary.csv` and `.png` |
| `run_all.m` | Makes every result again, stage by stage, and times each step |
| `buildfile.m` | The build plan for `buildtool`: Code Analyzer, then the tests |
| `README.md` | This file |
| `TEACH_ME.md` | The team's step-by-step guide |
| `MATHWORKS_AWARD_SECTION.md` | The MathWorks Modeling Award section of the report |

### `takecheck/`: the building blocks of the take analysis

| File | What it does |
|---|---|
| `align_take.m` | Finds where the song sits in a take, to the sample, even when ALZONA paused (held) and resumed |
| `load_parts.m` | Reads a song's part recordings the way the browser plays them (fixes a 26 ms MP3 decoding difference), and measures ALZONA's own pitch on every note |
| `track_pitch.m` | One pitch every 10 ms with MATLAB's `pitch()`, made accurate to a fraction of a cent, and which frames are clearly sung |
| `cancel_leak.m` | Takes ALZONA's voice, which leaks into the singer's microphone, out of the singer's channel |
| `cents_to_note.m`, `note_cents.m`, `sung_note.m` | The cents maths: how far a pitch is from a note, with whole octaves taken away |
| `offset_at.m` | The take's time offset at a given point of the song (it changes after each hold) |
| `pitch_resolution_check.m` | Self-test: `track_pitch` on 60 notes of known pitch |
| `alignment_selftest.m` | Self-test: `align_take` on fake takes with a known delay and a hold |
| `player_hold_selftest.m` | Self-test: holds made exactly the way ALZONA's player makes them |
| `leak_selftest.m` | Self-test: `cancel_leak` on fake singer channels |
| `measure_part_tuning.m` | ALZONA's own tuning, part by part, for every song in `songs.json`, measured exactly as `singing_check` measures her file tuning -> `results/part_tuning.json` |
| `reference_tone_check.m` | Is the starting tone the page plays before a song in tune with ALZONA's recordings? -> `results/reference_tone.csv` |

### `pitch_verification/`: is the browser's pitch detector right?

| File | What it does |
|---|---|
| `make_test_signals.m` | Makes 249 test sounds whose true pitch is known for every sample (voices from bass to soprano, vibrato, noise, a room echo) |
| `verify_pitch_detector.m` | Scores `pitch.js` and five MATLAB `pitch()` methods on them, frame by frame |
| `explain_pitchjs_failures.m` | Shows why `pitch.js` went wrong, on real failing frames |
| `clarity_roc.m` | Is `pitch.js`'s clarity cut-off of 0.5 a good choice? |
| `compare_real_takes.m` | `pitch.js` against MATLAB on the real takes |
| `review_checks.m` | The reviewer's independent checks of all of the above |
| `live_config.m`, `pitchjs_track.m`, `matlab_pitch_track.m`, `pitch_metrics.m` | The live page's settings, running `pitch.js` and `pitch()` on the same frames, and the scores |
| `run_all.m` | This folder's own steps in order (the top `run_all.m` runs them too) |
| `tools/run_pitchjs_many.mjs` | Runs several copies of `pitch.js` at once (Node) |

### `feedback_model/`: the singer's "in tune" display

| File | What it does |
|---|---|
| `build_feedback_model.m` | Builds `tuning_feedback.slx` from scratch: Simulink with a Stateflow chart (Silent, Listening, InTune, Flat, Sharp) |
| `tuning_feedback.slx` | The model it builds (this file is made by the script, so the script is the source) |
| `feedback_reference.m` | The same display rules in plain MATLAB, written a different way: the specification |
| `feedback_params.m` | The display's settings, with times turned into frames (60 per second) |
| `run_feedback_model.m` | Runs the Simulink model on any input |
| `check_model_vs_reference.m` | Proves the model and `feedback_reference.m` agree on every frame |
| `simulate_feedback.m` | Simulates today's page and 75 settings of the model on the real takes, and picks one by the agreed rule |
| `try_alternatives.m` | Tries three other fixes (smoothing, counting down, a stricter clarity) |
| `export_feedback_vectors.m` | Writes `feedback_vectors.json`, test data for a JavaScript version of the display (optional: other settings and another file) |
| `deploy_check.m` | The yes/no rule, fixed before the numbers were seen, for putting the new display (15/20 c, no hold) on the robot page: compares it with today's page on the review's frames and truths, per take and pooled, plus sensitivity rows |
| `export_deploy_vectors.m` | Only if `deploy_check` said yes: writes `feedback_vectors_deploy.json` from the Simulink model with the deployed settings, and runs the JavaScript back-to-back test on it |
| `display_delay_check.m` | Added after the review: the deploy check again with the screen 2 frames early to 4 frames late, for the leak-cancelled and the live panel's frames; says at each delay whether the rule would still say yes |
| `feedback_vectors_deploy.json` | The test data the robot page's display must pass, frame for frame (made by the script above) |
| `js/tuning_feedback.mjs`, `js/check_vectors.mjs` | A JavaScript version written from the rules, and the back-to-back test against the model |
| `live_rule.m` | What "today's page" showed: the rule in `Leader.jsx`, `SingMirror.jsx` and `Sing.jsx` until 20 Nov 2026 |
| `load_takes.m`, `singer_frames.m`, `take_truth.m` | The takes as frames from `pitch.js` (with the room gate like `Sing.jsx`, or without one like `Leader.jsx`), and the truth for every note |
| `feedback_metrics.m`, `pool_metrics.m`, `stress_input.m` | The scores (flicker, agreement, discrimination) and made-up input that takes every rule |

### `review/`: the reviewer's extra checks

`leak_gain_check.m`, `review_feedback_checks.m` and three Node scripts
(`compare_before_after.mjs`, `same_note_check.mjs`, `hold_gap_notes.mjs`).
They check the take analysis and the display study from another angle.
`review/before/` keeps the results from before the review, for comparison.

### `tools/`

| File | What it does |
|---|---|
| `run_pitchjs.mjs` | Runs the browser's own `pitch.js` over a recording, exactly as the live page does (Node). `--no-gate` calls it the way `Leader.jsx` does, with no noise gate; without it the output is byte for byte what it always was (checked on the 18:05 take) |
| `export_tuning_json.mjs` | Writes ALZONA's part tunings from `results/part_tuning.json` as the small table the robot page reads (`songs/alzonaTuning.json`, rounded to 0.01 c): `node tools/export_tuning_json.mjs results/part_tuning.json <out.json>` |
| `compare_results.m` | Compares two copies of the results file by file: did running everything again change anything? |

### `tests/`: the unit tests (`matlab.unittest`)

| File | What it tests |
|---|---|
| `CentsMathTest.m` | The cents and octave maths, on numbers worked out by hand |
| `AlignTakeTest.m` | `align_take` finds a delay and a hold that we put in a fake take, to the sample |
| `SingingCheckTest.m` | `singing_check` from start to end on a fake take whose answers are known (delay, part sung, tunings, leak) |
| `TrackPitchTest.m` | `track_pitch` to half a cent on a hard tone; noise is not sung |
| `CancelLeakTest.m` | `cancel_leak` removes a fake room's leak and leaves the singer |
| `PitchMetricsTest.m` | The pitch detector scores on a tiny hand-made example |
| `PitchjsBridgeTest.m` | MATLAB runs `pitch.js` on a known tone, on the same frames as `pitch()` |
| `FeedbackReferenceTest.m` | The display rules on hand-made frame sequences: hysteresis, hold, silence |
| `FeedbackModelTest.m` | The Stateflow model gives the same states as `feedback_reference.m` |
| `LiveRuleTest.m`, `FeedbackMetricsTest.m` | Today's page rule, and how the display study scores a display |
| `CompareResultsTest.m` | `compare_results` notices a changed number, picture or missing file |
| `PartTuningTest.m` | `measure_part_tuning` finds a part file made 7 cents sharp and one made 3 cents flat, to half a cent |
| `DeployVectorsTest.m` | `feedback_vectors_deploy.json` has the deploy decision's settings, and `feedback_reference.m` gives its state on every frame |
| `AlzonaTestCase.m`, `synthetic_song.m`, `display_cases.m` | Shared by the tests: the path, a made-up song, the hand-made display cases |

## Where the results are

| Folder | What is in it |
|---|---|
| `results/` | The take analysis: `findings_takes.md`, `takes_summary.csv/.png`, and for each take `<take>_check.json` (every note) with three pictures; the self-tests' CSVs; `part_tuning.json` (ALZONA's tuning per part, every song) and `reference_tone.csv` (the starting tone) |
| `pitch_verification/results/` | `findings_pitch.md`; the detector scores (`metrics_summary.csv`, `metrics_by_clip.csv`), mistakes, clarity sweep, real takes, `fig_*.png` |
| `feedback_model/results/` | `findings_feedback.md`; the display study: sweep, comparison, choice (`feedback_choice.json`), model checks, pictures of the model and chart; the deploy check (`deploy_check.csv/.png`, `deploy_decision.json`, `js_back_to_back_deploy.txt`); the display-delay check (`display_delay_check.csv/.png`) |
| `review/results/` | The reviewer's tables |
| `results/quality/` | The code checks: `code_issues.sarif`, `test_results.xml` (JUnit), `coverage/index.html` and `coverage.xml`, `run_all_timing.csv`, `regeneration_check.csv` |

The `work/` folders keep slow intermediate answers (`pitch.js` on every take and
test sound), so a second run is faster. They can be deleted; they are made again.
`.buildtool/` is where `buildtool` remembers what is already up to date; it can
be deleted too.

## The key results, in short

Every number below comes from a file in this folder. The three findings files
above explain each one in full.

### 1. The takes (`results/takes_summary.csv`, `results/<take>_check.json`)

- **Lining up the song.** The page pauses ALZONA when the singer pauses, so one
  time offset cannot fit a whole take. `align_take` splits each take at the
  pauses. The match score rose from 0.886 / 0.214 / 0.306 / 0.327 to
  0.886 / 0.730 / 0.793 / 0.655 (takes 16:00, 18:05, 18:08, 18:10). The
  self-tests find a known delay and hold with 0 ms error
  (`results/alignment_selftest.csv`), and every one of 328 notes gets the
  right offset in fake takes made like ALZONA's player makes them
  (`results/player_hold_selftest.csv`). On the real takes, ALZONA's own pitch
  lands on her notes on 59.4 / 57.6 / 58.9 / 80.0% of her sung frames. Moving
  the alignment helps little: the best shift is 0 / 0 / +10 / 0 ms, so the
  alignment is right to within 10 ms.
- **ALZONA's leak.** 52-66% of the singer's channel was still ALZONA's voice.
  `cancel_leak` brings that to 0.1-1.1% (`leak_share_before/after`). The leak
  was only 0.5-1.3 times as loud as her output, but the backend removes it
  with one volume factor, which cannot remove a room's delayed, coloured copy;
  in the 16:00 take it removed nothing (`review/results/leak_gain_check.csv`).
- **ALZONA's own tuning,** measured on her part files: -0.9 / +1.6 / -0.9 cents
  in Isang Mundo and +4.8 cents in Lupang Hinirang (not the -20.9 cents in the
  song's manifest, which comes from the first notes only).
- **The singer** (16:00 has too little clear singing for a verdict):

| Take | Part sung | Within 15 c of the nearest A440 note (the page's rule) | Within 15 / 25 / 50 c of ALZONA |
|---|---|---|---|
| 18:05 Isang Mundo | alto (clear) | 47.6% | 40.0 / 61.0 / 79.0% |
| 18:08 Isang Mundo | alto, but soprano almost as close (29.7 vs 32.4 c): undecided | 42.9% | 30.5 / 49.5 / 59.0% |
| 18:10 Lupang Hinirang | soprano (loose: 81.8 c spread) | 32.6% | 15.8 / 27.4 / 42.1% |

### 2. The pitch detector (`pitch_verification/results/`)

On the 249 test sounds (41,536 sung frames, not counting the three very low
"low-edge" sounds, which are scored on their own), `pitch.js` shows the right
note (within 50 cents) on 99.07% of sung frames, MATLAB's best method (NCF) on
94.90% (`metrics_summary.csv`). When it is right, `pitch.js` is very exact:
median error 0.31 cents. But NCF is wrong less often when it does give a
pitch (0.10% against 0.93% of the pitches shown). The weak points of
`pitch.js`: octave-up mistakes in a room with echo (0.23% wrong with no echo,
6.48% at RT60 0.4 s, 11.09% at 1.0 s); about 1200 Hz reported for any clean
pure tone at 80 Hz or below (sung vowels are right from 70 Hz up); and false
pitches in low rumbling (pink) noise: 13.5% of the frames between notes at
10 dB SNR. Raising its clarity cut-off from 0.5 to about 0.65-0.7 cuts false
alarms from 2.24% to 0.27% / 0.06% and keeps 98.3% / 97.6% of the singing that
both detectors agree on in the real takes (`clarity_sweep.csv`,
`real_takes_clarity.csv`). It does not reduce wrong pitches: those need a
change to how `pitch.js` picks its peak.

### 3. The display (`feedback_model/results/`, `review/results/`)

- **The model is verified.** The Stateflow chart and `feedback_reference.m`
  agree on every one of 107,700 simulated frames (25 runs), every transition of
  the chart was taken (`model_vs_reference.csv`, `model_transitions.csv`), and
  a JavaScript version written only from the rules agrees with the model on all
  11,276 test frames (`js_back_to_back.txt`).
- **Today's page** changes 15.6 times per second of singing and shows green on
  54.9% of the in-tune notes; its discrimination (in-tune notes shown green +
  out-of-tune notes not shown green - 1; 0 means the light tells the singer
  nothing) is 0.25 (`feedback_compare.csv`).
- **The setting the agreed rule picks** (TOL_IN 30, TOL_OUT 40 cents, no hold)
  is green on 97.9% of in-tune notes but flags only 14.2% of out-of-tune ones
  (discrimination 0.12): too close to an always-green light
  (`feedback_choice.json`). Counting only the green light going on and off,
  3 of the 75 settings are calmer than today AND tell notes apart at least as
  well, all with hysteresis and no hold: 15/20 c, 10/20 c and 15/25 c. With a
  hold of 50 ms or more the best is 0.14 (`review/results/feedback_green_flicker.csv`).
  If a wrong note sung on pitch counts as in tune (the intonation-only truth,
  232 notes), today scores 0.445, and 15/20 c (0.488) and 15/25 c (0.460) still
  beat it (`review/results/feedback_intonation_truth.csv`).
- **Why no setting is much better:** the notes are short (median 0.17-0.22 s,
  `feedback_note_facts.csv`), and 57 of the 120 out-of-tune notes were clean
  wrong notes on another semitone, which a display that only looks at the
  nearest semitone cannot see. The page should judge against the note the
  singer is supposed to sing.

### 4. Before the display goes onto the robot page (`feedback_model/results/deploy_check.*`, `results/part_tuning.json`, `results/reference_tone.csv`)

- **The rule, fixed first** (written at the top of `deploy_check.m` before any
  number was seen): the new display (green when within 15 cents of ALZONA's
  nearest note, stays green until 20 cents off, no hold, silent after 300 ms)
  goes on the page only if (1) its green light goes on and off less often than
  today's, pooled; (2) its discrimination is at least today's, pooled, under
  both truths; (3) on no take does its discrimination under the
  intonation-only truth fall more than 0.10 below today's.
- **The answer is yes** (`deploy_decision.json`). Pooled: 14.09 green on/off
  changes per second of singing against today's 15.58; discrimination 0.300
  against 0.249 (note-target truth) and 0.488 against 0.445 (intonation-only
  truth). Per take (intonation-only): 18:05 0.600 against 0.663 (lower, but
  inside the 0.10 allowed), 18:08 0.399 against 0.305, 18:10 0.406 against
  0.320. The pooled figures for today and for 15/20 c are exactly the
  review's (`review/results/feedback_green_flicker.csv`,
  `feedback_intonation_truth.csv`).
- **What it trades:** it shows green on more in-tune notes (72.5% against
  54.9%) but flags fewer out-of-tune notes (57.5% against 70.0%), note-target
  truth. It is calmer, not calm: still about 14 changes a second.
- **Sensitivity** (not part of the rule): with ALZONA's leak left in the
  singer's channel the new display still wins pooled (13.89 against 15.63
  changes per second; 0.204 against 0.187 and 0.419 against 0.393). Without
  `pitch.js`'s noise gate, as `Leader.jsx` calls it, not one frame's pitch
  changes in any take: the gate only ever refused 5-7 near-silent frames per
  take, where `pitch.js` finds no pitch anyway.
- **ALZONA's tuning per part** (`part_tuning.json`, cents from A440):
  Lupang Hinirang S -1.97, A +2.85, T +5.74, B +9.10 (all parts +4.75);
  Silent Night S +7.55, A +4.94, T +4.46, B +11.05 (all +6.01); Bahay Kubo
  S +2.03, A +0.22 (all +0.36); Isang Mundo S -1.83, A +1.58 (all -0.90).
  They equal the take files' `alzona.file_tuning_by_part` to the last digit.
- **The starting tone** (`reference_tone.csv`): Silent Night (351.2 Hz) and
  Bahay Kubo (523.6 Hz) are within 2.2 cents of ALZONA's soprano. Lupang
  Hinirang's 385.4 Hz is 27.4 cents below her G4, and Isang Mundo's 255.0 Hz
  is 42.6 cents below her C4. Tones that match her would be 391.5 Hz and
  261.3 Hz. Her first long G4 in Lupang is not flat (+6.1 cents): the tone is
  low because it is a median over the first second of singing, which takes in
  the slide up into the note.
- **What goes onto the robot page:** TOL_IN 15 c, TOL_OUT 20 c, no hold,
  SILENCE 18 frames (300 ms), judged against ALZONA's tuning from
  `part_tuning.json`. The deploy check used the median over her notes (for
  Lupang Hinirang with all four parts, +4.75 c); the robot page takes the mean
  of the tunings of the parts she plays (+3.93 c there). The check's "mean"
  sensitivity row gives the same yes. Its JavaScript must pass
  `feedback_vectors_deploy.json` (made by the Simulink model with these
  settings; `js/tuning_feedback.mjs` passes all 3 vectors,
  `js_back_to_back_deploy.txt`; `DeployVectorsTest` checks it against
  `feedback_reference.m`). The robot page's `src/tuneFeedback.js` passes the
  same test. It went onto the robot page on 20 Nov 2026, after two reviews of
  a staging copy (the old files are kept in `Desktop/tune-light-backup`, with
  how to undo it); nothing in this folder edits or runs on the robot.

## How we know the code is right

- **Unit tests** (`tests/`, `buildtool test`): 50 tests in 14 test classes;
  all 50 pass (`results/quality/test_results.xml`), in 177 s on the team
  laptop (20 Nov 2026, after the deploy check and the display-delay check
  were added; 42 tests in 169 s before). Each one checks an answer we know in advance: hand-worked numbers,
  or fake takes and tones made with a known delay, tuning or leak.
- **Code coverage** (`results/quality/coverage/index.html`): the tests run
  93.3% of the lines (880 of 943) of the 23 files they test (98.0%, 861 of
  879, before `measure_part_tuning.m` joined them: its one-song path is
  tested, its all-songs path is run by `run_all`): all of `takecheck/` except
  the self-test scripts and `reference_tone_check.m`, `singing_check.m`, the
  display rules and scores, the Simulink runner, the pitch scores, the bridge
  to `pitch.js` and `tools/compare_results.m`. Over all 49 code files (3,708
  lines that can run; the tests and `buildfile.m` are not counted) it is
  23.7% (880 of 3708): the long study scripts
  (`analyze_all_takes`, `verify_pitch_detector`, `simulate_feedback`, ...)
  need the real recordings and minutes to run, so they are checked by
  `run_all` and their own self-tests instead.
- **What the tests found:** `cents_to_note` never counted the LAST note of a
  part (MATLAB's `interp1` with 'previous' gives NaN after the last point).
  It is fixed. It only changed the check "ALZONA's frames on her notes":
  59.1 / 57.4 / 58.7 / 78.4% became 59.4 / 57.6 / 58.9 / 80.0%. The tests
  also showed that a hold's place inside its silence cannot be pinned down
  (see Limits).
- **Code Analyzer** (`buildtool check`): 0 errors, 0 warnings and 0 info
  messages in all 67 `.m` files (`results/quality/code_issues.sarif`). Before
  this check it reported 5: an unused output in `export_feedback_vectors.m` and
  four "grows in a loop" notes in `singing_check.m`. Both were rewritten
  without changing a single result (see "Making everything again" below). 32
  places that grow a list on purpose are marked `%#ok<AGROW>`.
- **Self-tests** inside the analysis (they stop `run_all` with an error if they
  fail): `pitch_resolution_check`, `alignment_selftest`, `leak_selftest`,
  `player_hold_selftest`, `check_model_vs_reference`, `export_feedback_vectors`
  and `export_deploy_vectors` (the model is checked against the reference
  before anything is written), the JavaScript back-to-back tests, and
  `deploy_check` (it first checks that its numbers equal the review's tables).
- **Making everything again:** `run_all` (stages 1-3) was run on 20 Nov 2026
  and every result compared with a copy made just before, with
  `tools/compare_results.m` (`results/quality/regeneration_check.csv`). 574 of
  589 files are identical: every table of the pitch verification and the
  display study, all 249 test sounds and every number of every note in the
  take analysis. The 15 that differ: 11 are the `cents_to_note` fix above (its
  numbers in the four `_check.json` files, `takes_summary.csv/.png`, the four
  `_align.png` pictures and `review/results/takes_before_after.csv`); 1 is the
  time written inside `feedback_vectors.json`; and 3 pictures (two
  `_tuning.png`, `fig_pitchjs_failures.png`) show the same data but MATLAB
  drew them narrower this time. Stage 4 was added afterwards; its steps were
  each run on their own, and it changed none of the earlier result files.

## Limits

- Only four takes, from two days (18-19 Nov 2026), and only three give a verdict on the
  singer. The 18:08 part choice is undecided and 18:10 is a weak measurement.
- The test voices for the pitch detector are made by computer. Real voices
  are less clean, and the room model is simple.
- The display was simulated on the singer's channel with ALZONA's leak taken
  out, not on the live microphone, and at exactly 60 frames per second.
- The deploy check's yes is a check, not an independent test: the 15/20 c
  setting was found by the review on these same takes (262 and 232 judged
  notes). New takes recorded with the new display should be run through
  `deploy_check` before the result is quoted as proven.
- The deploy check counted the green light only. If the page also shows FLAT
  and SHARP, the whole screen changes 21.8 times per second of singing, more
  than today's 15.6 (`review/results/feedback_green_flicker.csv`).
- The discrimination gain depends on display timing
  (`feedback_model/display_delay_check.m`, added after a review of the robot
  page; `feedback_model/results/display_delay_check.csv`). If each verdict is shown one frame
  (17 ms) later than the check assumed, the gain disappears on the
  leak-cancelled frames (note-target: today 0.187, new 0.188; intonation-only: today 0.324, new 0.319), and the
  deploy rule would say no. On the live panel's frames it survives one and two
  frames late, not three. Claim the calmer light and the judging against
  ALZONA's tuning, not a discrimination gain.
- A pause (hold) is placed somewhere inside its silence, but where exactly
  cannot be told from silence. A note that starts inside that silence would
  get the wrong offset. In the real takes ALZONA holds in rests, where no note
  starts (`review/results/hold_gap_notes.csv`); `tests/AlignTakeTest.m` shows it.
