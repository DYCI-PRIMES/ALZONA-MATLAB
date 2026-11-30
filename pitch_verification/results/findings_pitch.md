# Can we trust the robot page's pitch detector? Findings of the pitch test bench

*Updated 20 Nov 2026, after the review rebuilt the test sounds with a paired design and ran everything again. Made by the scripts in `pitch_verification/`.*

Every number below comes from a file in `pitch_verification/results/` unless another file is named. The first author's numbers came from a test set in which each version of a sound sang different notes. They are kept in `pitch_verification/work/original_results/` for comparison only; do not quote them.

See also: [`../../README.md`](../../README.md), [`../../TEACH_ME.md`](../../TEACH_ME.md), the take findings ([`../../results/findings_takes.md`](../../results/findings_takes.md)) and the display findings ([`../../feedback_model/results/findings_feedback.md`](../../feedback_model/results/findings_feedback.md)).

## Words used here

- **pitch.js**: the pitch detector inside the robot page (`alzona-final/dycinovus/src/pitch.js`). Here it runs unchanged, in Node, exactly as the page runs it (`tools/run_pitchjs.mjs`).
- **Frame**: one look at the sound. The page takes a 2048-sample window once per screen refresh: 800 samples apart at 48 kHz, 60 frames a second (`live_config.m`).
- **Voiced / unvoiced frame**: a frame where a note fills the whole window / a frame with no note.
- **Recall**: the share of voiced frames where the detector gives a pitch.
- **False alarm**: the share of unvoiced frames where it gives a pitch anyway.
- **Wrong**: a pitch more than 50 cents from the truth, as a share of the pitches the detector showed. An **octave error** is a wrong pitch about 1200 cents off.
- **Correct**: the share of voiced frames shown with a pitch within 50 cents of the truth. Missing and wrong frames both count against the detector.
- **Fine error**: how far off the correct frames are, in cents (1 cent = 1/100 of a semitone).
- **SNR**: signal-to-noise ratio. At 10 dB the noise has a tenth of the voice's power.
- **White noise** is an even hiss. **Pink noise** is a rumble, stronger at low pitches.
- **dBFS**: loudness compared with the loudest sound possible (0 dBFS).
- **RT60**: how long a room's echo takes to die away. 0.4 s is a small room, 1.0 s a hall.
- **Clarity**: pitch.js's own confidence, 0 to 1. Today it refuses a pitch with clarity under 0.5.
- **NSDF**: the curve pitch.js computes: how alike the window is to itself shifted by each lag (1 = identical). A note with a period of P samples gives a peak at lag P.
- **NCF, PEF, CEP, LHS, SRH**: the five methods of MATLAB's `pitch()` (Audio Toolbox). `pitch()` has no voiced or unvoiced answer, so here MATLAB calls a frame voiced when its harmonic ratio is at least 0.75 (as `singing_check.m` does; it also asks for a loud frame).

## In short

- **pitch.js shows the right note on 99.07% of sung frames**, MATLAB's best method (NCF) on 94.90% (`metrics_summary.csv`, overall). When pitch.js is right, it is very exact: a median error of 0.31 cents against 3.93 for NCF.
- **But NCF is wrong less often when it does give a pitch:** 0.10% of its pitches against 0.93% for pitch.js. NCF loses frames because of MATLAB's strict voicing rule, not because of wrong pitches.
- **pitch.js goes wrong in two ways.** In a room with echo it jumps an octave up: 0.23% wrong with no echo, 6.48% at RT60 0.4 s, 11.09% at 1.0 s. And at the bottom of its search range it reports about 1200 Hz for smooth low sounds: every frame of a clean pure tone at 80 Hz or below.
- **It hears false pitches in rumble, never in hiss:** 13.51% of the frames between notes with pink noise at 10 dB SNR, 0% with white noise.
- **Raising the clarity cut-off from 0.5 to 0.65-0.7** cuts false alarms from 2.24% to 0.27% / 0.06% and keeps 98.3% / 97.6% of the real singing both detectors agree on. It does not reduce wrong pitches (0.93-0.94% at every cut-off from 0.5 to 0.8).
- **On the real takes the two detectors agree** within 50 cents on 94.27% of the frames where both hear a note, a median 2.50 cents apart (`real_takes_agreement.csv`).
- **Withdrawn:** the first report said a singer exactly on ALZONA's Lupang Hinirang tuning (-20.9 c) is never shown in tune. -20.9 c is not her tuning; her part files sit within a few cents of A440.

