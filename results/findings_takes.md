# The four takes: what the take analysis found

*Updated 20 Nov 2026, after the review, the code-quality pass and the deploy check. Made by `singing_check.m`, `analyze_all_takes.m` and the building blocks in `takecheck/`.*

Every number below comes from a result file in `alzona-matlab/`. The file is named next to the number or under the table. Where an earlier report disagrees with a result file, the result file is right. The takes are named by the time they started: 16:00 (18 Nov 2026), 18:05, 18:08 and 18:10 (19 Nov 2026). Their full names are in `results/takes_summary.csv`.

See also: [`../README.md`](../README.md) (how to run everything), [`../TEACH_ME.md`](../TEACH_ME.md), the pitch detector findings ([`../pitch_verification/results/findings_pitch.md`](../pitch_verification/results/findings_pitch.md)) and the display findings ([`../feedback_model/results/findings_feedback.md`](../feedback_model/results/findings_feedback.md)).

## Words used here

- **Take**: one recording made on the robot page, a stereo WAV file in `alzona-final/recordings/analysis/`. The **left** channel is the singer's microphone, after the robot's backend has tried to take ALZONA's leak out (section 2.5). The **right** channel is ALZONA's harmony exactly as it went to her speaker.
- **Part**: one voice of a song: soprano (S), alto (A), tenor (T) or bass (B). ALZONA plays recorded part files (MP3). `contours.json` lists every note of every part: when it starts, how long it lasts and which note it is.
- **Cent**: 1/100 of a semitone. One piano key is 100 cents. A `+` means sharp (too high), a `-` means flat (too low).
- **A440**: concert pitch, where the note A4 is 440 Hz.
- **Tuning**: how many cents a whole recording sits above or below A440 (the median over its notes).
- **Median**: the middle value. Half of the values are above it and half below.
- **Leak**: ALZONA's voice going from her speaker into the singer's microphone.
- **Hold**: when the singer stops, the page pauses ALZONA's music and later resumes it from the same place. Everything after a hold is later in the take.
- **Offset**: take time minus song time. A take with holds has one offset for each stretch between holds (a **segment**).
- **Frame**: one short slice of sound that gets one pitch. The take analysis uses one frame every 10 ms.

## In short

- **The song is now lined up correctly, and this is tested.** Two takes had holds in them, so one offset could not fit the whole take. Each take is now split at its holds, and every segment is lined up to the sample. The right channel then matches ALZONA's part files with a waveform correlation of 0.994 to 0.99997, where 1 means identical (`results/<take>_check.json`, `segments`).
- **The first singer results mostly measured ALZONA.** 52-66% of the singer's channel was still ALZONA's voice (`results/takes_summary.csv`, `leak_share_before`). With it taken out, one take has too little singing to judge, and the part the singer sang changes in two takes.
- **ALZONA sings close to concert pitch.** Measured on her own part files, she sits at -0.90 c (Isang Mundo, soprano and alto), +1.58 c (Isang Mundo, alto) and +4.75 c (Lupang Hinirang, all four parts) (`results/takes_summary.csv`, `alzona_tuning_cents`). The -20.9 c in Lupang's manifest describes only the first note of each part.
- **The singer, on the clearest take (18:05, alto):** 47.6% of the notes would turn today's note name green (within 15 c of the nearest A440 note). 40.0 / 61.0 / 79.0% of the notes are within 15 / 25 / 50 c of ALZONA's tuning. On the notes they both sang, the singer is a median 7.1 c from ALZONA (`results/takes_summary.csv`).
- **ALZONA's own notes do not all pass a 15-cent test either.** Only 48-54% of her own notes are within 15 c of her own tuning (`results/<take>_check.json`, `alzona.within_15_of_tuning`).
- **Two starting tones are too low.** The tone the page plays before Lupang Hinirang is 27.4 c below ALZONA's soprano, and the one before Isang Mundo is 42.6 c below (`results/reference_tone.csv`).

## 1. What the take analysis does

`singing_check(wavPath, songDir, outDir, partsSung)` checks one take. `analyze_all_takes` runs it on all four takes and writes `results/takes_summary.csv` and `results/takes_summary.png`. For each take it does five things.

