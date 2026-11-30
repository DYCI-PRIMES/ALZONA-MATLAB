function review_feedback_checks()
%REVIEW_FEEDBACK_CHECKS  Reviewer's checks of the in-tune display study (../feedback_model).
%   Run after simulate_feedback and export_feedback_vectors:
%     cd C:/Users/Robotics/Documents/alzona-matlab/review; review_feedback_checks
%   Writes review/results/:
%   1. feedback_green_flicker.csv - simulate_feedback compares "display changes
%      per second" of today's page (2 states: green / not green) with the
%      model's (5 states: every Silent, Listening and Flat<->Sharp change counts
%      too). Here every display is also counted the same way: how often the
%      green light goes on or off per second of singing.
%   2. feedback_per_take_choice.csv - the agreed choice rule applied to each
%      take on its own: if the takes pick different settings, the pooled
%      choice is not a property of the display but of the mix of takes.
%   3. feedback_intonation_truth.csv - a second truth that measures what a
%      nearest-semitone display CAN see: each note's median pitch (MATLAB,
%      ../results/<take>_check.json) against the NEAREST semitone of ALZONA's
%      tuning: in tune |dev| <= 15 c, flat/sharp |dev| > 25 c, between left out.
%      A wrong note sung on pitch is "in tune" here. All 75 settings and today.
%   4. feedback_guard_counterpart.csv - the self-hearing guard (Sing.jsx)
%      measured against the parts ALZONA would really sing there. Sing.jsx never
%      plays the singer's own part, but in these takes (made with Leader.jsx)
%      ALZONA played the singer's part as well, so simulate_feedback's guard
%      figure is mostly unison doubling.
%   5. feedback_equivalence_random.csv - tuning_feedback.slx against
%      feedback_reference.m on random input built to sit on the thresholds,
%      with edge settings (no hold, SILENCE of 1 frame, TOL_IN = TOL_OUT).
%   6. feedback_vectors_vs_simulink.csv - every state in feedback_vectors.json
%      re-made by running tuning_feedback.slx on the file's own inputs.

here = fileparts(mfilename('fullpath'));
fm = fullfile(fileparts(here), 'feedback_model');
addpath(fm);
outDir = fullfile(here, 'results');
if ~exist(outDir, 'dir'), mkdir(outDir); end

