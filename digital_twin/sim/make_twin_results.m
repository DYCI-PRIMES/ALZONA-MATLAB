%MAKE_TWIN_RESULTS  Run the twin's main scenarios and save everything in digital_twin/results/.
%   Run from anywhere:   run('<...>/digital_twin/sim/make_twin_results.m')
%   It takes about 5-10 minutes. It makes:
%     results/twin_nominal.png            the mano, firmware as on the robot (2282fbf3)
%     results/twin_fixClimbOverflow.png   the same with the line-827 fix
%     results/twin_climbBlocked.png       the mano with the climb jammed
%     results/twin_encoderDead.png        the Climb button's bow with the dead
%                                         climb encoder of 27 Nov (scenario "encoderDead")
%     results/twin_encoderDead_vs_robot.png  that bow's telemetry next to the
%                                         robot's own bow of 27 Nov 14:27:21 (2282fbf3)
%     results/mano_timeline_comparison.csv  real manos vs the twin, event by event
%     results/twin_columns.csv            what each twin column of that CSV is
%     results/arm_margin_sweep.csv        how much heavier the arm can be before
%                                         the 35 % mano cap stops it
%     results/twin_mano_runs.mat          all time series, logs and tables
%   The same figures made on 27 Nov with the first bow firmware dc737298 (the
%   default then) are kept as results/twin_<name>_dc737298.png, with
%   twin_mano_runs_dc737298.mat and arm_margin_sweep_dc737298.csv.
%
%   THE FIGURE RUNS (firmware 2282fbf3 = the default, the version the robot
%   runs since 27 Nov 14:22:11; the plant's climb gearbox is the one that
%   firmware says, 3:1+4:1+5:1 = 54.83:1, plant_params(P))
%     nominal           "mano" at t = 1 s, the firmware exactly as on the robot
%     fixClimbOverflow  the same with the proposed fix of line 827
%                       (spec/finding_climb_speed_overflow.md)
%     climbBlocked      the nominal mano, but the plant's climb joint is
%                       locked from power-on (what the 26 Nov log shows)
%     encoderDead       "climb" (the bow alone) at t = 1 s with the climb
%                       encoder dead from power-on: the plant's climb moves,
%                       the firmware reads 0 counts (27 Nov, video + telemetry)
%
%   THE TIMELINE RUNS (40 s each) use the firmware the REAL manos ran:
%   fw_versions('runningAt', start). The two manos of 26 Nov (15:39:17 and
%   15:40:57) ran a028a41b (uploaded 15:39:11): the same mano code as today.
%   Its C_GEAR_RATIO said 54.83 (3:1+4:1+5:1) but the gearbox was then
%   5:1+5:1 (fab7a083 corrected the number 20 minutes later), so these runs
%   give the plant the 5:1+5:1 gearbox read from fab7a083: the firmware's
%   printed climb angles are then off by 2x, exactly as on the robot that
%   afternoon. Columns:
%     nominal, fixClimbOverflow, climbBlocked  as above
%     fixClimbBlocked   the fix AND the climb locked: shows that the climb
%                       rows cannot tell the overflow from the fix
%     armHeavy2x        climb locked + the arm's two masses doubled: a test
%                       of "not enough torque under the 35 % mano cap" as the
%                       cause of the 15:39:17 arm abort
%   The real log has whole-second times, so a "match" only says the twin is
%   consistent with the robot to within the log's 1 s resolution.

here = fileparts(mfilename('fullpath'));
root = fileparts(here);
addpath(here, fullfile(root, 'fw'), fullfile(root, 'plant'));
resultsDir = fullfile(root, 'results');
if ~isfolder(resultsDir), mkdir(resultsDir); end
warning('off', 'run_twin:liveIno');               % said once below instead of in every run

P = fw_params();                                  % the default pinned firmware (2282fbf3)
live = string(fw_params('-sha256', fw_versions('liveFile')));
fprintf('Twin firmware: %s (%s)\n', P.fwId, P.file);
if live ~= string(P.sha256)
    V = fw_versions();
    k = find(arrayfun(@(s) startsWith(live, s), V.sha256), 1);
    if isempty(k)
        what = "an unknown version";
    elseif isnat(V.uploadedAt(k))
        what = V.id(k) + ", on disk but NOT uploaded: the robot still runs " + P.fwId;
    else
        what = V.id(k);
    end
    fprintf('NOTE: the robot''s live .ino is now %s... (%s). See fw_versions.m.\n\n', ...
        extractBefore(live, 9), what);
end
locked = {0, @(p) p.setLocked("climb", true)};