1. **Find where the song is in the take** (`takecheck/align_take.m`). It compares the right channel with the part files ALZONA played, finds the holds, and gives one offset per segment, to the sample.
2. **Check that with ALZONA's own pitch.** On the right channel, her sung pitch must land on the notes of her parts. Her **tuning** (the pitch the singer is really singing against) is measured on her part files alone (`takecheck/load_parts.m`).
3. **Take ALZONA's leak out of the singer's channel** (`takecheck/cancel_leak.m`). Then track the singer's pitch every 10 ms (`takecheck/track_pitch.m`) and keep only the frames that are clearly sung.
4. **Judge every note.** For each note of each part, take the singer's median pitch over the middle of the note (20% to 85% of its length, because a voice slides at the start and the end). Express it in cents from the note, with whole octaves taken away. The part sung is the one with the smallest **spread** (the median distance of the singer's notes from that part's notes). A part only counts if the singer is heard on at least 30% of its notes (`singing_check.m`).
5. **Score each note three ways:** against the target note at A440; against ALZONA's tuning; and, where ALZONA played the same part, against her own pitch on that very note in her part file.

The output for each take is `results/<take>_check.json` (every note) and three pictures: `_check.png`, `_align.png` and `_tuning.png`.

## 2. Eight measurement mistakes, found and fixed

The first version had eight problems. They were found by the authors, the reviewer and the unit tests. Each one is fixed, and each fix is checked.

### 2.1 Holds (`takecheck/align_take.m`)

- **Problem.** The page pauses ALZONA when the singer pauses (`harmonyPlayer.js`, hold and resume). After a hold, the song is later in the take. The old code used one offset for the whole take, so in two takes half of the song was lined up wrong. The alignment match was only 0.214 and 0.306 in those takes (`results/takes_summary.csv`, `alignment_before`). The **match** is the envelope agreement: how well the rise and fall of loudness on the right channel follows the part files (1 = identical).
- **Fix.** Compare 6-second windows at every offset. Find the best chain of offsets, where the offset may only stay the same or jump later. A Viterbi search does this (a method that finds the best path step by step, so one window that looks like a repeated phrase cannot pull the answer away). Then line up each segment to the sample by matching the waveforms, and place the hold in 20 ms steps.
- **Proof.** A fake take with a 0.137 s delay and a 0.35 s hold at 30 s, with noise 10 dB below the music: both offsets are found with 0 ms error. The old method gives one offset that is 353 ms wrong before the hold (`results/alignment_selftest.csv`). A second test makes holds exactly as the robot's player does (60 ms fades, the real jumps, two holds 30 ms apart): all 328 notes of each fake take get the right offset (`results/player_hold_selftest.csv`).

### 2.2 Only the parts ALZONA played (`singing_check.m`, 4th argument)

- **Problem.** The old code lined the take up against the sum of all the song's parts, even when ALZONA played only one.
- **Fix.** The parts come from the take's own `.json` file (its `parts`). They are passed as the optional 4th argument.
- **Proof.** A fake alto-only take matches 0.725 against the alto alone, but only 0.356 against soprano + alto (`results/alignment_selftest.csv`).

### 2.3 MP3 decoding (`takecheck/load_parts.m`)

- **Problem.** MATLAB reads Lupang Hinirang's `alto.mp3` one MP3 frame later than the browser does (`takecheck/load_parts.m`). Of Lupang's four part files it is the only one with a constant-bitrate ("Info") header. One MP3 frame is 1152 samples, about 26 ms. Bahay Kubo's two part files also have that header; they stay in line with each other, so nothing is cut there (`results/part_tuning.json`, `cut_frames` 0).
- **Fix.** Every part should sit at the same place against its own notes in `contours.json`. As MATLAB decodes them, Lupang's parts sit 22 / 52 / 22 / 30 ms (S / A / T / B) after their notes. So the alto is one frame late, and that frame is cut (`results/part_tuning.json`, `contour_lag_ms` and `cut_frames`).
- **Proof.** After the cut, each of the four parts lines up with the right channel at 0 ms (`results/2026-11-19_18-10-46_Lupang-Hinirang_soprano-alto-tenor-bass_check.json`, `part_offsets_ms`). The waveform correlation is 0.99997.

### 2.4 The resolution of MATLAB's `pitch()` (`takecheck/track_pitch.m`)

- **Problem.** `pitch()` only answers whole-sample periods. At 48 kHz that is a 9-cent step at middle C and a 19-cent step at C5 (`takecheck/track_pitch.m`). That is too coarse to judge a 15-cent rule.
- **Fix.** Each frame is refined with a parabola through the autocorrelation around `pitch()`'s answer. The browser's `pitch.js` uses the same trick.
- **Proof.** On 60 test notes of known pitch, `pitch()` alone is off by a median 3.04 c (worst 16.43 c). Refined, it is off by a median 0.01 c (worst 0.10 c). 53 of the 60 notes were measured; the 7 missed are all at or below 102.1 Hz (`results/pitch_resolution.csv`; see Limits).

### 2.5 ALZONA's leak (`takecheck/cancel_leak.m`)

