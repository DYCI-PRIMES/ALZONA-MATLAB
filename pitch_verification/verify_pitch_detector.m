function S = verify_pitch_detector(fresh)
%VERIFY_PITCH_DETECTOR  How right is the singing page's pitch detector?
%   S = verify_pitch_detector()       reuse results already worked out in work/
%   S = verify_pitch_detector(true)   work everything out again
%   Measured on the test sounds from make_test_signals.m, whose true pitch is
%   known for every frame. Run (about 10 minutes the first time, most of it
%   pitch.js in Node):
%     matlab -batch "cd('C:/Users/Robotics/Documents/alzona-matlab/pitch_verification'); verify_pitch_detector"
%
%   Detectors, all on the very same frames (2048-sample window, hop 800):
%     pitch.js  ALZONA's browser detector, run exactly as live through the
%               team's runner ../tools/run_pitchjs.mjs (noise gate, clarity >= 0.5)
%     NCF PEF CEP LHS SRH  MATLAB pitch() methods with the same window, hop
%               and 65-1200 Hz range, and no median smoothing. pitch() never
%               says "no pitch", so for all five a frame counts as voiced when
%               its harmonicRatio is >= 0.75 (the rule singing_check.m uses).
%   Writes to results/:
%     metrics_by_clip.csv      every detector on every clip
%     metrics_summary.csv      the same grouped: overall (all tone clips except
%                              the low-edge stress test), by noise and SNR, voice
%                              range, sound, level, room, noise-only bursts, and
%                              the low-edge notes (65-100 Hz) one by one
%     pitchjs_reasons.csv      why pitch.js said "no pitch" (gate, unclear, ...)
%     pitchjs_mistakes.csv     what kind of mistakes pitch.js made, and where
%     intune_display.csv       how often Sing.jsx shows a perfectly sung note
%                              "in tune": as it is, and with a short average
%     best_matlab_method.json  the MATLAB method with most frames right
%     fig_*.png                the figures
%   and work/frames_synthetic.mat (every frame, every detector) for clarity_roc.m.
%   Rates in the tables are percentages; errors are in cents (100 = a semitone).

if nargin < 1, fresh = false; end
cfg = live_config();
resDir = fullfile(cfg.root, 'results');
if ~exist(resDir, 'dir'), mkdir(resDir); end

[F, clips] = all_frames(cfg, fresh);
D = ["pitch.js" cfg.matlabMethods];
O = detector_outputs(F, D, cfg);

%% Scores, grouped every way the report needs
setF = clips.set(F.clip);
core = setF == "core";
% The overall score: every clip with a tone, except the low-edge stress test
% (notes down to 65 Hz, below every voice range in the set), shown on its own.
toneClips = ~ismember(setF, ["noiseonly" "lowedge"]);
noiseF = noise_names(clips);
noiseF = noiseF(F.clip);
rangeF = clips.range(F.clip);
soundF = clips.sound(F.clip);
ranges = ["bass" "tenor" "alto" "soprano"];
noises = ["clean" "white30" "white20" "white10" "pink30" "pink20" "pink10"];

levelSet = (setF == "level" | (core & soundF == "vowel_a")) & ismember(noiseF, ["clean" "white20" "pink20"]);
levelGroups = string(repelem([-40 -30 -20 -10 -6], 3)) + " dBFS " + repmat(["clean" "white20" "pink20"], 1, 5);
roomSet = setF == "room" | (core & ismember(soundF, ["vowel_a" "vibrato"]) & noiseF == "clean");
roomGroups = "RT60 " + ["0" "0.4" "1"] + " s";
burstLabel = extractBefore(soundF, "_") + " burst " + string(F.burst_dbfs) + " dBFS";
burstLabel(isnan(F.burst_dbfs)) = "quiet room only (-70 dBFS)";
burstGroups = ["quiet room only (-70 dBFS)", ...
    reshape(["white"; "pink"] + " burst " + string([-40 -30 -20 -10 -6]) + " dBFS", 1, [])];
lowLabel = soundF + " " + string(round(440 * 2 .^ ((F.note_midi - 69) / 12))) + " Hz";
lowGroups = reshape(["sine"; "vowel_a"; "vowel_u"] + " " + string(65:5:100) + " Hz", 1, []);

