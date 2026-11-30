function R = clarity_roc()
%CLARITY_ROC  Is 0.5 the right clarity cut-off for pitch.js?
%   R = clarity_roc()
%   Needs work/frames_synthetic.mat and results/best_matlab_method.json from
%   verify_pitch_detector.m. Run (under a minute):
%     matlab -batch "cd('C:/Users/Robotics/Documents/alzona-matlab/pitch_verification'); clarity_roc"
%
%   In every frame that passes its noise gate, pitch.js finds a candidate
%   pitch and its clarity (how strongly the sound repeats at that period,
%   0 to 1), then refuses the candidate when clarity < 0.5. The runner logs
%   the candidate and its clarity even when refused, so the decision can be
%   replayed for any cut-off c: a frame is voiced when its candidate is in
%   65-1200 Hz and its clarity >= c (c = 0.5 gives exactly the live result).
%   For every c from 0 to 1, over the whole test set except the low-edge
%   stress test:
%     recall_pct        truly voiced frames given a pitch
%     correct_pct       truly voiced frames given a pitch within 50 cents
%     fa_all_pct        truly unvoiced frames given a pitch (silence, room
%                       noise between notes, noise bursts)
%     fa_bursts_pct     the same, only the noise bursts with no tone at all
%                       (noiseonly clips) - the frames that get past the gate
%     wrong_shown_pct   pitches shown that are more than 50 cents out
%     youden            recall_pct - fa_all_pct (higher is better)
%   The same sweep of MATLAB's voicing rule (harmonicRatio >= h, with the
%   best MATLAB method's pitch) is drawn for comparison.
%   Writes results/clarity_sweep.csv and results/fig_clarity_roc.png.

cfg = live_config();
resDir = fullfile(cfg.root, 'results');
load(fullfile(cfg.root, 'work', 'frames_synthetic.mat'), 'F', 'clips');
choice = jsondecode(fileread(fullfile(resDir, 'best_matlab_method.json')));
best = string(choice.method);

% The low-edge stress test (notes down to 65 Hz) is left out, as in the overall scores.
inSweep = clips.set(F.clip) ~= "lowedge";
voiced = F.voicing == 1 & inSweep;
unvoiced = F.voicing == 0 & inSweep;
bursts = unvoiced & clips.set(F.clip) == "noiseonly" & ~isnan(F.burst_dbfs);
cuts = (0:100)' / 100;                           % exact hundredths, so 0.5 is exactly 0.5
live = cuts == cfg.clarity;

% pitch.js: "ok" frames passed at 0.5, "unclear" ones were refused only for
% clarity - both have an in-range candidate. Using the logged reason at the
% live cut-off keeps c = 0.5 exact despite the CSV's 4-decimal rounding.
ok = F.pj_why == "ok";
unclear = F.pj_why == "unclear";
pjSays = @(c) (ok & F.pj_clarity >= c) | (unclear & F.pj_clarity >= c & c < cfg.clarity);
R = sweep(cuts, pjSays, F.pj_raw, F, voiced, unvoiced, bursts);
asLive = sweep(cfg.clarity, @(~) ~isnan(F.pj_hz), F.pj_raw, F, voiced, unvoiced, bursts);
assert(isequal(asLive{1, 2:end}, R{live, 2:end}), ...
    'replaying c = 0.5 does not reproduce the live decision');

H = sweep(cuts, @(h) F.hr >= h, F.(best), F, voiced, unvoiced, bursts);

% One CSV: pitch.js's sweep, then MATLAB's harmonicRatio sweep beside it.
Hcsv = H;
Hcsv.Properties.VariableNames = "matlab_hr_" + H.Properties.VariableNames;
writetable([renamevars(R, "cut", "clarity_cut"), Hcsv], fullfile(resDir, 'clarity_sweep.csv'));

[~, iBest] = max(R.youden);
fprintf('clarity 0.5: recall %.1f%%, correct %.1f%%, false alarms %.2f%% (bursts %.1f%%), wrong shown %.2f%%\n', ...
    R{live, ["recall_pct" "correct_pct" "fa_all_pct" "fa_bursts_pct" "wrong_shown_pct"]});
fprintf('best Youden cut-off: %.2f (recall %.1f%%, false alarms %.2f%%)\n', ...
    cuts(iBest), R.recall_pct(iBest), R.fa_all_pct(iBest));
disp(R(ismember(round(100 * cuts), 10:10:90), :));

plot_roc(R, H, F, voiced, bursts, best, cfg, fullfile(resDir, 'fig_clarity_roc.png'));
end

