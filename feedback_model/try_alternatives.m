function try_alternatives()
%TRY_ALTERNATIVES  Do the obvious fixes get past the display's trade-off, and what limits any display here?
%   Run (after simulate_feedback):
%     cd C:/Users/Robotics/Documents/alzona-matlab/feedback_model; try_alternatives
%   simulate_feedback finds no setting that is both calmer than today's page
%   and as good at telling in-tune notes from out-of-tune ones. This script
%   measures, on the same takes and with the same metrics, three obvious fixes
%   at eight settings (no HOLD; HOLD 50-150 ms):
%     count down - a frame with another verdict counts the pending verdict
%                  down instead of restarting it (feedback_reference with
%                  COUNT_DOWN), so one stray frame cannot reset a run
%     median 5 / median 9 - the display is given the median of the last 5 / 9
%                  voiced pitches instead of each frame's own
%     clarity >= 0.75 - frames the detector is less sure of count as no pitch
%                  (pitch.js accepts 0.5; ../pitch_verification found 0.75
%                  keeps most frames MATLAB agrees with)
%   Flicker is always per second of the singing pitch.js heard (clarity 0.5),
%   so the variants are compared on the same time.
%   Writes results/feedback_alternatives.csv (one row per variant x setting,
%   today's page first) and results/feedback_note_facts.csv (per take: how
%   long the judged notes are, how many out-of-tune notes sit cleanly on
%   ANOTHER semitone - which no nearest-semitone display can flag - and how
%   far pitch.js's frames wander inside the in-tune notes).

here = fileparts(mfilename('fullpath'));
outDir = fullfile(here, 'results');
takes = load_takes("cancelled");
judged = find(arrayfun(@(tk) height(tk.notes) > 0, takes));

variants = struct( ...
    'name', {"model as built"; "count down"; "median 5"; "median 9"; "clarity >= 0.75"}, ...
    'input', {@(tk) tk.hz; @(tk) tk.hz; @(tk) median_last(tk.hz, 5); @(tk) median_last(tk.hz, 9); ...
              @(tk) gate(tk.hz, tk.clarity, 0.75)}, ...
    'countDown', {false; true; false; false; false});
settings = [15 15 0; 25 30 0; 15 15 50; 20 20 50; 25 30 50; 30 40 50; 20 25 100; 25 30 150];

rows = {row("live page today", [15 15 0], score(@(tk) live_rule(tk.hz), 5, takes, judged))};
for v = 1:numel(variants)
    for s = 1:height(settings)
        P = feedback_params(settings(s, 1), settings(s, 2), settings(s, 3), 300);
        P.COUNT_DOWN = variants(v).countDown;
        show = @(tk) feedback_reference(variants(v).input(tk), tk.ref, P);
        rows{end + 1} = row(variants(v).name, settings(s, :), score(show, [3 4], takes, judged)); %#ok<AGROW>
    end
end
A = struct2table(vertcat(rows{:}));
writetable(A, fullfile(outDir, 'feedback_alternatives.csv'));
disp(A);

facts = arrayfun(@note_facts, takes(judged));
N = struct2table(facts);
writetable(N, fullfile(outDir, 'feedback_note_facts.csv'));
disp(N);
end

function s = score(display, outStates, takes, judged)
% Run a display on every take and pool the figures (see pool_metrics).
Ms = arrayfun(@(tk) feedback_metrics(display(tk), tk.hz, tk.t, tk.notes, outStates), takes);
s = pool_metrics(Ms, judged);
end

function r = row(name, setting, s)
r = struct('variant', name, 'TOL_IN', setting(1), 'TOL_OUT', setting(2), 'HOLD_ms', setting(3), ...
    'flicker', s.flicker, 'agreement', s.agreement, 'agreement_binary', s.agreement_binary, ...
    'agree_in_tune', s.agree_in_tune, 'agree_out_binary', s.agree_out_binary, ...
    'discrimination', s.discrimination);
end

function hs = median_last(hz, k)
% Each voiced frame gets the median of the last k voiced pitches (itself included).
hs = hz;
v = find(hz > 0);
for j = 1:numel(v)
    hs(v(j)) = median(hz(v(max(1, j - k + 1):j)));
end
end

function hz = gate(hz, clarity, cut)
hz(clarity < cut) = -1;
end

function f = note_facts(tk)
% What limits any display on this take's judged notes.
N = tk.notes;
out = N.verdict ~= 2;
onOther = out & abs(N.err - 100 * round(N.err / 100)) <= 25;   % cleanly on another semitone
spread = NaN(height(N), 1);
for j = find(~out)'
    a = N.t_take(j) + 0.20 * N.d(j);
    b = N.t_take(j) + 0.85 * N.d(j);
    c = 1200 * log2(tk.hz(tk.t >= a & tk.t <= b & tk.hz > 0));
    if numel(c) >= 3
        spread(j) = median(abs(c - median(c)));          % robust: octave slips do not dominate
    end
end
f = struct('take', tk.label, 'judged_notes', height(N), 'in_tune', nnz(~out), ...
    'out_of_tune', nnz(out), 'out_on_another_semitone', nnz(onOther), ...
    'note_s_median', median(N.d), 'note_s_p25', prctile(N.d, 25), 'note_s_p75', prctile(N.d, 75), ...
    'frames_in_note_median', median(round(0.65 * N.d * 60)), ...
    'pitchjs_spread_in_tune_cents', median(spread, 'omitnan'));
end
