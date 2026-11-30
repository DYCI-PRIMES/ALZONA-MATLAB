function [T, cases, Ys] = compare_with_replica(opts)
%COMPARE_WITH_REPLICA  Back-to-back test: the Stateflow controller against the firmware replica, pass by pass.
%   T = compare_with_replica()          every case; writes results/stateflow_equivalence.csv
%                                        and results/stateflow_compare_nominal.png
%   T = compare_with_replica(opts)      opts.which = "all" | "short" | case names
%                                        opts.rebuild = true: build the model again first
%                                        opts.write = false: no files
%
%   THE TWO IMPLEMENTATIONS
%     replica     fw/AlzonaFirmware.m: the .ino copied 1:1 into a MATLAB class
%     controller  stateflow/alzona_controller.slx: the same firmware drawn as
%                 Stateflow state machines + MATLAB functions, written separately
%                 (build_alzona_controller.m, chart_src/). It never calls the replica.
%   1. sf_record_cases runs the replica in closed loop with the plant (run_twin)
%      and with the robot's real sensor history (replay_telemetry), and keeps
%      for every loop pass its inputs and outputs (RecordingFirmware).
%      13 of the 14 telemetry runs were recorded while the robot ran 70f999cd
%      (runs 1-9) or 0079d570 (runs 10-13), only run 14 on 2282fbf3. Both
%      sides here run 2282fbf3, so these runs test chart = replica on real
%      input sequences, not chart = robot.
%   2. sf_run_model feeds the SAME per-pass inputs to the controller.
%   3. sf_compare_case compares every output, every printed line (as event
%      codes and the numbers in them) and 67 inside values, pass by pass.
%   The controller is driven "open loop" by the replica's recorded inputs:
%   as long as both give the same outputs, the closed loop would also be the same.
%
%   T: one row per case: scenario, source, passes, mismatches (passes with
%   any difference; floats at the single-precision level), mismatches_exact
%   (floats bit for bit), output / event / internal mismatches, events and
%   printed numbers compared, the largest float difference, the first
%   mismatch, the note, and the event codes the controller printed in that
%   case (coverage). Also writes results/stateflow_event_coverage.csv: every
%   event of sf_event_codes and the cases that printed it (an event no case
%   printed is a firmware path this comparison has NOT checked).

here = fileparts(mfilename('fullpath'));
root = fileparts(here);
addpath(fullfile(root, 'fw'), fullfile(root, 'plant'), fullfile(root, 'sim'), here);
if nargin < 1, opts = struct(); end
o = struct('which', "all", 'rebuild', false, 'write', true, 'quiet', false);
f = fieldnames(opts);
for i = 1:numel(f), o.(f{i}) = opts.(f{i}); end

mdlFile = fullfile(here, 'alzona_controller.slx');
% build again when asked, when missing, or when older than its sources
src = [dir(fullfile(here, 'chart_src', '*.m')); dir(fullfile(here, 'build_alzona_controller.m')); ...
       dir(fullfile(here, 'sf_event_codes.m')); dir(fullfile(here, 'sf_command_code.m')); ...
       dir(fullfile(here, 'sf_io_layout.m')); dir(fullfile(root, 'fw', 'fw_params.m'))];
m = dir(mdlFile);
if o.rebuild || isempty(m) || any([src.datenum] > m.datenum)
    build_alzona_controller(struct('pictures', o.write));
end
P = fw_params("2282fbf3");
cases = sf_record_cases(o.which, struct('quiet', o.quiet));
rows = cell(numel(cases), 1);
Ys = cell(numel(cases), 1);
for i = 1:numel(cases)
    t0 = tic;
    Ys{i} = sf_run_model(cases(i));
    R = sf_compare_case(cases(i), Ys{i}, P);
    rows{i} = R;
    if ~o.quiet
        fprintf('compare_with_replica: %-18s %6d passes  %d mismatches (exact %d)  events %d  %.1f s\n', ...
            R.name, R.passes, R.mismatches, R.mismatchesExact, R.eventsCompared, toc(t0));
        if strlength(R.first) > 0, fprintf('    first: %s\n', R.first); end
    end
end
S = [rows{:}];
% coverage: which event codes the controller printed in each case
E = sf_event_codes(P);
L = sf_io_layout();
seen = strings(numel(cases), 1);
seenBy = repmat({strings(1, 0)}, height(E), 1);      % per event name: the cases that printed it
for i = 1:numel(cases)
    [nm, base] = eventNames(Ys{i}, L, E);
    seen(i) = strjoin(nm, " ");
    for b = unique(base)
        seenBy{E.name == b}(end + 1) = cases(i).name;
    end
