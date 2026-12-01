function R = check_alzona_sm(opts)
%CHECK_ALZONA_SM  Drive the Simscape 3D plant and the MATLAB plant with the SAME inputs and compare.
%   R = check_alzona_sm()          runs all test profiles, writes results/simscape_check*.csv/png
%   R = check_alzona_sm(opts)      opts.profiles = ["shoulder" "servo" "climb"] (any subset)
%                                  opts.plots = true/false
%
%   Run it with:
%     matlab -batch "addpath('<digital_twin>/simscape'); check_alzona_sm"
%
%   WHY: plant/AlzonaPlant.m (hand-written equations, 0.1 ms fixed steps) and
%   alzona_arm_sm.slx (Simscape Multibody: gravity + inertia from 3D bodies,
%   implicit Simscape solver, smooth friction) are two independent models of the same robot with
%   the same numbers (sm_params). If both say the same thing, each one checks
%   the other. Where they differ, the difference has a reason (see the notes
%   in the table and in the help of build_alzona_sm).
%
%   THE TEST PROFILES (open loop: the inputs are fixed, no firmware)
%     shoulder  duty steps on the shoulder motor: +45 % (rise), +22 % (sink
%               to a lower balance), 0 % (fall back, braked), -15 % (push back).
%               With the FITTED arm (g 26 %, c 9 % of T100 since 1 Dec 2026;
%               22 / 12 % on 28 Nov) +45 % swings the arm over the top (no end
%               stop is modelled): both models agree,
%               it is a model-vs-model check, not a robot motion.
%     servo     arm lifted by a steady 22 % (the fitted gravity torque g of
%               28 Nov, kept as the input since the refit of 1 Dec 2026, g 26 %:
%               the fitted arm stays below the top; it was 30 % for the old
%               placeholder arm); the elbow D26 sweeps 40 -> 120
%               like the mano (1 deg per 25 ms) and back (1 deg per 60 ms),
%               the wrist D8 jumps 90 -> 150 and back
%     climb     climb motor -35 % for 3.1 s (past the TOP switch at -350 deg
%               onto its end stop at -360 deg), 0 %, then +30 % for 2.3 s (back
%               down past BOTTOM onto the bottom stop)
%   OUTPUT
%     R(k).name, .U (inputs), .A (MATLAB plant), .Y (Simscape), .metrics (table)
%     results/simscape_check.csv          every RMS / max difference
%     results/simscape_check_<name>.png   both plants on the same axes

if nargin < 1, opts = struct(); end
if ~isfield(opts, 'profiles'), opts.profiles = ["shoulder" "servo" "climb"]; end
if ~isfield(opts, 'plots'), opts.plots = true; end
here = fileparts(mfilename('fullpath'));
addpath(here, fullfile(here, '..', 'plant'), fullfile(here, '..', 'fw'));
resDir = fullfile(here, '..', 'results');
if ~exist(resDir, 'dir'), mkdir(resDir); end

P = sm_params();               % ONE set of numbers for BOTH plants
geo = sm_geometry(P);
profiles = makeProfiles(P);
profiles = profiles(ismember([profiles.name], string(opts.profiles)));

R = struct('name', {}, 'U', {}, 'A', {}, 'Y', {}, 'metrics', {});
allRows = table();
for k = 1:numel(profiles)
    pr = profiles(k);
    fprintf('\n=== profile "%s": %s (%.1f s)\n', pr.name, pr.title, pr.U.t_s(end));
    t0 = tic;
    A = runMatlabPlant(pr.U, P);
    fprintf('  MATLAB plant (AlzonaPlant): %.1f s\n', toc(t0));
    Y = sim_alzona_sm(pr.U, P);
    fprintf('  Simscape model:             %.1f s (incl. compile)\n', Y.wallTime_s);
    M = compareRuns(pr, A, Y, P, geo);
    disp(M);
    R(end+1) = struct('name', pr.name, 'U', pr.U, 'A', A, 'Y', Y, 'metrics', M); %#ok<AGROW>
    allRows = [allRows; M]; %#ok<AGROW>
    if opts.plots
        plotProfile(pr, A, Y, fullfile(resDir, sprintf('simscape_check_%s.png', pr.name)));
    end
    % Save as we go (a session can stop at any time).
    writetable(allRows, fullfile(resDir, 'simscape_check.csv'));
end
fprintf('\nWrote %s\n', fullfile(resDir, 'simscape_check.csv'));
end