S = [
    summarise(F, O, only(toneClips, repmat("all tone clips", height(F), 1)), "overall")
    summarise(F, O, only(core, noiseF), "noise (core set)", noises)
    summarise(F, O, only(core, rangeF), "voice range (core set)", ranges)
    summarise(F, O, only(core, soundF), "sound (core set)")
    summarise(F, O, only(core, rangeF + " " + noiseF), "range x noise (core set)")
    summarise(F, O, only(levelSet, string(clips.level_dbfs(F.clip)) + " dBFS " + noiseF), "level (vowel /a/)", levelGroups)
    summarise(F, O, only(roomSet, "RT60 " + string(clips.rt60_s(F.clip)) + " s"), "room (clean)", roomGroups)
    summarise(F, O, only(setF == "noiseonly", burstLabel), "noise only (no tone)", burstGroups)
    summarise(F, O, only(setF == "noiseonly" & ~isnan(F.burst_dbfs), ...
        extractBefore(soundF, "_") + " bursts, all levels"), "noise only (no tone)")
    summarise(F, O, only(setF == "lowedge", lowLabel), "low edge (clean, 65-100 Hz)", lowGroups)
    ];
writetable(S, fullfile(resDir, 'metrics_summary.csv'));

byClip = summarise(F, O, clips.id(F.clip), "clip");
byClip = renamevars(removevars(byClip, "factor"), "group", "id");
byClip = join(byClip, clips(:, ["id" "set" "range" "sound" "noise" "snr_db" "level_dbfs" "rt60_s" "clipped_pct"]), Keys="id");
writetable(byClip, fullfile(resDir, 'metrics_by_clip.csv'));

writetable(pitchjs_reasons(F), fullfile(resDir, 'pitchjs_reasons.csv'));
writetable(pitchjs_mistakes(F, setF, clips.noise(F.clip), cfg), fullfile(resDir, 'pitchjs_mistakes.csv'));
writetable(intune_display(F, clips, cfg), fullfile(resDir, 'intune_display.csv'));

% The MATLAB method that gets most sung frames right, for compare_real_takes.m
overall = S(S.factor == "overall" & S.detector ~= "pitch.js", :);
[~, i] = max(overall.correct_pct);
best = struct('method', overall.detector(i), 'correct_pct', overall.correct_pct(i), ...
    'rule', "highest correct_pct (voiced frames shown within 50 cents) over all tone clips");
writelines(jsonencode(best, PrettyPrint=true), fullfile(resDir, 'best_matlab_method.json'));

%% Figures
plot_vs_snr(S, D, D, "gross_pct", "wrong by > 50 cents (% of pitches shown)", ...
    "Gross pitch errors vs noise, per voice range", [0 100], fullfile(resDir, 'fig_error_vs_snr.png'));
plot_vs_snr(S, ["pitch.js" "NCF"], ["pitch.js (gate + clarity >= 0.5)" "MATLAB (harmonicRatio >= 0.75)"], ...
    "recall_pct", "sung frames given a pitch (%)", "Voicing recall vs noise, per voice range", ...
    [70 101], fullfile(resDir, 'fig_voicing_vs_snr.png'));
plot_by_range(S, D, ranges, fullfile(resDir, 'fig_by_range.png'));
plot_fine_error(F, O, core, noiseF, fullfile(resDir, 'fig_fine_error.png'));
plot_examples(F, O, clips, byClip, best.method, fullfile(resDir, 'fig_example_tracks.png'));
plot_intune_example(F, clips, cfg, fullfile(resDir, 'fig_intune_display.png'));

disp(S(S.factor == "overall", ["detector" "recall_pct" "false_alarm_pct" "gross_pct" ...
    "gpe_pct" "octave_pct" "fine_median_c" "fine_p95_c" "correct_pct" "cand_gross_pct"]));
fprintf('best MATLAB method: %s\n', best.method);
end

%% ---------------------------------------------------------------- frames
function [F, clips] = all_frames(cfg, fresh)
% Every frame of the test set: its truth and every detector's answer.
% Cached in work/frames_synthetic.mat until the test set changes.
workDir = fullfile(cfg.root, 'work');
cache = fullfile(workDir, 'frames_synthetic.mat');
truthFile = fullfile(cfg.root, 'test_signals', 'truth.mat');
if ~fresh && isfile(cache) && file_time(cache) > file_time(truthFile)
    load(cache, 'F', 'clips');
    return