% ---- 1. the figure runs (default firmware, its own climb gearbox)
base = struct('duration_s', 55, 'commands', {{1.0, "mano"}}, 'fwParams', P);
runs = struct();
o = base;  o.label = "nominal";
runs.nominal = run_twin(o);
o = base;  o.label = "fixClimbOverflow";  o.fixClimbOverflow = true;
runs.fixClimbOverflow = run_twin(o);
o = base;  o.scenario = "climbBlocked";
runs.climbBlocked = run_twin(o);
o = struct('duration_s', 12, 'commands', {{1.0, "climb"}}, 'fwParams', P, 'scenario', "encoderDead");
runs.encoderDead = run_twin(o);
names = fieldnames(runs);
for i = 1:numel(names)
    r = runs.(names{i});
    po = struct('file', fullfile(resultsDir, "twin_" + names{i} + ".png"));
    if names{i} == "encoderDead"
        po.title = "ALZONA digital twin - encoderDead: the Climb button's bow with a dead climb encoder (27 Nov)";
    end
    f = plot_twin(r, po);
    fprintf('%-17s %5.1f s wall  -> %s\n', names{i}, r.info.wall_s, f);
end
f = plotDeadEncoderVsRobot(runs.encoderDead, root, fullfile(resultsDir, 'twin_encoderDead_vs_robot.png'));
fprintf('encoderDead vs the robot -> %s\n', f);

% ---- 2. the timeline runs: the firmware the real manos ran
Pold = fw_params("a028a41b");
gear26 = plant_params("fab7a083");                % the 5:1+5:1 gearbox the robot had on 26 Nov
tb = struct('duration_s', 40, 'commands', {{1.0, "mano"}}, 'fwParams', Pold, 'plantParams', gear26);
heavy = gear26;
heavy.right.upperMass_kg = 2 * heavy.right.upperMass_kg;
heavy.right.foreMass_kg  = 2 * heavy.right.foreMass_kg;
warning('off', 'run_twin:climbGear');             % on purpose (see the help above)
tl = struct();
o = tb;  o.label = "nominal";                                          tl.nominal = run_twin(o);
o = tb;  o.label = "fixClimbOverflow"; o.fixClimbOverflow = true;      tl.fixClimbOverflow = run_twin(o);
o = tb;  o.label = "climbBlocked";     o.plantEvents = locked;         tl.climbBlocked = run_twin(o);
o = tb;  o.label = "fixClimbBlocked";  o.fixClimbOverflow = true;  o.plantEvents = locked;
tl.fixClimbBlocked = run_twin(o);
o = tb;  o.label = "armHeavy2x";       o.plantEvents = locked;  o.plantParams = heavy;
tl.armHeavy2x = run_twin(o);
warning('on', 'run_twin:climbGear');

csvFile = fullfile(resultsDir, 'mano_timeline_comparison.csv');
[timeline, realManos] = real_mano_timeline(tl);
% What agreement in each row can show (the climb rows of the blocked twins
% come from firmware timers only: they say nothing about the climb plant).
timeline.what_a_match_tests = arrayfun(@whatItTests, timeline.event);
writetable(timeline, csvFile);
cols = table(["nominal"; "fixClimbOverflow"; "climbBlocked"; "fixClimbBlocked"; "armHeavy2x"], ...
    repmat("a028a41b", 5, 1), [false; true; false; true; false], ...
    ["fitted arm; climb ESTIMATE placeholders (gearbox 5:1+5:1: no bow data)"; ...
     "fitted arm; climb ESTIMATE placeholders (gearbox 5:1+5:1: no bow data)"; ...
     "climb locked from power-on"; "climb locked from power-on"; ...
     "climb locked + fitted arm masses x2 (0.21 + 0.12 kg)"], ...
    ["the whole mano with a moving climb"; ...
     "the line-827 fix: climb starts at 35 % instead of 5 %"; ...
     "the robot's 26 Nov condition: climb rows = firmware timers only (holdI wind-up, C_ENC_SILENT_MS 1500, 3 s wait)"; ...
     "the same with the fix: if it also matches, the climb rows cannot tell the overflow from the fix"; ...
     "the 15:39:17 arm abort: not enough arm torque under the 35 % mano cap at ~40 deg"], ...
    'VariableNames', {'twin', 'firmware', 'fixClimbOverflow', 'plant', 'what_it_tests'});
writetable(cols, fullfile(resultsDir, 'twin_columns.csv'));

fprintf('\nReal manos found (firmware = fw_versions runningAt: the version uploaded last before it):\n');
for m = realManos(:).'
    fprintf('  %s  firmware %s  used = %d', char(m.start, 'yyyy-MM-dd HH:mm:ss'), m.firmware, m.used);
    if ~m.used, fprintf('  (%s)', m.why); end
    fprintf('\n');