% =====================================================================
function profiles = makeProfiles(P)
% Inputs every 1 ms. Servo pulses use the firmware's Servo library mapping:
% write(w) -> 544 + w*(2400-544)/180 us.
us = @(w) 544 + w * (2400 - 544) / 180;
restUs = [P.servo.initialUs.d26, P.servo.initialUs.d8, P.servo.initialUs.d27];
mk = @(T) struct('t_s', (0:0.001:T)');
profiles = struct('name', {}, 'title', {}, 'U', {});

% 1) shoulder duty steps
U = mk(5);  t = U.t_s;  n = numel(t);
U.dutyRight = zeros(n, 1);
U.dutyRight(t >= 0.2 & t < 1.2) = 45;
U.dutyRight(t >= 1.2 & t < 2.6) = 22;
U.dutyRight(t >= 3.4 & t < 4.0) = -15;
U.dutyClimb = zeros(n, 1);
U.us26 = restUs(1) * ones(n, 1);  U.us8 = restUs(2) * ones(n, 1);  U.us27 = restUs(3) * ones(n, 1);
profiles(end+1) = struct('name', "shoulder", 'title', 'shoulder duty steps +45/+22/0/-15 %', 'U', U);

% 2) elbow + wrist servos with the arm lifted
U = mk(8);  t = U.t_s;  n = numel(t);
U.dutyRight = 22 * (t >= 0.1);                  % 22 % = the fitted g of 28 Nov (kept as the input; g is 26 % since 1 Dec 2026): the arm rises to a balance below the top
U.dutyClimb = zeros(n, 1);
w = 40 * ones(n, 1);                                         % elbow write angle, deg
up = t >= 0.8 & t < 2.8;   w(up) = 40 + floor((t(up) - 0.8) / 0.025);    % +1 deg every 25 ms (mano sweep)
w(t >= 2.8 & t < 3.0) = 120;
dn = t >= 3.0;             w(dn) = max(40, 120 - floor((t(dn) - 3.0) / 0.060));   % -1 deg every 60 ms
U.us26 = round(us(min(w, 120)));
U.us8 = restUs(2) * ones(n, 1);
U.us8(t >= 1.5 & t < 6.0) = round(us(150));                   % wrist 90 -> 150 (MANO_WRIST_ANGLE)
U.us27 = restUs(3) * ones(n, 1);
profiles(end+1) = struct('name', "servo", 'title', 'arm at 22 %, elbow sweep 40->120->40, wrist 90->150->90', 'U', U);

% 3) climb push up, rest, push down
U = mk(7);  t = U.t_s;  n = numel(t);
U.dutyRight = zeros(n, 1);
U.dutyClimb = zeros(n, 1);
U.dutyClimb(t >= 0.2 & t < 3.3) = -35;          % long enough to pass TOP (-350 deg) and reach the end stop (-360)
U.dutyClimb(t >= 4.0 & t < 6.3) = 30;           % long enough to come back past BOTTOM onto the bottom stop
U.us26 = restUs(1) * ones(n, 1);  U.us8 = restUs(2) * ones(n, 1);  U.us27 = restUs(3) * ones(n, 1);
profiles(end+1) = struct('name', "climb", 'title', 'climb -35 % up, 0 %, +30 % down', 'U', U);
end

% =====================================================================
function A = runMatlabPlant(U, P)
% plant/AlzonaPlant.m, 1 ms per step, input k held from t(k) to t(k+1).
plant = AlzonaPlant(P);
n = numel(U.t_s);
f = {'shoulder_deg', 'climb_deg', 'encRight', 'encClimb', 'topPressed', 'bottomPressed', ...
     'servo_d26_deg', 'servo_d8_deg', 'servo_d27_deg', 'shoulderSpeed_dps', 'climbSpeed_dps', ...
     'currentRight_A', 'currentClimb_A', 'vbus_V', 'elbowBend_deg'};
for i = 1:numel(f), A.(f{i}) = NaN(n, 1); end
A.t_s = U.t_s;
sens = plant.sensors();
A = record(A, 1, plant, sens);
for k = 1:n - 1
    act.dutyRight = U.dutyRight(k);
    act.dutyClimb = U.dutyClimb(k);
    act.servoUs = struct('d26', U.us26(k), 'd8', U.us8(k), 'd27', U.us27(k));
    sens = plant.step(0.001, act);
    A = record(A, k + 1, plant, sens);
end
end