end
load(truthFile, 'clips', 'frames');
F = frames;
wav = fullfile(cfg.root, 'test_signals', clips.id + ".wav");

pj = pitchjs_track(wav, fullfile(workDir, 'pitchjs', clips.id + ".csv"), cfg, fresh);
pj = vertcat(pj{:});
assert(height(pj) == height(F) && max(abs(pj.t - F.t)) < 1e-4, ...
    'pitch.js frames do not line up with the truth frames');
F.pj_hz = pj.hz;
F.pj_hz(F.pj_hz <= 0) = NaN;                     % -1 = no pitch
F.pj_raw = pj.raw;
F.pj_raw(F.pj_raw <= 0) = NaN;
F.pj_clarity = pj.clarity;
F.pj_rms = pj.rms;
F.pj_gate = pj.gate;
F.pj_why = pj.why;

fprintf('MATLAB pitch() on %d clips...\n', height(clips));
M = cell(height(clips), 1);
for k = 1:height(clips)
    M{k} = matlab_pitch_track(audioread(wav(k)), cfg);
end
M = vertcat(M{:});
assert(height(M) == height(F) && max(abs(M.t - F.t)) < 1e-4, ...
    'MATLAB frames do not line up with the truth frames');
for m = cfg.matlabMethods
    F.(m) = M.(m);
end
F.hr = M.hr;
save(cache, 'F', 'clips');
end

function t = file_time(f)
d = dir(f);
t = d.datenum;
end

function O = detector_outputs(F, D, cfg)
% What each detector says for every frame: does it report a pitch (says),
% which (hz), and its best guess even when it reports none (cand).
O = struct('name', {}, 'says', {}, 'hz', {}, 'cand', {});
for d = D
    if d == "pitch.js"
        O(end + 1) = struct('name', d, 'says', ~isnan(F.pj_hz), 'hz', F.pj_hz, 'cand', F.pj_raw); %#ok<AGROW>
    else
        O(end + 1) = struct('name', d, 'says', F.hr >= cfg.hrVoiced, 'hz', F.(d), 'cand', F.(d)); %#ok<AGROW>
    end
end
end

function names = noise_names(clips)
names = clips.noise + string(clips.snr_db);
names(clips.noise == "none") = "clean";
end

function v = only(mask, v)
% Keep the labels of the frames in this view; the rest are left out.
v(~mask) = missing;
end

function T = summarise(F, O, label, factor, groups)
% One row of pitch_metrics per group (frames sharing a label) per detector.
if nargin < 5, groups = unique(label(~ismissing(label)), "stable"); end
rows = cell(numel(O), numel(groups));
for g = 1:numel(groups)
    sel = label == groups(g);
    for d = 1:numel(O)
        m = pitch_metrics(F.f0_true(sel), F.voicing(sel), O(d).says(sel), O(d).hz(sel), O(d).cand(sel));
        rows{d, g} = [table(factor, groups(g), O(d).name, VariableNames=["factor" "group" "detector"]), ...
            struct2table(m)];
    end
end
T = vertcat(rows{:});
end

%% ---------------------------------------------------------------- extra checks
function T = pitchjs_reasons(F)
% Why pitch.js gave no pitch, on truly voiced and truly unvoiced frames.
why = ["ok" "unclear" "range" "nopeak" "trimmed" "window" "gate"]';
voiced = F.voicing == 1;
unvoiced = F.voicing == 0;
count = @(mask) arrayfun(@(w) nnz(mask & F.pj_why == w), why);
T = table(why, count(voiced), 100 * count(voiced) / nnz(voiced), ...
    count(unvoiced), 100 * count(unvoiced) / nnz(unvoiced), ...
    VariableNames=["why" "voiced_frames" "voiced_pct" "unvoiced_frames" "unvoiced_pct"]);
end