## 1. What the test bench does

| Script | What it does |
|---|---|
| `make_test_signals.m` | Makes 249 test sounds whose true pitch is known for every sample |
| `verify_pitch_detector.m` | Runs pitch.js and the five `pitch()` methods on exactly the same frames (2048-sample window, 800-sample hop, 65-1200 Hz, no smoothing) and scores them frame by frame |
| `explain_pitchjs_failures.m` | Shows on real failing frames why pitch.js went wrong, with a MATLAB copy of its `detectPitch` |
| `clarity_roc.m` | Tests clarity cut-offs from 0 to 1 |
| `compare_real_takes.m` | Compares pitch.js with NCF on the four recorded takes |
| `review_checks.m` | The reviewer's independent checks, with its own code |

## 2. The test sounds, and how we know their truth

| Set | Clips | What is in it |
|---|---|---|
| core | 168 | 4 voice ranges x 6 sounds (pure tone, vowels /a/ /i/ /u/, vibrato of 5.5 Hz and +-40 cents, a glide) x 7 noise versions (clean; white and pink noise at 30, 20 and 10 dB SNR) |
| level | 48 | 4 ranges x the vowel /a/ at -40, -30, -10 and -6 dBFS x clean, white 20 dB, pink 20 dB (the core set is at -20 dBFS) |
| room | 16 | /a/ and vibrato in 4 ranges, with echo of RT60 0.4 s and 1.0 s |
| intune | 12 | steady notes and vibrato exactly on the A440 scale, and steady notes 20.9 c flat, 4 ranges |
| lowedge | 3 | clean pure tone, /a/ and /u/ from 65 to 100 Hz |
| noiseonly | 2 | white and pink noise bursts from -40 to -6 dBFS, no tone |

In total 249 clips, 1118 s of sound, 66,570 frames: 42,208 voiced and 18,650 unvoiced (`test_signals/clips.csv`). The voice ranges are bass 82-330 Hz, tenor 130-440, alto 175-700 and soprano 260-1050 (`make_test_signals.m`). The vowels are made from glottal pulses through formant filters.

**Paired design.** The 7 noise versions of each core sound now sing the same notes: 24 of 24 core sounds. In the first test set this was 0 of 24, so every comparison between noise levels or rooms mixed in a different choice of notes (`review_checks.csv`; `work/original_results/review_checks_original_testset.csv`).

**Checks of the truth** (`review_checks.csv`, all pass):

| Check | Result | Limit |
|---|---|---|
| SNR measured back from the audio, white noise | largest error 0.06 dB | under 1 dB |
| SNR measured back, pink noise | 0.37 dB | under 1 dB |
| Level of clean clips measured back | 0.03 dB | under 0.25 dB |
| True pitch of 608 clean tone frames against a fitted sine | 0.00002 cents | under 0.1 |
| Timing of truth against pitch.js frames, on glides | -1.44 ms | under 4 ms (one hop is 16.7 ms) |
| pitch.js run again from scratch on 30 clips | 30 of 30 outputs byte-identical | all |

## 3. Results on the test sounds

### 3.1 Overall

All tone clips except the low-edge set: 41,536 voiced and 17,508 unvoiced frames (`metrics_summary.csv`, factor `overall`).

| Detector | Correct | Wrong (of pitches shown) | Recall | False alarms | Fine error, median | Fine error, 95th percentile |
|---|---|---|---|---|---|---|
| pitch.js | 99.07% | 0.93% | 100% | 2.19% | 0.31 c | 6.13 c |
| NCF | 94.90% | 0.10% | 94.99% | 0% | 3.93 c | 11.38 c |
| PEF | 86.71% | 8.73% | 94.99% | 0% | 22.66 c | 45.51 c |
| SRH | 78.36% | 17.51% | 94.99% | 0% | 2.24 c | 14.02 c |
| LHS | 77.02% | 18.92% | 94.99% | 0% | 6.06 c | 16.18 c |
| CEP | 64.63% | 31.96% | 94.99% | 0% | 11.65 c | 42.00 c |

NCF is the best MATLAB method (`best_matlab_method.json`). The MATLAB methods share their recall and false alarms because the voicing decision is the harmonic-ratio rule, not the method.

