function T = check_model_vs_reference()
%CHECK_MODEL_VS_REFERENCE  Prove the Stateflow model and feedback_reference.m agree, frame for frame.
%   T = check_model_vs_reference()
%   Run:  cd C:/Users/Robotics/Documents/alzona-matlab/feedback_model
%         build_feedback_model; check_model_vs_reference
%   Runs tuning_feedback.slx (Simulink + Stateflow) and feedback_reference.m on
%   the same inputs and compares every frame:
%     - the state shown must be identical on every frame;
%     - the deviation must agree to 1e-9 cents;
%     - the model must have read each frame's own pitch (hz_seen = hz).
%   Inputs: stress_input (made-up singing that hits every rule, with three
%   reference tunings) and the four takes (the singer's pitch from pitch.js,
%   ALZONA's measured tuning). Settings: the live page's numbers (15/15 cents,
%   no hold), three more that span the sweep in simulate_feedback, and the
%   chosen setting once simulate_feedback has written results/feedback_choice.json.
%   The two are written differently on purpose - the chart counts each
%   condition with its own counter, the reference keeps one pending verdict -
%   so agreeing on every frame is a real check, not a copy compared with itself.
%   Writes results/model_vs_reference.csv (one row per input x setting) and
%   results/model_transitions.csv (how often the model took each transition,
%   over all runs). Stops with an error if any frame differs or any of the
%   chart's transitions was never taken.

here = fileparts(mfilename('fullpath'));
settings = [feedback_params(15, 15, 0, 300), feedback_params(10, 20, 50, 100), ...
    feedback_params(25, 30, 150, 300), feedback_params(30, 40, 250, 500)];
choiceFile = fullfile(here, 'results', 'feedback_choice.json');
if isfile(choiceFile)
    C = jsondecode(fileread(choiceFile));
    settings(end + 1) = feedback_params(C.TOL_IN, C.TOL_OUT, C.HOLD_ms, C.SILENCE_ms);
end

[hz, ref] = stress_input();
inputs = struct('name', "stress", 'hz', hz, 'ref', ref);
for tk = load_takes("cancelled")
    inputs(end + 1) = struct('name', tk.label, 'hz', tk.hz, 'ref', tk.ref); %#ok<AGROW>
end

[I, S] = ndgrid(1:numel(inputs), 1:numel(settings));
cases = arrayfun(@(i, s) struct('hz', inputs(i).hz, 'ref', inputs(i).ref, 'P', settings(s)), ...
    I(:), S(:));
fprintf('Simulating %d runs of tuning_feedback.slx...\n', numel(cases));
tic;
R = run_feedback_model(cases);
fprintf('...%.0f s\n', toc);

rows = cell(numel(cases), 1);
pairs = zeros(5);                              % pairs(from+1, to+1): times the model went from -> to
for c = 1:numel(cases)
    P = cases(c).P;
    [state, dev] = feedback_reference(cases(c).hz, cases(c).ref, P);
    m = R(c).state;
    hzIn = cases(c).hz(:);
    bad = find(m ~= state);
    first = NaN;
    if ~isempty(bad), first = bad(1); end
    rows{c} = struct('input', inputs(I(c)).name, 'TOL_IN', P.TOL_IN, 'TOL_OUT', P.TOL_OUT, ...
        'HOLD_FRAMES', P.HOLD_FRAMES, 'SILENCE_FRAMES', P.SILENCE_FRAMES, ...
        'frames', numel(state), 'frames_model', numel(m), ...
        'frames_read_wrong', nnz(R(c).hz_seen ~= hzIn), ...
        'state_mismatches', numel(bad), 'first_mismatch_frame', first, ...
        'max_dev_diff_cents', max(abs(R(c).dev - dev)), 'display_changes', nnz(diff(m)));
    change = find(diff(m) ~= 0);
    for j = change(:)'
        pairs(m(j) + 1, m(j + 1) + 1) = pairs(m(j) + 1, m(j + 1) + 1) + 1;
    end
end
T = struct2table([rows{:}]);
writetable(T, fullfile(here, 'results', 'model_vs_reference.csv'));
disp(T);

% The chart's eleven transitions, as state changes (Voice -> Silent can leave
% from any of the four Voice states, so it is counted once over all four).
names = ["SILENT", "LISTENING", "IN_TUNE", "FLAT", "SHARP"];
chartTransitions = {
    "Silent -> Voice (Listening)", pairs(1, 2)
    "Voice -> Silent", sum(pairs(2:5, 1))
    "Listening -> InTune", pairs(2, 3)
    "Listening -> Flat", pairs(2, 4)
    "Listening -> Sharp", pairs(2, 5)
    "InTune -> Flat", pairs(3, 4)
    "InTune -> Sharp", pairs(3, 5)
    "Flat -> InTune", pairs(4, 3)
    "Flat -> Sharp", pairs(4, 5)
    "Sharp -> InTune", pairs(5, 3)
    "Sharp -> Flat", pairs(5, 4)};
Tr = cell2table(chartTransitions, 'VariableNames', ["transition" "times_taken"]);
for k = 2:5                                     % which states Voice -> Silent left from
    Tr = [Tr; {"  of which " + names(k) + " -> SILENT", pairs(k, 1)}]; %#ok<AGROW>
end
writetable(Tr, fullfile(here, 'results', 'model_transitions.csv'));
disp(Tr);

assert(all(T.frames_model == T.frames), 'the model did not produce one state per frame');
assert(all(T.frames_read_wrong == 0), 'the model read some frames at the wrong time');
assert(all(T.state_mismatches == 0), 'model and feedback_reference disagree');
assert(all(T.max_dev_diff_cents < 1e-9), 'the Deviation block and feedback_reference disagree');
assert(all(Tr.times_taken(1:height(chartTransitions)) > 0), 'a transition was never taken');
fprintf(['check_model_vs_reference: %d runs, %d frames - the model and the reference ' ...
    'agree on every frame; every transition was taken\n'], height(T), sum(T.frames));
end
