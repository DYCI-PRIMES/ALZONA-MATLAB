function R = review_checks(tag)
%REVIEW_CHECKS  A second, independent look at the pitch-detector verification in this folder.
%   R = review_checks()       check the current test set and results
%   R = review_checks(tag)    the same, and the file names end in _<tag>
%   Run after run_all (about 6 minutes: pitch.js runs again on 30 test
%   clips, on the right channel of the 4 takes and on ALZONA's 4 Lupang
%   Hinirang part files):
%     matlab -batch "cd('C:/Users/Robotics/Documents/alzona-matlab/pitch_verification'); review_checks"
%
%   Written by the reviewer with its own code instead of the helpers the
%   other scripts share, so that a mistake in those helpers cannot hide here.
%     truth      Is the right answer right? Every core sound must have the
%                same notes in all 7 noise versions; the SNR and the level
%                measured back from the audio must match clips.csv; the true
%                pitch of the clean sine clips must match a sine fitted to
%                the very same 2048 samples; the truth and pitch.js's frames
%                must line up in time.
%     reproduce  pitch.js run again from nothing, straight through the team's
%                runner ../tools/run_pitchjs.mjs, on 30 clips: are its frames
%                identical to the cached ones, and do reported numbers come
%                out the same when they are recomputed here?
%     takes      Where only pitch.js hears a note in a real take: does MATLAB's
%                own NCF pitch agree there (ignoring harmonicRatio), and is it
%                ALZONA leaking through (pitch.js on the RIGHT channel)?
%     tuning     ALZONA's Lupang Hinirang part files measured with pitch.js
%                against contours.json: are they 20.9 cents flat, as
%                manifest.json says?
%   Writes to results/: review_checks.csv (one row per check: the value
%   measured, the value it should have, pass 1/0, or NaN when it only
%   informs), review_takes.csv and review_part_tuning.csv.

if nargin < 1, tag = ""; else, tag = "_" + string(tag); end
cfg = live_config();
resDir = fullfile(cfg.root, 'results');
workDir = fullfile(cfg.root, 'work', 'review');
if ~exist(workDir, 'dir'), mkdir(workDir); end
load(fullfile(cfg.root, 'test_signals', 'truth.mat'), 'clips', 'frames');

rows = [check_truth(clips, frames, cfg)
        check_reproduce(clips, frames, cfg, workDir)];
[takeRows, T] = check_takes(cfg, workDir);
[tuneRows, P] = check_part_tuning(cfg, workDir);
R = vertcat(rows{:}, takeRows{:}, tuneRows{:});
writetable(R, fullfile(resDir, "review_checks" + tag + ".csv"));
writetable(T, fullfile(resDir, "review_takes" + tag + ".csv"));
writetable(P, fullfile(resDir, "review_part_tuning" + tag + ".csv"));
disp(R(:, ["area" "check" "value" "expected" "pass"]));
end

%% ---------------------------------------------------------------- truth
function rows = check_truth(clips, frames, cfg)
wav = fullfile(cfg.root, 'test_signals', clips.id + ".wav");

% A paired design: the 7 noise versions of a core sound sing the same notes,
% so a change from clean to noisy is caused by the noise alone.
core = find(clips.set == "core");
key = clips.range(core) + " " + clips.sound(core);
keys = unique(key, "stable");
paired = arrayfun(@(g) same_notes(frames, core(key == g)), keys);
rows = {row("truth", "core sounds whose 7 noise versions sing the same notes", ...
    nnz(paired), string(numel(keys)), all(paired), ...
    "otherwise a difference between SNRs can come from different notes")};

% SNR: noise power from the frames with no tone, tone power = (tone + noise) - noise.
noisy = find(clips.set == "core" & clips.noise ~= "none");
snrErr = zeros(numel(noisy), 1);
for j = 1:numel(noisy)
    k = noisy(j);
    x = audioread(wav(k));
    F = frames(frames.clip == k, :);
    pTone = mean(x(covered(F, F.voicing == 1, numel(x), cfg)) .^ 2);
    pNoise = mean(x(covered(F, F.voicing == 0, numel(x), cfg)) .^ 2);
    snrErr(j) = 10 * log10(pTone / pNoise - 1) - clips.snr_db(k);
end
for kind = ["white" "pink"]
    e = max(abs(snrErr(clips.noise(noisy) == kind)));
    rows{end + 1, 1} = row("truth", "SNR measured back from the audio, " + kind + ...
        " noise: largest error (dB)", e, "< 1", e < 1, "over the 12 core clips with that noise"); %#ok<AGROW>