function T = pitchjs_mistakes(F, setF, noiseF, cfg)
% What kind of mistakes pitch.js makes, in each part of the test set.
% Wrong pitches (> 50 cents out) are sorted into: an octave up, an octave
% down, "search edge" - reported within 20 cents of an end of its search,
% 1200 Hz (a 40-sample period) or 65 Hz (739 samples) - and anything else.
% False alarms (a pitch reported where no tone is) are split the same way.
atEdge = F.pj_hz >= cfg.range(2) * 2 ^ (-20 / 1200) | F.pj_hz <= cfg.range(1) * 2 ^ (20 / 1200);
atTop = F.pj_hz >= cfg.range(2) * 2 ^ (-20 / 1200);
views = {
    "all tone clips",                  ~ismember(setF, ["noiseonly" "lowedge"])
    "core, clean",                     setF == "core" & noiseF == "none"
    "core, white noise 30/20/10 dB",   setF == "core" & noiseF == "white"
    "core, pink noise 30/20/10 dB",    setF == "core" & noiseF == "pink"
    "level clips (-40 to -6 dBFS)",    setF == "level"
    "room clips (RT60 0.4 and 1.0 s)", setF == "room"
    "noise only (all bursts and gaps)", setF == "noiseonly"
    "low edge (clean, 65-100 Hz)",     setF == "lowedge"
    };
rows = cell(size(views, 1), 1);
for v = 1:size(views, 1)
    in = views{v, 2};
    shown = in & F.voicing == 1 & ~isnan(F.pj_hz);
    err = 1200 * log2(F.pj_hz ./ F.f0_true);
    gross = shown & abs(err) > 50;
    up = gross & abs(err - 1200) <= 100;
    down = gross & abs(err + 1200) <= 100;
    edge = gross & ~up & ~down & atEdge;
    fa = in & F.voicing == 0 & ~isnan(F.pj_hz);
    rows{v} = table(views{v, 1}, nnz(shown), nnz(gross), 100 * nnz(gross) / nnz(shown), ...
        nnz(up), nnz(down), nnz(edge), nnz(gross & ~up & ~down & ~edge), ...
        nnz(in & F.voicing == 0), nnz(fa), 100 * nnz(fa) / nnz(in & F.voicing == 0), ...
        nnz(fa & atTop), nnz(fa & atEdge & ~atTop), ...
        VariableNames=["view" "pitches_shown" "wrong" "wrong_pct" "octave_up" "octave_down" ...
        "search_edge" "other_wrong" "unvoiced_frames" "false_alarms" "false_alarm_pct" ...
        "false_alarms_at_1200hz" "false_alarms_at_65hz"]);
end
T = vertcat(rows{:});
end

function T = intune_display(F, clips, cfg)
% Sing.jsx shows "in tune" when the pitch is within 15 cents of a semitone,
% judged afresh every frame. The intune clips are sung PERFECTLY on the A440
% scale (steady or with vibrato), or steadily 20.9 cents flat (the tuning
% manifest.json gives for Lupang Hinirang; review_checks.m measures the
% part files themselves at -0.5 to +8 cents). How often does the page say
% "in tune"?
%   perfect  - the rule applied to the true pitch (a flawless detector)
%   live     - the rule applied to pitch.js frame by frame, as the page does
%   averaged - the rule applied to pitch.js averaged over the last 11 frames
%              (183 ms = one cycle of a 5.5 Hz vibrato): a possible change
sel = clips.set(F.clip) == "intune";
G = F(sel, :);
sound = clips.sound(G.clip);
range = clips.range(G.clip);
n = round(cfg.fs / cfg.hop / 5.5);
shownMidi = 69 + 12 * log2(G.pj_hz / 440);
inTune = @(midi) abs(round(100 * (midi - round(midi)))) <= cfg.inTuneCents;   % noteLabel's rounding
live = inTune(shownMidi);
perfect = inTune(69 + 12 * log2(G.f0_true / 440));
averaged = inTune(trailing_mean(shownMidi, n));

rows = {};
for s = unique(sound, "stable")'
    for r = ["all" "bass" "tenor" "alto" "soprano"]
        g = G.voicing == 1 & sound == s & (r == "all" | range == r);
        rows{end + 1, 1} = table(s, r, nnz(g), 100 * mean(~isnan(G.pj_hz(g))), ...
            100 * mean(perfect(g)), 100 * mean(live(g)), 100 * mean(averaged(g)), ...
            VariableNames=["sound" "range" "voiced_frames" "pitch_shown_pct" ...
            "intune_perfect_pct" "intune_live_pct" "intune_averaged_pct"]); %#ok<AGROW>
    end