function A = record(A, k, plant, sens)
tr = plant.truth();
A.shoulder_deg(k) = tr.right.angle_deg;
A.climb_deg(k) = tr.climb.angle_deg;
A.encRight(k) = double(sens.encRight);
A.encClimb(k) = double(sens.encClimb);
A.topPressed(k) = double(sens.topPressed);
A.bottomPressed(k) = double(sens.bottomPressed);
A.servo_d26_deg(k) = tr.servo.d26.angle_deg;
A.servo_d8_deg(k) = tr.servo.d8.angle_deg;
A.servo_d27_deg(k) = tr.servo.d27.angle_deg;
A.shoulderSpeed_dps(k) = tr.right.speed_dps;
A.climbSpeed_dps(k) = tr.climb.speed_dps;
A.currentRight_A(k) = tr.right.current_A;
A.currentClimb_A(k) = tr.climb.current_A;
A.vbus_V(k) = tr.Vbus_V;
A.elbowBend_deg(k) = tr.right.elbowBend_deg;
end

% =====================================================================
function M = compareRuns(pr, A, Y, P, geo)
% One row per compared signal: RMS and largest difference (Simscape - MATLAB).
sig = { ...
    'shoulder_deg',      'deg',   'shoulder angle'
    'shoulderSpeed_dps', 'deg/s', 'shoulder speed'
    'currentRight_A',    'A',     'shoulder motor current'
    'encRight',          'count', 'shoulder encoder'
    'climb_deg',         'deg',   'climb shaft angle'
    'climbSpeed_dps',    'deg/s', 'climb shaft speed'
    'currentClimb_A',    'A',     'climb motor current'
    'encClimb',          'count', 'climb encoder'
    'servo_d26_deg',     'deg',   'elbow servo D26 angle'
    'servo_d8_deg',      'deg',   'wrist servo D8 angle'
    'servo_d27_deg',     'deg',   'servo D27 angle'
    'vbus_V',            'V',     'battery voltage'};
rows = {};
for i = 1:size(sig, 1)
    a = A.(sig{i, 1});  y = Y.(sig{i, 1});
    d = y - a;
    rows(end+1, :) = {pr.name, string(sig{i, 3}), string(sig{i, 2}), rms(d), max(abs(d)), max(abs(a)), ""}; %#ok<AGROW>
