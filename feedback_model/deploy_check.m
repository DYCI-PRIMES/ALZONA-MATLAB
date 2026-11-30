function D = deploy_check()
%DEPLOY_CHECK  Should the robot page get the new in-tune display? One yes/no, by a rule fixed before the numbers were seen.
%   D = deploy_check()
%   Run:  cd C:/Users/Robotics/Documents/alzona-matlab/feedback_model; D = deploy_check;
%   Needs ../results/<take>_check.json (analyze_all_takes) and the review's
%   pitch.js frames in work/. The frames without a gate are made here the
%   first time (pitch.js in Node, about half a minute per take and channel).
%   D - deploy (true/false), P (the candidate's settings), criteria (table),
%       rows (every number, as in the CSV)
%
%   THE CANDIDATE: TOL_IN 15 c, TOL_OUT 20 c, no hold (HOLD_FRAMES 0),
%   SILENCE 300 ms (SILENCE_FRAMES 18), judged against ALZONA's tuning
%   measured on her part files: alzona_tuning_cents in
%   ../results/<take>_check.json, the median over every note of the parts
%   she played in that take (+1.58 c for the 18:05 alto take, -0.90 c for
%   18:08, +4.75 c for Lupang Hinirang).
%   TODAY: the live page (songs/Leader.jsx, SingMirror.jsx, Sing.jsx): the
%   note name is green when it is within 15 cents of the nearest A440
%   semitone, judged afresh every frame; the last pitch stays on screen
%   (live_rule.m).
%
%   THE SAME INPUT AS THE REVIEW (../review/review_feedback_checks.m):
%   pitch.js frames of the singer's channel with ALZONA's leak taken out
%   (work/*_cancelled_pitchjs.csv), and two truths for each note:
%   (a) note-target truth (take_truth): the singer's median pitch on the
%       note they should sing, against that note at ALZONA's tuning: in tune
%       within 25 cents, flat or sharp beyond 50;
%   (b) intonation-only truth: the same median pitch against the NEAREST
%       semitone of ALZONA's tuning: in tune within 15 cents, flat or sharp
%       beyond 25. A wrong note sung on pitch counts as in tune here.
%   The scores, counted the way the review counted them:
%     green flicker  - times the green light goes on or off, per second of
%                      singing (frames with a pitch / 60)
%     in tune green  - share of in-tune notes whose most-shown state over the
%                      middle (20-85%) of the note is green (IN_TUNE)
%     out flagged    - share of out-of-tune notes shown as not in tune there
%                      (FLAT or SHARP; for today's page: not green)
%     discrimination - in tune green + out flagged - 1. 0 = the light says
%                      nothing about how the note was sung; 1 = always right
%   Per take (18:05, 18:08, 18:10) and pooled. "Pooled" is pooled as the
%   review did it: the flicker over all four takes (16:00 too - flicker needs
%   no truth), the note scores over the three takes with a verdict.
%
%   THE DECISION RULE (written here before any of these numbers was seen):
%   DEPLOY = true only if ALL of these hold on the frames above:
%   C1  pooled green flicker: candidate < today;
%   C2  pooled discrimination: candidate >= today, under BOTH truths;
%   C3  on each of the three takes alone, the candidate's discrimination
%       under the intonation-only truth is not more than 0.10 below today's.
%   Sensitivity rows (reported, NOT part of the decision):
%     - the left channel as saved, ALZONA's leak left in (room gate);
%     - the frames the live panel would see: Leader.jsx calls detectPitch
%       with NO gate (pitch.js's default floor), once per screen refresh,
%       on the microphone - here the saved left channel, leak left in;
%     - no gate on the leak-cancelled channel;
%     - the reference as the MEAN of the per-part file tunings
%       (alzona.file_tuning_by_part) instead of the median over her notes;
%     - every case also has a "3 judged takes only" pooled row (flicker
%       without 16:00).
%   Before anything else, the main case's pooled figures must equal the
%   review's own rows for today and 15/20/0 (review/results/
%   feedback_green_flicker.csv, feedback_intonation_truth.csv): proof that
%   these are the same frames and the same truths.
%
%   Writes results/deploy_check.csv (every number; the criteria and the
%   decision are the rows whose case is "DECISION"), results/deploy_check.png
%   and results/deploy_decision.json (decision, criteria and parameters, for
%   export_feedback_vectors and tests/DeployVectorsTest.m).

here = fileparts(mfilename('fullpath'));
root = fileparts(here);
outDir = fullfile(here, 'results');
wavDir = fullfile(fileparts(root), 'alzona-final', 'recordings', 'analysis');
P = feedback_params(15, 20, 0, 300);
assert(P.HOLD_FRAMES == 0 && P.SILENCE_FRAMES == 18, 'the candidate is HOLD 0 frames, SILENCE 18 frames');
MAX_TAKE_DROP = 0.10;
TRUTHS = ["note-target" "intonation-only"];
MAIN = "main: leak-cancelled, room gate (the review's frames)";
POOLED = "pooled (flicker 4 takes, notes 3 takes)";
POOLED3 = "pooled, 3 judged takes only";

main = load_takes("cancelled");
judged = find(arrayfun(@(tk) height(tk.notes) > 0, main));
truths = {arrayfun(@(tk) tk.notes, main, UniformOutput=false), ...
          arrayfun(@(tk) intonation_truth(tk, root), main, UniformOutput=false)};

refMean = main;
for k = 1:numel(refMean)
    refMean(k).ref = mean_part_reference(refMean(k), root);
end
cases = struct('name', {MAIN; ...
        "sensitivity: left channel as saved (leak in), room gate"; ...
        "sensitivity: live panel frames (leak in, no gate)"; ...
        "sensitivity: leak-cancelled, no gate"; ...
        "sensitivity: reference = mean of per-part file tunings"}, ...
    'short', {"main"; "leak in"; "live panel"; "no gate"; "mean ref"}, ...
    'takes', {main; load_takes("raw"); with_frames(main, wavDir, "raw", "none"); ...
              with_frames(main, wavDir, "cancelled", "none"); refMean});

rows = {};
for c = 1:numel(cases)
    rows = [rows; score_case(cases(c), truths, TRUTHS, judged, P, POOLED, POOLED3)]; %#ok<AGROW> five cases
end
T = struct2table(vertcat(rows{:}));
same_as_review(T(T.case == MAIN & T.take == POOLED, :), root);

%% The decision, by the rule above
pick = @(truth, take) T(T.case == MAIN & T.truth == truth & T.take == take, :);
crit = {};
a = pick("note-target", POOLED);
crit{end + 1} = criterion("C1 pooled green flicker: candidate < today", "", POOLED, ...
    a.today_green_flicker, a.cand_green_flicker, a.cand_green_flicker < a.today_green_flicker);
for truth = TRUTHS
    a = pick(truth, POOLED);
    crit{end + 1} = criterion("C2 pooled discrimination: candidate >= today", truth, POOLED, ...
        a.today_discrimination, a.cand_discrimination, ...
        a.cand_discrimination >= a.today_discrimination); %#ok<AGROW> one per truth
end
for k = judged
    a = pick("intonation-only", main(k).label);
    crit{end + 1} = criterion(sprintf("C3 one take: candidate >= today - %.2f", MAX_TAKE_DROP), ...
        "intonation-only", main(k).label, a.today_discrimination, a.cand_discrimination, ...
        a.cand_discrimination >= a.today_discrimination - MAX_TAKE_DROP - 1e-12); %#ok<AGROW> one per take
end
C = struct2table(vertcat(crit{:}));
deploy = all(C.met);
decisionRows = [C; struct2table(criterion("DEPLOY = C1 and C2 and C3", "", "", NaN, NaN, deploy))];
T.criterion_met = NaN(height(T), 1);
writetable([T; as_rows(decisionRows, T)], fullfile(outDir, 'deploy_check.csv'));

fprintf('\n== deploy check: candidate TOL_IN %g, TOL_OUT %g, HOLD %d frames, SILENCE %d frames\n', ...
    P.TOL_IN, P.TOL_OUT, P.HOLD_FRAMES, P.SILENCE_FRAMES);
disp(T(:, ["case" "take" "truth" "today_green_flicker" "cand_green_flicker" ...
    "today_discrimination" "cand_discrimination"]));
disp(decisionRows);
fprintf('DEPLOY = %s\n', string(deploy));

J = struct('made_by', sprintf('deploy_check.m (MATLAB %s), %s', version('-release'), ...
        string(datetime('now', Format='yyyy-MM-dd HH:mm'))), ...
    'rule', ['DEPLOY = true only if ALL hold, on the review''s frames (pitch.js, leak-cancelled ' ...
        'singer channel) and truths: C1 pooled green on/off changes per second of singing below ' ...
        'today''s; C2 pooled discrimination at least today''s under BOTH the note-target and the ' ...
        'intonation-only truth; C3 on each take (18:05, 18:08, 18:10) the discrimination under the ' ...
        'intonation-only truth not lower than today''s by more than 0.10. Pooled: flicker over all ' ...
        '4 takes, notes over the 3 judged takes, as review_feedback_checks.m.'], ...
    'deploy', deploy, ...
    'parameters', struct('TOL_IN', P.TOL_IN, 'TOL_OUT', P.TOL_OUT, 'HOLD_FRAMES', P.HOLD_FRAMES, ...
        'SILENCE_FRAMES', P.SILENCE_FRAMES, 'HOLD_ms', P.HOLD_ms, 'SILENCE_ms', P.SILENCE_ms, ...
        'frame_rate_hz', 60), ...
    'reference', ['ALZONA''s tuning measured on her part files, cents vs A440: the median over ' ...
        'every note of the parts she plays (results/part_tuning.json; in the takes ' ...
        'alzona_tuning_cents of results/<take>_check.json)'], ...
    'today', 'live page: |cents from the nearest A440 semitone| <= 15, every frame, no hysteresis', ...
    'criteria', table2struct(C));
fid = fopen(fullfile(outDir, 'deploy_decision.json'), 'w');
fwrite(fid, jsonencode(J, PrettyPrint=true), 'char');
fclose(fid);

plot_check(T, cases, judged, main, C, deploy, P, POOLED, fullfile(outDir, 'deploy_check.png'));
D = struct('deploy', deploy, 'P', P, 'criteria', C, 'rows', T);
end

function takes = with_frames(takes, wavDir, channel, gate)
% The same takes with pitch.js's frames from another channel or gate.
for k = 1:numel(takes)
    F = singer_frames(fullfile(wavDir, takes(k).name + ".wav"), channel, gate);
    assert(height(F) == numel(takes(k).hz), 'frame count differs for %s', takes(k).name);
    takes(k).t = F.t;
    takes(k).hz = F.hz;
    takes(k).clarity = F.clarity;
end
end

function ref = mean_part_reference(tk, root)
% The mean of the per-part file tunings of the parts ALZONA played, to 0.01 c.
S = jsondecode(fileread(check_file(tk, root)));
byPart = S.alzona.file_tuning_by_part;
ref = round(mean(cellfun(@(p) byPart.(p), cellstr(S.alzona_parts))), 2);
end

function rows = score_case(cs, truths, truthNames, judged, P, pooledName, pooled3Name)
% Today's page and the candidate on every take of one case, per take and pooled.
takes = cs.takes;
n = numel(takes);
today = arrayfun(@(tk) live_rule(tk.hz), takes, UniformOutput=false);
cand = arrayfun(@(tk) feedback_reference(tk.hz, tk.ref, P), takes, UniformOutput=false);
singing = arrayfun(@(tk) nnz(tk.hz > 0) / 60, takes);
greenToday = cellfun(@(s) nnz(diff(s == 2)), today);
greenCand = cellfun(@(s) nnz(diff(s == 2)), cand);
groups = [num2cell(1:n), {1:n}, {judged}];
labels = [[takes.label], pooledName, pooled3Name];
rows = cell(numel(truthNames) * numel(groups), 1);
i = 0;
for r = 1:numel(truthNames)
    N = truths{r};
    MsT = arrayfun(@(k) feedback_metrics(today{k}, takes(k).hz, takes(k).t, N{k}, 5), 1:n);
    MsC = arrayfun(@(k) feedback_metrics(cand{k}, takes(k).hz, takes(k).t, N{k}, [3 4]), 1:n);
    for g = 1:numel(groups)
        sel = groups{g};
        withNotes = find(ismember(sel, judged));
        sT = pool_metrics(MsT(sel), withNotes);
        sC = pool_metrics(MsC(sel), withNotes);
        verdicts = vertcat(MsT(sel(withNotes)).verdict);
        i = i + 1;
        rows{i} = struct('case', cs.name, 'take', labels(g), 'truth', truthNames(r), ...
            'takes_counted', numel(sel), 'singing_s', sum(singing(sel)), ...
            'today_green_changes', sum(greenToday(sel)), 'cand_green_changes', sum(greenCand(sel)), ...
            'today_green_flicker', sum(greenToday(sel)) / sum(singing(sel)), ...
            'cand_green_flicker', sum(greenCand(sel)) / sum(singing(sel)), ...
            'notes', numel(verdicts), 'in_tune_notes', nnz(verdicts == 2), ...
            'out_notes', nnz(verdicts ~= 2), ...
            'today_in_tune_green', sT.agree_in_tune, 'cand_in_tune_green', sC.agree_in_tune, ...
            'today_out_flagged', sT.agree_out_binary, 'cand_out_flagged', sC.agree_out_binary, ...
            'today_discrimination', sT.discrimination, 'cand_discrimination', sC.discrimination, ...
            'discrimination_change', sC.discrimination - sT.discrimination);
    end
end
end

function same_as_review(pooled, root)
% The main case's pooled rows must equal the review's rows for today and
% for 15/20 c, no hold: the same frames, the same truths, the same counting.
files = ["feedback_green_flicker.csv" "feedback_intonation_truth.csv"];
truths = ["note-target" "intonation-only"];
for f = 1:2
    R = readtable(fullfile(root, 'review', 'results', files(f)), TextType="string");
    mine = pooled(pooled.truth == truths(f), :);
    today = R(startsWith(R.display, "live page today"), :);
    cand = R(R.display == "model" & R.TOL_IN == 15 & R.TOL_OUT == 20 & R.HOLD_ms == 0, :);
    got = [mine.today_green_flicker mine.today_discrimination mine.today_in_tune_green ...
        mine.today_out_flagged mine.notes; mine.cand_green_flicker mine.cand_discrimination ...
        mine.cand_in_tune_green mine.cand_out_flagged mine.notes];
    want = [today.green_flicker today.discrimination today.agree_in_tune today.agree_out_binary ...
        today.notes; cand.green_flicker cand.discrimination cand.agree_in_tune ...
        cand.agree_out_binary cand.notes];
    assert(max(abs(got(:) - want(:))) < 1e-9, ...
        'deploy_check does not reproduce review/results/%s:\nmine %s\nreview %s', files(f), ...
        mat2str(got, 6), mat2str(want, 6));
    fprintf('reproduces review/results/%s (today and 15/20/0, pooled)\n', files(f));
end
end

function c = criterion(name, truth, take, today, cand, met)
c = struct('criterion', string(name), 'truth', string(truth), 'take', string(take), ...
    'today', today, 'candidate', cand, 'met', logical(met));
end

function R = as_rows(C, T)
% The criteria as rows of the result table: case "DECISION", the two values
% in the columns they compare, the rest empty.
R = repmat(T(1, :), height(C), 1);
for v = string(T.Properties.VariableNames)
    if isnumeric(R.(v)), R.(v)(:) = NaN; else, R.(v)(:) = ""; end
end
R.case(:) = "DECISION";
R.take = C.criterion + where(C.take);
R.truth = C.truth;
flick = startsWith(C.criterion, "C1");
R.today_green_flicker(flick) = C.today(flick);
R.cand_green_flicker(flick) = C.candidate(flick);
R.today_discrimination(~flick) = C.today(~flick);
R.cand_discrimination(~flick) = C.candidate(~flick);
R.discrimination_change(~flick) = C.candidate(~flick) - C.today(~flick);
R.criterion_met = double(C.met);
end

function s = where(take)
s = repmat("", size(take));
s(take ~= "") = " [" + take(take ~= "") + "]";
end

function N = intonation_truth(tk, root)
% The review's second truth (review_feedback_checks.m, intonation_truth),
% unchanged: each judged note of the part sung, by the distance of the
% singer's median pitch from the NEAREST semitone of ALZONA's tuning: in tune
% within 15 c, flat or sharp beyond 25 c, between left out.
N = table('Size', [0 3], 'VariableTypes', ["double" "double" "double"], ...
    'VariableNames', ["t_take" "d" "verdict"]);
S = jsondecode(fileread(check_file(tk, root)));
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

function f = check_file(tk, root)
f = fullfile(root, 'results', tk.name + "_check.json");
end

function v = value_or_nan(x)
% jsondecode turns JSON null into []: a note the singer was not heard on.
if isempty(x), v = NaN; else, v = x; end
end

function plot_check(T, cases, judged, main, C, deploy, P, pooledName, file)
% Top: the main case per take and pooled. Bottom: every case, pooled.
colors = hex2rgb(["#eb6834" "#2a78d6"]);           % today, candidate
fig = figure(Visible="off", Position=[0 0 1900 1020]);
theme(fig, "light");
tl = tiledlayout(fig, 2, 3, TileSpacing="compact", Padding="compact");
metrics = ["green_flicker" "discrimination" "discrimination"];
truths = ["note-target" "note-target" "intonation-only"];
titles = ["Green light on/off per second of singing (lower = calmer)", ...
    "Discrimination, note-target truth (higher = better)", ...
    "Discrimination, intonation-only truth (higher = better)"];
takeLabels = [[main(judged).label], pooledName];
mainName = cases(1).name;
axes1 = gobjects(1, 3);
for p = 1:3
    ax = nexttile(tl, p);
    axes1(p) = ax;
    Y = zeros(numel(takeLabels), 2);
    for k = 1:numel(takeLabels)
        r = T(T.case == mainName & T.take == takeLabels(k) & T.truth == truths(p), :);
        Y(k, :) = [r.("today_" + metrics(p)) r.("cand_" + metrics(p))];
    end
    b = bars(ax, Y, colors, replace(takeLabels, pooledName, "pooled"));
    if p == 3                                       % C3: the lowest the candidate may go
        x = b(2).XEndPoints(1:numel(judged));
        w = 0.6 * b(2).BarWidth / 2;
        plot(ax, [x - w / 2; x + w / 2], repmat(Y(1:numel(judged), 1)' - 0.10, 2, 1), "-", ...
            Color=[0.1 0.1 0.1], LineWidth=2.5, HandleVisibility="off");
        text(ax, x(1) + w / 2, Y(1, 1) - 0.10, "  lowest allowed (C3)", FontSize=9, ...
            VerticalAlignment="middle");
    end
    title(ax, titles(p) + " - main case");
end
caseNames = [cases.short];
for p = 1:3
    ax = nexttile(tl, 3 + p);
    Y = zeros(numel(cases), 2);
    for c = 1:numel(cases)
        r = T(T.case == cases(c).name & T.take == pooledName & T.truth == truths(p), :);
        Y(c, :) = [r.("today_" + metrics(p)) r.("cand_" + metrics(p))];
    end
    bars(ax, Y, colors, caseNames);
    title(ax, "Pooled, every case: " + extractBefore(titles(p), " ("));
end
lg = legend(axes1(1), ["today's page (A440, 15 c, every frame)", ...
    sprintf("candidate (%g/%g c, no hold, silence %g ms, vs ALZONA's part-file tuning)", ...
    P.TOL_IN, P.TOL_OUT, P.SILENCE_ms)], Orientation="horizontal");
lg.Layout.Tile = "north";
verdict = ["DO NOT DEPLOY" "DEPLOY"];
met = ["no" "yes"];
txt = strings(height(C), 1);
for k = 1:height(C)
    on = [C.take(k) C.truth(k)];
    txt(k) = sprintf("%s (%s): today %.3f, candidate %.3f - %s", C.criterion(k), ...
        strjoin(on(on ~= ""), ", "), C.today(k), C.candidate(k), met(C.met(k) + 1));
end
title(tl, sprintf("Deploy check: %s", verdict(deploy + 1)), FontWeight="bold");
subtitle(tl, strjoin(txt, newline), FontSize=9);
exportgraphics(fig, file, Resolution=100);
close(fig);
end

function b = bars(ax, Y, colors, labels)
% Grouped bars, today and candidate, each with its value.
hold(ax, "on");
b = bar(ax, Y, "grouped", EdgeColor="none", BarWidth=0.8);
for s = 1:2
    b(s).FaceColor = colors(s, :);
    up = b(s).YEndPoints >= 0;
    text(ax, b(s).XEndPoints(up), b(s).YEndPoints(up), compose("%.2f", Y(up, s)), ...
        HorizontalAlignment="center", VerticalAlignment="bottom", FontSize=9);
    text(ax, b(s).XEndPoints(~up), b(s).YEndPoints(~up), compose("%.2f", Y(~up, s)), ...
        HorizontalAlignment="center", VerticalAlignment="top", FontSize=9);
end
xticks(ax, 1:numel(labels));
xticklabels(ax, labels);
ylim(ax, [min(0, 1.25 * min(Y(:))), 1.15 * max(Y(:))]);    % room for the values
yline(ax, 0, "-", Color=[0.4 0.4 0.4], HandleVisibility="off");
grid(ax, "on");
ax.XGrid = "off";
end
