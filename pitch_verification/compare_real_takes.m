function T = compare_real_takes(fresh)
%COMPARE_REAL_TAKES  Do pitch.js and MATLAB agree on the team's real singing?
%   T = compare_real_takes()       reuse pitch.js results already in work/
%   T = compare_real_takes(true)   run pitch.js on the takes again
%   Run after verify_pitch_detector.m, which picks the MATLAB method (about
%   4 minutes the first time):
%     matlab -batch "cd('C:/Users/Robotics/Documents/alzona-matlab/pitch_verification'); compare_real_takes"
%
%   The analysis takes (alzona-final/recordings/analysis/*.wav; LEFT channel =
%   the singer, ALZONA's leak removed) have no ground truth, so this measures
%   AGREEMENT between pitch.js (run exactly as live) and the best MATLAB
%   method from the test set, on the same frames. MATLAB calls a frame voiced
%   when harmonicRatio >= 0.75. Per take and for all takes together:
%     pitchjs_voiced_pct, matlab_voiced_pct   frames each calls voiced (% of all)
%     both_voiced_pct      frames both call voiced (% of all frames)
%     voicing_agree_pct    frames where they make the same voiced/unvoiced call
%     -- over frames both call voiced:
%     within50_pct         the two pitches are within 50 cents
%     octave_pct           an octave apart (within 100 cents of 1200);
%                          split into pitch.js above (up) and below (down)
%     other_gross_pct      more than 50 cents apart but not an octave
%     median_diff_c        median |difference| of the frames within 50 cents
%   -- where they disagree about voicing:
%     pitchjs_only_pct, matlab_only_pct   frames only one calls voiced (% of all)
%     pitchjs_only_at_edge_pct  of the pitch.js-only frames, those reported
%                          within 20 cents of an end of its search (65 or 1200 Hz)
%     level_both_dbfs, level_pitchjs_only_dbfs  median loudness (RMS) of the
%                          frames both call voiced / only pitch.js calls voiced
%     hr_pitchjs_only      median harmonicRatio of the pitch.js-only frames
%   Writes results/real_takes_agreement.csv and results/fig_real_takes.png.

if nargin < 1, fresh = false; end
cfg = live_config();
resDir = fullfile(cfg.root, 'results');
choice = jsondecode(fileread(fullfile(resDir, 'best_matlab_method.json')));
best = string(choice.method);

takes = dir(fullfile(cfg.alzona, 'recordings', 'analysis', '*.wav'));
assert(~isempty(takes), 'No analysis takes found');
wav = string(fullfile({takes.folder}, {takes.name}))';
[~, names] = fileparts(wav);
names = string(names);
J = pitchjs_track(wav, fullfile(cfg.root, 'work', 'pitchjs_takes', names + ".csv"), cfg, fresh, 1);

tracks = cell(numel(wav), 1);
rows = cell(numel(wav) + 1, 1);
for k = 1:numel(wav)
    x = audioread(wav(k));
    M = matlab_pitch_track(x(:, 1), cfg, best);
    assert(height(M) == height(J{k}) && max(abs(M.t - J{k}.t)) < 1e-4, ...
        'pitch.js and MATLAB frames do not line up in %s', names(k));
    pjHz = J{k}.hz;
    pjHz(pjHz <= 0) = NaN;
    mHz = M.(best);
    mHz(M.hr < cfg.hrVoiced) = NaN;
    tracks{k} = table(M.t, pjHz, mHz, J{k}.clarity, J{k}.rms, M.hr, ...
        VariableNames=["t" "pitchjs_hz" "matlab_hz" "clarity" "rms" "hr"]);
    rows{k} = agreement(names(k), tracks{k}, cfg);
end
pooled = vertcat(tracks{:});
rows{end} = agreement("all takes", pooled, cfg);
T = vertcat(rows{:});
writetable(T, fullfile(resDir, 'real_takes_agreement.csv'));
disp(T);
C = clarity_on_takes(pooled);
writetable(C, fullfile(resDir, 'real_takes_clarity.csv'));
disp(C);
plot_takes(tracks, names, T, best, fullfile(resDir, 'fig_real_takes.png'));
end

function r = agreement(name, tr, cfg)
% tr: one row per frame; a NaN pitch = that detector calls the frame unvoiced.
a = tr.pitchjs_hz;
b = tr.matlab_hz;
va = ~isnan(a);
vb = ~isnan(b);
both = va & vb;
d = 1200 * log2(a(both) ./ b(both));            % + means pitch.js is higher
octave = abs(abs(d) - 1200) <= 100;
only = va & ~vb;
edge = only & (a >= cfg.range(2) * 2 ^ (-20 / 1200) | a <= cfg.range(1) * 2 ^ (20 / 1200));
dbfs = @(sel) 20 * log10(median(tr.rms(sel)));
r = table(name, numel(a), 100 * mean(va), 100 * mean(vb), 100 * mean(both), 100 * mean(va == vb), ...
    100 * mean(abs(d) <= 50), 100 * mean(octave), 100 * mean(octave & d > 0), ...
    100 * mean(octave & d < 0), 100 * mean(abs(d) > 50 & ~octave), median(abs(d(abs(d) <= 50))), ...
    100 * mean(only), 100 * mean(~va & vb), 100 * nnz(edge) / nnz(only), ...
    dbfs(both), dbfs(only), median(tr.hr(only)), ...
    VariableNames=["take" "frames" "pitchjs_voiced_pct" "matlab_voiced_pct" "both_voiced_pct" ...
    "voicing_agree_pct" "within50_pct" "octave_pct" "octave_pitchjs_up_pct" ...
    "octave_pitchjs_down_pct" "other_gross_pct" "median_diff_c" "pitchjs_only_pct" ...
    "matlab_only_pct" "pitchjs_only_at_edge_pct" "level_both_dbfs" "level_pitchjs_only_dbfs" ...
    "hr_pitchjs_only"]);
end

function C = clarity_on_takes(tr)
% clarity_roc.m finds a higher clarity cut-off than 0.5 better on the test
% sounds. Would it cost real singing? Of the pitch.js frames in each group,
% the share a cut-off c would still keep:
%   agreed       both detectors voiced and within 50 cents - surely singing
%   octave_apart both voiced but an octave apart - one of them is wrong
%   pitchjs_only MATLAB hears no clear voice there
both = ~isnan(tr.pitchjs_hz) & ~isnan(tr.matlab_hz);
d = 1200 * log2(tr.pitchjs_hz ./ tr.matlab_hz);
groups = {both & abs(d) <= 50, both & abs(abs(d) - 1200) <= 100, ~isnan(tr.pitchjs_hz) & isnan(tr.matlab_hz)};
cut = (0.5:0.05:0.9)';
kept = zeros(numel(cut), numel(groups));
for g = 1:numel(groups)
    kept(:, g) = arrayfun(@(c) 100 * mean(tr.clarity(groups{g}) >= c), cut);
end
C = array2table([cut kept], VariableNames=["clarity_cut" "agreed_kept_pct" ...
    "octave_apart_kept_pct" "pitchjs_only_kept_pct"]);
end

function plot_takes(tracks, names, T, best, file)
% An excerpt of every take (seconds 20-32) with both tracks, and the totals.
fig = figure(Visible="off", Position=[0 0 1500 1000]);
theme(fig, "light");
tl = tiledlayout(fig, 3, 2, TileSpacing="compact");
midi = @(hz) 69 + 12 * log2(hz / 440);
for k = 1:numel(tracks)
    nexttile(tl);
    hold on
    s = tracks{k}(tracks{k}.t >= 20 & tracks{k}.t <= 32, :);
    plot(s.t, midi(s.matlab_hz), 'o', Color=[0.00 0.45 0.74], MarkerSize=4, DisplayName="MATLAB " + best);
    plot(s.t, midi(s.pitchjs_hz), '.', Color=[0 0 0], MarkerSize=8, DisplayName="pitch.js");
    title(names(k), Interpreter="none", FontSize=9);
    xlabel("take time (s)");
    ylabel("MIDI note");
    grid on
    if k == 1, legend(Location="best"); end
end
nexttile(tl, [1 2]);
parts = [T.within50_pct, T.octave_pct, T.other_gross_pct];   % shares of both-voiced frames
labels = T.take;
long = strlength(labels) > 19;
labels(long) = extractBefore(labels(long), 20);             % the date and time of the take
b = bar(categorical(labels, labels), parts, "stacked");
b(1).DisplayName = "within 50 cents";
b(2).DisplayName = "an octave apart";
b(3).DisplayName = "other disagreement > 50 cents";
b(1).FaceColor = [0.47 0.67 0.19];
b(2).FaceColor = [0.85 0.33 0.10];
b(3).FaceColor = [0.6 0.6 0.6];
ylabel("% of frames both call voiced");
ylim([0 100]);
set(gca, TickLabelInterpreter="none");          % take names contain underscores
legend(Location="eastoutside");
title("Agreement between pitch.js and MATLAB " + best + " on the real takes");
grid on
exportgraphics(fig, file, Resolution=110);
close(fig);
end