end

% Level of the clean clips (louder than -10 dBFS they clip, on purpose).
clean = find(clips.noise == "none" & clips.rt60_s == 0 & clips.level_dbfs <= -10);
levelErr = arrayfun(@(k) level_error(wav(k), frames(frames.clip == k, :), clips.level_dbfs(k), cfg), clean);
rows{end + 1, 1} = row("truth", "level of clean clips measured back: largest error (dB)", ...
    max(abs(levelErr)), "< 0.25", max(abs(levelErr)) < 0.25, numel(clean) + " clips");

% The true pitch against a sine fitted to the very same 2048 samples. Only
% frames whose neighbours are voiced too: the first and last window of a
% note hold its 5 ms fade, which a constant-amplitude sine cannot fit.
sines = find(clips.set == "core" & clips.sound == "sine" & clips.noise == "none");
[cents, resid] = deal([]);
for k = sines'
    x = audioread(wav(k));
    v = frames.voicing(frames.clip == k) == 1;
    F = frames(frames.clip == k, :);
    F = F(v & [false; v(1:end-1)] & [v(2:end); false], :);
    first = round(F.t * cfg.fs) - cfg.win / 2;  % 0-based first sample of each window
    for j = 1:height(F)
        [f, r] = fit_sine(x(first(j) + 1:first(j) + cfg.win), cfg.fs, F.f0_true(j));
        cents(end + 1) = 1200 * log2(f / F.f0_true(j)); %#ok<AGROW>
        resid(end + 1) = r; %#ok<AGROW>
    end
end
rows{end + 1, 1} = row("truth", "clean sine frames: true pitch vs a fitted sine, largest error (cents)", ...
    max(abs(cents)), "< 0.1", max(abs(cents)) < 0.1, numel(cents) + " voiced frames clear of the fades");
rows{end + 1, 1} = row("truth", "clean sine frames: what the fitted sine leaves, largest (% of the window)", ...
    100 * max(resid), "< 0.1", 100 * max(resid) < 0.1, "a whole window of one clean sine");

% Timing: on a glide a truth late or early by d seconds shows as an error of
% +rate*d rising and -rate*d falling, so half the difference measures d.
% A truth on the wrong frame would be off by a hop (16.7 ms) or more; a few
% ms can come from pitch.js itself (its trimming moves the part of the
% window it measures).
S = load(fullfile(cfg.root, 'work', 'frames_synthetic.mat'), 'F');
G = S.F(clips.set(S.F.clip) == "core" & clips.sound(S.F.clip) == "glide" & ...
    clips.noise(S.F.clip) == "none" & S.F.voicing == 1, :);
err = 1200 * log2(G.pj_hz ./ G.f0_true);
slope = gradient(1200 * log2(G.f0_true)) / (cfg.hop / cfg.fs);   % cents per second
rate = median(abs(slope));                      % 400 cents a second
inGlide = abs(abs(slope) - rate) < 0.1 * rate;  % not the frames where one note meets the next
offsetMs = 1000 * (median(err(inGlide & slope > 0)) - median(err(inGlide & slope < 0))) / 2 / rate;
rows{end + 1, 1} = row("truth", "clean glides: truth vs pitch.js frame timing (ms)", offsetMs, ...
    "|d| < 4 (a hop is 16.7)", abs(offsetMs) < 4, "from pitch.js's signed error rising vs falling");
end

function same = same_notes(frames, ks)
notes = @(k) unique(round(frames.note_midi(frames.clip == k & frames.voicing == 1), 6));
ref = notes(ks(1));
same = all(arrayfun(@(k) isequal(notes(k), ref), ks));
end

function m = covered(F, sel, n, cfg)
% The samples that the windows of the selected frames cover.
m = false(n, 1);
for s = (round(F.t(sel) * cfg.fs) - cfg.win / 2)'
    m(s + 1:s + cfg.win) = true;
end
end

function e = level_error(file, F, level, cfg)
x = audioread(file);
e = 20 * log10(rms(x(covered(F, F.voicing == 1, numel(x), cfg)))) - level;
end

function [f, resid] = fit_sine(w, fs, guess)
% Frequency of the one sine (any amplitude and phase) that fits w best,
% searched within 1% of the guess; resid = what is left, relative to w.
n = (0:numel(w) - 1)';
basis = @(f) [cos(2 * pi * f * n / fs), sin(2 * pi * f * n / fs)];
misfit = @(f) norm(w - basis(f) * (basis(f) \ w));
f = fminbnd(misfit, 0.99 * guess, 1.01 * guess, optimset('TolX', 1e-7));
resid = misfit(f) / norm(w);
end

