function S = compare_alzona_twin(which)
%COMPARE_ALZONA_TWIN  The joined Simulink twin next to sim/run_twin: same commands, same fitted numbers.
%   S = compare_alzona_twin()               the mano, the bow (27 Nov: dead climb encoder)
%                                           and a bow with a working encoder
%   S = compare_alzona_twin(["mano" "bow"]) only these scenarios
%   S = compare_alzona_twin("manoClimbUnplugged")  a full mano with the CLIMB
%                                           NOT CONNECTED (sim_alzona_twin /
%                                           run_twin option climbConnected =
%                                           false: no climb motor torque, no
%                                           climb encoder counts), as the team
%                                           left the robot ON PURPOSE for the
%                                           mano video of 30 Nov 2026 and the
%                                           manos of 1 Dec 2026 (not a robot
%                                           fault). The firmware still runs its
%                                           climb logic: "no encoder count at
%                                           all" 2 s after the start, then its
%                                           way down is refused ("BOTTOM ... is
%                                           pressed"), as in the robot's log of
%                                           1 Dec; the head stays still. The 3D
%                                           mano pictures (make_alzona_twin_visuals)
%                                           are drawn from it.
%   (Until 1 Dec 2026 17:42 a run "manoEncoderDead" stood here: the climb
%   encoder dead but its motor still driven, so the head bowed 8.4 deg at
%   3.0-6.5 s. It was replaced by "manoClimbUnplugged" when the team said the
%   climb had not been connected on purpose; its rows are dropped from the
%   result files below.)
%
%   TWO TWINS OF THE SAME ROBOT
%     joined     simulink/alzona_twin.slx: the Stateflow controller (a copy of
%                stateflow/alzona_controller.slx) + the Simscape Multibody plant
%                (a copy of simscape/alzona_arm_sm.slx), ONE Simulink model
%     run_twin   sim/run_twin.m: the firmware replica fw/AlzonaFirmware.m +
%                plant/AlzonaPlant.m, a MATLAB loop
%   Both get the SAME numbers: run_twin is given plantParams = sm_params(),
%   the struct the Simscape plant reads (plant_params' fitted values, the
%   firmware's gear ratios). Both run one loop() pass per millisecond.
%
%   WHAT IS COMPARED (per scenario)
%     events     every line the firmware printed, as an event code
%                (twin_events.m): the n-th event of each kind in one twin
%                against the n-th of the same kind in the other; time difference
%     traces     arm angle, climb shaft angle, both motor duties, the elbow servo,
%                rightSide.phase and manoClimb, millisecond by millisecond
%     the copy   the controller INSIDE the joined model is a copy: the inputs
%                it read in every pass are fed to the ORIGINAL
%                stateflow/alzona_controller.slx (sf_run_model) and all 124
%                output columns (duties, pulses, states, events, numbers,
%                internals) must be identical in every pass
%
%   FILES (results/)
%     alzona_twin_compare_events.csv   one row per event and scenario
%     alzona_twin_compare_traces.csv   one row per trace and scenario
%     alzona_twin_summary.csv          the headline numbers
%     alzona_twin_compare_<scenario>.png
%     alzona_twin_runs.mat             both twins' traces + events (for the pictures)

if nargin < 1, which = ["mano", "bow", "bowEncoderAlive", "manoClimbUnplugged"]; end
which = string(which);
root = twin_paths();
resDir = fullfile(root, 'results');
scen = struct( ...
    'mano', struct('duration_s', 50, 'commands', {{1.0, "mano"}}, 'encoderDead', false, 'climbConnected', true, ...
                   'what', 'a full mano (typed at 1 s), climb encoder working'), ...
    'bow', struct('duration_s', 12, 'commands', {{1.0, "climb"}}, 'encoderDead', true, 'climbConnected', true, ...
                  'what', 'a bow (the Climb button, typed at 1 s) with the climb encoder dead from power-on, as in all 14 bows of 27 Nov'), ...
    'bowEncoderAlive', struct('duration_s', 30, 'commands', {{1.0, "climb"}}, 'encoderDead', false, 'climbConnected', true, ...
                  'what', 'the same bow with a working climb encoder'), ...
    'manoClimbUnplugged', struct('duration_s', 50, 'commands', {{1.0, "mano"}}, 'encoderDead', false, 'climbConnected', false, ...
                  'what', 'a full mano with the climb NOT CONNECTED (team, on purpose, as for the 30 Nov video and the 1 Dec 2026 manos): no climb motor torque, no climb encoder counts. The firmware still runs its climb logic ("no encoder count at all" at +2 s, the way down refused at +5 s: BOTTOM pressed); the head stays still'));
if isequal(which, "replot")                          % only redraw the pictures from the .mat
    S = load(fullfile(resDir, 'alzona_twin_runs.mat'));
    for s = string(fieldnames(S)).'
        r = S.(s);
        wh = r.what;  if isfield(scen, s), wh = scen.(s).what; end   % the current description (1 Dec 2026)
        plotCompare(r.runTwin, r.joined, r.events, s, struct('what', wh), ...
            fullfile(resDir, "alzona_twin_compare_" + s + ".png"));
    end
    return
end
P = fw_params("2282fbf3");
pp = sm_params();

matFile = fullfile(resDir, 'alzona_twin_runs.mat');
if isfile(matFile), RUNS = load(matFile); else, RUNS = struct(); end
evRows = table();  trRows = table();  sumRows = table();
evFile = fullfile(resDir, 'alzona_twin_compare_events.csv');
trFile = fullfile(resDir, 'alzona_twin_compare_traces.csv');
smFile = fullfile(resDir, 'alzona_twin_summary.csv');
known = string(fieldnames(scen));
for r = setdiff(string(fieldnames(RUNS)), known).'   % a retired run (e.g. manoEncoderDead, until 1 Dec 2026)
    RUNS = rmfield(RUNS, r);
end
for f = {evFile, trFile, smFile}                     % keep other scenarios' rows (only the known ones)
    if isfile(f{1})
        T0 = readtable(f{1}, 'TextType', 'string');
        T0 = T0(~ismember(T0.scenario, which) & ismember(T0.scenario, known), :);
        switch f{1}
            case evFile, evRows = T0;
            case trFile, trRows = T0;
            otherwise,   sumRows = T0;
        end
    end
end

for s = which
    sc = scen.(s);
    fprintf('\n=== %s: %s\n', s, sc.what);
    % ---- the joined Simulink model
    J = sim_alzona_twin(struct('duration_s', sc.duration_s, 'commands', {sc.commands}, ...
        'encoderDead', sc.encoderDead, 'climbConnected', sc.climbConnected, 'label', s));
    fprintf('  joined model: %.0f s of robot time in %.1f s wall\n', sc.duration_s, J.wall_s);
    % ---- run_twin with the same numbers
    o = struct('duration_s', sc.duration_s, 'commands', {sc.commands}, 'plantParams', pp, ...
        'fwParams', P, 'encoderDead', sc.encoderDead, 'climbConnected', sc.climbConnected, 'label', s);
    w = warning('off', 'run_twin:liveIno');
    R = run_twin(o);
    warning(w);
    fprintf('  run_twin: %.1f s wall\n', R.info.wall_s);
    ER = twin_events(R.log, P);
    EJ = J.events;

    % ---- 1) the copied controller = the original, pass by pass
    copyChk = checkCopy(J.Y);
    fprintf('  controller copy vs alzona_controller.slx: %d passes, %d with any difference\n', ...
        copyChk.passes, copyChk.mismatchPasses);

    % ---- 2) events
    M = matchEvents(ER, EJ);
    M.scenario = repmat(s, height(M), 1);
    M = movevars(M, 'scenario', 'Before', 1);
    evRows = [evRows; M]; %#ok<AGROW>
    both = ~isnan(M.t_runTwin_s) & ~isnan(M.t_joined_s);
    dt = M.diff_ms(both);
    fprintf('  events: run_twin %d, joined %d, matched %d; |time difference| median %.0f ms, max %.0f ms\n', ...
        height(ER), height(EJ), nnz(both), median(abs(dt)), max([0; abs(dt)]));

    % ---- 3) traces
    Tr = compareTraces(R.ts, J.ts);
    Tr.scenario = repmat(s, height(Tr), 1);
    Tr = movevars(Tr, 'scenario', 'Before', 1);
    trRows = [trRows; Tr]; %#ok<AGROW>
    disp(Tr(:, {'trace', 'unit', 'rms_diff', 'max_abs_diff', 'max_abs_value', 'note'}));

    % ---- 4) the summary
    sameSeq = isequal(ER.code, EJ.code);
    add = @(metric, value, unit, note) table(s, string(metric), value, string(unit), string(note), ...
        'VariableNames', {'scenario', 'metric', 'value', 'unit', 'note'});
    sumRows = [sumRows; ...
        add('robot time simulated', sc.duration_s, 's', sc.what); ...
        add('joined model wall time', J.wall_s, 's', 'Simscape plant at 0.1 ms steps + Stateflow every 1 ms'); ...
        add('run_twin wall time', R.info.wall_s, 's', 'replica + AlzonaPlant'); ...
        add('controller copy: passes compared', copyChk.passes, 'passes', 'inputs the copy read, fed to stateflow/alzona_controller.slx'); ...
        add('controller copy: passes with any difference', copyChk.mismatchPasses, 'passes', '124 columns: outputs, events, numbers, internals; must be 0'); ...
        add('events run_twin', height(ER), 'events', 'printed lines as event codes'); ...
        add('events joined', height(EJ), 'events', ''); ...
        add('same event sequence', double(sameSeq), '1 = yes', 'the same codes in the same order'); ...
        add('events matched', nnz(both), 'events', 'n-th of a kind against n-th of the same kind'); ...
        add('event time |diff| median', median(abs(dt)), 'ms', 'joined - run_twin'); ...
        add('event time |diff| max', max([0; abs(dt)]), 'ms', ''); ...
        add('arm angle max |diff|', Tr.max_abs_diff(Tr.trace == "arm angle"), 'deg', ''); ...
        add('climb shaft angle max |diff|', Tr.max_abs_diff(Tr.trace == "climb shaft angle"), 'deg', '')];

    % ---- 5) picture + save as we go
    plotCompare(R, J, M, s, sc, fullfile(resDir, "alzona_twin_compare_" + s + ".png"));
    RUNS.(s) = struct('joined', slim(J), 'runTwin', struct('ts', R.ts, 'events', ER, 'log', R.log), ...
        'events', M, 'traces', Tr, 'copyCheck', copyChk, 'what', sc.what);
    save(matFile, '-struct', 'RUNS');
    writetable(evRows, evFile);
    writetable(trRows, trFile);
    writetable(sumRows, smFile);
