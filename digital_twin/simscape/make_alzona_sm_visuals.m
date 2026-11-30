function V = make_alzona_sm_visuals(opts)
%MAKE_ALZONA_SM_VISUALS  Pictures + a short video of the Simscape 3D plant doing a scripted mano.
%   V = make_alzona_sm_visuals()            stills + video
%   V = make_alzona_sm_visuals(struct('video', false))   stills only
%
%   Run it with:
%     matlab -batch "addpath('<digital_twin>/simscape'); make_alzona_sm_visuals"
%
%   WHAT IT DOES
%   1. Builds alzona_sm_mano_demo.slx: a copy of the 3D plant (alzona_arm_sm)
%      plus a small DEMO controller (NOT the robot's firmware): the arm goes
%      up to 120 deg (gravity feed-forward + PD on the shoulder motor duty),
%      the elbow servo D26 sweeps 40 -> 120 like the mano (1 deg / 25 ms),
%      the wrist D8 turns 90 -> 150, and the climb motor bows the head (up
%      to the TOP switch, hold 2 s, down to BOTTOM). Then everything goes back.
%   2. Simulates it (Simscape Multibody does the dynamics).
%   3. Draws the robot from the simulated joint angles:
%        results/simscape_rest.png          at rest (t = 0)
%        results/simscape_arm120_elbow.png  arm at 120 deg, elbow bent, head bowed
%        results/simscape_mano_demo.mp4     the whole motion (25 frames/s)
%        results/simscape_mano_demo.csv     the joint angles every 10 ms
%   The pictures are drawn with render_alzona_sm (MATLAB graphics, the same
%   shapes and joint rule as the Simscape model), because Simscape's
%   Mechanics Explorer needs a desktop session with Java and these scripts
%   run in "matlab -batch". On a desktop, sm_mechanics_explorer_video.m
%   makes the same video in the real Mechanics Explorer (smwritevideo).

if nargin < 1, opts = struct(); end
if ~isfield(opts, 'video'), opts.video = true; end
here = fileparts(mfilename('fullpath'));
addpath(here, fullfile(here, '..', 'plant'), fullfile(here, '..', 'fw'));
resDir = fullfile(here, '..', 'results');
P = sm_params();
geo = sm_geometry(P);

%% 1) the demo model
demo = build_mano_demo(here, P);
load_system(fullfile(here, [demo '.slx']));
try   % no 3D window (batch mode has no Java); the parameter is missing in some setups
    set_param(demo, 'SimMechanicsOpenEditorOnUpdate', 'off');
catch
end

%% 2) simulate it
cp = sm_demo_numbers(P);
in = Simulink.SimulationInput(demo);
in = in.setModelParameter('StopTime', num2str(cp.tEnd), ...
    'Decimation', num2str(round(0.01 / P.sm.num.fixedStep_s)), ...   % outputs every 10 ms
    'TimeOut', P.sm.num.timeOut_s);
fprintf('make_alzona_sm_visuals: simulating the %.0f s demo mano ...\n', cp.tEnd);
wall = tic;
out = sim(in);
fprintf('  done in %.1f s\n', toc(wall));
Y = datasetToStruct(out.yout);
V.Y = Y;
fn = fieldnames(Y);                                   % the one-column signals go in the CSV
oneCol = cellfun(@(f) isequal(size(Y.(f)), [numel(Y.t_s) 1]), fn);
writetable(struct2table(rmfield(Y, fn(~oneCol))), fullfile(resDir, 'simscape_mano_demo.csv'));

%% 3) stills
q0 = poseAt(Y, 1, P);
h = render_alzona_sm(geo, q0);
caption(h, Y, 1, 'at rest (power-on pose)');
f1 = fullfile(resDir, 'simscape_rest.png');
exportgraphics(h.fig, f1, 'Resolution', 150);
close(h.fig);
[~, kUp] = min(abs(Y.t_s - cp.tStill));
qUp = poseAt(Y, kUp, P);
h = render_alzona_sm(geo, qUp);
caption(h, Y, kUp, 'mano: arm up, elbow bent, wrist turned, head bowed');
f2 = fullfile(resDir, 'simscape_arm120_elbow.png');
exportgraphics(h.fig, f2, 'Resolution', 150);
close(h.fig);
fprintf('  stills: %s\n          %s\n', f1, f2);
V.stills = {f1, f2};