%% ---------------------------------------------------------------- reproduce
function rows = check_reproduce(clips, frames, cfg, workDir)
ids = [clips.id(clips.set == "core" & clips.noise == "pink" & clips.snr_db == 10)
       "room_alto_vowel_a_clean_rt0p4"
       clips.id(clips.set == "intune" & clips.sound == "vibrato")
       "noiseonly_pink_bursts"];
runner = fullfile(fileparts(cfg.root), 'tools', 'run_pitchjs.mjs');
outDir = fullfile(workDir, 'pitchjs');
if ~exist(outDir, 'dir'), mkdir(outDir); end
fprintf('pitch.js again on %d clips, one at a time...\n', numel(ids));
J = cell(numel(ids), 1);
identical = false(numel(ids), 1);
for i = 1:numel(ids)
    x = audioread(fullfile(cfg.root, 'test_signals', ids(i) + ".wav"));
    f32 = fullfile(outDir, ids(i) + ".f32");
    csv = fullfile(outDir, ids(i) + ".csv");
    fid = fopen(f32, 'w');
    fwrite(fid, x, 'float32');
    fclose(fid);
    % The hop is given explicitly: 800 samples = one analysis per 60 Hz screen frame.
    [status, out] = system(sprintf('node "%s" "%s" %d "%s" %d', runner, f32, cfg.fs, csv, cfg.hop));
    delete(f32);
    assert(status == 0, 'run_pitchjs.mjs failed on %s:\n%s', ids(i), out);
    identical(i) = strcmp(fileread(csv), fileread(fullfile(cfg.root, 'work', 'pitchjs', ids(i) + ".csv")));
    J{i} = readtable(csv, TextType="string");
    J{i}.clip = repmat(find(clips.id == ids(i)), height(J{i}), 1);
end
rows = {row("reproduce", "clips whose fresh pitch.js frames are byte-identical to work/pitchjs", ...
    nnz(identical), string(numel(ids)), all(identical), "run straight through tools/run_pitchjs.mjs")};

% The fresh frames next to the truth, by clip and time - not by position.
J = vertcat(J{:});
[ok, at] = ismember([J.clip, round(J.t * cfg.fs)], [frames.clip, round(frames.t * cfg.fs)], "rows");
assert(all(ok), 'fresh pitch.js frames not found in the truth');
V = frames(at, :);
hz = J.hz;
hz(hz <= 0) = NaN;
setOf = clips.set(V.clip);
idOf = clips.id(V.clip);

S = readtable(fullfile(cfg.root, 'results', 'metrics_summary.csv'), TextType="string");
B = readtable(fullfile(cfg.root, 'results', 'metrics_by_clip.csv'), TextType="string");
I = readtable(fullfile(cfg.root, 'results', 'intune_display.csv'), TextType="string");
reported = @(T, factor, group, col) T.(col)(T.factor == factor & T.group == group & T.detector == "pitch.js");

sel = setOf == "core" & V.voicing == 0;
rows{end + 1, 1} = same_number("core, pink noise 10 dB: false alarms (%)", 100 * mean(~isnan(hz(sel))), ...
    reported(S, "noise (core set)", "pink10", "false_alarm_pct"), "metrics_summary.csv");

sel = idOf == "room_alto_vowel_a_clean_rt0p4" & V.voicing == 1 & ~isnan(hz);
rows{end + 1, 1} = same_number("room_alto_vowel_a_clean_rt0p4: wrong by > 50 cents (%)", ...
    100 * mean(abs(1200 * log2(hz(sel) ./ V.f0_true(sel))) > 50), ...
    B.gross_pct(B.id == "room_alto_vowel_a_clean_rt0p4" & B.detector == "pitch.js"), "metrics_by_clip.csv");

sel = setOf == "intune" & V.voicing == 1;
rows{end + 1, 1} = same_number("vibrato on pitch: frames shown in tune, live (%)", ...
    100 * mean(shown_in_tune(hz(sel))), ...
    I.intune_live_pct(I.sound == "vibrato" & I.range == "all"), "intune_display.csv");
rows{end + 1, 1} = same_number("vibrato on pitch: frames in tune with a flawless detector (%)", ...
    100 * mean(shown_in_tune(V.f0_true(sel))), ...
    I.intune_perfect_pct(I.sound == "vibrato" & I.range == "all"), "intune_display.csv");