end
S = RUNS;
fprintf('\nWrote %s\n      %s\n      %s\n      %s\n', evFile, trFile, smFile, matFile);
end


% =====================================================================
function c = checkCopy(Y)
% Feed the inputs the copied chart read to the ORIGINAL controller model.
L = sf_io_layout();
cs.rec.IN = Y.ctlInputs;
cs.fix = false;
Yo = sf_run_model(cs);
Jm = [Y.dutyRight, Y.dutyClimb, Y.usD26, Y.usD8, Y.usD27, Y.sidePhase, Y.manoClimb, Y.armPhase, ...
      Y.eventCodes, Y.eventV1, Y.eventV2, Y.internals];
d = (Jm ~= Yo) & ~(isnan(Jm) & isnan(Yo));
c = struct('passes', size(Jm, 1), 'columns', size(Jm, 2), 'mismatchPasses', nnz(any(d, 2)), ...
    'expectedColumns', L.nCols);
close_system('alzona_controller', 0);
end

function M = matchEvents(ER, EJ)
% The n-th event of a kind in run_twin against the n-th of the same kind in the joined twin.
codes = unique([ER.code; EJ.code], 'stable');
rows = {};
for c = codes.'
    a = find(ER.code == c);  b = find(EJ.code == c);
    for n = 1:max(numel(a), numel(b))
        tr = NaN;  tj = NaN;  vr = NaN;  vj = NaN;  nm = "";
        if n <= numel(a), tr = ER.t_s(a(n)); vr = ER.v1(a(n)); nm = ER.name(a(n)); end
        if n <= numel(b), tj = EJ.t_s(b(n)); vj = EJ.v1(b(n)); nm = EJ.name(b(n)); end
        rows(end + 1, :) = {nm, c, n, tr, tj, round((tj - tr) * 1000), vr, vj}; %#ok<AGROW>
    end