%% 4) video
if opts.video
    f3 = fullfile(resDir, 'simscape_mano_demo.mp4');
    vw = VideoWriter(f3, 'MPEG-4');
    vw.FrameRate = 25;
    vw.Quality = 90;
    open(vw);
    h = render_alzona_sm(geo, q0);
    txt = caption(h, Y, 1, '');
    for tf = 0:1 / vw.FrameRate:cp.tEnd
        [~, k] = min(abs(Y.t_s - tf));
        render_alzona_sm(geo, poseAt(Y, k, P), h);
        set(txt, 'String', captionText(Y, k, ''));
        drawnow;
        try
            fr = getframe(h.fig);
            img = fr.cdata;
        catch
            img = print(h.fig, '-RGBImage', '-r0');
        end
        writeVideo(vw, img);
    end
    close(vw);
    close(h.fig);
    fprintf('  video: %s\n', f3);
    V.video = f3;
end
end

% =====================================================================
function q = poseAt(Y, k, P)
% Joint angles (deg) of sample k, from the Simscape outputs.
q.shoulder = Y.shoulder_deg(k);
q.elbow = Y.elbowJoint_deg(k);
q.wrist = P.sm.wristSign * (Y.servo_d8_deg(k) - P.smx.servoInit_deg(2));
q.d27 = P.sm.d27Sign * (Y.servo_d27_deg(k) - P.smx.servoInit_deg(3)) + P.right.elbowPlane_deg;
q.bow = Y.bow_deg(k);
q.climb = Y.climb_deg(k);
end

function t = caption(h, Y, k, extra)
annotation(h.fig, 'textbox', [0.02 0.90 0.96 0.08], 'String', ...
    'ALZONA digital twin - Simscape Multibody 3D plant (alzona\_arm\_sm), scripted mano with a demo controller', ...
    'EdgeColor', 'none', 'FontSize', 12, 'Color', [0.1 0.1 0.1]);
t = annotation(h.fig, 'textbox', [0.02 0.02 0.96 0.12], 'String', captionText(Y, k, extra), ...
    'EdgeColor', 'none', 'FontSize', 11, 'FontName', 'Consolas', 'Color', [0.2 0.2 0.2]);
end

function s = captionText(Y, k, extra)
s = sprintf(['t = %5.2f s   shoulder %6.1f deg   elbow bend %7.1f deg   wrist servo %6.1f deg\n' ...
             'climb shaft %7.1f deg   head bow %4.2f deg   TOP %d  BOTTOM %d   %s'], ...
    Y.t_s(k), Y.shoulder_deg(k), Y.elbowJoint_deg(k), Y.servo_d8_deg(k), ...
    Y.climb_deg(k), Y.bow_deg(k), round(Y.topPressed(k)), round(Y.bottomPressed(k)), extra);
end

