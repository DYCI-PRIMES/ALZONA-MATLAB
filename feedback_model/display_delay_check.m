function R = display_delay_check(shifts)
%DISPLAY_DELAY_CHECK  Does the deploy check's answer still hold if the screen shows each verdict a frame or two later?
%   R = display_delay_check()
%   R = display_delay_check(shifts)   shifts in frames at 60 per second (default -2:4)
%   Run:  cd C:/Users/Robotics/Documents/alzona-matlab/feedback_model; R = display_delay_check;
%
%   WHY: deploy_check.m scores each note by what the display shows during the
%   middle 20-85% of the note, and assumes a frame is on screen the moment
%   its 2048-sample window ends. A real screen is later than that: React
%   draws the new state at the next screen refresh, and the microphone adds
%   its own delay. A note's middle is often only about 8 frames, so one or
%   two frames can change its verdict. The staging review (20 Nov 2026) found
%   this in JavaScript; this is the same check in MATLAB, so the report's
%   numbers can be made again from this folder.
%
%   ADDED AFTER deploy_check.m's decision. It is a sensitivity check, not
%   part of the decision rule, which was fixed before any number was seen.
%
%   What it does, for each shift s (s > 0: the screen is s frames late):
%   today's page (live_rule) and the deployed display (feedback_reference,
%   TOL_IN 15, TOL_OUT 20, no hold, SILENCE 300 ms) are run on the same
%   pitch.js frames, then scored by feedback_metrics with every frame shown
%   s/60 s later. The green flicker does not depend on s (a delay moves the
%   changes, it does not add or remove any). Two sets of frames:
%     "main"       - the singer's channel with ALZONA's leak taken out, as in
%                    deploy_check's decision
%     "live panel" - the left channel as saved, pitch.js with no gate, as the
%                    live panel (songs/Leader.jsx) calls it
%   and both truths of deploy_check (note-target and intonation-only). For
%   each shift it also says whether deploy_check's rule (C1, C2, C3) would
%   still say yes.
%
%   Check: at s = 0 the "main" figures must equal deploy_check.csv's main
%   pooled and per-take rows (to 1e-9), so these are the same frames, truths
%   and counting.
%
%   Writes results/display_delay_check.csv (one row per frames x shift x
%   truth x take) and results/display_delay_check.png.

if nargin < 1, shifts = -2:4; end
here = fileparts(mfilename('fullpath'));
root = fileparts(here);
outDir = fullfile(here, 'results');
wavDir = fullfile(fileparts(root), 'alzona-final', 'recordings', 'analysis');
P = feedback_params(15, 20, 0, 300);
FRAME = 1 / 60;
MAX_TAKE_DROP = 0.10;          % deploy_check's C3
TRUTHS = ["note-target" "intonation-only"];
POOLED = "pooled (3 judged takes)";

main = load_takes("cancelled");
live = main;
for k = 1:numel(live)
    F = singer_frames(fullfile(wavDir, live(k).name + ".wav"), "raw", "none");
    assert(height(F) == numel(live(k).hz), 'frame count differs for %s', live(k).name);
    live(k).t = F.t;
    live(k).hz = F.hz;
end
judged = find(arrayfun(@(tk) height(tk.notes) > 0, main));
truth = {arrayfun(@(tk) tk.notes, main, UniformOutput=false), ...
         arrayfun(@(tk) intonation_truth(tk, root), main, UniformOutput=false)};
sets = struct('name', {"main: leak-cancelled (deploy_check's frames)"; ...
                       "live panel: leak in, no gate (Leader.jsx)"}, ...
              'short', {"main"; "live panel"}, 'takes', {main; live});

