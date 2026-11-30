function export_deploy_vectors()
%EXPORT_DEPLOY_VECTORS  Write feedback_vectors_deploy.json: the test data for the display going onto the robot page.
%   Run, after deploy_check:
%     cd C:/Users/Robotics/Documents/alzona-matlab/feedback_model; export_deploy_vectors
%   Reads results/deploy_decision.json (deploy_check.m). Only if it says
%   DEPLOY, it writes feedback_vectors_deploy.json with export_feedback_vectors:
%   the same three inputs as feedback_vectors.json (the whole 18:05 take, a
%   3000-frame stretch of the 18:10 take, the made-up stress input), each
%   frame's hz, ref_cents (ALZONA's tuning measured on her part files), the
%   state tuning_feedback.slx (Simulink + Stateflow) gives with the deployed
%   settings, the deviation, and the complete rules. Then it runs the
%   JavaScript back-to-back test on it (js/check_vectors.mjs, Node); its
%   printout goes to results/js_back_to_back_deploy.txt and any mismatch
%   stops with an error.
%   Check:  node js/check_vectors.mjs feedback_vectors_deploy.json [your module.mjs]

here = fileparts(mfilename('fullpath'));
root = fileparts(here);
D = jsondecode(fileread(fullfile(here, 'results', 'deploy_decision.json')));
if ~D.deploy
    fprintf('deploy_check decided NOT to deploy: no feedback_vectors_deploy.json\n');
    return
end
p = D.parameters;
P = feedback_params(p.TOL_IN, p.TOL_OUT, p.HOLD_ms, p.SILENCE_ms);
assert(P.HOLD_FRAMES == p.HOLD_FRAMES && P.SILENCE_FRAMES == p.SILENCE_FRAMES, ...
    'the decision''s frame counts do not follow from its times');
ref = @(take) take_reference(fullfile(root, 'results', [take '_check.json']));

extra.about = ['Test vectors for the singer''s in-tune display as it goes onto the robot ' ...
    'page (songs/Leader.jsx, mirrored by songs/SingMirror.jsx), with the settings ' ...
    'deploy_check.m decided on (feedback_model/results/deploy_decision.json). Feed each ' ...
    'vector''s frames, in order, to your implementation, starting fresh (state SILENT) at ' ...
    'frame 1 of each vector; its state must equal "state" on every frame.'];
extra.inputs = struct( ...
    'hz', 'pitch of the frame from detectPitch (pitch.js), Hz; -1 = no pitch (any value <= 0 counts as no pitch)', ...
    'ref_cents', sprintf(['the reference tuning in cents vs A440: ALZONA''s tuning measured ' ...
    'on her part files (results/part_tuning.json; the median over every note of the parts ' ...
    'she plays). In these vectors %+.2f (Isang Mundo, alto) and %+.2f (Lupang Hinirang, all ' ...
    'four parts); the stress vector uses 0, +9.42 and -20.9 only to move the semitone grid.'], ...
    ref('2026-11-19_18-05-36_Isang-Mundo-Isang-Awit_alto'), ...
    ref('2026-11-19_18-10-46_Lupang-Hinirang_soprano-alto-tenor-bass')));
extra.parameters_source = sprintf(['feedback_model/results/deploy_decision.json, written by ' ...
    'feedback_model/deploy_check.m: TOL_IN %g c, TOL_OUT %g c, HOLD_FRAMES %d, SILENCE %g ms, ' ...
    'accepted by a rule fixed before the numbers were seen (see results/deploy_check.csv).'], ...
    P.TOL_IN, P.TOL_OUT, P.HOLD_FRAMES, P.SILENCE_ms);
export_feedback_vectors(P, 'feedback_vectors_deploy.json', extra);

[status, printed] = system(sprintf('node "%s" "%s"', fullfile(here, 'js', 'check_vectors.mjs'), ...
    fullfile(here, 'feedback_vectors_deploy.json')));
fprintf('%s', printed);
fid = fopen(fullfile(here, 'results', 'js_back_to_back_deploy.txt'), 'w');
fwrite(fid, printed, 'char');
fclose(fid);
assert(status == 0, 'the JavaScript back-to-back test failed on feedback_vectors_deploy.json');
end

function c = take_reference(checkFile)
% ALZONA's tuning in a take, from her part files, to 0.01 cent (as load_takes).
S = jsondecode(fileread(checkFile));
c = round(S.alzona_tuning_cents, 2);
end