### 3.2 Noise (core set)

| Noise | pitch.js correct | pitch.js wrong | pitch.js false alarms | NCF correct | NCF wrong |
|---|---|---|---|---|---|
| clean | 99.93% | 0.07% | 0% | 96.56% | 0% |
| white 30 dB | 99.93% | 0.07% | 0% | 96.54% | 0% |
| white 20 dB | 99.88% | 0.12% | 0% | 96.29% | 0% |
| white 10 dB | 99.44% | 0.56% | 0% | 92.18% | 0% |
| pink 30 dB | 99.85% | 0.15% | 0% | 96.56% | 0% |
| pink 20 dB | 99.61% | 0.39% | 3.77% | 96.34% | 0% |
| pink 10 dB | 97.46% | 2.54% | 13.51% | 93.63% | 0.08% |

NCF has 0% false alarms in every row (`metrics_summary.csv`, factor `noise (core set)`).

### 3.3 Room echo (paired notes)

| Echo | pitch.js wrong | NCF wrong | pitch.js fine error, 95th percentile |
|---|---|---|---|
| none (RT60 0 s) | 0.23% | 0% | 4.35 c |
| small room (RT60 0.4 s) | 6.48% | 0.33% | 23.7 c |
| hall (RT60 1.0 s) | 11.09% | 2.76% | 25.9 c |

Source: `metrics_summary.csv`, factor `room (clean)`. 224 of pitch.js's 225 wrong room frames are an octave up (`pitchjs_mistakes.csv`). The 16 room clips differ a lot: from 0% to 24.4% wrong, worst for the tenor (`metrics_by_clip.csv`). With unpaired notes the first report had 0 / 11.88 / 9.38%, which does not even rise with the echo (`work/original_results/metrics_summary.csv`).

### 3.4 Voice ranges and sounds (core set)

| Range | pitch.js correct | NCF correct |
|---|---|---|
| bass | 99.70% | 82.50% |
| tenor | 98.53% | 99.56% |
| alto | 99.85% | 99.97% |
| soprano | 99.70% | 99.74% |

NCF loses bass frames to the voicing rule (recall 82.50%), not to wrong pitches (0% wrong). For pitch.js the hardest sound is vibrato (1.81% wrong, all octave errors); /i/ and /u/ have no wrong frames (`metrics_summary.csv`, factors `voice range` and `sound`).

### 3.5 Loudness

pitch.js gets every frame of /a/ right from -40 to -6 dBFS (100% correct). Its false alarms between notes with pink noise at 20 dB SNR grow with loudness: 0 / 0 / 2.36 / 14.19 / 11.82% at -40 / -30 / -20 / -10 / -6 dBFS. With white noise they stay at 0% (`metrics_summary.csv`, factor `level`).

### 3.6 Noise alone, and why pitch.js refused frames

On noise bursts with no tone, pitch.js gave a pitch on 13.16% of pink-noise frames (25 of 190) and 0% of white-noise frames; NCF on none (`metrics_summary.csv`, factor `noise only`). Of all 18,650 unvoiced test frames, pitch.js refused 72.2% at its noise gate, 24.6% for clarity under 0.5 and 1.05% for a pitch outside 65-1200 Hz; it accepted 2.19% (`pitchjs_reasons.csv`). On the real takes, by contrast, the gate refused only 5-7 frames per take (`feedback_model/work/*_pitchjs.csv`). In a real room the clarity cut-off does nearly all the work.

### 3.7 The low edge (clean, 65-100 Hz)

| True pitch | Pure tone: frames reported at about 1200 Hz | Sung /a/ correct | Sung /u/ correct | MATLAB voicing rule: frames voiced |
|---|---|---|---|---|
| 65 Hz | 100% | 85.7% (the rest: no pitch) | 82.1% (the rest: no pitch) | 0% |
| 70, 75, 80 Hz | 100% | 100% | 100% | 0% |
| 85 Hz | 82.1% | 100% | 100% | 0% |
| 90 Hz | 3.6% | 100% | 100% | 0% |
| 95 Hz | 0% | 100% | 100% | 0% |
| 100 Hz | 0% | 100% | 100% | 64-96% |

Source: `metrics_summary.csv`, factor `low edge` (28 voiced frames per sound and pitch). At 100 Hz NCF's pure-tone pitch is wrong on every frame. ALZONA's lowest part notes are F#2 = 92.5 Hz (Lupang Hinirang) and F2 = 87.3 Hz (Silent Night) (`alzona-final/source/harmony/*/contours.json`).