- **Problem.** The robot's backend (`recordings.py`, `remove_leak`) subtracts ALZONA's signal with **one** volume factor. A room does more than change the volume: it delays the sound and changes its colour. After the backend, 54.6 / 62.0 / 66.0 / 52.2% of the singer's channel was still ALZONA (takes 16:00 / 18:05 / 18:08 / 18:10; `results/takes_summary.csv`, `leak_share_before`). In the 16:00 take the backend's line-up was 19 ms off, its factor came out negative and was set to 0, so nothing was removed at all (`review/results/leak_gain_check.csv`: one gain left -0.100, strongest filter tap at -18.9 ms).
- **Fix.** Estimate the room's filter from speaker to microphone over the whole take, pass the right channel through it, and subtract the result.
- **Proof.** Fake singer channels were made with a known leak, once with the singer doubling ALZONA (unison) and once in harmony. The leaky channel moves the singer's notes by a median 18.5 c (unison) and 221.3 c (harmony). After `cancel_leak` they move by 0.96 c and 0.87 c, with 1.1% and 1.2% of the leak left (`results/leak_selftest.csv`). On the real takes the leak drops to 0.19 / 1.11 / 0.24 / 0.13% of the channel (`results/takes_summary.csv`, `leak_share_after`). If the filter is refitted every 2 s, 0.8 / 1.6 / 1.6 / 2.1% is left (`drift_share_after`), so the room hardly changed during a take.
- **Corrected claim.** The first report said the leak was up to 9.3 times louder than ALZONA's output. 9.3 is one tap of the fitted filter (`leak_gain`), not the loudness. The leak was 0.53 / 1.30 / 1.21 / 1.23 times as loud as the right channel (`review/results/leak_gain_check.csv`, `loudness_ratio`).

### 2.6 The song's lag: 12 ms and 26 ms (`takecheck/load_parts.m`)

- **Problem.** `contours.json` marks each note a little before it is heard in the part file: 12 ms in Isang Mundo and 26 ms in Lupang Hinirang (`results/<take>_check.json`, `song_lag_ms`). The first version measured this lag but never used it.
- **Fix.** Every note window is moved later by the song's lag.
- **Proof.** Shift the alignment from -300 to +300 ms and count how many of ALZONA's sung frames land on her notes. The best shift was +20 / +10 / +20 / +30 ms before this fix. It is now 0 / 0 / +10 / 0 ms (`review/results/takes_before_after.csv`, `pitch_peak_shift_ms`).

### 2.7 ALZONA's tuning from her part files (`singing_check.m`, `takecheck/load_parts.m`)

- **Problem.** ALZONA's tuning was measured on the right channel. When several parts sound together, the pitch tracker is pulled by the other voices. On the same notes, the right channel and the part file differ by a median 0.97 c with one part, 5.93 c with two parts and 21.01 c with four (`review/results/same_note_check.csv`).
- **Fix.** The right channel IS the part files, sample for sample. So her tuning is now measured on each part file alone, note by note, and the median over all her notes is used.
- **Result.** -0.90 / +1.58 / -0.90 / +4.75 c (`results/takes_summary.csv`, `alzona_tuning_cents`), not -2.13 / +1.17 / -2.32 / +9.42 c as first reported (`review/results/takes_before_after.csv`).

### 2.8 The last note of every part (`takecheck/cents_to_note.m`)

- **Problem.** Found while writing the unit tests (`tests/CentsMathTest.m` now checks it). MATLAB's `interp1` with `'previous'` gives NaN after the last point, so the last note of every part was never counted.
- **Fix.** `discretize` is used instead.
- **Effect.** Only the check of ALZONA's frames on her notes moved: 59.1 / 57.4 / 58.7 / 78.4% became 59.4 / 57.6 / 58.9 / 80.0% (`results/quality/regeneration_check.csv` lists every file that changed; `results/takes_summary.csv`, `on_her_notes_after`).

### Alignment, take by take

| Take | ALZONA played | Holds found (song time, s) | Holds the robot logged (song time, s) | Offsets per segment (s) | Match: one offset -> segments | Waveform correlation per segment | ALZONA's frames on her notes: one offset -> segments |
|---|---|---|---|---|---|---|---|
| 16:00 Isang Mundo | S+A | none | none | -0.0920 | 0.886 -> 0.886 | 0.998 | 59.4% -> 59.4% |
| 18:05 Isang Mundo | A | 22.795 | 22.75 | -0.1154, +0.1339 | 0.214 -> 0.730 | 0.997, 0.997 | 44.7% -> 57.6% |
| 18:08 Isang Mundo | S+A | 22.847, 56.243 | 22.76 and 22.79, 56.13 | -0.1273, +0.0567, +0.1674 | 0.306 -> 0.793 | 0.998, 0.998, 0.994 | 46.7% -> 58.9% |
| 18:10 Lupang Hinirang | S+A+T+B | none | none | -0.4638 | 0.327 -> 0.655 | 0.99997 | 78.0% -> 80.0% |