end
fprintf('\nTimeline comparison (s after "MANO: arm up"; real times are whole seconds, +/- 1 s):\n');
disp(timeline(:, {'mano', 'event', 'real_s', 'nominal_s', 'climbBlocked_s', 'climbBlocked_agree', ...
    'fixClimbBlocked_s', 'fixClimbBlocked_agree', 'armHeavy2x_s', 'armHeavy2x_agree'}));
fprintf('CSV: %s\n', csvFile);

% ---- 3. the arm's torque margin under the 35 % mano cap (finding: the
% arm timing "matches" only while gravity + friction need less than 35 %)
factors = [1.0 1.2 1.3 1.6 2.0];
sweep = table();
pp0 = plant_params(P);
for f = factors
    pp = pp0;
    pp.right.upperMass_kg = f * pp0.right.upperMass_kg;
    pp.right.foreMass_kg  = f * pp0.right.foreMass_kg;
    o = struct('duration_s', 12, 'commands', {{1.0, "mano"}}, 'fwParams', P, ...
        'plantParams', pp, 'label', "arm x" + f);
    r = run_twin(o);
    ts = r.ts;
    up = ts.t_s >= 1 & (ts.sidePhase == AlzonaFirmware.S_ARM_UP | ts.sidePhase == AlzonaFirmware.S_TOP_PAUSE);
    at90 = up & abs(ts.armAngle_deg - 90) < 2;
    atTop = ts.sidePhase == AlzonaFirmware.S_TOP_PAUSE;
    abortRow = startsWith(r.log.text, "! Right angle move stopped");
    row = table(f, f * pp0.right.upperMass_kg, f * pp0.right.foreMass_kg, ...
        max(abs(ts.armDuty_pct(up))), sum(abs(ts.armDuty_pct(up)) >= double(P.MANO_HOLD_MAX)), ...
        mean(ts.armDuty_pct(at90)), mean(ts.armDuty_pct(atTop)), max(ts.armAngle_deg(up)), ...
        'VariableNames', {'mass_factor', 'upper_kg', 'fore_kg', 'peak_duty_pct', 'ms_at_35pct_cap', ...
        'duty_passing_90deg_pct', 'hold_duty_at_120deg_pct', 'max_angle_deg'});
    if any(abortRow)
        k = find(abortRow, 1);
        row.abort_rel_s = r.log.t_s(k) - 1;
        row.abort_text = r.log.text(k);
    else
        row.abort_rel_s = NaN;
        row.abort_text = "";
    end
    sweep = [sweep; row]; %#ok<AGROW>
end
sweep.firmware = repmat(string(P.fwId), height(sweep), 1);
writetable(sweep, fullfile(resultsDir, 'arm_margin_sweep.csv'));
fprintf('\nArm margin under the 35 %% mano cap (masses x factor, firmware %s):\n', P.fwId);
disp(sweep);

% ---- the .mat file: everything except the live objects
saved = struct();
for i = 1:numel(names)
    saved.(names{i}) = rmfield(runs.(names{i}), {'fw', 'plant'});   % plot_twin works on these too
end
tln = fieldnames(tl);
timelineRuns = struct();
for i = 1:numel(tln)
    timelineRuns.(tln{i}) = rmfield(tl.(tln{i}), {'fw', 'plant'});
end
matFile = fullfile(resultsDir, 'twin_mano_runs.mat');
save(matFile, '-struct', 'saved');
save(matFile, 'timeline', 'realManos', 'timelineRuns', 'sweep', '-append');
fprintf('MAT: %s\n', matFile);
warning('on', 'run_twin:liveIno');


% =====================================================================
function s = whatItTests(event)
% What agreement between the real robot and the twin can show for an event.
climb = ["TOP switch", "climb done at TOP", "mano: climb at TOP", "climb move aborted", ...
    "climb holds at its cap", "mano: climb stopped before TOP", "mano: no TOP in 35 s", ...
    "mano: no TOP in 60 s", "climb run down starts", "climb down refused (on BOTTOM)", ...
    "mano: climb could not go down", "BOTTOM switch", "climb done at BOTTOM", ...
    "mano: no BOTTOM in 20 s", "mano: no BOTTOM in 60 s", "climb already at TOP"];
if any(event == ["mano start", "arm ramp up starts", "climb run up starts"])
    s = "nothing physical: printed in the same loop pass as the command";
elseif any(event == climb)
    s = "blocked climb: only the firmware's climb timers; moving climb: the climb plant (ESTIMATE placeholders: no bow data with the 5:1+5:1 gearbox)";
elseif any(event == ["wrist back (pause over)", "arm ramp down starts"])
    s = "firmware timers (4 s ramp, servo sweeps, 3 s pause) + how fast the arm settles at 120 deg";