end
T = table([S.name]', [cases.source]', [S.passes]', [S.mismatches]', [S.mismatchesExact]', ...
    [S.outputMismatches]', [S.eventMismatches]', [S.internalMismatches]', [S.eventsCompared]', ...
    [S.valuesCompared]', [S.unknownLines]', [S.maxFloatDiff]', [S.first]', [cases.note]', seen, ...
    'VariableNames', {'scenario', 'source', 'passes', 'mismatches', 'mismatches_exact', ...
    'output_mismatches', 'event_mismatches', 'internal_mismatches', 'events_compared', ...
    'printed_numbers_compared', 'unknown_lines', 'max_float_abs_diff', 'first_mismatch', 'note', 'event_codes_seen'});
nCases = cellfun(@numel, seenBy);
C = table(E.name, E.code, E.kind, nCases, string(cellfun(@(c) strjoin(c, " "), seenBy, "UniformOutput", false)), ...
    'VariableNames', {'event', 'code', 'kind', 'cases_printing_it', 'cases'});
if ~o.quiet
    fprintf('compare_with_replica: %d of %d events printed in at least one case\n', nnz(nCases > 0), height(E));
end
if o.write
    resultsDir = fullfile(root, 'results');
    writetable(T, fullfile(resultsDir, 'stateflow_equivalence.csv'));
    writetable(C, fullfile(resultsDir, 'stateflow_event_coverage.csv'));
    k = find([cases.name] == "nominalMano", 1);
    if ~isempty(k)
        plotNominal(cases(k), Ys{k}, fullfile(resultsDir, 'stateflow_compare_nominal.png'));
    end
end
end


function [nm, base] = eventNames(Y, L, E)
% The event codes the controller put out in one case, as names: plain codes
% by their name, motor codes as NAME_Left/Right/Climb, "who" codes as
% NAME_MANO/CLIMB (see sf_event_codes). base = the row names in E.
c = Y(:, L.col.ev);
c = unique(c(c > 0))';
nm = strings(1, numel(c));  base = strings(1, numel(c));
mot = ["Left" "Right" "Climb"];  who = ["MANO" "CLIMB"];
for i = 1:numel(c)
    k = find(E.code == c(i) & E.kind == "plain", 1);
    if ~isempty(k), nm(i) = E.name(k);  base(i) = E.name(k);  continue; end
    k = find(E.kind == "motor" & c(i) - E.code >= 1 & c(i) - E.code <= 3, 1);
    if ~isempty(k), nm(i) = E.name(k) + "_" + mot(c(i) - E.code(k));  base(i) = E.name(k);  continue; end
    k = find(E.kind == "who" & c(i) - E.code >= 0 & c(i) - E.code <= 1, 1);
    if ~isempty(k), nm(i) = E.name(k) + "_" + who(c(i) - E.code(k) + 1);  base(i) = E.name(k);  continue; end
    nm(i) = "code" + c(i);
end
base = base(base ~= "");
end


function plotNominal(c, Y, file)
% The nominal mano: the replica's outputs and the controller's on top.
L = sf_io_layout();
t = c.rec.IN(:, 1) / 1000;
fig = figure('Visible', 'off', 'Position', [100 100 1100 800]);
theme(fig, "light");
tl = tiledlayout(fig, 4, 1, 'TileSpacing', 'compact');
title(tl, 'Nominal mano (fw 2282fbf3): firmware replica (MATLAB class) vs Stateflow controller, every loop pass');
items = {1, 'shoulder duty, %'; 2, 'climb duty, %'; [6 7], 'rightSide.phase / manoClimb'; [3 4 5], 'servo pulses D26 / D8 / D27, us'};
for i = 1:size(items, 1)
    ax = nexttile(tl);
    hold(ax, 'on');
    cols = items{i, 1};
    for j = cols
        plot(ax, t, c.rec.OUT(:, j), '-', 'LineWidth', 2.5, 'Color', [0.65 0.8 0.95]);
        plot(ax, t, Y(:, L.col.out(j)), '--', 'LineWidth', 1, 'Color', [0.1 0.2 0.5]);
    end
    ylabel(ax, items{i, 2});
    grid(ax, 'on');
    if i == 1, legend(ax, {'replica (AlzonaFirmware)', 'Stateflow controller'}, 'Location', 'best'); end
end
xlabel(ax, 'time, s');
exportgraphics(fig, file, 'Resolution', 130);
close(fig);
end