Sources: `results/takes_summary.csv` (`alignment_before`, `alignment`, `on_her_notes_before`, `on_her_notes_after`), `results/<take>_check.json` (`segments`), `review/results/hold_gap_notes.csv` (holds the robot logged). Lupang's better match comes from the MP3 fix (2.3), not from holds.

- Each hold put the rest of the song later in the take: by 249 ms (18:05), and by 184 ms and 111 ms (18:08) (differences of the offsets above).
- The holds were found 45-113 ms after the robot logged them. No note starts in that gap: the next notes start at 23.582, 23.582 and 56.482 s (`review/results/hold_gap_notes.csv`).
- The first offset can also be predicted from the player's own timing (0.060 s + the backend's lag - the lead-in). It matches the offset found within +12.0 / +11.6 / +11.7 / -12.8 ms (`review/results/offset_vs_player.csv`). This confirms the sign of the offset and the lead-in handling.

## 3. ALZONA's own tuning

| Take | ALZONA played | Her tuning from her part files (the reference) | Measured on the right channel | First report (right channel, before the fixes) | Her notes within 15 / 25 / 50 c of her tuning |
|---|---|---|---|---|---|
| 16:00 | S+A | -0.90 c | -0.78 c | -2.13 c | 54.3 / 79.1 / 97.2% (326 of 328 notes measured) |
| 18:05 | A | +1.58 c | +1.62 c | +1.17 c | 53.2 / 80.4 / 98.7% (158 of 158) |
| 18:08 | S+A | -0.90 c | -0.79 c | -2.32 c | 54.3 / 79.1 / 97.2% (326 of 328) |
| 18:10 | S+A+T+B | +4.75 c | +8.43 c | +9.42 c | 48.2 / 72.5 / 97.1% (652 of 717) |

Sources: `results/takes_summary.csv` (`alzona_tuning_cents`, `alzona_tuning_take_cents`, `alzona_notes_measured`, `alzona_notes`), `review/results/takes_before_after.csv` (first report), `results/<take>_check.json` (`alzona.within_15_of_tuning` and the 25 and 50 c versions).

**Every part of every song.** `takecheck/measure_part_tuning.m` measures each part file the same way and writes `results/part_tuning.json` (cents from A440; notes measured of notes in the part):

| Song | Soprano | Alto | Tenor | Bass | All parts |
|---|---|---|---|---|---|
| Lupang Hinirang | -1.97 (206 of 212) | +2.85 (166 of 177) | +5.74 (135 of 147) | +9.10 (145 of 181) | +4.75 (652 notes) |
| Silent Night | +7.55 (177 of 182) | +4.94 (181 of 188) | +4.46 (159 of 165) | +11.05 (102 of 156) | +6.01 (619) |
| Bahay Kubo | +2.03 (53 of 54) | +0.22 (40 of 40) | - | - | +0.36 (93) |
| Isang Mundo, Isang Awit | -1.83 (168 of 170) | +1.58 (158 of 158) | - | - | -0.90 (326) |

For Lupang Hinirang and Isang Mundo these equal `alzona.file_tuning_by_part` in the take files to the last digit (`results/<take>_check.json`).

**The manifest's -20.9 c.** Lupang's `manifest.json` gives `tuning_cents_vs_a440` = -20.9. It equals the mean of the four parts' starting pitches (`start_hz`) against A440: -29.4 / -21.1 / -17.2 / -16.0 c (`results/2026-11-19_18-10-46_..._check.json`, `manifest_start_cents`). Over all their notes, the parts sit at -1.97 to +9.10 c. So -20.9 is 18.9 c below her soprano and 25.7 c below all four parts (`results/reference_tone.csv`). The comment in `Leader.jsx` that the takes sit about 21 cents below concert pitch comes from this figure. It is not true of her part files.

**The starting tone.** Before a song, `Leader.jsx` plays a tone so the singer can find the first note. It is the soprano's `start_hz` from the manifest. `takecheck/reference_tone_check.m` compares it with ALZONA's soprano (`results/reference_tone.csv`). The note the tone stands for is the A440 note nearest the tone, where the soprano first sings it:

| Song | Tone the page plays | Note the tone stands for (length) | Tone against that note at her soprano tuning | That note as ALZONA first sings it (vs A440) | Tone that would match her |
|---|---|---|---|---|---|
| Lupang Hinirang | 385.4 Hz | G4, 0.6 s | -27.4 c | +6.1 c | 391.5 Hz |
| Silent Night | 351.2 Hz | F4, 0.58 s | +2.2 c | +13.2 c | 350.8 Hz |
| Bahay Kubo | 523.6 Hz | C5, 0.96 s | -0.9 c | +23.1 c | 523.9 Hz |
| Isang Mundo, Isang Awit | 255.0 Hz | C4, 0.17 s | -42.6 c | -23.6 c | 261.3 Hz |