rows = {};
for f = 1:numel(sets)
    takes = sets(f).takes;
    today = arrayfun(@(tk) live_rule(tk.hz), takes, UniformOutput=false);
    cand = arrayfun(@(tk) feedback_reference(tk.hz, tk.ref, P), takes, UniformOutput=false);
    singing = arrayfun(@(tk) nnz(tk.hz > 0) / 60, takes);
    flickToday = sum(cellfun(@(s) nnz(diff(s == 2)), today)) / sum(singing);
    flickCand = sum(cellfun(@(s) nnz(diff(s == 2)), cand)) / sum(singing);
    for s = shifts
        for r = 1:numel(TRUTHS)
            MsT = arrayfun(@(k) feedback_metrics(today{k}, takes(k).hz, takes(k).t, ...
                truth{r}{k}, 5, s * FRAME), judged);
            MsC = arrayfun(@(k) feedback_metrics(cand{k}, takes(k).hz, takes(k).t, ...
                truth{r}{k}, [3 4], s * FRAME), judged);
            groups = [num2cell(1:numel(judged)), {1:numel(judged)}];
            labels = [[takes(judged).label], POOLED];
            for g = 1:numel(groups)
                sT = pool_metrics(MsT(groups{g}));
                sC = pool_metrics(MsC(groups{g}));
                rows{end + 1, 1} = struct('frames', sets(f).short, 'shift_frames', s, ...
                    'shift_ms', 1000 * s * FRAME, 'truth', TRUTHS(r), 'take', labels(g), ...
                    'notes', sT.notes, ...
                    'today_green_flicker', flickToday, 'cand_green_flicker', flickCand, ...
                    'today_in_tune_green', sT.agree_in_tune, 'cand_in_tune_green', sC.agree_in_tune, ...
                    'today_out_flagged', sT.agree_out_binary, 'cand_out_flagged', sC.agree_out_binary, ...
                    'today_discrimination', sT.discrimination, ...
                    'cand_discrimination', sC.discrimination, ...
                    'discrimination_change', sC.discrimination - sT.discrimination); %#ok<AGROW> 2 x shifts x 2 x 4 rows
            end
        end
    end
end
T = struct2table(vertcat(rows{:}));

%% deploy_check's rule at every shift
T.rule_holds = NaN(height(T), 1);
summary = {};
for f = ["main" "live panel"]
    for s = shifts
        at = T.frames == f & T.shift_frames == s;
        pooled = T(at & T.take == POOLED, :);
        c1 = pooled.cand_green_flicker(1) < pooled.today_green_flicker(1);
        c2 = all(pooled.cand_discrimination >= pooled.today_discrimination);
        per = T(at & T.truth == "intonation-only" & T.take ~= POOLED, :);
        c3 = all(per.cand_discrimination >= per.today_discrimination - MAX_TAKE_DROP - 1e-12);
        T.rule_holds(at) = double(c1 && c2 && c3);
        summary{end + 1, 1} = struct('frames', f, 'shift_frames', s, 'C1', c1, 'C2', c2, ...
            'C3', c3, 'rule_holds', c1 && c2 && c3); %#ok<AGROW> one per frames and shift
    end
end
S = struct2table(vertcat(summary{:}));
same_as_deploy_check(T(T.frames == "main" & T.shift_frames == 0, :), here, POOLED);
writetable(T, fullfile(outDir, 'display_delay_check.csv'));

fprintf('\n== display delay: pooled discrimination, today -> deployed (3 judged takes)\n');
P0 = T(T.take == POOLED, :);
disp(P0(:, ["frames" "shift_ms" "truth" "today_discrimination" "cand_discrimination" ...
    "discrimination_change" "rule_holds"]));
disp(S);
plot_delay(T, POOLED, shifts, fullfile(outDir, 'display_delay_check.png'));
R = struct('rows', T, 'rule', S);
end

function same_as_deploy_check(T0, here, pooledName)
% At no shift the main frames must give deploy_check.csv's numbers exactly.
D = readtable(fullfile(here, 'results', 'deploy_check.csv'), TextType="string", ...
    VariableNamingRule="preserve");                % keeps the column "case" (a MATLAB keyword)
D = D(startsWith(D.("case"), "main"), :);
D.take(startsWith(D.take, "pooled (flicker")) = pooledName;
cols = ["today_discrimination" "cand_discrimination" "today_in_tune_green" ...
    "cand_in_tune_green" "today_out_flagged" "cand_out_flagged" "notes"];