function Y = datasetToStruct(ds)
% Every logged signal on ONE time base (the first signal's), so that
% sample k means the same moment for every joint. Signals logged at another
% rate (e.g. the 1 ms discrete ones) are held to that time base.
tRef = [];
for k = 1:ds.numElements
    el = ds{k};
    name = el.BlockPath.getBlock(1);
    name = name(find(name == '/', 1, 'last') + 1:end);
    d = double(el.Values.Data);
    t = double(el.Values.Time(:));
    if ndims(d) == 3, d = permute(d, [3 1 2]); end
    if size(d, 1) ~= numel(t), d = reshape(d, numel(t), []); end
    if isempty(tRef)
        tRef = t;
        Y.t_s = tRef;
    end
    if numel(t) ~= numel(tRef) || any(t ~= tRef)
        [tu, iu] = unique(t, 'last');
        if numel(tu) == 1
            d = repmat(d(iu, :), numel(tRef), 1);
        else
            d = interp1(tu, d(iu, :), tRef, 'previous', 'extrap');
        end
    end
    Y.(name) = d;
end
end

function demo = build_mano_demo(here, P)
% alzona_sm_mano_demo.slx = (a copy of) the 3D plant + the demo controller.
demo = 'alzona_sm_mano_demo';
plantMdl = 'alzona_arm_sm';
file = fullfile(here, [demo '.slx']);
if bdIsLoaded(demo), close_system(demo, 0); end
if exist(file, 'file'), delete(file); end
load_system(fullfile(here, [plantMdl '.slx']));
new_system(demo);
load_system(demo);
set_param(demo, 'SolverType', 'Fixed-step', 'SolverName', 'ode1', 'FixedStep', num2str(P.sm.num.fixedStep_s), ...
    'StopTime', '14.5', 'SaveOutput', 'on', 'SaveFormat', 'Dataset', 'SignalLogging', 'off', 'SaveTime', 'on');
mws = get_param(demo, 'ModelWorkspace');
mws.DataSource = 'MATLAB Code';
mws.MATLABCode = sprintf(['%% Numbers of the plant (sm_params) and of the demo controller.\n' ...
    'smDir__ = fileparts(get_param(''%s'', ''FileName''));\n' ...
    'if ~isempty(smDir__), addpath(smDir__, fullfile(smDir__, ''..'', ''plant''), fullfile(smDir__, ''..'', ''fw'')); end\n' ...
    'smP = sm_params();\n' ...
    'cp = sm_demo_numbers(smP);\n'], demo);
% the plant: copy its contents into a subsystem (keeps every block as it is)
add_block('built-in/Subsystem', [demo '/ALZONA plant (alzona_arm_sm)'], 'Position', [500 80 700 520], ...
    'BackgroundColor', 'yellow');
Simulink.BlockDiagram.copyContentsToSubsystem(plantMdl, [demo '/ALZONA plant (alzona_arm_sm)']);
try   % only exists once the model holds Multibody blocks (not in every release)
    set_param(demo, 'SimMechanicsOpenEditorOnUpdate', 'on');
catch
end
mws.reload;
% the demo controller
ctl = [demo '/Demo controller (not the firmware)'];
add_block('simulink/User-Defined Functions/MATLAB Function', ctl, 'Position', [220 150 400 330]);
rt = sfroot;
ch = rt.find('-isa', 'Stateflow.EMChart', 'Path', ctl);
ch.Script = controllerCode();
d = ch.find('-isa', 'Stateflow.Data', 'Name', 'cp');
d.Scope = 'Parameter';
add_block('simulink/Sources/Clock', [demo '/Clock'], 'Position', [20 150 40 170]);
zoh = {'t', 'shoulder', 'speed', 'top', 'bottom'};
for k = 1:numel(zoh)
    add_block('simulink/Discrete/Zero-Order Hold', [demo '/1 ms ' zoh{k}], 'SampleTime', '0.001', ...
        'Position', [110 145 + 40 * (k - 1) 140 165 + 40 * (k - 1)]);
end
S = 'ALZONA plant (alzona_arm_sm)';
L = @(a, b) add_line(demo, a, b, 'autorouting', 'smart');
L('Clock/1', '1 ms t/1');
L([S '/1'], '1 ms shoulder/1');      % shoulder_deg
L([S '/11'], '1 ms speed/1');        % shoulderSpeed_dps
L([S '/5'], '1 ms top/1');           % topPressed
L([S '/6'], '1 ms bottom/1');        % bottomPressed
for k = 1:numel(zoh)
    L(['1 ms ' zoh{k} '/1'], ['Demo controller (not the firmware)/' num2str(k)]);
end
for k = 1:5
    L(['Demo controller (not the firmware)/' num2str(k)], [S '/' num2str(k)]);
end
% log every plant output (same names) + the controller's duties and target
pOut = find_system([demo '/' S], 'SearchDepth', 1, 'BlockType', 'Outport');
for k = 1:numel(pOut)
    nm = get_param(pOut{k}, 'Name');
    pn = str2double(get_param(pOut{k}, 'Port'));
    add_block('simulink/Sinks/Out1', [demo '/' nm], 'Position', [900 30 + 30 * (pn - 1) 930 44 + 30 * (pn - 1)]);
    L([S '/' num2str(pn)], [nm '/1']);
end
extra = {'dutyRight_cmd', 'dutyClimb_cmd', '', '', '', 'shoulderTarget_deg'};
for k = [1 2 6]
    add_block('simulink/Sinks/Out1', [demo '/' extra{k}], 'Position', [500 600 + 30 * k 530 614 + 30 * k]);
    L(['Demo controller (not the firmware)/' num2str(k)], [extra{k} '/1']);
end
save_system(demo, file);
fprintf('  built %s\n', file);
end

function c = controllerCode()
c = strjoin({
'function [dutyRight, dutyClimb, us26, us8, us27, ref] = demo_controller(t, th, w, top, bottom, cp)'
'% A simple DEMO controller (NOT the robot''s firmware) that makes the 3D plant'
'% do a mano: arm up to 120 deg, elbow D26 sweeps 40 -> 120, wrist D8 turns'
'% 90 -> 150, the climb motor bows the head (TOP, hold, BOTTOM), then back.'
'%   t s, th = shoulder angle deg, w = shoulder speed deg/s, top/bottom = switches'
'persistent climbPhase tPhase'
'if isempty(climbPhase), climbPhase = 0; tPhase = 0; end'
'% shoulder target: up at cp.rate deg/s to 120, hold, back down'
'if t < cp.t0'
'    ref = 0;'
'elseif t < cp.t0 + 120 / cp.rate'
'    ref = cp.rate * (t - cp.t0);'
'elseif t < cp.tDown'
'    ref = 120;'
'elseif t < cp.tDown + 120 / cp.rate'
'    ref = 120 - cp.rate * (t - cp.tDown);'
'else'
'    ref = 0;'
'end'
'% elbow write angle (the mano sweep: 1 deg every 25 ms up, every 60 ms back)'
'if t < cp.tElbow'
'    we = 40;'
'elseif t < cp.tDown'
'    we = min(120, 40 + floor((t - cp.tElbow) / 0.025));'
'else'
'    we = max(40, 120 - floor((t - cp.tDown) / 0.060));'
'end'
'if t >= cp.tWrist && t < cp.tDown, ww = 150; else, ww = 90; end'
'us26 = 544 + we * (2400 - 544) / 180;      % Servo library: write(angle) -> pulse'
'us8  = 544 + ww * (2400 - 544) / 180;'
'us27 = 544 + 90 * (2400 - 544) / 180;'
'% gravity feed-forward (with the commanded elbow bend) + PD on the angle'
'b  = cp.bendSign * ((us26 - 1500) * 0.135 - cp.straight_deg) * pi / 180;'
'gA = cp.mu * cp.cu + cp.mf * (cp.Lu + cp.cf * cos(b));'
'gB = cp.mf * cp.cf * sin(b);'
'Tg = cp.g * (gA * sind(th) + gB * cosd(th));   % N*m needed to hold the arm here'
'duty = Tg / cp.Nm_per_pct + cp.Kp * (ref - th) - cp.Kd * w;'
'dutyRight = min(max(duty, -60), 60);'
'% head bow: up to the TOP switch, hold, down to BOTTOM'
'switch climbPhase'
'    case 0'
'        dutyClimb = 0;'
'        if t >= cp.tBow, climbPhase = 1; end'
'    case 1'
'        dutyClimb = -35;'
'        if top > 0.5, climbPhase = 2; tPhase = t; end'
'    case 2'
'        dutyClimb = cp.holdClimb;'
'        if t - tPhase >= cp.bowHold_s, climbPhase = 3; end'
'    case 3'
'        dutyClimb = 30;'
'        if bottom > 0.5, climbPhase = 4; end'
'    otherwise'
'        dutyClimb = 0;'
'end'
}, newline);
end