end
M = cell2table(rows, 'VariableNames', {'event', 'code', 'nth', 't_runTwin_s', 't_joined_s', 'diff_ms', ...
    'value_runTwin', 'value_joined'});
M.event = string(M.event);
[~, o] = sort(min(M.t_runTwin_s, M.t_joined_s));
M = M(o, :);
end

function Tr = compareTraces(a, b)
% a = run_twin's ts, b = the joined twin's ts (same names), on the same milliseconds.
ta = round(a.t_s * 1000);  tb = round(b.t_s * 1000);
[~, ia, ib] = intersect(ta, tb);
defs = {
    'arm angle',          'armAngle_deg',   'deg'
    'climb shaft angle',  'climbAngle_deg', 'deg'
    'arm motor duty',     'armDuty_pct',    '%'
    'climb motor duty',   'climbDuty_pct',  '%'
    'elbow servo D26',    'd26_deg',        'deg'
    'wrist servo D8',     'd8_deg',         'deg'
    'arm holdI',          'armHoldI_pct',   '%'
    'climb encoder seen', 'climbEncSeen',   'count'
    };
rows = {};
for i = 1:size(defs, 1)
    x = double(a.(defs{i, 2})(ia));  y = double(b.(defs{i, 2})(ib));
    d = y - x;
    ok = ~isnan(d);
    rows(end + 1, :) = {defs{i, 1}, defs{i, 3}, sqrt(mean(d(ok) .^ 2)), max(abs(d(ok))), ...
        max(abs([x(ok); y(ok)])), ""}; %#ok<AGROW>