sel = setOf == "noiseonly" & ~isnan(V.burst_dbfs) & V.voicing == 0;
rows{end + 1, 1} = same_number("pink noise bursts: false alarms (%)", 100 * mean(~isnan(hz(sel))), ...
    reported(S, "noise only (no tone)", "pink bursts, all levels", "false_alarm_pct"), "metrics_summary.csv");

% MATLAB's side of one clip, called here directly: NCF, voiced when harmonicRatio >= 0.75.
id = "room_alto_vowel_a_clean_rt0p4";
x = audioread(fullfile(cfg.root, 'test_signals', id + ".wav"));
[f0, loc] = pitch(x, cfg.fs, Method="NCF", Range=cfg.range, WindowLength=cfg.win, ...
    OverlapLength=cfg.win - cfg.hop, MedianFilterLength=1);
hr = harmonicRatio(x, cfg.fs, Window=hamming(cfg.win, "periodic"), OverlapLength=cfg.win - cfg.hop);
k = find(clips.id == id);
[ok, at] = ismember(loc - cfg.win, round(frames.t(frames.clip == k) * cfg.fs) - cfg.win / 2);
assert(all(ok), 'pitch() frames do not start where the truth frames start');
Fk = frames(frames.clip == k, :);
Fk = Fk(at, :);
sel = Fk.voicing == 1 & hr >= cfg.hrVoiced;
rows{end + 1, 1} = same_number(id + ": NCF wrong by > 50 cents (%)", ...
    100 * mean(abs(1200 * log2(f0(sel) ./ Fk.f0_true(sel))) > 50), ...
    B.gross_pct(B.id == id & B.detector == "NCF"), "metrics_by_clip.csv");
end

function in = shown_in_tune(hz)
% Sing.jsx: noteLabel(hz).cents = Math.round((midi - Math.round(midi)) * 100);
% in tune when |cents| <= 15 and a pitch is shown. JavaScript's Math.round
% rounds halves up, which floor(x + 0.5) copies.
midi = 69 + 12 * log2(hz / 440);
cents = floor((midi - floor(midi + 0.5)) * 100 + 0.5);
in = abs(cents) <= 15 & hz > 0;
end

function r = same_number(what, mine, theirs, source)
r = row("reproduce", what, mine, sprintf("%.4f (%s)", theirs, source), abs(mine - theirs) < 1e-6, ...
    "recomputed from the fresh pitch.js run");
end

%% ---------------------------------------------------------------- takes
function [rows, T] = check_takes(cfg, workDir)
% Frames where only pitch.js hears a pitch: is there really a voice there?
takes = dir(fullfile(cfg.alzona, 'recordings', 'analysis', '*.wav'));
wav = string(fullfile({takes.folder}, {takes.name}))';
[~, names] = fileparts(wav);
names = string(names);
left = pitchjs_track(wav, fullfile(cfg.root, 'work', 'pitchjs_takes', names + ".csv"), cfg);
right = pitchjs_track(wav, fullfile(workDir, 'pitchjs_takes_right', names + ".csv"), cfg, false, 2);

cents = @(a, b) 1200 * log2(a ./ b);
T = table();
pooled = cell(numel(wav), 1);
for k = 1:numel(wav)
    x = audioread(wav(k));
    [f0, ~] = pitch(x(:, 1), cfg.fs, Method="NCF", Range=cfg.range, WindowLength=cfg.win, ...
        OverlapLength=cfg.win - cfg.hop, MedianFilterLength=1);
    hr = harmonicRatio(x(:, 1), cfg.fs, Window=hamming(cfg.win, "periodic"), OverlapLength=cfg.win - cfg.hop);
    pj = left{k}.hz;
    pj(pj <= 0) = NaN;
    her = right{k}.hz;
    her(her <= 0) = NaN;
    agreed = ~isnan(pj) & hr >= cfg.hrVoiced & abs(cents(pj, f0)) <= 50;
    only = ~isnan(pj) & hr < cfg.hrVoiced;
    pooled{k} = table(agreed, only, abs(cents(pj, f0)) <= 50, abs(cents(pj, her)) <= 50, ...
        ~isnan(her), left{k}.clarity, VariableNames=["agreed" "only" "ncf_agrees" "on_alzona" ...
        "alzona_sounding" "clarity"]);
    T = [T; take_row(names(k), pooled{k})]; %#ok<AGROW>