The two low tones are not explained by a flat first note. Lupang's first G4 is +6.1 c. Isang Mundo's first C4 is short (0.17 s) and flat (-23.6 c), but the tone is still 20.8 c below it (`tone_vs_start_note_measured`). The tone was taken as the median over the first second of singing, which includes the slide up into the first note. Over that second, Lupang's soprano is 19.3 c below its G4 and Isang Mundo's is 37.8 c below its C4 (`results/reference_tone.csv`, `first_second_cents_vs_start_note`). Against her tuning over all parts in a take, the tones are -34.1 c (Lupang) and -43.5 / -46.0 c (Isang Mundo) (`results/<take>_check.json`, `reference_tone`).

## 4. The singer

### 4.1 How much of the singer's channel was the singer

| Take | Share of the singer's channel that is ALZONA: as saved -> after `cancel_leak` | Clearly sung frames of 10 ms: before -> after | Clear singing after |
|---|---|---|---|
| 16:00 | 54.6% -> 0.19% | 1745 -> 547 | 5.5 s |
| 18:05 | 62.0% -> 1.11% | 3984 -> 3073 | 30.7 s |
| 18:08 | 66.0% -> 0.24% | 3536 -> 2764 | 27.6 s |
| 18:10 | 52.2% -> 0.13% | 1448 -> 1216 | 12.2 s |

Source: `results/takes_summary.csv` (`leak_share_before`, `leak_share_after`, `singer_frames_before`, `singer_frames_after`; seconds = frames x 10 ms).

### 4.2 The results

| Take | Part the singer sang (spread; runner-up) | Notes heard | Singer's tuning vs A440 | Within 15 c of the nearest A440 note (today's page) | Within 15 c of the target note at A440 | Within 15 / 25 / 50 c of ALZONA's tuning | Singer vs ALZONA on the same note (median) |
|---|---|---|---|---|---|---|---|
| 16:00 Isang Mundo (ALZONA S+A) | no verdict: heard on 19 of 170 soprano and 22 of 158 alto notes, under the 30% needed | - | - | - | - | - | - |
| 18:05 Isang Mundo (ALZONA A) | alto (19.1 c; soprano 175.3 c) | 105 of 158 | +2.50 c | 47.6% | 41.0% | 40.0 / 61.0 / 79.0% | 7.1 c (105 notes) |
| 18:08 Isang Mundo (ALZONA S+A) | alto, but soprano is almost as close (29.7 c; soprano 32.4 c): undecided | 105 of 158 | +11.27 c | 42.9% | 29.5% | 30.5 / 49.5 / 59.0% | 23.8 c (105 notes) |
| 18:10 Lupang Hinirang (ALZONA S+A+T+B) | soprano, loosely (81.8 c; bass 173.2 c) | 95 of 212 | +9.78 c | 32.6% | 16.8% | 15.8 / 27.4 / 42.1% | 62.6 c (92 notes) |

Sources: `results/takes_summary.csv` (`singer_sang`, `part_spread_cents`, `runner_up`, `runner_up_spread_cents`, `notes_heard`, `notes`, `tuning_vs_a440_cents`, `within_15_nearest_a440`, `within_15_a440`, `within_15_alzona`, `within_25_alzona`, `within_50_alzona`, `median_error_vs_alzona_note`, `notes_vs_alzona_note`); 16:00 notes heard from `results/2026-11-18_16-00-12_..._check.json` (`summary.<part>.notes_sung`).

The column for today's page and the column for the target note differ because the page judges the **nearest** semitone. A wrong note sung on pitch is green on the page, but not in the target-note column.

### 4.3 Take by take

- **16:00 Isang Mundo: no verdict.** 54.6% of the singer's channel was ALZONA, and the backend removed nothing. Once the leak is taken out, only 5.5 s of clear singing is left. The old result (soprano, 76% of notes within 50 c, `results/takes_summary_v1.csv`) was mostly ALZONA.
- **18:05 Isang Mundo: the clearest take.** One hold. The singer clearly sang alto, the part ALZONA played. 47.6% of the notes would be green on today's page; 40.0% are within 15 c of ALZONA's tuning. On the same notes the singer is 7.1 c from ALZONA. With the leak left in, this figure read 2.5 c (`no_cancel_error_vs_alzona_note`): that was the leak matching itself.
- **18:08 Isang Mundo: undecided part.** Two holds. Alto fits best, but soprano is almost as close (29.7 c against 32.4 c). The two lines share many notes. The singer's figures here are fragile: moving the note windows by 12 ms (fix 2.6) changed the singer's tuning from +4.35 to +11.27 c (`review/results/takes_before_after.csv`). On the 63 notes the old and the new measure both saw, the singer is 8.3 c from ALZONA's note (`review/results/same_note_check.csv`).
- **18:10 Lupang Hinirang: a weak measurement.** No holds; the match rose from 0.327 to 0.655 after the MP3 fix. Soprano fits best, but loosely (81.8 c spread, only 42.1% of notes within 50 c of ALZONA). Only 12.2 s of clear singing was captured. This is not a verdict on the singer.