end
for st = {'sidePhase', 'manoClimb', 'topPressed', 'bottomPressed'}
    x = double(a.(st{1})(ia));  y = double(b.(st{1})(ib));
    rows(end + 1, :) = {st{1}, 'ms different', NaN, nnz(x ~= y), NaN, ...
        sprintf('%d of %d ms differ', nnz(x ~= y), numel(x))}; %#ok<AGROW>
end
Tr = cell2table(rows, 'VariableNames', {'trace', 'unit', 'rms_diff', 'max_abs_diff', 'max_abs_value', 'note'});
Tr.trace = string(Tr.trace);  Tr.unit = string(Tr.unit);  Tr.note = string(Tr.note);
end

function L = wrapWords(s, n)
% Split a text into lines of at most about n characters, at spaces.
w = split(s, " ");
L = strings(0, 1);  cur = "";
for k = 1:numel(w)
    if strlength(cur) > 0 && strlength(cur) + 1 + strlength(w(k)) > n
        L(end + 1, 1) = cur; %#ok<AGROW>
        cur = w(k);
    elseif strlength(cur) > 0
        cur = cur + " " + w(k);
    else
        cur = w(k);
    end
end
if strlength(cur) > 0, L(end + 1, 1) = cur; end
end

function J = slim(J)
% Keep what the pictures need (the full Y with internals is large).
keep = {'t_s', 'shoulder_deg', 'climb_deg', 'elbowJoint_deg', 'servo_d26_deg', 'servo_d8_deg', ...
    'servo_d27_deg', 'bow_deg', 'dutyRight', 'dutyClimb', 'sidePhase', 'manoClimb', 'armPhase', ...
    'topPressed', 'bottomPressed', 'encRight', 'encClimb', 'ctlInputs'};
J.Y = rmfield(J.Y, setdiff(fieldnames(J.Y), keep));
end

function plotCompare(R, J, M, s, sc, file)
fig = figure('Visible', 'off', 'Position', [50 50 1200 1050]);
theme(fig, "light");
tl = tiledlayout(fig, 5, 1, 'TileSpacing', 'compact', 'Padding', 'compact');
title(tl, sprintf('ALZONA twin "%s"\njoined Simulink model (Stateflow + Simscape) vs run\\_twin (replica + AlzonaPlant)', s), ...
    'FontWeight', 'bold');
both = ~isnan(M.diff_ms);
whatTxt = strjoin(wrapWords(string(sc.what), 120), newline);   % long descriptions on several lines (1 Dec 2026: they were cut off)
subtitle(tl, sprintf('%s\n%d of %d events matched (same kind, same order); event time |joined - run\\_twin|: median %.0f ms, max %.0f ms', ...
    whatTxt, nnz(both), height(M), median(abs(M.diff_ms(both))), max([0; abs(M.diff_ms(both))])));
