function export_feedback_vectors(P, file, extra)
%EXPORT_FEEDBACK_VECTORS  Write feedback_vectors.json: a back-to-back test for the JavaScript display.
%   Run, after simulate_feedback has chosen the setting:
%     cd C:/Users/Robotics/Documents/alzona-matlab/feedback_model; export_feedback_vectors
%   Then:  node js/check_vectors.mjs          (the reference port in js/)
%          node js/check_vectors.mjs feedback_vectors.json <your module.mjs>
%
%   export_feedback_vectors(P, file, extra) - optional, for other settings:
%   P     - the display's settings (feedback_params); [] = the chosen ones
%           in results/feedback_choice.json, as without arguments
%   file  - where to write; "" or left out = feedback_vectors.json here
%   extra - a struct whose fields replace or add top-level fields of the
%           file (e.g. about, inputs, parameters_source), written before
%           the vectors
%   Example (the deployed display, deploy_check.m's decision):
%     export_feedback_vectors(feedback_params(15, 20, 0, 300), 'feedback_vectors_deploy.json')
%   With no arguments it does exactly what it always did.
%
%   The file holds the chosen parameters (results/feedback_choice.json), the
%   exact rules and state numbers, and - for three inputs - every frame's
%   inputs (hz, ref_cents) and the state the Simulink model (tuning_feedback.slx)
%   put out for it:
%     - the whole 18:05 take (Isang Mundo, ALZONA on alto, the clearest singing)
%     - the 3000 frames of the 18:10 take (Lupang Hinirang, ALZONA at +9.42
%       cents) with the most singing in them
%     - stress_input: made-up singing that takes every one of the chart's
%       transitions, with three different references
%   Each vector starts from SILENT at its own first frame. The model's states
%   are checked against feedback_reference first; if one frame differs,
%   nothing is written.

here = fileparts(mfilename('fullpath'));
if nargin < 1 || isempty(P)
    C = jsondecode(fileread(fullfile(here, 'results', 'feedback_choice.json')));
    P = feedback_params(C.TOL_IN, C.TOL_OUT, C.HOLD_ms, C.SILENCE_ms);
end
if nargin < 2 || strlength(file) == 0
    file = fullfile(here, 'feedback_vectors.json');
elseif ~isfolder(fileparts(file))
    file = fullfile(here, file);                % a bare name goes next to this file
end
if nargin < 3, extra = struct(); end

takes = load_takes("cancelled");
whole = takes(contains([takes.label], "18:05"));
lupang = takes(contains([takes.label], "18:10"));
EXCERPT = 3000;
sung = movsum(double(lupang.hz > 0), [0 EXCERPT - 1], Endpoints="discard");
[~, first] = max(sung);
part = first:first + EXCERPT - 1;
[stressHz, stressRef] = stress_input();
V = struct( ...
    'name', {"18:05 Isang Mundo, whole take"; ...
             sprintf("18:10 Lupang Hinirang, frames %d-%d", part(1), part(end)); ...
             "stress: made-up singing that takes every transition"}, ...
    'source', {whole.name; lupang.name; "stress_input.m (rng 7)"}, ...
    'hz', {whole.hz; lupang.hz(part); stressHz}, ...
    'ref', {repmat(whole.ref, numel(whole.hz), 1); repmat(lupang.ref, EXCERPT, 1); stressRef});

R = run_feedback_model(arrayfun(@(v) struct('hz', v.hz, 'ref', v.ref, 'P', P), V));
vectors = cell(numel(V), 1);
for k = 1:numel(V)
    state = feedback_reference(V(k).hz, V(k).ref, P);
    assert(isequal(R(k).state(:), state) && all(R(k).hz_seen(:) == V(k).hz(:)), ...
        'model and feedback_reference disagree on "%s"', V(k).name);
    vectors{k} = struct('name', V(k).name, 'source', V(k).source, 'frames', numel(state), ...
        'hz', V(k).hz(:)', 'ref_cents', V(k).ref(:)', 'state', R(k).state(:)', ...
        'dev', round(R(k).dev(:)' * 1e6) / 1e6, ...
        'state_counts', struct('SILENT', nnz(state == 0), 'LISTENING', nnz(state == 1), ...
        'IN_TUNE', nnz(state == 2), 'FLAT', nnz(state == 3), 'SHARP', nnz(state == 4)));
end

J.about = ['Test vectors for the singer''s in-tune display (Sing.jsx). Feed each vector''s ' ...
    'frames, in order, to your implementation, starting fresh (state SILENT) at frame 1 of ' ...
    'each vector; its state must equal "state" on every frame.'];
J.made_by = sprintf(['export_feedback_vectors.m: tuning_feedback.slx (Simulink + Stateflow, ' ...
    'MATLAB %s), checked frame by frame against feedback_reference.m, %s'], version('-release'), ...
    string(datetime('now', Format='yyyy-MM-dd HH:mm')));
J.frame_rate_hz = 60;
J.parameters = struct('TOL_IN', P.TOL_IN, 'TOL_OUT', P.TOL_OUT, 'HOLD_FRAMES', P.HOLD_FRAMES, ...
    'SILENCE_FRAMES', P.SILENCE_FRAMES, 'HOLD_ms', P.HOLD_ms, 'SILENCE_ms', P.SILENCE_ms);
J.states = struct('value', {0; 1; 2; 3; 4}, ...
    'name', {'SILENT'; 'LISTENING'; 'IN_TUNE'; 'FLAT'; 'SHARP'}, ...
    'screen', {'no verdict: nothing sung for SILENCE_FRAMES frames (also the start)'; ...
               'a voice is heard, the verdict is not decided yet'; ...
               'in tune with ALZONA'; 'flat: sing a little higher'; 'sharp: sing a little lower'});
J.inputs = struct( ...
    'hz', 'pitch of the frame from detectPitch (pitch.js), Hz; -1 = no pitch (any value <= 0 counts as no pitch)', ...
    'ref_cents', 'the reference tuning in cents vs A440: ALZONA''s measured tuning in the song, e.g. +9.42');
J.rules = {
    'Frames are processed in order, one per screen refresh (60 per second). Start: state = SILENT (0), pending = 0, seen = 0, quiet = 0.'
    'voiced = hz > 0.'
    'NOT voiced: quiet = quiet + 1. If state != SILENT and quiet >= SILENCE_FRAMES, then state = SILENT, pending = 0, seen = 0. Nothing else changes: pending and seen are kept through short gaps. Output state.'
    'Voiced: quiet = 0. semis = 12 * log2(hz / 440) - ref_cents / 100; dev = 100 * (semis - floor(semis + 0.5)). dev is the distance in cents from the nearest semitone of the REFERENCE tuning, -50 <= dev < 50.'
    'Voiced: tol = TOL_OUT if state == IN_TUNE, else TOL_IN (hysteresis). verdict = IN_TUNE if abs(dev) <= tol; otherwise FLAT if dev < 0, else SHARP.'
    'Voiced: if verdict == pending then seen = seen + 1, else pending = verdict and seen = 1.'
    'Voiced: if state == SILENT then state = LISTENING; else if verdict != state and seen > HOLD_FRAMES (strictly greater) then state = verdict. The state changes at most once per frame. Output state.'
    'HOLD_FRAMES and SILENCE_FRAMES count frames at 60 per second (HOLD_ms = HOLD_FRAMES / 60 s). On a screen that refreshes faster (120 Hz) either analyse 60 times per second or recompute the frame counts for that rate.'};
J.reference_js = 'js/tuning_feedback.mjs implements these rules; js/check_vectors.mjs runs any implementation over this file.';
J.pass = 'state equal on every frame of every vector; dev (rounded here to 1e-6 cents) within 1e-5.';
for f = string(fieldnames(extra))'
    J.(f) = extra.(f);
end
J.vectors = vectors;
fid = fopen(file, 'w');
fwrite(fid, one_line_number_lists(jsonencode(J, PrettyPrint=true)), 'char');
fclose(fid);
fprintf('wrote %s: %s frames\n', file, strjoin(string(cellfun(@(v) v.frames, vectors)), ' + '));
end

function txt = one_line_number_lists(txt)
% PrettyPrint puts every number of a list on its own line; keep each list on
% one line so the rules at the top stay easy to read.
txt = regexprep(txt, '\[\s*\n\s*(-?\d)', '[$1');
txt = regexprep(txt, ',\s*\n\s*(-?\d)', ',$1');
txt = regexprep(txt, '(\d)\s*\n\s*\]', '$1]');
end
