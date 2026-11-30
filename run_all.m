function T = run_all(stages)
%RUN_ALL  Make every result in this folder again, in order, and time each step.
%   run_all                         all four stages, in order
%   run_all("takes")                one stage: "takes", "pitch", "feedback" or "deploy"
%   run_all(["pitch" "feedback"])   several (they always run in the order below)
%   T = run_all(...)                also returns the timing table
%   From Git Bash (MATLAB R2026b; Node.js must be on the PATH). The shell
%   removes double quotes, so write MATLAB text in single quotes there:
%     matlab -batch "cd('C:/Users/Robotics/Documents/alzona-matlab'); run_all"
%     matlab -batch "cd('C:/Users/Robotics/Documents/alzona-matlab'); run_all('takes')"
%   Needs the robot project next to this folder, ../alzona-final (only read):
%   the recorded takes, the songs and the browser's own pitch.js.
%   Each stage can run in a MATLAB session of its own. The order matters:
%   stage 3 reads the take analysis that stage 1 writes, and stage 4 reads
%   stages 1 and 3 (and the reviewer's tables) as well.
%   Every self-test and check stops the run with an error if it fails.
%   Each step's time goes to results/quality/run_all_timing.csv (a stage run
%   on its own replaces only its own rows).
%
%   The steps, and the time each took on the team laptop on 20 Nov 2026 with
%   the robot's backend running (seconds, from run_all_timing.csv; add about
%   1.5 minutes for MATLAB to start). All three stages: 1735 s, about 29 min.
%   1. "takes": the take analysis -> results/, review/results/     458 s (7.6 min)
%      takecheck/pitch_resolution_check  track_pitch on 60 known notes        11
%      takecheck/alignment_selftest      align_take: a known delay and hold   22
%      takecheck/leak_selftest           cancel_leak on fake singer channels  59
%      takecheck/player_hold_selftest    holds made like ALZONA's player      17
%      review/leak_gain_check            how loud the leak really was         30
%      analyze_all_takes                 singing_check on all four takes     318
%      review/compare_before_after.mjs, same_note_check.mjs, hold_gap_notes.mjs
%                                        the reviewer's tables (Node)        < 1 each
%   2. "pitch": the pitch detector -> pitch_verification/results/  1076 s (17.9 min)
%      make_test_signals                 249 test sounds of known pitch       78
%      verify_pitch_detector             pitch.js and pitch() scored         839
%                                        (most of it pitch.js in Node: new
%                                        test sounds make it run on all of them)
%      explain_pitchjs_failures          why pitch.js went wrong              11
%      clarity_roc                       the clarity cut-off                  15
%      compare_real_takes                pitch.js vs pitch() on the takes     27
%      review_checks                     the reviewer's checks               107
%   3. "feedback": the in-tune display -> feedback_model/results/   201 s (3.4 min)
%      build_feedback_model              builds tuning_feedback.slx           72
%      simulate_feedback                 today's page and 75 settings         87
%      check_model_vs_reference          Stateflow = reference, every frame   12
%      export_feedback_vectors           feedback_vectors.json                 4
%      try_alternatives                  three other fixes                     5
%      js/check_vectors.mjs              JavaScript back-to-back test (Node) < 1
%      review/review_feedback_checks     the reviewer's checks                20
%   4. "deploy": before the display goes onto the robot page (20 Nov 2026,
%      each step timed on its own, not yet by run_all)   ~710 s first, ~370 s after
%      feedback_model/deploy_check       candidate vs today's page, the
%                                        yes/no rule, every number           404
%                                        (most of it pitch.js without a gate,
%                                        made once and kept: 59 s after that)
%      takecheck/measure_part_tuning     ALZONA's tuning, every part and song 87
%      takecheck/reference_tone_check    the starting tone vs her tuning     ~115
%                                        (it measures the songs again; 28 s
%                                        when given measure_part_tuning's answer)
%      feedback_model/export_deploy_vectors  feedback_vectors_deploy.json
%                                        from Simulink + the JS test          50
%      feedback_model/display_delay_check  the deploy check with the screen
%                                        2 frames early to 4 late (added after
%                                        the review)                         ~60
%   pitch.js's answers on the real takes are kept in pitch_verification/work/
%   and feedback_model/work/ and only worked out again when a take changes.

root = fileparts(mfilename('fullpath'));
steps = all_steps();
order = unique([steps.stage], 'stable');
if nargin < 1, stages = order; end
stages = string(stages);
unknown = setdiff(stages, order);
assert(isempty(unknown), 'run_all: no stage "%s" (the stages are %s)', ...
    strjoin(unknown, ', '), strjoin(order, ', '));

todo = steps(ismember([steps.stage], stages));
rows = cell(numel(todo), 1);
for k = 1:numel(todo)
    s = todo(k);
    fprintf('\n===== %s, step %d of %d: %s =====\n', s.stage, k, numel(todo), s.name);
    started = tic;
    run_step(fullfile(root, s.folder), s.name, s.output);
    rows{k} = struct('stage', s.stage, 'step', fullfile(s.folder, s.name), ...
        'seconds', round(toc(started), 1), ...
        'finished', string(datetime('now', Format='yyyy-MM-dd HH:mm:ss')));
end
T = save_timing(fullfile(root, 'results', 'quality', 'run_all_timing.csv'), ...
    struct2table(vertcat(rows{:})), order);
disp(T);
end

function steps = all_steps()
% Every step: its stage, the folder it runs in, what it runs (a MATLAB
% function in that folder, or a Node script) and, for a Node script, the file
% its printout is kept in ("" = none).
step = @(stage, folder, name, output) struct('stage', stage, 'folder', folder, ...
    'name', name, 'output', output);
steps = [
    step("takes", "takecheck", "pitch_resolution_check", "")
    step("takes", "takecheck", "alignment_selftest", "")
    step("takes", "takecheck", "leak_selftest", "")
    step("takes", "takecheck", "player_hold_selftest", "")
    step("takes", "review", "leak_gain_check", "")
    step("takes", "", "analyze_all_takes", "")
    step("takes", "review", "compare_before_after.mjs", "")
    step("takes", "review", "same_note_check.mjs", "")
    step("takes", "review", "hold_gap_notes.mjs", "")
    step("pitch", "pitch_verification", "make_test_signals", "")
    step("pitch", "pitch_verification", "verify_pitch_detector", "")
    step("pitch", "pitch_verification", "explain_pitchjs_failures", "")
    step("pitch", "pitch_verification", "clarity_roc", "")
    step("pitch", "pitch_verification", "compare_real_takes", "")
    step("pitch", "pitch_verification", "review_checks", "")
    step("feedback", "feedback_model", "build_feedback_model", "")
    step("feedback", "feedback_model", "simulate_feedback", "")
    step("feedback", "feedback_model", "check_model_vs_reference", "")
    step("feedback", "feedback_model", "export_feedback_vectors", "")
    step("feedback", "feedback_model", "try_alternatives", "")
    step("feedback", fullfile("feedback_model", "js"), "check_vectors.mjs", ...
        fullfile("..", "results", "js_back_to_back.txt"))
    step("feedback", "review", "review_feedback_checks", "")
    step("deploy", "feedback_model", "deploy_check", "")
    step("deploy", "takecheck", "measure_part_tuning", "")
    step("deploy", "takecheck", "reference_tone_check", "")
    step("deploy", "feedback_model", "export_deploy_vectors", "")
    step("deploy", "feedback_model", "display_delay_check", "")];
end

function run_step(folder, name, output)
% Run one step from its own folder, as its help says to, and come back.
back = cd(folder);
restore = onCleanup(@() cd(back));
if endsWith(name, ".mjs")
    [status, printed] = system(sprintf('node "%s"', name));
    fprintf('%s', printed);
    assert(status == 0, 'run_all: node %s failed', name);
    if output ~= ""
        fid = fopen(output, 'w');
        fwrite(fid, printed, 'char');
        fclose(fid);
    end
else
    feval(name);
end
end

function T = save_timing(file, new, order)
% The timing table: this run's stages replace their rows from an earlier
% run, the other stages' rows are kept, all in stage order.
T = new;
if isfile(file)
    opts = setvartype(detectImportOptions(file), ["stage" "step" "finished"], 'string');
    old = readtable(file, opts);
    T = [old(~ismember(old.stage, new.stage), :); new];
end
[~, rank] = ismember(T.stage, order);
[~, i] = sort(rank);              % sort keeps the steps' own order within a stage
T = T(i, :);
folder = fileparts(file);
if ~exist(folder, 'dir'), mkdir(folder); end
writetable(T, file);
end