c1 = [0.00 0.45 0.74];  c2 = [0.85 0.33 0.10];
ax = nexttile(tl);
plot(ax, R.ts.t_s, R.ts.armAngle_deg, '-', 'Color', c1, 'LineWidth', 1.6); hold(ax, 'on');
plot(ax, J.ts.t_s, J.ts.armAngle_deg, '--', 'Color', c2, 'LineWidth', 1.2);
ylabel(ax, {'arm angle', '(firmware deg)'}); grid(ax, 'on');
legend(ax, {'run\_twin', 'joined Simulink'}, 'Location', 'best');
ax = nexttile(tl);
plot(ax, R.ts.t_s, R.ts.climbAngle_deg, '-', 'Color', c1, 'LineWidth', 1.6); hold(ax, 'on');
plot(ax, J.ts.t_s, J.ts.climbAngle_deg, '--', 'Color', c2, 'LineWidth', 1.2);
ylabel(ax, 'climb shaft (deg)'); grid(ax, 'on');
ax = nexttile(tl);
plot(ax, R.ts.t_s, R.ts.armDuty_pct, '-', 'Color', c1, 'LineWidth', 1.2); hold(ax, 'on');
plot(ax, J.ts.t_s, J.ts.armDuty_pct, '--', 'Color', c2, 'LineWidth', 1.0);
plot(ax, R.ts.t_s, R.ts.climbDuty_pct, '-', 'Color', [0.3 0.6 0.3], 'LineWidth', 1.2);
plot(ax, J.ts.t_s, J.ts.climbDuty_pct, '--', 'Color', [0.5 0.2 0.6], 'LineWidth', 1.0);
ylabel(ax, 'duty (%)'); grid(ax, 'on');
legend(ax, {'arm, run\_twin', 'arm, joined', 'climb, run\_twin', 'climb, joined'}, 'Location', 'best');
% the arm's phase (rightSide.phase): only the phases that occur, evenly spaced
phaseNames = {'S_IDLE', 'S_ELBOW_UP', 'S_ARM_UP', 'S_TOP_PAUSE', 'S_ELBOW_DOWN', 'S_ARM_SETTLE', ...
    'S_SERVO_UP', 'S_WRIST_TURN', 'S_WRIST_BACK', 'S_SERVO_BACK', 'S_ARM_DOWN', 'S_CLIMB_WAIT'};
used = unique([R.ts.sidePhase; J.ts.sidePhase]);
lvl = @(p) arrayfun(@(x) find(used == x), p) - 1;
ax = nexttile(tl);
stairs(ax, R.ts.t_s, lvl(R.ts.sidePhase), '-', 'Color', c1, 'LineWidth', 1.6); hold(ax, 'on');
stairs(ax, J.ts.t_s, lvl(J.ts.sidePhase), '--', 'Color', c2, 'LineWidth', 1.2);
ylabel(ax, 'arm phase'); grid(ax, 'on');
yticks(ax, 0:numel(used) - 1);
yticklabels(ax, strrep(phaseNames(used + 1), '_', '\_'));
ylim(ax, [-0.4, numel(used) - 0.6]);
% the climb's phase (manoClimb)
ax = nexttile(tl);
stairs(ax, R.ts.t_s, R.ts.manoClimb, '-', 'Color', [0.3 0.6 0.3], 'LineWidth', 1.6); hold(ax, 'on');
stairs(ax, J.ts.t_s, J.ts.manoClimb, '--', 'Color', [0.5 0.2 0.6], 'LineWidth', 1.2);
ylabel(ax, 'climb phase'); xlabel(ax, 'time (s)'); grid(ax, 'on');
yticks(ax, 0:3);
yticklabels(ax, {'MC\_IDLE', 'MC\_UP', 'MC\_TOP\_WAIT', 'MC\_DOWN'});
ylim(ax, [-0.4, 3.4]);
legend(ax, {'run\_twin', 'joined'}, 'Location', 'best');
linkaxes(findall(fig, 'Type', 'axes'), 'x');
exportgraphics(fig, file, 'Resolution', 130);
close(fig);
end