end
T = vertcat(rows{:});
end

function s = trailing_mean(v, n)
% Mean of the last n values, restarting after every gap (NaN) - what a live
% page could keep while the singer holds a note.
s = nan(size(v));
ok = ~isnan(v);
first = find(ok & ~[false; ok(1:end-1)]);
last = find(ok & ~[ok(2:end); false]);
for r = 1:numel(first)
    i = first(r):last(r);
    s(i) = movmean(v(i), [n - 1, 0]);
end
end

%% ---------------------------------------------------------------- figures
function c = detector_color(d)
switch d
    case "pitch.js", c = [0 0 0];
    case "NCF", c = [0.00 0.45 0.74];
    case "PEF", c = [0.85 0.33 0.10];
    case "CEP", c = [0.93 0.69 0.13];
    case "LHS", c = [0.49 0.18 0.56];
    otherwise,  c = [0.47 0.67 0.19];           % SRH
end
end

function plot_vs_snr(S, D, names, metric, yLabel, figTitle, yLimits, file)
% One tile per noise kind and voice range: the metric against SNR, all
% tiles on the same scale so they can be compared at a glance.
R = S(S.factor == "range x noise (core set)", :);
fig = figure(Visible="off", Position=[0 0 1500 650]);
theme(fig, "light");
tl = tiledlayout(fig, 2, 4, TileSpacing="compact");
for kind = ["white" "pink"]
    for rg = ["bass" "tenor" "alto" "soprano"]
        nexttile(tl);
        hold on
        groups = rg + " " + ["clean", kind + [30 20 10]];
        for k = 1:numel(D)
            y = arrayfun(@(g) R.(metric)(R.group == g & R.detector == D(k)), groups);
            plot(1:4, y, '-o', Color=detector_color(D(k)), LineWidth=1 + (D(k) == "pitch.js"), ...
                MarkerSize=4, DisplayName=names(k));
        end
        xticks(1:4);
        xticklabels(["clean" "30" "20" "10"]);
        xlim([0.7 4.3]);
        ylim(yLimits);
        title(sprintf("%s, %s noise", rg, kind));
        grid on
    end
end
xlabel(tl, "SNR (dB)");
ylabel(tl, yLabel);
title(tl, figTitle);
lg = legend(nexttile(tl, 1));
lg.Layout.Tile = "east";
exportgraphics(fig, file, Resolution=110);
close(fig);
end

function plot_by_range(S, D, ranges, file)
R = S(S.factor == "voice range (core set)", :);
fig = figure(Visible="off", Position=[0 0 1300 420]);
theme(fig, "light");
tl = tiledlayout(fig, 1, 2, TileSpacing="compact");
metrics = ["gross_pct" "octave_pct"];
titles = ["Wrong by more than 50 cents" "Wrong by an octave"];
for j = 1:2
    nexttile(tl);
    Y = zeros(numel(ranges), numel(D));
    for k = 1:numel(D)
        Y(:, k) = arrayfun(@(g) R.(metrics(j))(R.group == g & R.detector == D(k)), ranges);
    end
    b = bar(categorical(ranges, ranges), Y);
    for k = 1:numel(D)
        b(k).FaceColor = detector_color(D(k));
        b(k).DisplayName = D(k);
    end
    ylabel("% of pitches shown");
    title(titles(j) + " (core set, all noise levels)");
    grid on
end
legend(Location="eastoutside");
exportgraphics(fig, file, Resolution=110);
close(fig);
end

