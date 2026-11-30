function R = run_feedback_model(cases)
%RUN_FEEDBACK_MODEL  Run tuning_feedback.slx (Simulink + Stateflow) on one or more inputs.
%   R = run_feedback_model(cases)
%   cases - struct array, one per run:
%           hz  - the pitch in each frame (Hz, -1 = no pitch), one per 1/60 s
%           ref - reference tuning, cents vs A440 (one number or one per frame)
%           P   - the display's settings (feedback_params)
%   R     - struct array: state (the model's output, one per frame), dev (the
%           Deviation block's output), hz_seen (the pitch the model read in
%           each frame - the checks use it to prove no frame was shifted)
%   Example:  R = run_feedback_model(struct('hz', hz, 'ref', 9.42, 'P', feedback_params(20, 30, 100, 300)));
%   Build the model first with build_feedback_model.

model = 'tuning_feedback';
here = fileparts(mfilename('fullpath'));
load_system(fullfile(here, [model '.slx']));
cleanup = onCleanup(@() close_system(model, 0));
in = repmat(Simulink.SimulationInput(model), numel(cases), 1);
for k = 1:numel(cases)
    hz = cases(k).hz(:);
    n = numel(hz);
    % Frame k is at (k-1) x 1/60 s - the same product the fixed-step solver
    % forms - so with interpolation off each step reads exactly its own frame.
    t = (0:n - 1)' * (1 / 60);
    ds = Simulink.SimulationData.Dataset;
    ds = ds.addElement(timeseries(hz, t), 'hz');
    ds = ds.addElement(timeseries(cases(k).ref(:) .* ones(n, 1), t), 'ref_cents');
    in(k) = in(k).setExternalInput(ds);
    in(k) = in(k).setModelParameter('StopTime', sprintf('%.17g', t(end)));
    for name = ["TOL_IN" "TOL_OUT" "HOLD_FRAMES" "SILENCE_FRAMES"]
        in(k) = in(k).setVariable(name, cases(k).P.(name), 'Workspace', model);
    end
end
out = sim(in, 'ShowProgress', 'off', 'UseFastRestart', 'on');
R = struct('state', cell(numel(cases), 1), 'dev', [], 'hz_seen', []);
for k = 1:numel(cases)
    assert(isempty(out(k).ErrorMessage), 'run %d failed: %s', k, out(k).ErrorMessage);
    y = out(k).yout;
    R(k).state = squeeze(y.get('state').Values.Data);
    R(k).dev = squeeze(y.get('dev').Values.Data);
    R(k).hz_seen = squeeze(y.get('hz').Values.Data);     % the hz_seen outport logs line "hz"
end
end
