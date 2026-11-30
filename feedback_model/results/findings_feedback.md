# The singer's in-tune display: model, simulation and deploy check

*Updated 20 Nov 2026, after the review and the deploy check. Made by the scripts in `feedback_model/` and by `review/review_feedback_checks.m`.*

Every number below comes from a file in `feedback_model/results/` unless another file is named. Where an earlier report disagrees with a result file, the result file is right.

See also: [`../../README.md`](../../README.md), [`../../TEACH_ME.md`](../../TEACH_ME.md), [`../../MATHWORKS_AWARD_SECTION.md`](../../MATHWORKS_AWARD_SECTION.md), the take findings ([`../../results/findings_takes.md`](../../results/findings_takes.md)) and the pitch detector findings ([`../../pitch_verification/results/findings_pitch.md`](../../pitch_verification/results/findings_pitch.md)).

## Words used here

- **Frame**: one look at the microphone. The robot page analyses the microphone once per screen refresh: 60 frames a second on a 60 Hz screen.
- **pitch.js**: the robot page's own pitch detector. Here it runs unchanged in Node (`tools/run_pitchjs.mjs`).
- **Cent**: 1/100 of a semitone. **A440**: concert pitch. **Tuning**: how many cents a recording sits above or below A440.
- **Simulink**: MATLAB's tool for building a model from blocks that runs step by step in time.
- **Stateflow**: the Simulink tool for a state machine: a chart of states (what the screen shows) and the rules, called transitions, that move between them.
- **Hysteresis**: one threshold to enter in tune (TOL_IN) and a wider one to leave it (TOL_OUT), so a voice on the edge does not blink.
- **Hold**: a new verdict must be seen on more than HOLD_FRAMES frames in a row before the screen changes.
- **Discrimination**: (share of in-tune notes shown green) + (share of out-of-tune notes not shown green) - 1. 0 means the light tells the singer nothing; a light that is always green scores 0. 1 means it is always right.
- **Green flicker**: how many times per second of singing the green light goes on or off.
- **Screen changes**: every change of what the screen shows, including Flat to Sharp and Silent or Listening.
- **Today's page**: the in-tune rule the robot page used until 20 Nov 2026 (green within 15 c of the nearest A440 note, every frame); the new light replaced it that day (section 8).

## In short