for i = 1:height(T0)
    d = D(D.take == T0.take(i) & D.truth == T0.truth(i), :);
    assert(height(d) == 1, 'no deploy_check row for %s, %s', T0.take(i), T0.truth(i));
    got = T0{i, cols};
    want = d{1, cols};
    assert(max(abs(got - want)) < 1e-9, ...
        'display_delay_check at shift 0 does not reproduce deploy_check.csv (%s, %s):\nmine %s\ndeploy_check %s', ...
        T0.take(i), T0.truth(i), mat2str(got, 6), mat2str(want, 6));
end
fprintf('reproduces deploy_check.csv at shift 0 (%d rows)\n', height(T0));
end

function plot_delay(T, pooledName, shifts, file)
% Pooled discrimination of today's page and the deployed display against the
% shift, one tile per set of frames, both truths.
fig = figure(Visible="off", Position=[0 0 1500 560]);
theme(fig, "light");
tl = tiledlayout(fig, 1, 2, TileSpacing="compact");
title(tl, "How much the 'better at telling notes apart' result depends on screen timing");
sets = ["main" "live panel"];
names = ["leak-cancelled singer channel (the deploy check's frames)", ...
    "left channel as saved, no gate (what the live panel hears)"];
blue = [0.00 0.45 0.74];
orange = [0.85 0.33 0.10];
for f = 1:2
    ax = nexttile(tl);
    hold(ax, "on");
    for truth = ["note-target" "intonation-only"]
        Q = T(T.frames == sets(f) & T.take == pooledName & T.truth == truth, :);
        style = "-o";
        if truth == "intonation-only", style = "--s"; end
        plot(ax, 1000 * Q.shift_frames / 60, Q.today_discrimination, style, Color=blue, ...
            LineWidth=1.5, DisplayName="today's page, " + truth + " truth");
        plot(ax, 1000 * Q.shift_frames / 60, Q.cand_discrimination, style, Color=orange, ...
            LineWidth=1.5, DisplayName="deployed display, " + truth + " truth");
    end
    xline(ax, 0, ":", "deploy check's timing", LabelVerticalAlignment="top", ...
        LabelOrientation="horizontal", HandleVisibility="off");
    xticks(ax, 1000 * shifts / 60);
    xticklabels(ax, compose("%+d", round(1000 * shifts / 60)));
    xlabel(ax, "screen later than assumed (ms; one frame = 16.7 ms)");
    ylabel(ax, "pooled discrimination (0 = tells nothing, 1 = always right)");
    yline(ax, 0, "-", Color=[0.5 0.5 0.5], HandleVisibility="off");
    grid(ax, "on");
    title(ax, names(f));
    legend(ax, Location="southwest");
end
exportgraphics(fig, file, Resolution=110);
close(fig);
end

function N = intonation_truth(tk, root)
% deploy_check.m's intonation-only truth (the review's), unchanged - checked
% by same_as_deploy_check: each judged note of the part sung, by the distance
% of the singer's median pitch from the NEAREST semitone of ALZONA's tuning:
% in tune within 15 c, flat or sharp beyond 25 c, between left out.
N = table('Size', [0 3], 'VariableTypes', ["double" "double" "double"], ...
    'VariableNames', ["t_take" "d" "verdict"]);
S = jsondecode(fileread(fullfile(root, 'results', tk.name + "_check.json")));
if isempty(S.sang_part), return, end
R = S.notes(strcmp({S.notes.part}, S.sang_part));
hz = arrayfun(@(n) value_or_nan(n.sung_hz), R);
semis = 12 * log2(hz / 440) - tk.ref / 100;
dev = 100 * (semis - floor(semis + 0.5));
verdict = NaN(size(dev));
verdict(abs(dev) <= 15) = 2;
verdict(dev < -25) = 3;
verdict(dev > 25) = 4;
keep = ~isnan(verdict);
N = table([R(keep).t_take]', [R(keep).d]', verdict(keep), ...
    'VariableNames', ["t_take" "d" "verdict"]);
end

function v = value_or_nan(x)
% jsondecode turns JSON null into []: a note the singer was not heard on.
if isempty(x), v = NaN; else, v = x; end
end