### 4.4 Before and after the fixes

| Take | First version (`results/takes_summary_v1.csv`) | Now (`results/takes_summary.csv`) |
|---|---|---|
| 16:00 | soprano, 75 notes heard, spread 19.2 c, 76% within 50 c | no verdict (too little of the singer) |
| 18:05 | alto, 133 notes, spread 20.8 c, tuning +4.42 c | alto, 105 notes, 19.1 c, +2.50 c |
| 18:08 | soprano, 110 notes, 39.3 c, -7.36 c | alto (soprano close), 105 notes, 29.7 c, +11.27 c |
| 18:10 | alto, 92 notes, 24.5 c, +13.71 c | soprano, 95 notes, 81.8 c, +9.78 c |

The old singer numbers were measured through the leak and with the coarse `pitch()` steps. Do not quote them.

## 5. Self-tests and unit tests

| Check | What it shows | Result | File |
|---|---|---|---|
| `takecheck/pitch_resolution_check` | `track_pitch` is exact on known notes | refined: median 0.01 c, worst 0.10 c, on 53 of 60 notes | `results/pitch_resolution.csv` |
| `takecheck/alignment_selftest` | `align_take` finds a known delay and hold | 0 ms error; the old method is 353 ms wrong | `results/alignment_selftest.csv` |
| `takecheck/player_hold_selftest` | holds made the way ALZONA's player makes them | 328 of 328 notes right in both fake takes; the hold is placed 73-125 ms late, inside the rest | `results/player_hold_selftest.csv` |
| `takecheck/leak_selftest` | `cancel_leak` removes the leak, not the singer | notes move 0.96 c (unison) and 0.87 c (harmony); 1.1% and 1.2% of the leak left | `results/leak_selftest.csv` |
| `review/leak_gain_check` | how loud the leak was, and what one volume factor leaves | 0.53-1.30 times the right channel; in three takes no single factor is left to remove (0.000-0.004); 16:00 nothing removed | `review/results/leak_gain_check.csv` |

Each self-test stops `run_all` with an error if it fails. All of them were run again by `run_all('takes')` on 20 Nov 2026 (`results/quality/run_all_timing.csv`) and gave identical files (`results/quality/regeneration_check.csv`).

**Unit tests** (`tests/`, `matlab.unittest`): `CentsMathTest` (7 tests), `AlignTakeTest` (4), `SingingCheckTest` (7, a whole fake take with a known delay, part, tunings and leak), `TrackPitchTest` (2), `CancelLeakTest` (2) and `PartTuningTest` (3, part files made 7 c sharp and 3 c flat). All pass (`results/quality/test_results.xml`). The tests run every line of `align_take.m`, `cancel_leak.m`, `track_pitch.m` and `cents_to_note.m`, 311 of 315 lines of `singing_check.m` and 40 of 41 of `load_parts.m` (`results/quality/coverage.xml`).

## 6. What this means for the robot page

1. **Leak removal in the backend.** One volume factor cannot remove a room's delayed, coloured copy of ALZONA. After the backend, 52-66% of the singer's channel was still her (`results/takes_summary.csv`), and in 16:00 nothing was removed (`review/results/leak_gain_check.csv`). A fitted room filter, as in `takecheck/cancel_leak.m`, leaves 0.1-1.1%.
2. **Starting tone.** Play 391.5 Hz instead of 385.4 Hz before Lupang Hinirang, and 261.3 Hz instead of 255.0 Hz before Isang Mundo (`results/reference_tone.csv`). Silent Night and Bahay Kubo are already within 2.2 c. This is the team's decision; MATLAB did not change any manifest.
3. **Do not use -20.9 c as Lupang's tuning**, and correct the comment in `Leader.jsx` that the takes sit about 21 cents below concert pitch. Use ALZONA's measured tuning from `results/part_tuning.json`.
4. **Judge against ALZONA, and against the note the singer should sing.** See [`../feedback_model/results/findings_feedback.md`](../feedback_model/results/findings_feedback.md). The display that went onto the robot page on 20 Nov 2026 already uses her measured tuning.
5. **Holds move the song.** Each hold put the rest of the song 111-249 ms later in the take. Anything that compares a take with the score must follow the holds.
6. **Record new takes** with the singer close to the microphone and louder than the speaker, ALZONA on a different part from the singer, and automatic gain control kept off. Two of the four takes have little clean singing (5.5 s and 12.2 s, section 4.1): one gives no verdict and the other only a weak one.