## 4. The two ways pitch.js goes wrong

pitch.js looks at lags 40 to 739 samples (1200 Hz down to 65 Hz at 48 kHz). It takes the **earliest** NSDF peak that reaches 90% of the highest one (`OCTAVE_TOLERANCE = 0.9` in pitch.js). `explain_pitchjs_failures.m` picks one failing frame of each kind, recomputes the NSDF with a MATLAB copy of `detectPitch`, checks that the copy gives the same answer, and draws `fig_pitchjs_failures.png`.

| Failure | Test sound | True pitch | pitch.js said | Lag chosen | True lag | Clarity |
|---|---|---|---|---|---|---|
| Search edge | `lowedge_low_sine_clean` | 85 Hz | 1200 Hz | 40 | 565 | 0.90 |
| Octave up | `room_tenor_vowel_a_clean_rt0p4` | 381.4 Hz | 764.8 Hz | 63 | 126 | 0.90 |

Source: `pitchjs_failure_frames.csv`. The MATLAB copy gave the same 1200 Hz and 764.8 Hz.

1. **Search edge.** A smooth low sound, or pink rumble, has an NSDF that is still falling from lag 0 when the search starts at lag 40. pitch.js counts that slope as a peak and reports about 1200 Hz. In the test set this caused 22 wrong sung frames in pink noise, 136 low-edge frames and 117 of the 384 false alarms (`pitchjs_mistakes.csv`).
2. **Octave up.** Echo weakens the fundamental. The peak at half the period then reaches 90% of the true peak and, being earlier, wins. 365 of the 388 wrong frames are octave-up errors; none is octave down (`pitchjs_mistakes.csv`).

Both kinds of error have a clarity of about 0.9, so no clarity cut-off can remove them. Only a change to the peak picking can.

## 5. The clarity cut-off

| Cut-off | False alarms (all unvoiced frames, with the noise bursts) | Recall | Wrong pitches shown | Real takes: agreed singing frames kept |
|---|---|---|---|---|
| 0.5 (today) | 2.24% | 100% | 0.93% | 100% |
| 0.6 | 0.66% | 99.998% | 0.93% | 98.88% |
| 0.65 | 0.27% | 99.98% | 0.93% | 98.27% |
| 0.7 | 0.06% | 99.95% | 0.93% | 97.58% |
| 0.75 | 0.01% | 99.87% | 0.94% | 94.63% |
| 0.8 | 0% | 99.81% | 0.93% | 85.18% |