end
% Switches: how many milliseconds they disagree, and the first change times.
for s = ["topPressed", "bottomPressed"]
    a = A.(s);  y = Y.(s);
    nd = sum(a ~= y);
    note = sprintf('changes at MATLAB [%s] s / Simscape [%s] s', num2str(A.t_s(find(diff(a)) + 1)', '%.3f '), ...
        num2str(Y.t_s(find(diff(y)) + 1)', '%.3f '));
    rows(end+1, :) = {pr.name, s + " (ms different)", "ms", NaN, nd, 1, string(note)}; %#ok<AGROW>
end
% Elbow bend: the joint angle Simscape actually used vs the MATLAB plant's bend.
d = Y.elbowJoint_deg - A.elbowBend_deg;
rows(end+1, :) = {pr.name, "elbow bend (joint)", "deg", rms(d), max(abs(d)), max(abs(A.elbowBend_deg)), ...
    "Simscape joint lags the servo by the 1 ms motion filter"};
% Simscape-only checks
link = P.sm.bow.linkRatio * (P.climb.initialAngle_deg - Y.climb_deg);
d = Y.bow_deg - link;
rows(end+1, :) = {pr.name, "bow vs linkage formula", "deg", rms(d), max(abs(d)), max(abs(link)), ...
    "bow joint follows linkRatio x climb (1 ms filter + 1 step memory)"};
err = fkError(Y, geo);
rows(end+1, :) = {pr.name, "palm position: MATLAB sm_fk vs Simscape sensor", "m", rms(err), max(err), NaN, ...
    "render_alzona_sm uses sm_fk: this shows its kinematics = Simscape's"};
M = cell2table(rows, 'VariableNames', {'profile', 'signal', 'unit', 'rms_diff', 'max_abs_diff', 'max_abs_value', 'note'});
end

function err = fkError(Y, geo)
% Palm position from the forward kinematics (sm_fk) with the joint angles of
% the Simscape run, compared with the Simscape Transform Sensor (every 10 ms).
P = sm_params();
idx = 1:10:numel(Y.t_s);
err = zeros(numel(idx), 1);
pt = geo.points(strcmp({geo.points.name}, 'palm'));
for m = 1:numel(idx)
    k = idx(m);
    q.shoulder = P.right.armAngleScale * Y.shoulder_deg(k);   % the REAL arm angle (shoulder_deg = gearbox output; plant_params armAngleScale, 1 Dec 2026)
    q.climb = Y.climb_deg(k);
    q.bow = Y.bow_deg(k);
    q.elbow = Y.elbowJoint_deg(k);
    q.wrist = P.sm.wristSign * (Y.servo_d8_deg(k) - P.smx.servoInit_deg(2));
    q.d27 = P.sm.d27Sign * (Y.servo_d27_deg(k) - P.smx.servoInit_deg(3)) + P.right.elbowPlane_deg;
    T = sm_fk(geo, q);
    p = T.hand * [pt.pos_m(:); 1];
    err(m) = norm(p(1:3)' - Y.palm_xyz_m(k, :));
end
end

% =====================================================================
function plotProfile(pr, A, Y, file)
% Both plants on the same axes (blue = MATLAB plant, orange = Simscape),
% and the difference in its own panel (never two y-scales on one axis).
blue = [42 120 214] / 255;  orange = [235 104 52] / 255;  grey = [0.32 0.32 0.31];
switch pr.name
    % y-labels in two short lines, so they never run into the next panel
    case "shoulder"
        panels = {{'shoulder_deg', {'shoulder', 'angle (deg)'}}, {'diff', 'shoulder_deg', {'Simscape -', 'MATLAB (deg)'}}, ...
                  {'currentRight_A', {'shoulder motor', 'current (A)'}}, {'input', 'dutyRight', {'shoulder', 'duty (%)'}}};
    case "servo"
        panels = {{'shoulder_deg', {'shoulder', 'angle (deg)'}}, {'diff', 'shoulder_deg', {'Simscape -', 'MATLAB (deg)'}}, ...
                  {'servo_d26_deg', {'elbow servo', 'D26 (deg)'}}, {'servo_d8_deg', {'wrist servo', 'D8 (deg)'}}, ...
                  {'yonly', 'elbowTorque_Nm', {'elbow torque (N*m)', 'Simscape only'}}};
    otherwise
        panels = {{'climb_deg', {'climb shaft (deg)', '+ = down'}}, {'diff', 'climb_deg', {'Simscape -', 'MATLAB (deg)'}}, ...
                  {'bottomPressed', {'BOTTOM', 'switch D14'}}, {'topPressed', {'TOP', 'switch D15'}}, ...
                  {'yonly', 'bow_deg', {'head bow (deg)', 'Simscape only'}}, {'input', 'dutyClimb', {'climb', 'duty (%)'}}};
end
fig = figure('Visible', 'off', 'Position', [100 100 900 185 * numel(panels) + 80]);
theme(fig, "light");
tl = tiledlayout(fig, numel(panels), 1, 'TileSpacing', 'compact', 'Padding', 'compact');
title(tl, sprintf('Simscape 3D plant vs MATLAB plant - %s', pr.title), 'FontWeight', 'normal', 'Interpreter', 'none');
for i = 1:numel(panels)
    p = panels{i};
    ax = nexttile(tl);
    hold(ax, 'on');  grid(ax, 'on');
    ax.GridAlpha = 0.12;
    switch p{1}
        case 'diff'
            plot(ax, Y.t_s, Y.(p{2}) - A.(p{2}), 'Color', grey, 'LineWidth', 1.2);
            ylabel(ax, p{3});
        case 'yonly'
            plot(ax, Y.t_s, Y.(p{2}), 'Color', orange, 'LineWidth', 1.5);
            ylabel(ax, p{3});
        case 'input'
            stairs(ax, pr.U.t_s, pr.U.(p{2}), 'Color', grey, 'LineWidth', 1.2);
            ylabel(ax, p{3});
        otherwise
            plot(ax, A.t_s, A.(p{1}), 'Color', blue, 'LineWidth', 2.0, 'DisplayName', 'MATLAB plant (AlzonaPlant.m)');
            plot(ax, Y.t_s, Y.(p{1}), '--', 'Color', orange, 'LineWidth', 1.5, 'DisplayName', 'Simscape Multibody (alzona\_arm\_sm)');
            ylabel(ax, p{2});
            if i == 1, legend(ax, 'Location', 'best', 'Box', 'off'); end
    end
    if i < numel(panels), ax.XTickLabel = []; end
end
xlabel(ax, 'time (s)');
exportgraphics(fig, file, 'Resolution', 130);
close(fig);
fprintf('  figure: %s\n', file);
end