## 7. Limits

- Only four takes, from two days (18 and 19 Nov 2026). Only three give a verdict on the singer; the 18:08 part choice is undecided and 18:10 is weak.
- Singer figures move by several cents with small changes (18:08: +4.35 -> +11.27 c after a 12 ms shift, `review/results/takes_before_after.csv`). Treat them as rough.
- Very low notes are not measured. A frame only counts as clearly sung if its harmonic ratio (how much of the sound is a clean tone) is above 0.75 and it is loud enough (`takecheck/track_pitch.m`). In the self-test, no note at or below 102.1 Hz was measured; the lowest note measured was 104.8 Hz (`results/pitch_resolution.csv`). ALZONA's lowest notes are below that: F#2 (92.5 Hz) in Lupang Hinirang and F2 (87.3 Hz) in Silent Night (`alzona-final/source/harmony/*/contours.json`). This explains only part of the missing bass notes: 13 of Lupang's 181 bass notes and 11 of Silent Night's 156 are at or below 102.1 Hz (`contours.json`), but 36 and 54 bass notes were not measured (`results/part_tuning.json`: 145 of 181, 102 of 156). The other misses are not broken down here.
- ALZONA's tuning in Lupang is only good to a few cents. Her four part files span 11 c (soprano -1.97 to bass +9.10, `results/part_tuning.json`), and the right channel reads +8.43 c against +4.75 c from the files (`results/takes_summary.csv`).
- Holds are searched within 8 s of the whole-take offset, with 6-second windows taken every second (`takecheck/align_take.m`). Holds very close together come out as one: 18:08's two logged holds, 30 ms apart, were found as one (`review/results/hold_gap_notes.csv`). A hold in the last seconds of a take could be missed. Where in its silence a hold sits cannot be told from silence (`tests/AlignTakeTest.m`), so a note starting inside that silence would get the earlier offset. In these takes no note does.
- The leak cancellation assumes the room stays the same through a take. Refitted every 2 s, 0.8-2.1% of the leak is left (`drift_share_after`), so it held here.
- Everything here is per note, on the middle 20-85% of each note. The live page judges every frame; that is studied in [`../feedback_model/results/findings_feedback.md`](../feedback_model/results/findings_feedback.md).
- Even with the right alignment, only 58-80% of ALZONA's own sung frames land on her notes (`on_her_notes_after`). This check is used for its best shift (0 / 0 / +10 / 0 ms), not for its level.

## 8. How to reproduce

From Git Bash (one MATLAB session at a time; MATLAB takes about 1.5 minutes to start; write MATLAB text in single quotes):

```
"/c/Program Files/MATLAB/R2026b/bin/matlab.exe" -batch "cd('C:/Users/Robotics/Documents/alzona-matlab'); run_all('takes')"
```

This runs, in order (seconds on 20 Nov 2026, `results/quality/run_all_timing.csv`): `pitch_resolution_check` 11, `alignment_selftest` 22, `leak_selftest` 59, `player_hold_selftest` 17, `review/leak_gain_check` 30, `analyze_all_takes` 318, then the reviewer's Node scripts `compare_before_after.mjs`, `same_note_check.mjs` and `hold_gap_notes.mjs` (under 1 s each). In total 458 s, about 7.6 minutes.

ALZONA's tuning for every song and the starting-tone check (part of stage 4, `run_all('deploy')`; 87 s and 28 s, `run_all.m`):

```
"/c/Program Files/MATLAB/R2026b/bin/matlab.exe" -batch "cd('C:/Users/Robotics/Documents/alzona-matlab/takecheck'); T = measure_part_tuning; reference_tone_check(T);"
```

One take, in MATLAB, from the `alzona-matlab` folder:

```matlab
alz = 'C:/Users/Robotics/Documents/alzona-final';
S = singing_check([alz '/recordings/analysis/2026-11-19_18-05-36_Isang-Mundo-Isang-Awit_alto.wav'], ...
    [alz '/source/harmony/isang-mundo'], 'results', {'alto'});
```

The unit tests: `buildtool test`, or `runtests('tests')` without coverage. MATLAB only reads `alzona-final`; nothing here writes to it.

## Review (20 Nov 2026), brought up to date

*This is the reviewer's section. It is kept as written where it still holds. Notes in italics mark what changed after the review.*