takes = load_takes("cancelled");
judged = find(arrayfun(@(tk) height(tk.notes) > 0, takes));
[tolIn, gap, holdMs] = ndgrid([10 15 20 25 30], [0 5 10], [0 50 100 150 250]);
settings = arrayfun(@(i) feedback_params(tolIn(i), tolIn(i) + gap(i), holdMs(i), 300), ...
    (1:numel(tolIn))');
today = arrayfun(@(tk) live_rule(tk.hz), takes, UniformOutput=false);
model = cell(numel(settings), 1);
for s = 1:numel(settings)
    model{s} = arrayfun(@(tk) feedback_reference(tk.hz, tk.ref, settings(s)), takes, ...
        UniformOutput=false);
end

%% 1 + 3. Every display counted the same way, against both truths
truths = struct('name', {"note the singer should sing (as simulate_feedback)"; ...
                         "nearest semitone of ALZONA's tuning (intonation only)"}, ...
                'notes', {arrayfun(@(tk) tk.notes, takes, UniformOutput=false); ...
                          arrayfun(@intonation_truth, takes, UniformOutput=false)});
files = ["feedback_green_flicker.csv" "feedback_intonation_truth.csv"];
for r = 1:numel(truths)
    N = truths(r).notes;
    rows = {score_row("live page today (A440, 15 c)", [15 15 0], today, 5, takes, N, judged)};
    for s = 1:numel(settings)
        P = settings(s);
        rows{end + 1} = score_row("model", [P.TOL_IN P.TOL_OUT P.HOLD_ms], model{s}, [3 4], ...
            takes, N, judged); %#ok<AGROW>
    end
    T = struct2table(vertcat(rows{:}));
    t0 = T(1, :);
    T.calmer_and_as_discriminating = T.green_flicker < t0.green_flicker & ...
        T.discrimination >= t0.discrimination;
    T.calmer_and_as_discriminating(1) = false;
    writetable(T, fullfile(outDir, files(r)));
    fprintf('\n== truth: %s (%d notes: %d in tune, %d out)\n', truths(r).name, t0.notes, ...
        t0.in_tune_notes, t0.notes - t0.in_tune_notes);
    fprintf('today: green flicker %.2f/s, discrimination %.3f\n', t0.green_flicker, t0.discrimination);
    fprintf('settings with less green flicker AND at least today''s discrimination: %d of %d\n', ...
        nnz(T.calmer_and_as_discriminating), numel(settings));
    disp(sortrows(T(T.calmer_and_as_discriminating, :), "discrimination", "descend"));
end

%% 2. The agreed rule, take by take
C = jsondecode(fileread(fullfile(fm, 'results', 'feedback_choice.json')));
rows = {};
for h = judged
    Ms = cellfun(@(sh) feedback_metrics(sh{h}, takes(h).hz, takes(h).t, takes(h).notes, [3 4]), ...
        model, UniformOutput=false);
    Ms = [Ms{:}];
    m = arrayfun(@(M) pool_metrics(M), Ms);
    k = agreed_rule([m.flicker]', [m.agreement]', [settings.HOLD_ms]', ...
        [settings.TOL_OUT]' - [settings.TOL_IN]');
    pooled = find([settings.TOL_IN] == C.TOL_IN & [settings.TOL_OUT] == C.TOL_OUT & ...
        [settings.HOLD_ms] == C.HOLD_ms);
    rows{end + 1} = struct('take', takes(h).label, 'TOL_IN', settings(k).TOL_IN, ...
        'TOL_OUT', settings(k).TOL_OUT, 'HOLD_ms', settings(k).HOLD_ms, ...
        'agreement', m(k).agreement, 'discrimination', m(k).discrimination, ...
        'flicker', m(k).flicker, 'pooled_choice_agreement', m(pooled).agreement, ...
        'pooled_choice_discrimination', m(pooled).discrimination); %#ok<AGROW>
end
T = struct2table(vertcat(rows{:}));
writetable(T, fullfile(outDir, 'feedback_per_take_choice.csv'));
fprintf('\n== the agreed rule on each take alone (pooled choice: %g/%g c, %g ms)\n', ...
    C.TOL_IN, C.TOL_OUT, C.HOLD_ms);
disp(T);

%% 4. The guard against the parts ALZONA would sing in Sing.jsx
G = struct2table(arrayfun(@guard_counterpart, takes(judged)));
writetable(G, fullfile(outDir, 'feedback_guard_counterpart.csv'));
fprintf('\n== self-hearing guard\n');
disp(G);

%% 5. Simulink vs feedback_reference on random input at the thresholds
rng(11);
edge = [feedback_params(15, 15, 0, 300), feedback_params(20, 20, 50, 17), ...
    feedback_params(10, 30, 250, 300)];
edge(end + 1) = feedback_params(25, 25, 0, 300); edge(end).SILENCE_FRAMES = 1;
for k = 1:8
    tin = 5 * randi([1 6]);
    edge(end + 1) = feedback_params(tin, tin + 5 * randi([0 3]), 50 * randi([0 4]), 50 * randi([1 8])); %#ok<AGROW>
end
cases = arrayfun(@(P) random_case(P), edge);
R = run_feedback_model(cases);
rows = cell(numel(cases), 1);
for c = 1:numel(cases)
    state = feedback_reference(cases(c).hz, cases(c).ref, cases(c).P);
    P = cases(c).P;
    rows{c} = struct('TOL_IN', P.TOL_IN, 'TOL_OUT', P.TOL_OUT, 'HOLD_FRAMES', P.HOLD_FRAMES, ...
        'SILENCE_FRAMES', P.SILENCE_FRAMES, 'frames', numel(state), ...
        'frames_on_a_threshold', cases(c).onEdge, ...
        'state_mismatches', nnz(R(c).state(:) ~= state), ...
        'display_changes', nnz(diff(state)));
end
T = struct2table(vertcat(rows{:}));
writetable(T, fullfile(outDir, 'feedback_equivalence_random.csv'));
fprintf('\n== Simulink vs feedback_reference, random input: %d runs, %d frames, %d mismatches\n', ...
    height(T), sum(T.frames), sum(T.state_mismatches));
disp(T);

%% 6. feedback_vectors.json re-made by the model
J = jsondecode(fileread(fullfile(fm, 'feedback_vectors.json')));
P = feedback_params(J.parameters.TOL_IN, J.parameters.TOL_OUT, J.parameters.HOLD_ms, ...
    J.parameters.SILENCE_ms);
V = J.vectors;
R = run_feedback_model(arrayfun(@(v) struct('hz', v.hz, 'ref', v.ref_cents, 'P', P), V));
T = table(string({V.name}'), arrayfun(@(v) v.frames, V), ...
    arrayfun(@(k) nnz(R(k).state(:) ~= V(k).state(:)), (1:numel(V))'), ...
    arrayfun(@(k) max(abs(R(k).dev(:) - V(k).dev(:))), (1:numel(V))'), ...
    'VariableNames', ["vector" "frames" "states_differ" "max_dev_diff_cents"]);
writetable(T, fullfile(outDir, 'feedback_vectors_vs_simulink.csv'));
fprintf('\n== feedback_vectors.json re-made by tuning_feedback.slx\n');
disp(T);
end

function r = score_row(name, setting, shown, outStates, takes, notes, judged)
% One display on every take, against one truth, counted three ways.
Ms = arrayfun(@(k) feedback_metrics(shown{k}, takes(k).hz, takes(k).t, notes{k}, outStates), ...
    1:numel(takes));
s = pool_metrics(Ms, judged);
singing = sum([Ms.singing_s]);
green = sum(cellfun(@(sh) nnz(diff(sh == 2)), shown)) / singing;
verdicts = vertcat(Ms(judged).verdict);
r = struct('display', name, 'TOL_IN', setting(1), 'TOL_OUT', setting(2), 'HOLD_ms', setting(3), ...
    'flicker', s.flicker, 'green_flicker', green, 'notes', s.notes, ...
    'in_tune_notes', nnz(verdicts == 2), 'agreement_binary', s.agreement_binary, ...
    'agree_in_tune', s.agree_in_tune, 'agree_out_binary', s.agree_out_binary, ...
    'discrimination', s.discrimination);
end

function k = agreed_rule(flicker, agreement, holdMs, gap)
% simulate_feedback's choice rule, unchanged: within 2 points of the best
% exact agreement, the least flicker; ties to the shorter HOLD, then the smaller gap.
ok = find(agreement >= max(agreement) - 0.02);
[~, order] = sortrows([flicker(ok) holdMs(ok) gap(ok)]);
k = ok(order(1));
end

function N = intonation_truth(tk)
% Each judged note of the part sung, by its distance from the NEAREST
% semitone of ALZONA's tuning (not from the note it should be).
N = table('Size', [0 3], 'VariableTypes', ["double" "double" "double"], ...
    'VariableNames', ["t_take" "d" "verdict"]);
S = jsondecode(fileread(check_file(tk)));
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

function g = guard_counterpart(tk)
% Share of the singer's voiced frames that Sing.jsx's guard (within 0.35
% semitone of a note ALZONA is singing at that moment) would throw away,
% (a) with the parts ALZONA really played in the take, as simulate_feedback
% measured it, and (b) with every part EXCEPT the singer's, which is what
% Sing.jsx plays (it never sings the singer's own line).
S = jsondecode(fileread(check_file(tk)));
v = find(tk.hz > 0);
tNow = tk.t(v) + 1024 / 48000;            % the page's "now" is the window's end
midi = 69 + 12 * log2(tk.hz(v) / 440);
played = ismember({S.notes.part}, S.alzona_parts);
other = ~strcmp({S.notes.part}, S.sang_part);
[aPlaying, aThrown] = guarded(S.notes(played), tNow, midi);
[bPlaying, bThrown] = guarded(S.notes(other), tNow, midi);
g = struct('take', tk.label, 'singer_part', string(S.sang_part), ...
    'alzona_played', string(strjoin(S.alzona_parts, '+')), ...
    'share_thrown_as_played', aThrown / max(1, aPlaying), ...
    'other_parts', string(strjoin(setdiff(unique({S.notes.part}), {S.sang_part}), '+')), ...
    'share_thrown_other_parts_only', bThrown / max(1, bPlaying));
end

function [playing, thrown] = guarded(notes, tNow, midi)
on = false(size(tNow));
hit = false(size(tNow));
for j = 1:numel(notes)
    now = tNow >= notes(j).t_take & tNow < notes(j).t_take + notes(j).d;
    on = on | now;
    hit = hit | (now & abs(midi - notes(j).midi) < 0.35);
end
playing = nnz(on);
thrown = nnz(hit);
end

function c = random_case(P)
% Random singing: runs of voiced frames whose deviation is drawn so that a
% third of the frames sit within 0.01 cent of TOL_IN or TOL_OUT, split by
% gaps of 1 .. 2 x SILENCE_FRAMES unvoiced frames, under a random reference.
n = 3000;
ref = 40 * rand - 20;
dev = 100 * rand(n, 1) - 50;
edges = [P.TOL_IN, P.TOL_OUT] .* [-1; 1];                 % the four thresholds
pick = rand(n, 1) < 1 / 3;
dev(pick) = edges(randi(4, nnz(pick), 1)) + 0.02 * rand(nnz(pick), 1) - 0.01;
% Hold a value for a few frames at a time, as a voice does.
runs = cumsum(rand(n, 1) < 0.3);
dev = dev(runs - runs(1) + 1);
semitone = randi([-20 15], n, 1);
hz = 440 * 2 .^ ((semitone + ref / 100 + dev / 100) / 12);
k = 1;
while k < n                                               % unvoiced gaps
    k = k + randi(60);
    len = randi(2 * P.SILENCE_FRAMES + 1);
    hz(k:min(n, k + len - 1)) = -1;
    k = k + len;
end
onEdge = min(abs(abs(dev) - [P.TOL_IN P.TOL_OUT]), [], 2) <= 0.01;
c = struct('hz', hz, 'ref', ref, 'P', P, 'onEdge', nnz(onEdge & hz > 0));
end

function f = check_file(tk)
f = fullfile(fileparts(fileparts(mfilename('fullpath'))), 'results', tk.name + "_check.json");
end

function v = value_or_nan(x)
% jsondecode turns JSON null into []: a note the singer was not heard on.
if isempty(x), v = NaN; else, v = x; end
end