end
T = [T; take_row("all takes", vertcat(pooled{:}))];
a = T(end, :);
rows = {
    row("takes", "pitch.js-only frames where MATLAB NCF's own pitch (ignoring harmonicRatio) is within 50 cents (%)", ...
        a.only_ncf_agrees_pct, "informs", NaN, "high = a real periodic sound both detectors hear")
    row("takes", "pitch.js-only frames on ALZONA's own note, pitch.js on the RIGHT channel (%)", ...
        a.only_on_alzona_pct, sprintf("agreed frames: %.1f", a.agreed_on_alzona_pct), NaN, ...
        "much higher than the agreed frames would mean ALZONA leaking through")
    row("takes", "median clarity: pitch.js-only frames", a.only_clarity, ...
        sprintf("agreed frames: %.2f", a.agreed_clarity), NaN, "")
    };
end

function r = take_row(name, P)
r = table(name, nnz(P.agreed), nnz(P.only), ...
    100 * mean(P.ncf_agrees(P.only)), ...
    100 * mean(P.on_alzona(P.agreed)), 100 * mean(P.on_alzona(P.only)), ...
    100 * mean(P.alzona_sounding(P.agreed)), 100 * mean(P.alzona_sounding(P.only)), ...
    median(P.clarity(P.agreed)), median(P.clarity(P.only)), ...
    VariableNames=["take" "agreed_frames" "pitchjs_only_frames" "only_ncf_agrees_pct" ...
    "agreed_on_alzona_pct" "only_on_alzona_pct" "agreed_alzona_sounding_pct" ...
    "only_alzona_sounding_pct" "agreed_clarity" "only_clarity"]);
end

%% ---------------------------------------------------------------- tuning
function [rows, P] = check_part_tuning(cfg, workDir)
% Each note's median pitch over its middle (20-85% of its length, so a
% 26 ms decoder offset cannot matter) against its MIDI note at A440,
% folded into one octave; then the median over the notes of a part.
songDir = fullfile(cfg.alzona, 'source', 'harmony');
M = jsondecode(fileread(fullfile(songDir, 'manifest.json')));
C = jsondecode(fileread(fullfile(songDir, 'contours.json')));
parts = string(fieldnames(M.parts))';
partDir = fullfile(workDir, 'parts');
if ~exist(partDir, 'dir'), mkdir(partDir); end
wav = fullfile(partDir, parts + ".wav");
for k = 1:numel(parts)
    if ~isfile(wav(k))                         % the browser plays the mp3 at 48 kHz
        [y, fy] = audioread(fullfile(songDir, M.parts.(parts(k)).file));
        audiowrite(wav(k), resample(mean(y, 2), cfg.fs, fy), cfg.fs, BitsPerSample=32);
    end
end
J = pitchjs_track(wav, fullfile(partDir, parts + ".csv"), cfg);
P = table();
for k = 1:numel(parts)
    notes = C.(parts(k)).notes;
    c = nan(numel(notes), 1);
    for n = 1:numel(notes)
        in = J{k}.t >= notes(n).t + 0.20 * notes(n).d & J{k}.t <= notes(n).t + 0.85 * notes(n).d & J{k}.hz > 0;
        raw = 1200 * log2(median(J{k}.hz(in)) / (440 * 2 ^ ((notes(n).midi - 69) / 12)));
        c(n) = raw - 1200 * round(raw / 1200);
    end
    P = [P; table(parts(k), numel(notes), nnz(~isnan(c)), median(c, "omitnan"), ...
        100 * mean(abs(c(~isnan(c))) <= 15), VariableNames=["part" "notes" "notes_measured" ...
        "median_cents_vs_a440" "notes_within_15c_of_a440_pct"])]; %#ok<AGROW>
end
rows = arrayfun(@(k) row("tuning", "Lupang Hinirang " + P.part(k) + ".mp3: median cents vs A440 (pitch.js)", ...
    P.median_cents_vs_a440(k), sprintf("%.1f (manifest.json)", M.tuning_cents_vs_a440), ...
    abs(P.median_cents_vs_a440(k) - M.tuning_cents_vs_a440) <= 5, ...
    sprintf("%.0f%% of its notes within 15 cents of A440", P.notes_within_15c_of_a440_pct(k))), ...
    1:numel(parts), UniformOutput=false)';
end

%% ---------------------------------------------------------------- table row
function r = row(area, check, value, expected, pass, note)
r = table(string(area), string(check), double(value), string(expected), double(pass), string(note), ...
    VariableNames=["area" "check" "value" "expected" "pass" "note"]);
end