Checked: the alignment, the sign of the offset, the lead-in, the MP3 cut, ALZONA's tuning, the leak and the live-rule column. Two bugs fixed, two claims corrected, and `analyze_all_takes` run again (`results/takes_summary.csv`; before and after in `review/results/takes_before_after.csv`).

**Holds up**

- **Alignment.** The new test `takecheck/player_hold_selftest.m` makes holds the way `harmonyPlayer.js` does: a 60 ms faded tail, a fade-in 60 ms after resume, a negative start offset, the real jumps of 0.09-0.25 s, and two holds 30 ms apart. All 328 notes of both fake takes get their offset to the sample. The hold's position lands 73-125 ms late, inside the rest, so the 23 ms of the first self-test applies only to clean silence. In the real takes no note starts between the logged and the found hold (`review/results/hold_gap_notes.csv`).
- **Offset sign and lead-in.** The predicted first offset (0.060 s + lag_ms - lead_in) matches the one found within 11.6-12.8 ms in all four takes (`review/results/offset_vs_player.csv`).
- **MP3 cut.** Each part on its own lines up with the right channel at 0 ms.

**Fixed**

1. **Note windows.** `contours.json` marks notes 12 ms (Isang Mundo) and 26 ms (Lupang) before they are heard. The lag was measured but never applied. `load_parts` now returns `song_lag_s`, and every window and `t_take` moves by it. ALZONA's pitch scan now peaks at 0 / 0 / +10 / 0 ms (it was +20 / +10 / +20 / +30).
2. **ALZONA's tuning** is now measured on her solo part files. The right channel IS those files, and in a mix the other parts pull the tracker. On the same notes, take and file values differ by 0.97 c (1 part), 5.9 c (2 parts) and 21.0 c (4 parts) (`review/results/same_note_check.csv`). The same-note comparison now uses the file note too.

**Corrected claims**

- **Leak.** It was 0.53 / 1.30 / 1.21 / 1.23 times ALZONA's level, not up to 9.3 times (9.3 is one filter tap). In three takes no single gain is left to remove (0.000-0.004). In 16:00 the gain was clamped to 0 (line-up 19 ms off), so nothing was removed (`review/results/leak_gain_check.csv`). The comment in `cancel_leak.m` is corrected.
- **Live-rule column.** It measured the distance from the target note. The page judges the nearest semitone: 47.6 / 42.9 / 32.6% of notes (new column `within_15_nearest_a440`).

**Numbers that changed**

- **ALZONA's tuning:** -0.9 / +1.6 / -0.9 / +4.8 c (Lupang files: S -2.0, A +2.9, T +5.7, B +9.1).
- **ALZONA's notes within 15 / 25 / 50 c of her tuning:** 54 / 79 / 97% (S+A), 53 / 80 / 99% (alto), 48 / 73 / 97% (Lupang).
- **Reference tone against ALZONA:** Lupang -34.1 c; Isang Mundo -43.5 / -46.0 c. *Later, `results/reference_tone.csv` measured the tones against her soprano part, which the tone is taken from: Lupang 27.4 c low and Isang Mundo 42.6 c low. The reviewer's figures are against her tuning over all the parts in each take; both are right for what they measure.*
- **18:05:** alto (19.1 c against soprano 175.3 c), 105 notes, +2.5 c; against ALZONA 40.0 / 61.0 / 79.0%; same note 7.1 c.
- **18:08:** alto 29.7 c against soprano 32.4 c, so effectively undecided; 105 notes, +11.3 c (the 12 ms shift alone moved it 7 c); against ALZONA 30.5 / 49.5 / 59.0%; same note 23.8 c on 105 notes (8.3 c on the 63 the old measure saw).
- **18:10:** soprano 81.8 c (runner-up bass 173.2 c), 95 notes, +9.8 c; against ALZONA 15.8 / 27.4 / 42.1%; same note 62.6 c on 92 notes (the old 28.2 c was on 32 notes).

**Not re-run by the reviewer:** `pitch_resolution_check`, `alignment_selftest`, `leak_selftest` (the part audio they use did not change). *They were run again by `run_all('takes')` on 20 Nov 2026 and gave identical CSVs (`results/quality/regeneration_check.csv`).*

*After the review:*

- *`cents_to_note.m` now counts the last note of every part. ALZONA's frames on her notes went from 59.1 / 57.4 / 58.7 / 78.4% to 59.4 / 57.6 / 58.9 / 80.0%; the regeneration check shows that only this check and the pictures drawn from it changed (`results/quality/regeneration_check.csv`).*
- *ALZONA's tuning for every part of all four songs is now in `results/part_tuning.json` (`takecheck/measure_part_tuning.m`). It equals the take files' `file_tuning_by_part` exactly, and the starting tones are checked against it in `results/reference_tone.csv`.*