elseif any(event == ["arm move aborted", "arm failed, going back", "arm failed, stopped"])
    s = "the arm plant: torque needed vs the 35 % mano cap (lag guard 1.5 s)";
elseif any(event == ["arm back at start", "arm done, climb pending", "mano done"])
    s = "the 6 deg/s down ramp (~20 s) + the arm plant";
else
    s = "operator command";
end
s = string(s);
end


% =====================================================================
function file = plotDeadEncoderVsRobot(out, root, file)
% The twin's own telemetry lines in the "encoderDead" bow next to the
% robot's bow of 27 Nov 14:27:21 (firmware 2282fbf3, climb encoder dead,
% the climb did not leave the BOTTOM switch). Both are the same firmware;
% with no encoder count it does the same whatever the climb does, so the
% climb's push and holdI must agree, while the BOTTOM switch shows how the
% plant differs from the robot (the twin's default bottom sticking is 0;
% the robot's run 14 needed at least 1.02 N*m to stay on BOTTOM).
robot = read_telemetry(fullfile(root, 'tests', 'data', 'telemetry_2282fbf3_2026-11-27_142721.csv'));
D = robot(1).T;
T = out.fw.telemetryTable();
W = T(T.kind == "DATA", :);
col.robot = hex('#2a78d6');  col.twin = hex('#eb6834');
col.ink = hex('#0b0b0b');  col.ink2 = hex('#52514e');  col.ref = hex('#8a8985');
fig = figure('Visible', 'off', 'Units', 'pixels', 'Position', [50 50 1100 900], 'Color', 'w');
theme(fig, "light");
tl = tiledlayout(fig, 4, 1, 'TileSpacing', 'compact', 'Padding', 'compact');
title(tl, "Dead climb encoder: the twin's bow against the robot's (27 Nov 14:27:21, firmware 2282fbf3)", ...
    'FontWeight', 'bold', 'FontSize', 13, 'Color', col.ink, 'Interpreter', 'none');
subtitle(tl, {['Dots: the robot''s telemetry (every 50 ms). Line: the twin''s own telemetry lines ' ...
    '(firmware replica + fitted plant, scenario "encoderDead"). Time since START.'], ...
    ['The robot''s run 14 never left BOTTOM (it needs an extra bottom sticking of at least 1.02 N*m, ' ...
    'fit_climb_runs.csv); the twin''s default sticking is 0, so its bow leaves BOTTOM.']}, ...
    'FontSize', 10, 'Color', col.ink2, 'Interpreter', 'none');
rows = {'climbOut', 'climb push (%)', 1; 'climbHoldI10', 'climb holdI (%)', 10; ...
        'sw', 'switches (2 = BOTTOM)', 1; 'mc', 'bow state', 1};
axs = gobjects(0);
for i = 1:size(rows, 1)
    ax = nexttile(tl);  hold(ax, 'on');
    sc = rows{i, 3};
    hT = stairs(ax, W.ms / 1000, W.(rows{i, 1}) / sc, '-', 'Color', col.twin, 'LineWidth', 1.8);
    hR = plot(ax, D.ms / 1000, D.(rows{i, 1}) / sc, 'o', 'MarkerSize', 4, 'MarkerFaceColor', col.robot, ...
        'MarkerEdgeColor', 'none', 'LineStyle', 'none');
    ylabel(ax, rows{i, 2});
    if strcmp(rows{i, 1}, 'mc')
        ax.YTick = 0:3;  ax.YTickLabel = {'idle', 'up', 'top wait', 'down'};  ax.YLim = [-0.3 3.3];
    end
    if strcmp(rows{i, 1}, 'sw')
        ax.YTick = 0:3;  ax.YLim = [-0.3 3.3];
    end
    if i == 1
        legend(ax, [hR hT], {'robot 14:27:21', 'twin (encoderDead)'}, 'Location', 'northeast', 'Box', 'off');
    end
    axs(end + 1) = ax; %#ok<AGROW>
end
xlabel(axs(end), 'time since START (s)');
for ax = axs
    ax.XLim = [0, max([D.ms; W.ms]) / 1000 + 0.1];
    ax.Box = 'off';  ax.TickDir = 'out';  ax.FontSize = 9;
    ax.XColor = col.ink2;  ax.YColor = col.ink2;
    ax.GridColor = col.ref;  ax.GridAlpha = 0.15;
    grid(ax, 'on');
end
exportgraphics(fig, file, 'Resolution', 150);
close(fig);
end


function c = hex(h)
% '#rrggbb' -> [r g b] from 0 to 1
c = sscanf(h(2:end), '%2x%2x%2x', [1 3]) / 255;
end