function plot_fine_error(F, O, core, noiseF, file)
% How small are the small errors? |error| of the frames within 50 cents.
conds = {core & noiseF == "clean", core & ismember(noiseF, ["white10" "pink10"])};
names = ["clean" "10 dB SNR (white and pink)"];
fig = figure(Visible="off", Position=[0 0 1300 420]);
theme(fig, "light");
tl = tiledlayout(fig, 1, 2, TileSpacing="compact");
for j = 1:2
    nexttile(tl);
    hold on
    for d = 1:numel(O)
        shown = conds{j} & F.voicing == 1 & O(d).says;
        e = abs(1200 * log2(O(d).hz(shown) ./ F.f0_true(shown)));
        e = e(e <= 50);
        [p, x] = ecdf(e);
        plot(x, 100 * p, Color=detector_color(O(d).name), LineWidth=1 + (O(d).name == "pitch.js"), ...
            DisplayName=O(d).name);
    end
    xline(15, "--", "Sing.jsx in-tune window: 15 cents", HandleVisibility="off", ...
        LabelVerticalAlignment="bottom");
    set(gca, XScale="log");
    xlim([0.1 50]);
    xlabel("|error| (cents, log scale)");
    ylabel("% of frames within 50 cents");
    title("Fine error, core set, " + names(j));
    grid on
end
legend(Location="eastoutside");
exportgraphics(fig, file, Resolution=110);
close(fig);
end

function plot_examples(F, O, clips, byClip, best, file)
% The true pitch against pitch.js and the best MATLAB method, on a typical
% clip and on the core clip where pitch.js went wrong most often.
pj = byClip(byClip.detector == "pitch.js" & byClip.set == "core", :);
[~, worst] = max(pj.gross_pct);
ids = ["core_alto_vibrato_clean", pj.id(worst)];
midi = @(hz) 69 + 12 * log2(hz / 440);
bestOut = O([O.name] == best);
pjOut = O([O.name] == "pitch.js");
fig = figure(Visible="off", Position=[0 0 1400 450]);
theme(fig, "light");
tl = tiledlayout(fig, 1, 2, TileSpacing="compact");
for id = ids
    sel = F.clip == find(clips.id == id);
    nexttile(tl);
    hold on
    plot(F.t(sel), midi(F.f0_true(sel)), '-', Color=[0.6 0.6 0.6], LineWidth=5, DisplayName="true pitch");
    s = sel & bestOut.says;
    plot(F.t(s), midi(bestOut.hz(s)), 'o', Color=detector_color(best), MarkerSize=4, ...
        DisplayName="MATLAB " + best);
    s = sel & pjOut.says;
    plot(F.t(s), midi(pjOut.hz(s)), '.', Color=[0 0 0], MarkerSize=8, DisplayName="pitch.js");
    xlabel("time (s)");
    ylabel("MIDI note (60 = middle C)");
    title(id, Interpreter="none");
    grid on
end
legend(Location="best");
exportgraphics(fig, file, Resolution=110);
close(fig);
end

function plot_intune_example(F, clips, cfg, file)
% One perfectly centred vibrato note, as the in-tune rule sees it.
sel = find(F.clip == find(clips.id == "intune_alto_vibrato_clean") & F.voicing == 1);
sel = sel(1:find(diff(sel) > 1, 1));            % the first note only
t = F.t(sel) - F.t(sel(1));
midiShown = 69 + 12 * log2(F.pj_hz(sel) / 440);
ref = round(F.note_midi(sel(1)));
n = round(cfg.fs / cfg.hop / 5.5);
fig = figure(Visible="off", Position=[0 0 1000 380]);
theme(fig, "light");
hold on
yregion(-cfg.inTuneCents, cfg.inTuneCents, FaceColor=[0.47 0.67 0.19], FaceAlpha=0.2, ...
    DisplayName="shown in tune (+-15 cents)");
plot(t, 100 * (69 + 12 * log2(F.f0_true(sel) / 440) - ref), '-', Color=[0.6 0.6 0.6], ...
    LineWidth=4, DisplayName="true pitch");
plot(t, 100 * (midiShown - ref), '.-', Color=[0 0 0], MarkerSize=9, DisplayName="pitch.js, each frame");
plot(t, 100 * (trailing_mean(midiShown, n) - ref), '-', Color=[0 0.45 0.74], LineWidth=2, ...
    DisplayName=sprintf("pitch.js averaged over %d frames", n));
xlabel("time in the note (s)");
ylabel("cents from the note");
title("A perfectly centred vibrato note (alto, +-40 cents, 5.5 Hz)");
legend(Location="eastoutside");
grid on
exportgraphics(fig, file, Resolution=110);
close(fig);
end