Sources: `clarity_sweep.csv` (test sounds) and `real_takes_clarity.csv` (frames where pitch.js and NCF both hear a note within 50 cents of each other). On the test sounds the best balance of recall against false alarms (Youden's index, recall minus false-alarm rate) is at 0.70. Real voices are less clear than test voices, so 0.65-0.7 is the recommended range; 0.8 would drop 14.8% of real singing.

The 2.24% here and the 2.19% in section 3.1 use different frames (this one also counts the noise bursts). Do not mix them.

## 6. The real takes

`compare_real_takes.m` runs both detectors on the left channel of the four takes as saved (17,733 frames). There is no truth here, only agreement (`real_takes_agreement.csv`, all takes):

- pitch.js calls 79.3% of the frames voiced, NCF 37.6%; both 34.9%. They make the same voiced or unvoiced call on 52.8% of frames.
- Where both hear a note: within 50 cents of each other on 94.27%, an octave apart on 1.46% (pitch.js higher on 1.16%, lower on 0.29%), otherwise more than 50 cents apart on 4.27%. The median difference is 2.50 cents.
- Frames only pitch.js calls voiced are 44.5% of all frames. 2.55% of them are at the search edge. They are a little quieter (median -17.0 dBFS against -13.7) and their median harmonic ratio is 0.62, under MATLAB's 0.75 rule.
- On those pitch.js-only frames, NCF's own pitch (ignoring its voicing rule) agrees within 50 cents on 84.4%. Their clarity is lower (median 0.68 against 0.89), and they land on ALZONA's note less often than the agreed frames (50.5% against 79.8%) (`review_takes.csv`).

So the poor voicing agreement mostly measures MATLAB's strict voicing rule, not a fault of pitch.js.

## 7. The page's in-tune rule on test sounds

The page shows a note green when it is within 15 cents of the nearest A440 note, judged every frame (`intune_display.csv`, 800 voiced frames per sound over the 4 ranges):

| Test sound | Shown in tune: the live page | With a perfect detector | With pitch.js averaged over 11 frames (183 ms) |
|---|---|---|---|
| Steady note on A440 | 100% | 100% | 95.75% |
| Vibrato of +-40 cents centred on the note | 28.0% | 25.4% | 89.25% |
| Steady note 20.9 cents flat | 0% | 0% | 3.5% |

A singer with a good, centred vibrato is shown in tune on only about a quarter of the frames, even with a perfect detector. The problem is the rule, not the detector. An average over one vibrato cycle fixes most of it, but costs 4% on steady notes.

The last row was first read as a singer exactly on ALZONA's Lupang tuning. That reading is withdrawn: it is simply a singer 21 cents flat. pitch.js measures Lupang's part files at -0.5 / +5.5 / +5.0 / +8.0 cents (S / A / T / B), and only 50.9 / 46.5 / 41.5 / 36.5% of ALZONA's own notes are within 15 cents of A440 (`review_part_tuning.csv`). MATLAB's measure of the same files (`results/part_tuning.json`: -1.97 / +2.85 / +5.74 / +9.10) agrees within 2.6 cents.

## 8. What the review corrected

| First report | Now |
|---|---|
| pitch.js is the most accurate detector | pitch.js shows the most sung frames correctly (99.07% against NCF's 94.90%) and is about ten times finer (median 0.31 against 3.93 c). NCF is wrong less often when it answers (0.10% against 0.93%) and copes better with echo (2.76% against 11.09% wrong at RT60 1.0 s) |
| Room errors 0 / 11.9 / 9.4% | 0.23 / 6.48 / 11.09% with paired notes |
| The search-edge fault comes with low sounds and noise | It needs no noise: a clean pure tone at 80 Hz or below is always reported at about 1200 Hz. Sung vowels are right from 70 Hz up |
| A singer on ALZONA's Lupang tuning (-20.9 c) is never shown in tune | Withdrawn. -20.9 c comes from the parts' first notes only |
| Clarity cut-off 0.6-0.65 | 0.65-0.7, and it does not reduce wrong pitches |
| The real takes' left channel has ALZONA's leak removed | Found later: the backend left 52-66% of ALZONA in the saved left channel (`results/takes_summary.csv`), so the real-take comparison partly measures her voice |

## 9. Recommendations

For `pitch.js` (none of these was tested, because pitch.js must not be changed from here; `verify_pitch_detector.m` is ready to measure them):

1. **Search edge.** Only accept a peak that is a true local maximum inside the search range: skip a stretch that is still falling at lag 40, as McLeod's method does by taking peaks only after the NSDF first crosses zero. This targets the frames reported at about 1200 Hz (117 false alarms and 22 wrong sung frames in the test set, plus the low-edge tones).
2. **Octave up.** Make the earlier, half-period peak harder to win, for example a tolerance nearer 0.95 when the chosen peak sits at about half the best peak's lag, or prefer the octave of the last few frames. Then check that octave-down errors (0 today) do not appear.
3. **Clarity cut-off.** Raise it from 0.5 to about 0.65-0.7 (section 5).
4. **The noise gate.** Its cap of 0.012 means that in a loud, rumbling room (like a competition hall) only the clarity test blocks noise. On the real takes the gate refused only 5-7 frames per take. Fixes 1 and 3 help here without touching the gate.

For the page and the analysis:

5. **Judge in tune on a short average** (about one vibrato cycle, 180 ms) and **against ALZONA's tuning or her current note**, not single frames against A440. The display model and the deploy check study this: [`../../feedback_model/results/findings_feedback.md`](../../feedback_model/results/findings_feedback.md).
6. **For `singing_check.m`:** the harmonic-ratio rule hears no voiced frames below 100 Hz (section 3.7), so it is not suitable for a bass singer.

## 10. Limits

- The test voices are made by computer: no jitter, breath or consonants, and fixed adult formants. Real voices are less clear (section 6), so the best test-set cut-off (0.70) may be strict for real singing.
- The room model is simple, and there are only 16 room clips, which differ from 0% to 24.4% wrong. Treat the room figures as rough. With vibrato in a room, part of the large fine error comes from defining the truth as the dry pitch.
- MATLAB's voicing rule (harmonic ratio at least 0.75) is too strict for real singing and silent below 100 Hz. PEF, CEP, LHS and SRH were run at pitch.js's window and range, which may not be their best settings.
- The real takes have no truth, and their left channel as saved still holds most of ALZONA's leak.
- Not modelled: the browser's microphone path (automatic gain control, the analyser), the slower analysis `Sing.jsx` uses before it engages, and any change in the frame rate (60 per second assumed).
- The 11-frame average (183 ms) spans about one cycle of the test's 5.5 Hz vibrato (182 ms). Other vibrato rates and the delay after a note change were not measured.

## 11. How to reproduce

From Git Bash (one MATLAB session at a time; write MATLAB text in single quotes):

```
"/c/Program Files/MATLAB/R2026b/bin/matlab.exe" -batch "cd('C:/Users/Robotics/Documents/alzona-matlab'); run_all('pitch')"
```

This runs, in order (seconds on 20 Nov 2026, `results/quality/run_all_timing.csv`): `make_test_signals` 78, `verify_pitch_detector` 839 (most of it pitch.js in Node on new test sounds), `explain_pitchjs_failures` 11, `clarity_roc` 15, `compare_real_takes` 27 and `review_checks` 107. In total 1076 s, about 18 minutes, plus about 1.5 minutes for MATLAB to start.

- pitch.js's answers are kept in `pitch_verification/work/` and reused while the sound files are unchanged. To force a fresh run: `verify_pitch_detector(true)` or `compare_real_takes(true)`.
- pitch.js runs through `system()`: `node pitch_verification/tools/run_pitchjs_many.mjs <jobs.txt> 48000 3`, which calls the unchanged `tools/run_pitchjs.mjs` once per file.
- The unit tests `PitchMetricsTest` (the scores on a hand-made example) and `PitchjsBridgeTest` (MATLAB runs pitch.js on a known tone, on the same frames as `pitch()`) pass (`results/quality/test_results.xml`).

## Review (20 Nov 2026)

*This is the reviewer's section. The numbers in this file are the ones the review produced, so it needed no correction, except one note at the end.*

Checked: the frame clocks (truth, runner and `pitch()` frames all centred on the same sample), the voiced and unvoiced truth, the SNR and level definitions, the vibrato and glide truth, the score formulas (cents, gross pitch error, octave, recall, false alarm, correct), the clarity replay, the in-tune rule against `noteLabel`, and the conclusions.

Independent checks in `review_checks.m`, with its own code: SNR measured back from the audio within 0.37 dB, level within 0.03 dB, the true pitch of 608 clean tone frames within 0.00002 cents of a fitted sine, truth and pitch.js timing within 1.4 ms. pitch.js was run again from scratch on 30 clips: byte-identical output, and six reported numbers reproduced exactly.

**Bug fixed.** Every clip had its own random seed, so the noise, level and room versions of a sound sang different notes (0 of 24 paired). Comparisons across SNR and room were therefore confounded. Notes now come from one seed per voice range and sound, noise from one seed per clip, and everything was run again.

**Added.** A low-edge set (65-100 Hz, clean). `explain_pitchjs_failures.m` now picks its example frames from the data.

**Corrections to the conclusions.** (1) NCF makes fewer gross errors than pitch.js (0.10% against 0.93% of the pitches shown); pitch.js wins on fine accuracy and on frames right overall (99.07% against 94.90%). (2) The search-edge fault needs no noise: clean tones at 80 Hz or below are reported at 1200 Hz, but sung vowels are fine down to 65-70 Hz. (3) The -20.9 cent tuning is not what ALZONA plays: her Lupang part files measure -0.5 to +8 cents, and only 36-51% of their notes are within 15 cents of A440.

*Note added after the review:* the review wrote that ALZONA's lowest part note is F#2 = 92.5 Hz. That is Lupang Hinirang's bass. Silent Night's bass goes down to F2 = 87.3 Hz (`contours.json`). That lies between 85 Hz, where 82.1% of clean pure-tone frames are still reported at about 1200 Hz, and 90 Hz, where 3.6% are; sung vowels are right there (section 3.7). The take analysis later found that the saved left channel still holds 52-66% of ALZONA's leak, so the real-take agreement in section 6 is partly agreement on her voice.