function T = sweep(cuts, saysAt, hz, F, voiced, unvoiced, bursts)
% Score a voicing rule at every cut-off. saysAt(c) -> frames given a pitch.
n = numel(cuts);
[recall, correct, faAll, faBursts, wrong] = deal(zeros(n, 1));
right = abs(1200 * log2(hz ./ F.f0_true)) <= 50;   % NaN pitch -> false
for k = 1:n
    says = saysAt(cuts(k));
    recall(k) = 100 * mean(says(voiced));
    correct(k) = 100 * mean(says(voiced) & right(voiced));
    faAll(k) = 100 * mean(says(unvoiced));
    faBursts(k) = 100 * mean(says(bursts));
    shown = says & voiced;
    wrong(k) = 100 * mean(~right(shown));
end
T = table(cuts, recall, correct, faAll, faBursts, wrong, recall - faAll, ...
    VariableNames=["cut" "recall_pct" "correct_pct" "fa_all_pct" "fa_bursts_pct" ...
    "wrong_shown_pct" "youden"]);
end

function plot_roc(R, H, F, voiced, bursts, best, cfg, file)
fig = figure(Visible="off", Position=[0 0 1400 820]);
theme(fig, "light");
tl = tiledlayout(fig, 2, 2, TileSpacing="compact");
pjCol = [0 0 0];
hrCol = [0.00 0.45 0.74];
marks = [0.3 0.5 0.7 0.9];

fa = ["fa_all_pct" "fa_bursts_pct"];
faLabel = ["false alarms (% of all unvoiced frames)" "false alarms (% of noise-burst frames)"];
rocTitle = ["ROC over all unvoiced frames" "ROC over noise bursts only (no tone)"];
faZoom = [15 60];                                % the useful corner of each ROC
for j = 1:2                                      % ROC: all unvoiced frames, then bursts only
    nexttile(tl);
    hold on
    plot(H.(fa(j)), H.recall_pct, '--', Color=hrCol, LineWidth=1.5, DisplayName="MATLAB, harmonicRatio cut-off");
    plot(R.(fa(j)), R.recall_pct, '-', Color=pjCol, LineWidth=2, DisplayName="pitch.js, clarity cut-off");
    for c = marks
        i = abs(R.cut - c) < 1e-9;
        plot(R.(fa(j))(i), R.recall_pct(i), 'o', Color=pjCol, MarkerFaceColor=(c == 0.5) * [1 0.2 0.2] + (c ~= 0.5) * [1 1 1], ...
            HandleVisibility="off");
        text(R.(fa(j))(i), R.recall_pct(i), "  " + c, Color=pjCol, FontSize=8);
        i = abs(H.cut - c) < 1e-9;
        plot(H.(fa(j))(i), H.recall_pct(i), 's', Color=hrCol, HandleVisibility="off");
        text(H.(fa(j))(i), H.recall_pct(i), "  " + c, Color=hrCol, FontSize=8);
    end
    xlim([0 faZoom(j)]);
    ylim([90 100.5]);
    xlabel(faLabel(j));
    ylabel("recall (% of sung frames given a pitch)");
    title(rocTitle(j) + ", zoomed in");
    grid on
    if j == 1, legend(Location="southeast"); end
end

nexttile(tl);                                    % what each cut-off would do
hold on
plot(R.cut, R.recall_pct, '-', Color=pjCol, LineWidth=2, DisplayName="recall");
plot(R.cut, R.correct_pct, '--', Color=pjCol, LineWidth=1.5, DisplayName="given a pitch within 50 cents");
plot(R.cut, R.fa_bursts_pct, '-', Color=[0.85 0.33 0.10], LineWidth=1.5, DisplayName="false alarms on noise bursts");
plot(R.cut, R.fa_all_pct, ':', Color=[0.85 0.33 0.10], LineWidth=2, DisplayName="false alarms, all unvoiced");
plot(R.cut, R.wrong_shown_pct, '-', Color=[0.49 0.18 0.56], LineWidth=1.5, DisplayName="pitches shown > 50 cents out");
xline(cfg.clarity, "--", "live: 0.5", HandleVisibility="off");
xlabel("pitch.js clarity cut-off");
ylabel("%");
title("pitch.js: what each clarity cut-off would do");
legend(Location="eastoutside");
grid on

nexttile(tl);                                    % clarity of tones vs of noise that got past the gate
hold on
hasCand = ismember(F.pj_why, ["ok" "unclear"]);
edges = 0:0.02:1;
histogram(F.pj_clarity(voiced & hasCand), edges, Normalization="probability", ...
    FaceColor=[0.47 0.67 0.19], DisplayName="sung frames");
histogram(F.pj_clarity(bursts & hasCand), edges, Normalization="probability", ...
    FaceColor=[0.85 0.33 0.10], DisplayName="noise-burst frames");
xline(cfg.clarity, "--", "0.5", HandleVisibility="off");
set(gca, YScale="log");
xlabel("clarity of pitch.js's candidate");
ylabel("share of frames (log scale)");
title("Clarity of frames that passed the noise gate");
legend(Location="northwest");
grid on

title(tl, "pitch.js clarity cut-off (MATLAB comparison uses " + best + " + harmonicRatio)");
exportgraphics(fig, file, Resolution=110);
close(fig);
end