- **The model is verified.** The Stateflow chart and a plain-MATLAB version written a different way agree on every one of 107,700 simulated frames, and on 36,000 random frames, 9,288 of them within 0.01 c of a threshold. A JavaScript version written only from the exported rules agrees with the model on all 11,276 test frames.
- **Today's page** (green within 15 c of the nearest A440 note, judged afresh every frame): the green light goes on or off 15.58 times per second of singing. It is green on 54.9% of in-tune notes and flags 70.0% of out-of-tune notes: a discrimination of 0.249 (`review/results/feedback_green_flicker.csv`).
- **The rule agreed before the sweep picked a setting we did not use.** It picked 30/40 c with no hold. That setting is green on 97.9% of in-tune notes but flags only 14.2% of out-of-tune ones (discrimination 0.121). Its pick also changed when the note windows moved by 12-26 ms.
- **Counted like for like, three settings beat today's page on both flicker and discrimination:** 15/20 c, 10/20 c and 15/25 c, all with no hold (note-target truth; under the intonation-only truth, 15/20 c and 15/25 c). No setting with a hold of 50 ms or more does.
- **Deploy check: yes, for 15/20 c with no hold.** The yes/no rule was written into `deploy_check.m` before its numbers were computed (by its author's account), and all three of its criteria pass. The gain is modest: 14.09 instead of 15.58 green changes per second, and a discrimination of 0.300 instead of 0.249 (note-target truth) and 0.488 instead of 0.445 (intonation-only truth). On the 18:05 take it is lower (0.600 against 0.663), inside the 0.10 allowed (`deploy_decision.json`). The discrimination gain also depends on display timing (section 10).
- **What goes onto the robot page:** TOL_IN 15 c, TOL_OUT 20 c, no hold, silent after 300 ms, judged against ALZONA's measured tuning (on the robot page: the mean of the tunings of the parts she plays). Its JavaScript must pass `feedback_vectors_deploy.json` frame for frame, and the robot page's version does. It went onto the robot page on 20 Nov 2026, after two reviews of a staging copy.
- **The real limit is the notes, not the settings.** The notes last a median 0.17-0.22 s, and 57 of the 120 out-of-tune notes were clean wrong notes on another semitone. The next real improvement is to judge against the note the singer should sing.

## 1. The model

`build_feedback_model.m` builds `tuning_feedback.slx` from scratch every time, so the script is the model's source. Pictures: `tuning_feedback_model.png` (the blocks) and `tuning_feedback_chart.png` (the chart). The model runs once per frame, every 1/60 s.

```
hz (Hz, -1 = no pitch) ---+
                          +--> Deviation ---voiced, dev---> Feedback chart ---> state
ref_cents (vs A440) ------+    (MATLAB Function)            (Stateflow)
```

- **Inputs.** `hz`, the pitch of the frame from pitch.js (-1 = no pitch), and `ref_cents`, ALZONA's measured tuning in cents from A440.
- **Deviation.** `semis = 12*log2(hz/440) - ref_cents/100`, then `dev = 100*(semis - floor(semis + 0.5))`. This is the distance in cents from the nearest semitone of ALZONA's tuning, from -50 to just under +50. A singer exactly matching ALZONA reads 0.
- **The chart.** Five states, which are the output: Silent (0), Listening (1), InTune (2), Flat (3), Sharp (4). A parent state, Display, counts frames in its `during` action with five counters (frames in a row with `|dev| <= TOL_IN`, `dev < -TOL_IN`, `dev > TOL_IN`, `dev < -TOL_OUT`, `dev > TOL_OUT`) and a silence counter. A parent state, Voice, holds Listening, InTune, Flat and Sharp. There are 11 transitions.
- **The rules.** InTune is entered when `|dev| <= TOL_IN` and left only when `|dev| > TOL_OUT` (hysteresis). A change needs more than HOLD_FRAMES voiced frames in a row. SILENCE_FRAMES frames in a row with no pitch make the screen Silent. The first voiced frame after Silent shows Listening.
- **Parameters**, kept in the model workspace: TOL_IN, TOL_OUT, HOLD_FRAMES and SILENCE_FRAMES (`feedback_params.m` turns milliseconds into frames at 60 per second).
- **The specification.** `feedback_reference.m` writes the same display in plain MATLAB a different way: one pending verdict instead of five counters. It is fast, so the sweep uses it.
- **Today's page.** `live_rule.m` copies the rule the page used until 20 Nov 2026: the note name is green when it is within 15 c of the nearest A440 semitone (whole cents, rounded the JavaScript way), judged afresh every frame, and the last pitch stays on screen when a frame has none.

## 2. How we know the model is right

| Check | What it shows | Result | File |
|---|---|---|---|
| `check_model_vs_reference` | the Stateflow chart equals `feedback_reference.m` | 25 runs (made-up stress input and 4 takes, 5 settings), 107,700 frames: 0 states differ, the deviation is identical | `model_vs_reference.csv` |
| Every transition used | the runs above take all 11 transitions of the chart | the rarest, Listening to Flat, 143 times | `model_transitions.csv` |
| Random threshold test (reviewer) | they agree right on the thresholds, also for odd settings (HOLD 0, SILENCE 1 frame, TOL_IN = TOL_OUT) | 12 runs, 36,000 frames, 9,288 of them within 0.01 c of a threshold: 0 differ | `review/results/feedback_equivalence_random.csv` |
| Simulink on the takes | the real model on all four takes | 17,733 frames, 0 differ | `feedback_simulink_check.csv` |
| Test data made by the model | `feedback_vectors.json` re-made by `tuning_feedback.slx` | 4469 + 3000 + 3807 frames, 0 states differ, deviation within 5e-7 c | `review/results/feedback_vectors_vs_simulink.csv` |
| JavaScript back-to-back | `js/tuning_feedback.mjs`, written only from the rules text, against the model | 3 vectors, 11,276 frames, 0 states differ, for both the study settings and the deployed ones | `js_back_to_back.txt`, `js_back_to_back_deploy.txt` |
| Unit tests | hand-made frame sequences (hysteresis, hold, silence), the model, the deploy test data | `FeedbackReferenceTest` 6, `FeedbackModelTest` 3, `DeployVectorsTest` 4, `LiveRuleTest` 3, `FeedbackMetricsTest` 3: all pass | `results/quality/test_results.xml` |

The tests run every line of `feedback_reference.m`, `feedback_metrics.m`, `live_rule.m`, `run_feedback_model.m` and `take_truth.m` (`results/quality/coverage.xml`).

## 3. Inputs and truths

- **The singer's pitch.** pitch.js itself, frame by frame, on each take's singer channel with ALZONA's leak taken out (`takecheck/cancel_leak.m`), 60 frames a second (`work/<take>_cancelled_pitchjs.csv`).
- **The reference.** ALZONA's tuning measured on her part files: +1.58 c (18:05, alto), -0.90 c (16:00 and 18:08, soprano and alto) and +4.75 c (18:10, Lupang, all four parts) (`results/takes_summary.csv`).
- **Two truths for each note**, from the take analysis (the singer's median pitch over the middle 20-85% of the note):
  - **Note-target truth.** Against the note the singer should sing, at ALZONA's tuning. In tune within 25 c; flat or sharp beyond 50 c; notes in between are left out. 262 notes in 3 takes: 142 in tune, 120 out (`deploy_check.csv`).
  - **Intonation-only truth.** Against the nearest semitone of ALZONA's tuning. In tune within 15 c; out beyond 25 c. A wrong note sung on pitch counts as in tune. 232 notes: 126 in tune, 106 out (`deploy_check.csv`).
- **The 16:00 take** has no singer verdict, so it only counts for flicker.
- **Scores.** A note counts as shown green if green is the state shown most during its middle. Flicker is counted per second of singing (frames with a pitch, divided by 60).

## 4. Today's page against the model

Pooled over the takes, note-target truth, leak taken out:

| Display | Screen changes per s | Green on/off per s | In-tune notes shown green | Out-of-tune notes flagged | Discrimination |
|---|---|---|---|---|---|
| Today's page (A440, 15 c, every frame) | 15.59 | 15.58 | 54.9% | 70.0% | 0.249 |
| Model with today's numbers (15/15 c, no hold), against A440 | 23.49 | - | 59.2% | 63.3% | 0.225 |
| Model, 15/15 c, no hold, against ALZONA | 23.82 | 15.75 | 62.7% | 61.7% | 0.243 |
| Model, 30/40 c, no hold: the agreed rule's pick | 13.10 | 9.77 | 97.9% | 14.2% | 0.121 |
| Model, 30/40 c, 50 ms hold: the pick before the take fixes | 1.46 | 0.90 | 95.1% | 1.7% | -0.033 |
| Model, 20/20 c, 50 ms hold: the best with any hold | 4.16 | 2.93 | 64.8% | 49.2% | 0.140 |
| Model, 15/20 c, no hold: deployed | 21.84 | 14.09 | 72.5% | 57.5% | 0.300 |

Sources: `feedback_compare.csv` (rows 1-3; flicker of all screen changes) and `review/results/feedback_green_flicker.csv` (green on/off for every row, and rows 4-7). Today's page has only two looks, green or not, and keeps the last pitch through gaps. The model has five states. So the model's screen changes more often than its green light.

With ALZONA's leak left in the channel, today's page changes 15.64 times per second with a discrimination of 0.187, and the agreed rule's pick 12.14 times with 0.072 (`feedback_compare.csv`, rows `raw (leak left in)`).

## 5. The sweep, and why the agreed rule's pick was rejected

`simulate_feedback.m` tries 75 settings: TOL_IN 10, 15, 20, 25 or 30 c; TOL_OUT 0, 5 or 10 c above that; HOLD 0, 50, 100, 150 or 250 ms; SILENCE 300 ms (`feedback_sweep.csv`, `feedback_pareto.png`, `feedback_timeline.png`).

**The rule, fixed before the results were seen** (`simulate_feedback.m`): of the settings within 2 points of the best exact agreement (54.6%), take the one with the fewest screen changes; on a tie, the shorter hold, then the smaller gap. It picks **TOL_IN 30, TOL_OUT 40, no hold** (`feedback_choice.json`).

We did not use it, for three reasons:

1. **It is nearly an always-green light.** Exact agreement rewards a mostly green light, because 142 of the 262 judged notes are in tune. The pick is green on 97.9% of in-tune notes but flags only 14.2% of out-of-tune ones: a discrimination of 0.121, half of today's 0.249.
2. **Its answer depends on one note.** Before the take fixes, the same rule picked 30/40 c with a 50 ms hold. After them, that setting's exact agreement is 52.29%, just 0.29 points under the cut-off of 52.58%: less than one note of 262 (`feedback_sweep.csv`, `feedback_choice.json`).
3. **It differs by take.** Choosing on one take at a time, the rule picks 30/40/0 on 18:05 and 18:08 but 20/20 c with 50 ms on 18:10 (`review/results/feedback_per_take_choice.csv`). On 18:10 the pooled pick is right on in tune or not for only 35.8% of notes, against 66.7% for today's page, with a discrimination of 0.014 against 0.245 (`feedback_leave_one_out.csv`). Leaving one take out still picks 30/40/0 each time, so the pick is steady across takes but not across a 12-26 ms change in the note windows.

The first report said no setting is both calmer and as good as today. That compared all screen changes of a five-state display with a two-state page. Counted like for like, with green on/off for every display:

| Setting (TOL_IN / TOL_OUT, hold) | Green on/off per s | Discrimination, note-target | Discrimination, intonation-only | Beats today on both? note-target | Beats today on both? intonation-only |
|---|---|---|---|---|---|
| Today's page | 15.58 | 0.249 | 0.445 | - | - |
| 15 / 20 c, no hold | 14.09 | 0.300 | 0.488 | yes | yes |
| 10 / 20 c, no hold | 11.28 | 0.274 | 0.442 | yes | no |
| 15 / 25 c, no hold | 12.64 | 0.262 | 0.460 | yes | yes |
| 20 / 20 c, 50 ms | 2.93 | 0.140 | 0.168 | no | no |

Sources: `review/results/feedback_green_flicker.csv` and `review/results/feedback_intonation_truth.csv`. With a hold of 50 ms or more, the best discrimination is 0.140.

## 6. What limits any display here

| Take | Judged notes | In tune | Out of tune | Out of tune, but cleanly on another semitone | Note length: median (middle half) | Frames in the judged middle (median) | pitch.js spread inside in-tune notes |
|---|---|---|---|---|---|---|---|
| 18:05 | 86 | 64 | 22 | 11 | 0.17 s (0.12-0.26) | 7 | 6.7 c |
| 18:08 | 95 | 52 | 43 | 23 | 0.17 s (0.12-0.26) | 7 | 7.8 c |
| 18:10 | 81 | 26 | 55 | 23 | 0.22 s (0.16-0.325) | 9 | 22.1 c |
| All | 262 | 142 | 120 | 57 | | | |

Source: `feedback_note_facts.csv`.

- **The notes are short.** A hold long enough to calm the screen is still showing the previous note when the next one is already sung.
- **Many out-of-tune notes are wrong notes, not bad tuning.** 57 of the 120 sit cleanly on another semitone. A display that only measures the distance to the nearest semitone cannot see them.
- **The frames themselves are steady** inside in-tune notes (median spread 6.7 and 7.8 c in Isang Mundo), so the detector is not the problem.

`try_alternatives.m` tried three obvious fixes (`feedback_alternatives.csv`; flicker here is all screen changes):

| Variant | Setting (TOL_IN / TOL_OUT, hold) | Screen changes per s | Discrimination |
|---|---|---|---|
| Today's page | 15 / 15, none | 15.59 | 0.249 |
| Model as built | 20 / 20, 50 ms | 4.16 | 0.140 |
| Count down instead of starting the count again | 20 / 20, 50 ms | 2.79 | 0.026 |
| Median of the last 9 pitches | 15 / 15, none | 12.26 | 0.126 |
| Median of the last 9 pitches | 25 / 30, none | 9.60 | 0.141 |
| Only frames with clarity at least 0.75 | 20 / 20, 50 ms | 3.51 | -0.335 |

None reaches today's 0.249 with fewer screen changes.

**The self-hearing guard.** `Sing.jsx` throws away frames where the singer is close to ALZONA's note, so the page does not judge ALZONA herself. With the parts ALZONA played in these takes, it would throw away 29.5 / 41.1 / 44.3 / 32.4% of the singer's frames (16:00 / 18:05 / 18:08 / 18:10, `feedback_guard.csv`). In these takes ALZONA doubled the singer's own part. Against the parts `Sing.jsx` would play (all but the singer's), it is 19.2 / 37.0 / 24.6% (18:05 / 18:08 / 18:10, `review/results/feedback_guard_counterpart.csv`). `Leader.jsx`, which recorded the takes, has no guard.

## 7. The deploy check

`deploy_check.m` decides one thing: should the robot page get the new display? Its rule is written in the file's header; its author wrote it there before computing any of its numbers:

- **C1.** Pooled green flicker: the new display lower than today.
- **C2.** Pooled discrimination: the new display at least as good as today, under both truths.
- **C3.** On each of the three judged takes alone, the new display's discrimination under the intonation-only truth at most 0.10 below today's.

It uses the review's frames and truths. It first checks that its own pooled figures for today and for 15/20/0 equal the review's tables (`review/results/feedback_green_flicker.csv`, `feedback_intonation_truth.csv`) to within 1e-9, which proves they are the same frames and truths. Pooled means: flicker over all four takes, notes over the three judged takes, as the review did it.

| Criterion | Truth | Today | New display (15/20 c, no hold) | Needed | Met |
|---|---|---|---|---|---|
| C1: green on/off per second of singing, pooled over 4 takes | - | 15.583 | 14.087 | lower than today | yes |
| C2: discrimination, pooled over 3 takes | note-target | 0.249 | 0.300 | at least today | yes |
| C2 | intonation-only | 0.445 | 0.488 | at least today | yes |
| C3: 18:05 alone | intonation-only | 0.663 | 0.600 | at least 0.563 | yes |
| C3: 18:08 alone | intonation-only | 0.305 | 0.399 | at least 0.205 | yes |
| C3: 18:10 alone | intonation-only | 0.320 | 0.406 | at least 0.220 | yes |

**Decision: DEPLOY = yes** (`deploy_decision.json`; the `DECISION` rows of `deploy_check.csv`; picture `deploy_check.png`).

Take by take (main case, `deploy_check.csv`):

| Take | Green on/off per s: today -> new | In-tune notes green (note-target) | Out-of-tune notes flagged (note-target) | Discrimination, note-target | Discrimination, intonation-only |
|---|---|---|---|---|---|
| 16:00 | 16.89 -> 15.14 | no verdict | no verdict | - | - |
| 18:05 | 14.97 -> 13.22 | 57.8% -> 70.3% | 72.7% -> 54.5% | 0.305 -> 0.249 | 0.663 -> 0.600 |
| 18:08 | 15.59 -> 13.62 | 53.8% -> 71.2% | 62.8% -> 55.8% | 0.166 -> 0.270 | 0.305 -> 0.399 |
| 18:10 | 15.51 -> 15.08 | 50.0% -> 80.8% | 74.5% -> 60.0% | 0.245 -> 0.408 | 0.320 -> 0.406 |
| Pooled | 15.58 -> 14.09 | 54.9% -> 72.5% | 70.0% -> 57.5% | 0.249 -> 0.300 | 0.445 -> 0.488 |

**It is a trade, not a clear win.** The new display shows green on more in-tune notes (72.5% against 54.9%) but flags fewer out-of-tune notes (57.5% against 70.0%). Under the intonation-only truth: 76.2% against 64.3%, and 72.6% against 80.2%. On 18:05, the clearest take, it is lower under both truths. It is calmer, not calm: the green light still changes about 14 times a second, 9.6% fewer than today.

**Sensitivity rows** (reported, not part of the rule; `deploy_check.csv`):

| Case | Green on/off per s: today -> new | Discrimination, note-target | Discrimination, intonation-only | Same answer? |
|---|---|---|---|---|
| ALZONA's leak left in (left channel as saved) | 15.63 -> 13.89 | 0.187 -> 0.204 | 0.393 -> 0.419 | yes, pooled; but on 18:08 under the note-target truth 0.162 -> 0.130 |
| The frames the live panel sees (`Leader.jsx`: no noise gate, leak in) | 15.63 -> 13.89 | 0.187 -> 0.204 | 0.393 -> 0.419 | identical to the row above |
| Leak taken out, no noise gate | 15.58 -> 14.09 | 0.249 -> 0.300 | 0.445 -> 0.488 | identical to the main case |
| Reference = mean of her part tunings, not the median over her notes | 15.58 -> 14.05 | 0.249 -> 0.309 | 0.445 -> 0.496 | yes |
| Flicker over the 3 judged takes only | 15.33 -> 13.88 | 0.249 -> 0.300 | 0.445 -> 0.488 | yes |

The noise gate makes no difference on these recordings. With the gate, pitch.js refused only 5-7 near-silent frames per take, and not one frame's pitch differs between the runs with and without it, in all 8 take and channel runs (`work/*_pitchjs.csv` against `work/*_nogate_pitchjs.csv`).

## 8. What goes onto the robot page

**The setting** (`feedback_vectors_deploy.json`, `parameters` and `rules`): TOL_IN 15 c, TOL_OUT 20 c, HOLD_FRAMES 0, SILENCE_FRAMES 18 (300 ms), at 60 frames a second. States: SILENT 0, LISTENING 1, IN_TUNE 2, FLAT 3, SHARP 4.

**The reference** is ALZONA's tuning from `results/part_tuning.json`. The deploy check and the test data use the median over every note of the parts she plays: with every part, `all_parts_cents` (Lupang Hinirang +4.75, Silent Night +6.01, Bahay Kubo +0.36, Isang Mundo -0.90); Isang Mundo alto only, +1.58. The robot page does something slightly different. It takes the mean of the tunings of the parts she plays, from `songs/alzonaTuning.json` (made from `part_tuning.json` by `tools/export_tuning_json.mjs`, rounded to 0.01 c). With every part that is about Lupang Hinirang +3.9, Silent Night +7.0, Bahay Kubo +1.1 and Isang Mundo -0.1; with one part it is that part's own value (Isang Mundo alto only: +1.58). The mean differs from the median by 0.76-0.99 c on the four songs (0.82 c at most on the two songs in the takes). The deploy check's sensitivity row for the mean gives the same yes (section 7). The team should sign this choice off.

**The test data.** `export_deploy_vectors.m` runs only after a yes. It makes `feedback_vectors_deploy.json` from `tuning_feedback.slx` with the deployed setting: the whole 18:05 take (4469 frames, reference +1.58), a 3000-frame stretch of 18:10 (reference +4.75) and the made-up stress input (3807 frames), each frame's pitch, reference, state and deviation, and the full rules in words. `js/tuning_feedback.mjs` passes all three (`js_back_to_back_deploy.txt`), and `feedback_reference.m` reproduces every state (`tests/DeployVectorsTest.m`, 4 tests, pass). Any JavaScript version is checked with:

```
node C:/Users/Robotics/Documents/alzona-matlab/feedback_model/js/check_vectors.mjs C:/Users/Robotics/Documents/alzona-matlab/feedback_model/feedback_vectors_deploy.json <module.mjs>
```

**The robot-side change.** It went onto the robot page on 20 Nov 2026, after two reviews of a staging copy (the old files are kept in `Desktop/tune-light-backup`): a new `src/tuneFeedback.js` (the chart's rules in JavaScript), `src/tuneFeedback.test.mjs` (replays a copy of `feedback_vectors_deploy.json` frame by frame; every state must equal the Simulink model's), `src/songs/alzonaTuning.json` (ALZONA's measured part tunings), wired into `src/songs/Leader.jsx` (the live panel), `src/songs/SingMirror.jsx` (the phones) and `src/Sing.jsx`. The command above, run on the robot page's own `tuneFeedback.js`, passes all 3 vectors. Its copy of the vectors is byte-identical to `feedback_vectors_deploy.json`, and its own test passes in the robot's folder (76 checks, no failures). Nothing in this folder runs on the robot.

**How the robot page wires it:**

- `Leader.jsx` steps the light once per analysed frame, and counts each step by the time since the last one (the audio clock). So SILENCE stays 300 ms on a faster screen: exactly so at 120 Hz; at other rates the first verdict can come up to one 60 Hz frame (17 ms) early (comments in `tuneFeedback.js`).
- The light stays dark while ALZONA plays her starting tone and count-in clicks. It starts judging when the harmony starts.
- `/sing_share` sends the phones the singer's pitch about 8 times a second, not the robot's light. So `SingMirror.jsx` runs its own copy of the light, one step per report. In a pause the phone goes dark about 0.5 s after the singer stops, the robot after about 0.3 s (a script model of the page: 0.54 s and 0.28 s). For the phones to show the robot's own light, the backend must share it (`_SING_SHARE_KEYS` in `main.py`), which needs a restart.
- The microphone also hears ALZONA. So during a take the light goes dark mainly when she is quiet too.

## 9. Product feedback

### For the robot page

1. **Done on 20 Nov 2026: 15/20 c, no hold, against ALZONA's measured tuning is on the page**, as the deploy check decided. Present it honestly: a calmer light, judged against her tuning. The discrimination gain is small and depends on display timing (section 10).
2. **Judge against the note the singer should sing.** The page has the contours, the playhead and, after it identifies the part, the singer's part. 57 of the 120 out-of-tune notes were clean wrong notes that no nearest-semitone display can flag. This is the next real improvement, and a natural second Stateflow model.
3. **Judge over a longer stretch:** a phrase, the last 0.5-1 s, or only notes longer than about 0.3 s. The notes here last a median 0.17-0.22 s.
4. **Keep the screen calm.** The green light changes 14.09 times a second, but with FLAT and SHARP shown as well the whole screen changes 21.84 times a second, more than today's 15.59 (`review/results/feedback_green_flicker.csv`). The deploy check counted only the green light. Show FLAT and SHARP as a quiet hint, or only green and not green. The robot page does the first: flat and sharp share one colour (a cream note, amber cents and needle), and the small word "flat" or "sharp" beside the cents says which.
5. **Fix the starting tones.** A singer who matches today's tones starts 27.4 c (Lupang Hinirang) or 42.6 c (Isang Mundo) below ALZONA's soprano and will see FLAT. Tones of 391.5 Hz and 261.3 Hz would match her (`results/reference_tone.csv`).
6. **The self-hearing guard** in `Sing.jsx` would throw away 19-37% of the singer's own frames (section 6). Revisit it before using it with the new display.
7. **Test any JavaScript version** with `feedback_vectors_deploy.json` and `js/check_vectors.mjs`.
8. **Record new takes** with the new display on the real page (ALZONA on another part, the singer close to the microphone), then run `deploy_check` on them.

### For MathWorks (MATLAB and Simulink, met while building this)

1. **Building a Stateflow chart from a script.** In R2026b the chart property `UserSpecifiedStateTransitionExecutionOrder` no longer exists, and explicit end points are only allowed on default transitions. `build_feedback_model.m` places every arrow with o'clock positions (`SourceOClock`, `DestinationOClock`) and an explicit `ExecutionOrder`. A documented, script-friendly way to lay out transitions would help.
2. **`sfprint`** draws a MATLAB Function inside a chart as its signature only; its body is not in the picture (`tuning_feedback_chart.png`).
3. **`pitch()` answers whole-sample periods:** a 9-cent step at middle C and 19 cents at C5 at 48 kHz (`takecheck/track_pitch.m`). We refine it ourselves; a sub-sample option would help anyone judging tuning.
4. **`pitch()` has no voiced or unvoiced output.** With `harmonicRatio` at 0.75 and a 2048-sample window, no frame below 100 Hz counts as voiced, even clean sung vowels (`pitch_verification/results/metrics_summary.csv`, low edge).
5. **`audioread` of a constant-bitrate MP3** starts one 1152-sample frame (26 ms) later than browsers do (`takecheck/load_parts.m`).
6. **`interp1` with `'previous'`** gives NaN after the last sample point. It is documented, but it hid the last note of every part from us (`takecheck/cents_to_note.m`).
7. **Figures in `-batch`** need `theme(fig, "light")` for printable pictures (for example `analyze_all_takes.m`), and a hidden figure's size can change between runs: three pictures came out narrower with identical data (`results/quality/regeneration_check.csv`).
8. **Code coverage** printed a decision-node warning for an anonymous function in `pitch_verification/pitchjs_track.m`; the build still passed.
9. **Running JavaScript.** There is no direct way to call a JavaScript module from MATLAB, so we run Node through `system()` (`tools/run_pitchjs.mjs`). `matlab -batch` takes about 1.5 minutes to start on the team laptop (`run_all.m`), so we run many steps in one session.

## 10. Limits

- **Not tested on new data.** The deploy rule was fixed before `deploy_check` ran, but 15/20/0 itself was found by the review on these same three takes. The yes is a check, not an independent test. It rests on 262 notes (note-target) and 232 notes (intonation-only) from one session.
- **The input is the singer's channel with the leak taken out**, not the live microphone, which carries the full leak. With the leak left in, the answer holds pooled, but on 18:08 (note-target) the new display is lower (0.130 against 0.162). The saved left channel is the closest thing to the raw microphone we have.
- **Timing.** Frames are assumed at exactly 60 a second, and the deploy check ignores React's drawing delay (the next point tests it).
- **Display delay** (`display_delay_check.m`, added after a review of the staged robot page; `display_delay_check.csv`, `display_delay_check.png`). It scores both lights again with every frame shown 2 frames early to 4 frames late. If the screen shows each verdict one frame (17 ms) later than the check assumed, the discrimination gain disappears on the leak-cancelled frames (note-target: today 0.187, new 0.188; intonation-only: today 0.324, new 0.319), and the deploy rule would say no; on the live panel's frames it survives one and two frames late, not three. The calmer light holds at every delay (a delay moves the changes, it does not add any). Both lights lose much of their discrimination when the screen is late: under the intonation-only truth, 0.445 and 0.488 at the check's timing, 0.161 and 0.142 at 50 ms late. So claim the calmer light and the judging against ALZONA's tuning, not a discrimination gain, and keep the page's own delay small.

  | Screen late by | Leak-cancelled: note-target | Leak-cancelled: intonation-only | Live panel: note-target | Live panel: intonation-only | Rule still yes (cancelled / live) |
  |---|---|---|---|---|---|
  | 0 ms (the check) | 0.249 -> 0.300 | 0.445 -> 0.488 | 0.187 -> 0.204 | 0.393 -> 0.419 | yes / yes |
  | 17 ms | 0.187 -> 0.188 | 0.324 -> 0.319 | 0.123 -> 0.156 | 0.271 -> 0.300 | no / yes |
  | 33 ms | 0.238 -> 0.140 | 0.251 -> 0.240 | 0.061 -> 0.102 | 0.147 -> 0.191 | no / yes |
  | 50 ms | 0.142 -> 0.083 | 0.161 -> 0.142 | 0.025 -> -0.008 | 0.098 -> 0.063 | no / no |

  Pooled discrimination over the 3 judged takes, today -> new. These equal the staging review's JavaScript figures.
- **Two analyses meet here.** The truth comes from MATLAB's per-note analysis; the display uses pitch.js frames. On 16:00, MATLAB hears 5.5 s of clear singing (`results/takes_summary.csv`), but pitch.js gives a pitch on 29.8 s (`deploy_check.csv`, `singing_s`). That take's flicker, which counts in every pooled flicker figure, may come from noise or leftover leak.
- **ALZONA's tuning** is only good to a few cents in Lupang: her parts span 11 c (`results/part_tuning.json`).
- **The recordings were made with `Leader.jsx`** (no gate, no guard, ALZONA doubling the singer). The study simulates `Sing.jsx`'s frames; the deploy check adds `Leader.jsx`'s frames as a sensitivity row, with the same result.

## 11. How to reproduce

From Git Bash (one MATLAB session at a time; write MATLAB text in single quotes). Stage 3 needs the take analysis (stage 1); stage 4 needs stages 1 and 3.

```
"/c/Program Files/MATLAB/R2026b/bin/matlab.exe" -batch "cd('C:/Users/Robotics/Documents/alzona-matlab'); run_all('feedback')"
"/c/Program Files/MATLAB/R2026b/bin/matlab.exe" -batch "cd('C:/Users/Robotics/Documents/alzona-matlab'); run_all('deploy')"
node C:/Users/Robotics/Documents/alzona-matlab/feedback_model/js/check_vectors.mjs C:/Users/Robotics/Documents/alzona-matlab/feedback_model/feedback_vectors_deploy.json
```

- Stage 3 (seconds on 20 Nov 2026, `results/quality/run_all_timing.csv`): `build_feedback_model` 72, `simulate_feedback` 87, `check_model_vs_reference` 12, `export_feedback_vectors` 4, `try_alternatives` 5, `js/check_vectors.mjs` under 1, `review/review_feedback_checks` 20. In total 201 s.
- Stage 4 (each step timed on its own, `run_all.m`): `deploy_check` 404 s the first time (it makes the 8 pitch.js runs without a gate, kept in `work/`) and 59 s after; `measure_part_tuning` 87 s; `reference_tone_check` 28 s when given `measure_part_tuning`'s answer, and an estimated 115 s without it, because it then measures the parts again (that is how `run_all('deploy')` calls it); `export_deploy_vectors` 50 s; `display_delay_check` 59 s. `run_all('deploy')` has not yet been timed end to end.
- The first run of stage 3 also runs pitch.js on 4 takes x 2 channels (about a minute each); the results are kept in `feedback_model/work/`.

## Review (20 Nov 2026), brought up to date

*This is the reviewer's section. It is kept as written where it still holds. Notes in italics mark what changed after the review.*

**Holds up**

- **The chart implements the rules.** Display's `during` action runs before its children's transitions. Silent's entry resets the counters. InTune is entered on `|dev| <= TOL_IN` and left on `|dev| > TOL_OUT`. Changes need strictly more than HOLD_FRAMES frames.
- **Model against `feedback_reference`.** `check_model_vs_reference` run again: 107,700 frames, 0 mismatches, all 11 transitions taken. A new random test placed on the thresholds (9,288 frames within 0.01 c of a tolerance; HOLD 0, SILENCE 1 frame, TOL_IN = TOL_OUT) gives 0 mismatches in 36,000 frames (`review/results/feedback_equivalence_random.csv`).
- **`feedback_vectors.json`** simulated again from `tuning_feedback.slx`: 0 of 11,276 states differ. The JavaScript back-to-back test passes on the remade file.
- **Same frames.** Today's rule and the model use the same pitch.js frames and note windows.

**Run again after the take fixes.** The note windows moved 12-26 ms later, and ALZONA's reference is now -0.90 / +1.58 / -0.90 / +4.75 c, not -2.13 / +1.17 / -2.32 / +9.42.

- **Judged notes:** 262 (142 in tune, 120 out, 57 on another semitone).
- **Today:** 15.6 changes per second; in-tune notes green 54.9%; out-of-tune flagged 70.0%; discrimination 0.25 (it was 0.19).
- **The agreed rule now picks 30/40 c with no hold:** 13.1 changes per second, 97.9% green on in-tune notes, 14.2% of out-of-tune notes flagged, discrimination 0.12. The old pick (30/40 c, 50 ms) is 0.29 points under the cut-off, less than one note.
- **Take by take,** the rule picks 30/40/0 on 18:05 and 18:08 but 20/20/50 on 18:10. On 18:10 the pooled pick is right on in tune or not for 35.8% of notes against today's 66.7%.
- **Flicker was not counted the same way.** The model's count includes every Silent, Listening and Flat-Sharp change; today's page has two states. Counting green on/off for every display, today is 15.58 per second, and 3 of 75 settings are calmer AND at least as discriminating, all without hold: 15/20 c (14.1 per second, 0.30), 10/20 c (11.3, 0.27), 15/25 c (12.6, 0.26). None with HOLD of 50 ms or more (`review/results/feedback_green_flicker.csv`).
- **With an intonation-only truth** (nearest semitone of ALZONA's tuning; 232 notes): today 0.445; 15/20/0 (0.488) and 15/25/0 (0.460) beat it with less green flicker.
- **Guard.** These takes (`Leader.jsx`) had ALZONA doubling the singer's part. Against the parts `Sing.jsx` would play, the guard drops 19.2 / 37.0 / 24.6% of the singer's frames, not 41 / 44 / 32%.
- **`Leader.jsx`,** which recorded the takes, has no noise gate and no guard. The simulation is of `Sing.jsx`, as asked. *The deploy check later added `Leader.jsx`'s frames (no gate, leak in) as a sensitivity row: identical to the leak-in row, because the gate changed no frame's pitch (`deploy_check.csv`).*

**Conclusions kept:** do not ship a calm setting with a hold as a pitch judge; judge against the note the singer should sing.

**Not verified by the reviewer:** that the sweep's choice rule was really fixed before its results were seen, and that the JavaScript version was written only from the rules (its code does match the rules text).

*After the review:*

- *`deploy_check.m` tested the review's best setting, 15/20 c with no hold, with a yes/no rule written into its header before its numbers were computed, on exactly the review's frames and truths (its pooled figures equal the review's tables to 1e-9). All three criteria pass, so it is the setting that goes onto the robot page (section 7). Because the review found 15/20/0 on these same takes, this is a check, not an independent test.*
- *`feedback_vectors_deploy.json` was made from `tuning_feedback.slx` with that setting; the JavaScript test passes on all three vectors, and `tests/DeployVectorsTest.m` checks its settings and every state against `feedback_reference.m`.*
