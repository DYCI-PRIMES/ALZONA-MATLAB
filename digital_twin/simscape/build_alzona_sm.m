function mdl = build_alzona_sm()
%BUILD_ALZONA_SM  Build alzona_arm_sm.slx, the Simscape Multibody model of ALZONA's upper body, by script.
%   build_alzona_sm()     (re)creates simscape/alzona_arm_sm.slx from scratch
%
%   Run it with:
%     matlab -batch "addpath('<digital_twin>/simscape'); build_alzona_sm"
%   Building by script means anyone can re-create the exact same model, and
%   every block is explained here in words.
%
%   WHAT THE MODEL IS (the "plant" of the digital twin, in 3D)
%     INPUTS  (Simulink inports, what the firmware's pins do, held for 1 ms):
%       1 dutyRight    -100..100 %   right shoulder BTS7960 duty (+ = arm up)
%       2 dutyClimb    -100..100 %   climb BTS7960 duty (+ = DOWN, - = climb up)
%       3 servoUs_d26  microseconds  elbow servo pulse (NaN = no pulses)
%       4 servoUs_d8   microseconds  wrist servo pulse
%       5 servoUs_d27  microseconds  the servo below the shoulder
%     OUTPUTS (see the outport names): shoulder angle (at the gearbox
%       output = the firmware's degrees; the REAL arm angle in the 3D model
%       is armAngleScale times it, plant_params, since 1 Dec 2026), climb shaft angle,
%       encoder counts, TOP/BOTTOM switches, the 3 servos' real angles, the
%       head bow angle, speeds, motor currents, battery voltage, the torque
%       the elbow servo and the neck linkage must give, and where the palm
%       and the head are in space.
%
%   HOW IT IS SPLIT (blocks at the top level)
%     Battery and drivers   battery voltage under load (same formula as AlzonaPlant)
%     Right shoulder motor  REV HD Hex + UltraPlanetary 4:1+5:1 -> torque
%     Climb motor           REV HD Hex + 3:1+4:1+5:1 + the climb's gravity -> torque
%     Servos                3 servos: pulse -> real angle (rate limited); each has its
%                           own pulse scale (D26: 180-deg hobby, D8/D27: REV 270-deg)
%     Bow linkage           climb shaft angle -> head bow angle ("linkage ratio")
%     ALZONA 3D             Simscape Multibody: torso, head, right arm, climb shaft.
%                           Gravity, inertia and the elbow's swing come from the
%                           3D masses here (NOT from hand-written formulas).
%     Sensors               encoders (whole counts) and the climb limit switches
%   All numbers come from sm_params.m (model workspace variable smP).

here = fileparts(mfilename('fullpath'));
addpath(here, fullfile(here, '..', 'plant'), fullfile(here, '..', 'fw'));
P = sm_params();
geo = sm_geometry(P);

mdl = 'alzona_arm_sm';
file = fullfile(here, [mdl '.slx']);
if bdIsLoaded(mdl), close_system(mdl, 0); end
if exist(file, 'file'), delete(file); end
new_system(mdl);
load_system(mdl);
load_system('sm_lib');
load_system('nesl_utility');

%% Model settings
% Fixed steps of 0.1 ms (like AlzonaPlant): Euler for the Simulink blocks,
% and the Simscape network gets its own implicit local solver (set on the
% Solver Configuration block in add3D). Outputs are saved every 1 ms.
set_param(mdl, 'SolverType', 'Fixed-step', 'SolverName', 'ode1', ...
    'FixedStep', num2str(P.sm.num.fixedStep_s), ...
    'StopTime', '5', ...
    'SaveOutput', 'on', 'SaveFormat', 'Dataset', 'Decimation', num2str(P.sm.num.outputDecimation), ...
    'SaveState', 'off', 'SignalLogging', 'off', 'SaveTime', 'on');
% The model's numbers live in its model workspace, made by sm_params.m.
% (The first lines put the twin's folders on the MATLAB path.)
mws = get_param(mdl, 'ModelWorkspace');
mws.DataSource = 'MATLAB Code';
mws.MATLABCode = sprintf(['%% All numbers of this model. Change them in sm_params.m, not here.\n' ...
    'smDir__ = fileparts(get_param(''%s'', ''FileName''));\n' ...
    'if ~isempty(smDir__), addpath(smDir__, fullfile(smDir__, ''..'', ''plant''), fullfile(smDir__, ''..'', ''fw'')); end\n' ...
    'smP = sm_params();\n'], mdl);
mws.reload;
set_param(mdl, 'Description', ['ALZONA digital twin - Simscape Multibody plant of the upper body ' ...
    '(right arm + bow). Built by build_alzona_sm.m. Numbers: sm_params.m (smP).']);

%% Inports (zero-order hold for 1 ms, like the firmware's loop)
inNames = {'dutyRight', 'dutyClimb', 'servoUs_d26', 'servoUs_d8', 'servoUs_d27'};
for k = 1:numel(inNames)
    add_block('simulink/Sources/In1', [mdl '/' inNames{k}], 'Position', box(30, 40 + 70 * (k - 1), 30, 14), ...
        'SampleTime', '0.001', 'Interpolate', 'off');
end

%% Battery and drivers
blk = [mdl '/Battery and drivers'];
addMaskedMF(blk, box(250, 20, 150, 70), batteryCode(), {'bp'}, {'smP.smx.battery'}, ...
    'Battery voltage at the two BTS7960 drivers (sags with their current; 12 V when Rint = 0).');

%% Motors (REV HD Hex + UltraPlanetary + friction): duty -> torque at the gearbox output
addMotor([mdl '/Right shoulder motor'], box(250, 130, 150, 80), 'smP.smx.right', false);
addMotor([mdl '/Climb motor'], box(250, 250, 150, 90), 'smP.smx.climb', true);

%% Servos (D26: 180-deg hobby scale; D8, D27: REV Smart Robot Servo, 270 deg mode)
addServos([mdl '/Servos'], box(250, 380, 150, 110));

%% Bow linkage: climb shaft angle -> head bow angle
add_block('simulink/User-Defined Functions/Fcn', [mdl '/Bow linkage'], 'Position', box(470, 520, 150, 40), ...
    'Expr', 'smP.sm.bow.linkRatio*(smP.climb.initialAngle_deg - u(1))');
set_param([mdl '/Bow linkage'], 'Description', ...
    ['Head bow angle (deg) = linkRatio x (climb angle at rest - climb angle). Climbing (negative climb angle) ' ...
     'bows the head forward. linkRatio is an ESTIMATE (5 deg of head at the TOP switch, video 27 Nov).']);
% The climb angle comes OUT of the 3D model and the bow angle goes back IN.
% Simulink would see that as an "algebraic loop" (a signal that depends on
% itself). A Memory block (the value from the previous solver step, well
% under 1 ms old) breaks it; the 1 ms motion filter smooths it anyway.
add_block('simulink/Discrete/Memory', [mdl '/climb angle (last step)'], 'Position', box(470, 470, 40, 26), ...
    'InitialCondition', 'smP.climb.initialAngle_deg');

%% ALZONA 3D (Simscape Multibody)
sys3d = [mdl '/ALZONA 3D (Simscape Multibody)'];
add3D(sys3d, box(700, 60, 220, 470), P, geo);
% (this setting exists only once the model has Multibody blocks)
set_param(mdl, 'SimMechanicsOpenEditorOnUpdate', 'on');   % open Mechanics Explorer when run on a desktop

%% Sensors
addSensors([mdl '/Sensors'], box(1000, 60, 150, 120));

%% Outports
outNames = {'shoulder_deg', 'climb_deg', 'encRight', 'encClimb', 'topPressed', 'bottomPressed', ...
    'servo_d26_deg', 'servo_d8_deg', 'servo_d27_deg', 'bow_deg', 'shoulderSpeed_dps', 'climbSpeed_dps', ...
    'currentRight_A', 'currentClimb_A', 'vbus_V', 'elbowTorque_Nm', 'neckTorque_Nm', ...
    'palm_xyz_m', 'head_xyz_m', 'elbowJoint_deg'};
for k = 1:numel(outNames)
    add_block('simulink/Sinks/Out1', [mdl '/' outNames{k}], 'Position', box(1300, 30 + 40 * (k - 1), 30, 14));
end
add_block('simulink/Math Operations/Gain', [mdl '/speed to deg per s (arm)'], 'Gain', '180/pi', 'Position', box(1100, 420, 60, 30));
add_block('simulink/Math Operations/Gain', [mdl '/speed to deg per s (climb)'], 'Gain', '180/pi', 'Position', box(1100, 470, 60, 30));

%% Wires (Simulink signals)
S3 = 'ALZONA 3D (Simscape Multibody)';
L = @(a, b) add_line(mdl, a, b, 'autorouting', 'smart');
% 3D outputs: 1 shoulder deg, 2 shoulder rad/s, 3 climb deg, 4 climb rad/s,
% 5 elbow joint deg, 6 elbow torque, 7 bow deg, 8 neck torque, 9 palm xyz, 10 head xyz
L('dutyRight/1', 'Battery and drivers/1');
L('dutyClimb/1', 'Battery and drivers/2');
L([S3 '/2'], 'Battery and drivers/3');
L([S3 '/4'], 'Battery and drivers/4');
L('dutyRight/1', 'Right shoulder motor/1');
L([S3 '/2'], 'Right shoulder motor/2');
L('Battery and drivers/1', 'Right shoulder motor/3');
L('dutyClimb/1', 'Climb motor/1');
L([S3 '/4'], 'Climb motor/2');
L('Battery and drivers/1', 'Climb motor/3');
L([S3 '/3'], 'Climb motor/4');
L('servoUs_d26/1', 'Servos/1');
L('servoUs_d8/1', 'Servos/2');
L('servoUs_d27/1', 'Servos/3');
L([S3 '/1'], 'Servos/4');
L([S3 '/3'], 'climb angle (last step)/1');
L('climb angle (last step)/1', 'Bow linkage/1');
L('Right shoulder motor/1', [S3 '/1']);
L('Climb motor/1', [S3 '/2']);
L('Servos/1', [S3 '/3']);
L('Servos/2', [S3 '/4']);
L('Servos/3', [S3 '/5']);
L('Bow linkage/1', [S3 '/6']);
L([S3 '/1'], 'Sensors/1');
L([S3 '/3'], 'Sensors/2');
L([S3 '/1'], 'shoulder_deg/1');
L([S3 '/3'], 'climb_deg/1');
L('Sensors/1', 'encRight/1');
L('Sensors/2', 'encClimb/1');
L('Sensors/3', 'topPressed/1');
L('Sensors/4', 'bottomPressed/1');
L('Servos/1', 'servo_d26_deg/1');
L('Servos/2', 'servo_d8_deg/1');
L('Servos/3', 'servo_d27_deg/1');
L([S3 '/7'], 'bow_deg/1');
L([S3 '/2'], 'speed to deg per s (arm)/1');
L('speed to deg per s (arm)/1', 'shoulderSpeed_dps/1');
L([S3 '/4'], 'speed to deg per s (climb)/1');
L('speed to deg per s (climb)/1', 'climbSpeed_dps/1');
L('Right shoulder motor/2', 'currentRight_A/1');
L('Climb motor/2', 'currentClimb_A/1');
L('Battery and drivers/1', 'vbus_V/1');
L([S3 '/6'], 'elbowTorque_Nm/1');
L([S3 '/8'], 'neckTorque_Nm/1');
L([S3 '/9'], 'palm_xyz_m/1');
L([S3 '/10'], 'head_xyz_m/1');
L([S3 '/5'], 'elbowJoint_deg/1');

%% Notes on the canvas (for people reading the model)
note(mdl, [20 560 640 700], sprintf(['ALZONA digital twin - 3D plant (Simscape Multibody). Built by build_alzona_sm.m.\n' ...
    'Inputs = what the firmware''s pins do (motor duties %%, servo pulses us), held 1 ms.\n' ...
    'Motor, battery and servo equations = the same as plant/AlzonaPlant.m (MATLAB Function blocks).\n' ...
    'Gravity, inertia and the forearm''s swing = computed by Simscape Multibody from the 3D masses.\n' ...
    'Masses, frictions, linkage ratio = ESTIMATES (sm_params.m) to be fitted from robot telemetry.\n' ...
    'Compare with the MATLAB plant: check_alzona_sm.m']));

set_param(mdl, 'ZoomFactor', 'FitSystem');
save_system(mdl, file);
fprintf('build_alzona_sm: saved %s\n', file);
end

% =====================================================================
%  Parts of the model
% =====================================================================
function addMotor(blk, pos, paramExpr, isClimb)
% A masked subsystem: duty, speed, Vbus (+ climb angle) -> output torque, current.
add_block('built-in/Subsystem', blk, 'Position', pos, 'BackgroundColor', 'lightBlue');
inN = {'duty_pct', 'w_rad_s', 'Vbus_V'};
if isClimb, inN{end+1} = 'climb_deg'; end
for k = 1:numel(inN)
    add_block('simulink/Sources/In1', [blk '/' inN{k}], 'Position', box(20, 30 + 50 * (k - 1), 30, 14));
end
add_block('simulink/Sinks/Out1', [blk '/torque_Nm'], 'Position', box(620, 40, 30, 14));
add_block('simulink/Sinks/Out1', [blk '/current_A'], 'Position', box(620, 120, 30, 14));
addMF([blk '/motor + gearbox + friction'], box(200, 20, 200, 120), motorCode(), {'mp'});
add_block('simulink/Continuous/Integrator', [blk '/current (A)'], 'Position', box(450, 110, 40, 30), 'InitialCondition', '0');
L = @(a, b) add_line(blk, a, b, 'autorouting', 'smart');
L('duty_pct/1', 'motor + gearbox + friction/1');
L('w_rad_s/1', 'motor + gearbox + friction/2');
L('current (A)/1', 'motor + gearbox + friction/3');
L('Vbus_V/1', 'motor + gearbox + friction/4');
L('motor + gearbox + friction/1', 'current (A)/1');
L('current (A)/1', 'current_A/1');
if isClimb
    % The climb's own load: gravity at the output shaft (+ pulls DOWN), a table over the angle.
    add_block('simulink/Lookup Tables/1-D Lookup Table', [blk '/climb gravity (N*m)'], 'Position', box(200, 180, 80, 40), ...
        'BreakpointsForDimension1', 'smP.smx.climbGravity.angle_deg', 'Table', 'smP.smx.climbGravity.torque_Nm', ...
        'ExtrapMethod', 'Clip');
    add_block('simulink/Math Operations/Sum', [blk '/motor + gravity'], 'Inputs', '++', 'Position', box(520, 40, 30, 40));
    L('climb_deg/1', 'climb gravity (N*m)/1');
    L('motor + gearbox + friction/2', 'motor + gravity/1');
    L('climb gravity (N*m)/1', 'motor + gravity/2');
    L('motor + gravity/1', 'torque_Nm/1');
    desc = ['REV HD Hex + UltraPlanetary 3:1+4:1+5:1 (54.83:1) + friction + the climb''s gravity torque ' ...
            '(smP.climb.gravityTorque_Nm, ESTIMATE). Output = torque on the climb shaft, + = DOWN.'];
else
    L('motor + gearbox + friction/2', 'torque_Nm/1');
    desc = 'REV HD Hex + UltraPlanetary 4:1+5:1 (18.93:1) + friction. Output = torque on the shoulder, + = arm up.';
end
mo = Simulink.Mask.create(blk);
mo.addParameter('Name', 'mp', 'Value', paramExpr, 'Type', 'edit', 'Prompt', 'Motor numbers (from sm_params)');
mo.Description = desc;
set_param(blk, 'Description', desc);
end

function addServos(blk, pos)
% Three servo channels. Each: pulse -> commanded angle (kept when the pulse
% is missing) -> rate-limited first-order follower -> real angle.
add_block('built-in/Subsystem', blk, 'Position', pos, 'BackgroundColor', 'lightBlue');
names = {'d26', 'd8', 'd27'};
for k = 1:3
    add_block('simulink/Sources/In1', [blk '/us_' names{k}], 'Position', box(20, 40 + 120 * (k - 1), 30, 14));
end
add_block('simulink/Sources/In1', [blk '/shoulder_deg'], 'Position', box(20, 400, 30, 14));
for k = 1:3
    n = names{k};
    y0 = 20 + 120 * (k - 1);
    mf = ['servo ' n];
    addMF([blk '/' mf], box(200, y0, 180, 90), servoCode(), {'sp'});
    add_block('simulink/Discrete/Memory', [blk '/last command ' n], 'Position', box(120, y0 + 60, 40, 26), ...
        'InitialCondition', sprintf('smP.smx.servoInit_deg(%d)', k));
    add_block('simulink/Continuous/Integrator', [blk '/angle ' n], 'Position', box(440, y0 + 10, 40, 30), ...
        'InitialCondition', sprintf('smP.smx.servoInit_deg(%d)', k));
    add_block('simulink/Sources/Constant', [blk '/load on ' n], 'Position', box(120, y0 + 95, 30, 20), ...
        'Value', num2str(double(k == 1)));            % only the elbow (D26) feels the forearm's weight
    add_block('simulink/Sources/Constant', [blk '/servo index ' n], 'Position', box(60, y0 + 95, 30, 20), ...
        'Value', num2str(k));                         % 1 = D26, 2 = D8, 3 = D27: picks this servo's pulse scale in sp
    add_block('simulink/Sinks/Out1', [blk '/angle_' n '_deg'], 'Position', box(560, y0 + 18, 30, 14));
    L = @(a, b) add_line(blk, a, b, 'autorouting', 'smart');
    L(['us_' n '/1'], [mf '/1']);
    L(['last command ' n '/1'], [mf '/2']);
    L(['angle ' n '/1'], [mf '/3']);
    L('shoulder_deg/1', [mf '/4']);
    L(['load on ' n '/1'], [mf '/5']);
    L(['servo index ' n '/1'], [mf '/6']);
    L([mf '/1'], ['angle ' n '/1']);
    L([mf '/2'], ['last command ' n '/1']);
    L(['angle ' n '/1'], ['angle_' n '_deg/1']);
end
mo = Simulink.Mask.create(blk);
mo.addParameter('Name', 'sp', 'Value', 'smP.smx.servo', 'Type', 'edit', 'Prompt', 'Servo numbers (from sm_params)');
desc = ['Servos D26 (elbow), D8 (wrist), D27 (below the shoulder), each with its own pulse scale ' ...
        '(D26: 544-2400 us = 180 deg, a hobby servo, ESTIMATE since 1 Dec 2026; D8, D27: REV SRS 500-2500 us = 270 deg); ' ...
        'first-order follower (20 ms) with a speed limit (0.13 s/60 deg); the forearm''s weight slows the elbow; ' ...
        'a servo marked frozen ignores its pulses. Same model as AlzonaPlant.stepServos.'];
mo.Description = desc;
set_param(blk, 'Description', desc);
end

function addSensors(blk, pos)
add_block('built-in/Subsystem', blk, 'Position', pos, 'BackgroundColor', 'lightBlue');
add_block('simulink/Sources/In1', [blk '/shoulder_deg'], 'Position', box(20, 40, 30, 14));
add_block('simulink/Sources/In1', [blk '/climb_deg'], 'Position', box(20, 140, 30, 14));
addMF([blk '/encoders'], box(150, 30, 160, 70), encoderCode(), {'ep'});
add_block('simulink/Sinks/Out1', [blk '/encRight'], 'Position', box(450, 40, 30, 14));
add_block('simulink/Sinks/Out1', [blk '/encClimb'], 'Position', box(450, 80, 30, 14));
add_block('simulink/Sinks/Out1', [blk '/topPressed'], 'Position', box(450, 160, 30, 14));
add_block('simulink/Sinks/Out1', [blk '/bottomPressed'], 'Position', box(450, 220, 30, 14));
% TOP switch D15: closes when the climb goes up past topSwitch_deg (more
% negative), opens again only switchHysteresis_deg back down.
add_block('simulink/Math Operations/Gain', [blk '/minus'], 'Gain', '-1', 'Position', box(150, 150, 30, 26));
add_block('simulink/Discontinuities/Relay', [blk '/TOP switch D15'], 'Position', box(250, 150, 60, 30), ...
    'OnSwitchValue', '-smP.climb.topSwitch_deg', ...
    'OffSwitchValue', '-smP.climb.topSwitch_deg - smP.climb.switchHysteresis_deg', ...
    'OnOutputValue', '1', 'OffOutputValue', '0');
% BOTTOM switch D14: closes going down past bottomSwitch_deg.
add_block('simulink/Discontinuities/Relay', [blk '/BOTTOM switch D14'], 'Position', box(250, 210, 60, 30), ...
    'OnSwitchValue', 'smP.climb.bottomSwitch_deg', ...
    'OffSwitchValue', 'smP.climb.bottomSwitch_deg - smP.climb.switchHysteresis_deg', ...
    'OnOutputValue', '1', 'OffOutputValue', '0');
L = @(a, b) add_line(blk, a, b, 'autorouting', 'smart');
L('shoulder_deg/1', 'encoders/1');
L('climb_deg/1', 'encoders/2');
L('encoders/1', 'encRight/1');
L('encoders/2', 'encClimb/1');
L('climb_deg/1', 'minus/1');
L('minus/1', 'TOP switch D15/1');
L('TOP switch D15/1', 'topPressed/1');
L('climb_deg/1', 'BOTTOM switch D14/1');
L('BOTTOM switch D14/1', 'bottomPressed/1');
mo = Simulink.Mask.create(blk);
mo.addParameter('Name', 'ep', 'Value', 'smP.smx.sensor', 'Type', 'edit', 'Prompt', 'Sensor numbers (from sm_params)');
desc = ['Encoders: 28 counts per motor turn x gear ratio, whole counts, 0 at power-on. ' ...
        'Climb switches: angle thresholds with hysteresis (the same as AlzonaPlant).'];
mo.Description = desc;
set_param(blk, 'Description', desc);
end

function add3D(sys, pos, P, geo)
% The Simscape Multibody part. Simulink signals in/out; inside: physical
% connections (frames) between bodies and joints.
add_block('built-in/Subsystem', sys, 'Position', pos, 'BackgroundColor', 'yellow');
set_param(sys, 'Description', ['Simscape Multibody: torso (fixed), head + neck on the bow joint, ' ...
    'climb gearbox shaft, right arm (shoulder -> D27 -> elbow D26 -> wrist D8 -> hand). ' ...
    'Masses: Inertia blocks (ESTIMATES). Shapes: Solid blocks without mass (only for the picture).']);
inN = {'shoulderTorque_Nm', 'climbTorque_Nm', 'servo_d26_deg', 'servo_d8_deg', 'servo_d27_deg', 'bow_deg'};
for k = 1:numel(inN)
    add_block('simulink/Sources/In1', [sys '/' inN{k}], 'Position', box(20, 40 + 80 * (k - 1), 30, 14));
end
outN = {'shoulder_deg', 'shoulder_rad_s', 'climb_deg', 'climb_rad_s', 'elbowJoint_deg', 'elbowTorque_Nm', ...
        'bowJoint_deg', 'neckTorque_Nm', 'palm_xyz_m', 'head_xyz_m'};
for k = 1:numel(outN)
    add_block('simulink/Sinks/Out1', [sys '/' outN{k}], 'Position', box(2700, 40 + 60 * (k - 1), 30, 14));
end
L = @(a, b) add_line(sys, a, b, 'autorouting', 'smart');

% --- servo angles -> joint angles (deg)
addFcn(sys, 'elbow joint angle', box(110, 190, 150, 30), 'smP.right.elbowBendSign*(u(1) - smP.smx.servo.straight_deg)');
addFcn(sys, 'wrist joint angle', box(110, 270, 150, 30), 'smP.sm.wristSign*(u(1) - smP.smx.servoInit_deg(2))');
addFcn(sys, 'D27 joint angle',   box(110, 350, 150, 30), 'smP.sm.d27Sign*(u(1) - smP.smx.servoInit_deg(3)) + smP.right.elbowPlane_deg');
L('servo_d26_deg/1', 'elbow joint angle/1');
L('servo_d8_deg/1', 'wrist joint angle/1');
L('servo_d27_deg/1', 'D27 joint angle/1');

% --- Simulink -> physical signal converters
cv = struct();
cv.shoulder = addS2PS(sys, 'torque -> PS (shoulder)', box(320, 30, 40, 30), 'N*m', false);
cv.climb    = addS2PS(sys, 'torque -> PS (climb)',    box(320, 110, 40, 30), 'N*m', false);
cv.elbow    = addS2PS(sys, 'angle -> PS (elbow)',     box(320, 190, 40, 30), 'deg', true);
cv.wrist    = addS2PS(sys, 'angle -> PS (wrist)',     box(320, 270, 40, 30), 'deg', true);
cv.d27      = addS2PS(sys, 'angle -> PS (D27)',       box(320, 350, 40, 30), 'deg', true);
cv.bow      = addS2PS(sys, 'angle -> PS (bow)',       box(320, 430, 40, 30), 'deg', true);
% The shoulder joint below is the REAL arm angle. The gearbox output (the
% motor block, the encoder, every outport) turns 1/armAngleScale times as
% far (plant_params, 1 Dec 2026: a rigid extra reduction, ESTIMATE 0.76):
% torque at the arm = torque at the gearbox output / armAngleScale, and the
% joint's angle and speed / armAngleScale = the gearbox output's.
addFcn(sys, 'shoulder torque at the arm', box(200, 30, 100, 30), 'u(1)/smP.right.armAngleScale');
addFcn(sys, 'shoulder: gearbox angle', box(2600, 40, 70, 30), 'u(1)/smP.right.armAngleScale');
addFcn(sys, 'shoulder: gearbox speed', box(2600, 100, 70, 30), 'u(1)/smP.right.armAngleScale');
add_line(sys, 'shoulder: gearbox angle/1', 'shoulder_deg/1', 'autorouting', 'smart');
add_line(sys, 'shoulder: gearbox speed/1', 'shoulder_rad_s/1', 'autorouting', 'smart');
L('shoulderTorque_Nm/1', 'shoulder torque at the arm/1');
L('shoulder torque at the arm/1', 'torque -> PS (shoulder)/1');
L('climbTorque_Nm/1', 'torque -> PS (climb)/1');
L('elbow joint angle/1', 'angle -> PS (elbow)/1');
L('wrist joint angle/1', 'angle -> PS (wrist)/1');
L('D27 joint angle/1', 'angle -> PS (D27)/1');
L('bow_deg/1', 'angle -> PS (bow)/1');

% --- world, gravity, solver
add_block('sm_lib/Frames and Transforms/World Frame', [sys '/World'], 'Position', box(450, 600, 40, 40));
add_block('sm_lib/Utilities/Mechanism Configuration', [sys '/Gravity (Mechanism Configuration)'], ...
    'Position', box(450, 700, 40, 40), 'GravityVector', '[0 0 -smP.gravity_mps2]');
add_block('nesl_utility/Solver Configuration', [sys '/Solver Configuration'], 'Position', box(450, 800, 40, 40), ...
    'UseLocalSolver', 'on', 'LocalSolverChoice', 'NE_BACKWARD_EULER_ADVANCER', ...
    'LocalSolverSampleTime', 'smP.sm.num.fixedStep_s');
set_param([sys '/Solver Configuration'], 'Description', ...
    'Local solver: implicit Backward Euler, fixed 0.1 ms steps (stable with stiff end stops; same step as AlzonaPlant).');
hW = ph([sys '/World'], 'R', 1);
connect(sys, hW, ph([sys '/Gravity (Mechanism Configuration)'], 'R', 1));
connect(sys, hW, ph([sys '/Solver Configuration'], 'R', 1));

% --- the bodies (each a subsystem with its shapes and masses)
frame = struct();            % body name -> frame port handle that IS that body's frame
frame.torso = hW;            % the torso is fixed: its frame is the world frame
titles = struct('torso', 'Torso (fixed)', 'head', 'Head + neck', 'climbShaft', 'Climb shaft', ...
    'shoulder', 'Upper arm (shoulder cover)', 'upper', 'Below D27 + elbow ball', ...
    'forearm', 'Forearm', 'hand', 'Hand');
pointPort = struct();
[bR, pts] = addBody(sys, titles.torso, 'torso', geo, box(560, 600, 120, 60));
connect(sys, hW, bR);
pointPort = mergeStruct(pointPort, pts);

% --- the joints, in order (parent before child)
col = 0;
for k = 1:numel(geo.joints)
    j = geo.joints(k);
    col = col + 1;
    x0 = 750 + 280 * (col - 1);
    Rj = sm_frame_from_z(j.axis);
    base = [sys '/' j.name ' joint place'];
    add_block('sm_lib/Frames and Transforms/Rigid Transform', base, 'Position', box(x0, 600, 40, 40), ...
        'TranslationMethod', 'Cartesian', 'TranslationCartesianOffset', j.pExpr, ...
        'RotationMethod', 'RotationMatrix', 'RotationMatrix', mat2str(Rj, 15));
    jb = [sys '/' j.name ' joint'];
    add_block('sm_lib/Joints/Revolute Joint', jb, 'Position', box(x0 + 70, 600, 50, 50));
    back = [sys '/' j.name ' joint back'];
    add_block('sm_lib/Frames and Transforms/Rigid Transform', back, 'Position', box(x0 + 150, 600, 40, 40), ...
        'RotationMethod', 'RotationMatrix', 'RotationMatrix', mat2str(Rj', 15));
    set_param(base, 'Description', sprintf('Moves to the %s joint and turns Z onto its axis [%s] (in the %s frame).', ...
        j.name, num2str(j.axis), j.parent));
    set_param(back, 'Description', 'Turns the frame back, so the child body''s frame is parallel to its parent''s at 0 deg.');
    % joint settings
    switch j.name
        case 'shoulder'
            set_param(jb, 'TorqueActuationMode', 'InputTorque', 'MotionActuationMode', 'ComputedMotion', ...
                'SensePosition', 'on', 'SenseVelocity', 'on', ...
                'PositionTargetSpecify', 'on', 'PositionTargetValue', 'smP.right.initialAngle_deg', 'PositionTargetPriority', 'High', ...
                'VelocityTargetSpecify', 'on', 'VelocityTargetValue', '0', 'VelocityTargetPriority', 'High');
            set_param(jb, 'Description', ['Right shoulder (pitch): the REAL arm angle, 0 = arm hanging down, + = forward/up. ' ...
                'Driven by the shoulder motor torque / armAngleScale; its angle / armAngleScale is the gearbox output (shoulder_deg).']);
        case 'climb'
            set_param(jb, 'TorqueActuationMode', 'InputTorque', 'MotionActuationMode', 'ComputedMotion', ...
                'SensePosition', 'on', 'SenseVelocity', 'on', ...
                'PositionTargetSpecify', 'on', 'PositionTargetValue', 'smP.climb.initialAngle_deg', 'PositionTargetPriority', 'High', ...
                'VelocityTargetSpecify', 'on', 'VelocityTargetValue', '0', 'VelocityTargetPriority', 'High', ...
                'LowerLimitSpecify', 'on', 'LowerLimitBound', 'smP.climb.topStop_deg', ...
                'LowerLimitStiffness', 'smP.sm.num.limitStiffness', 'LowerLimitDamping', 'smP.sm.num.limitDamping', ...
                'UpperLimitSpecify', 'on', 'UpperLimitBound', 'smP.climb.bottomStop_deg', ...
                'UpperLimitStiffness', 'smP.sm.num.limitStiffness', 'UpperLimitDamping', 'smP.sm.num.limitDamping');
            set_param(jb, 'Description', ['Climb gearbox output shaft: 0 = where BOTTOM closes, + = DOWN. ' ...
                'End stops (joint limits) at topStop_deg and bottomStop_deg. Driven by the climb motor torque.']);
        otherwise
            set_param(jb, 'TorqueActuationMode', 'ComputedTorque', 'MotionActuationMode', 'InputMotion', ...
                'SensePosition', 'on', 'SenseTorqueForce', 'on');
            set_param(jb, 'Description', sprintf(['%s joint: moved to the commanded angle (servo / linkage). ' ...
                'Simscape works out the torque needed (sensed).'], j.name));
    end
    connect(sys, frame.(j.parent), ph(base, 'L', 1));
    connect(sys, ph(base, 'R', 1), ph(jb, 'L', 1));
    connect(sys, ph(jb, 'R', 1), ph(back, 'L', 1));
    hChild = ph(back, 'R', 1);
    frame.(j.child) = hChild;
    % actuation input
    connect(sys, ph([sys '/' cvName(j.name)], 'R', 1), ph(jb, 'L', 2));
    % the child body
    [bR, pts] = addBody(sys, titles.(j.child), j.child, geo, box(x0 + 110, 720, 120, 60));
    connect(sys, hChild, bR);
    pointPort = mergeStruct(pointPort, pts);
    % sensing outputs (q first, then w or the actuator torque)
    pJ = get_param(jb, 'PortHandles');
    fprintf('  %s joint: %d left ports, %d right ports\n', j.name, numel(pJ.LConn), numel(pJ.RConn));
    switch j.name
        case 'shoulder'
            addPS2S(sys, 'shoulder q', box(x0 + 70, 480, 40, 24), 'deg', pJ.RConn(2), 'shoulder: gearbox angle');
            addPS2S(sys, 'shoulder w', box(x0 + 70, 520, 40, 24), 'rad/s', pJ.RConn(3), 'shoulder: gearbox speed');
        case 'climb'
            addPS2S(sys, 'climb q', box(x0 + 70, 480, 40, 24), 'deg', pJ.RConn(2), 'climb_deg');
            addPS2S(sys, 'climb w', box(x0 + 70, 520, 40, 24), 'rad/s', pJ.RConn(3), 'climb_rad_s');
        case 'elbow'
            addPS2S(sys, 'elbow q', box(x0 + 70, 480, 40, 24), 'deg', pJ.RConn(2), 'elbowJoint_deg');
            addPS2S(sys, 'elbow torque', box(x0 + 70, 520, 40, 24), 'N*m', pJ.RConn(3), 'elbowTorque_Nm');
        case 'bow'
            addPS2S(sys, 'bow q', box(x0 + 70, 480, 40, 24), 'deg', pJ.RConn(2), 'bowJoint_deg');
            addPS2S(sys, 'neck torque', box(x0 + 70, 520, 40, 24), 'N*m', pJ.RConn(3), 'neckTorque_Nm');
        otherwise
            % D27 and wrist: angle + torque sensed but not sent out (kept for later use)
            addTerm(sys, [j.name ' q (unused)'], box(x0 + 70, 480, 40, 24), pJ.RConn(2));
            addTerm(sys, [j.name ' torque (unused)'], box(x0 + 70, 520, 40, 24), pJ.RConn(3));
    end
end

% --- where the palm and the head are (Transform Sensors, world coordinates)
addPointSensor(sys, 'palm', pointPort.palm, hW, box(2400, 600, 50, 50), 'palm_xyz_m');
addPointSensor(sys, 'head', pointPort.head, hW, box(2400, 760, 50, 50), 'head_xyz_m');
end

function name = cvName(jointName)
switch jointName
    case 'shoulder', name = 'torque -> PS (shoulder)';
    case 'climb',    name = 'torque -> PS (climb)';
    case 'elbow',    name = 'angle -> PS (elbow)';
    case 'wrist',    name = 'angle -> PS (wrist)';
    case 'd27',      name = 'angle -> PS (D27)';
    case 'bow',      name = 'angle -> PS (bow)';
end
end

function [hR, pts] = addBody(sys, title, body, geo, pos)
% A subsystem holding one body's shapes (no mass) and masses (Inertia blocks).
% Port R = the body's frame. Extra ports = named points (for sensors).
blk = [sys '/' title];
add_block('built-in/Subsystem', blk, 'Position', pos, 'BackgroundColor', 'orange');
hRin = addConnPort(blk, 'R', 'Left', box(20, 40, 30, 20));
k = 0;
for s = geo.shapes(strcmp({geo.shapes.body}, body))
    k = k + 1;
    y0 = 20 + 90 * (k - 1);
    tb = [blk '/' s.name ' place'];
    add_block('sm_lib/Frames and Transforms/Rigid Transform', tb, 'Position', box(120, y0, 40, 40), ...
        'TranslationMethod', 'Cartesian', 'TranslationCartesianOffset', mat2str(s.pos_m, 6));
    if any(any(abs(s.R - eye(3)) > 1e-12))
        set_param(tb, 'RotationMethod', 'RotationMatrix', 'RotationMatrix', mat2str(s.R, 15));
    end
    sb = [blk '/' s.name];
    switch s.type
        case "box"
            add_block('sm_lib/Body Elements/Brick Solid', sb, 'BrickDimensions', mat2str(s.dims, 6));
        case "cyl"
            add_block('sm_lib/Body Elements/Cylindrical Solid', sb, 'CylinderRadius', num2str(s.dims(1), 6), ...
                'CylinderLength', num2str(s.dims(2), 6));
        case "sphere"
            add_block('sm_lib/Body Elements/Spherical Solid', sb, 'SphereRadius', num2str(s.dims(1), 6));
        case "ellipsoid"
            add_block('sm_lib/Body Elements/Ellipsoidal Solid', sb, 'EllipsoidRadii', mat2str(s.dims, 6));
    end
    set_param(sb, 'Position', box(220, y0, 50, 50), ...
        'InertiaType', 'Custom', 'Mass', '0', 'CenterOfMass', '[0 0 0]', ...
        'MomentsOfInertia', '[0 0 0]', 'ProductsOfInertia', '[0 0 0]', ...
        'GraphicDiffuseColor', mat2str(s.color, 4));
    connect(blk, hRin, ph(tb, 'L', 1));
    connect(blk, ph(tb, 'R', 1), ph(sb, 'any', 1));
end
for m = geo.masses(strcmp({geo.masses.body}, body))
    k = k + 1;
    y0 = 20 + 90 * (k - 1);
    ib = [blk '/' m.name];
    add_block('sm_lib/Body Elements/Inertia', ib, 'Position', box(220, y0, 50, 50), ...
        'InertiaType', 'Custom', 'Mass', m.massExpr, 'CenterOfMass', m.comExpr, ...
        'MomentsOfInertia', m.momentsExpr, 'ProductsOfInertia', '[0 0 0]', 'GraphicType', 'None');
    set_param(ib, 'Description', 'ESTIMATE - to be fitted from robot data (see sm_params.m).');
    connect(blk, hRin, ph(ib, 'any', 1));
end
pts = struct();
for p = geo.points(strcmp({geo.points.body}, body))
    k = k + 1;
    y0 = 20 + 90 * (k - 1);
    tb = [blk '/' p.name ' point'];
    add_block('sm_lib/Frames and Transforms/Rigid Transform', tb, 'Position', box(120, y0, 40, 40), ...
        'TranslationMethod', 'Cartesian', 'TranslationCartesianOffset', mat2str(p.pos_m, 6));
    connect(blk, hRin, ph(tb, 'L', 1));
    hp = addConnPort(blk, [p.name ' frame'], 'Right', box(320, y0 + 10, 30, 20));
    connect(blk, ph(tb, 'R', 1), hp);
    pts.(p.name) = [];   % filled below with the OUTSIDE port handle
end
% outside port handles of the subsystem: left = R, right = the points (in order)
pb = get_param(blk, 'PortHandles');
hR = pb.LConn(1);
names = fieldnames(pts);
for i = 1:numel(names)
    pts.(names{i}) = pb.RConn(i);
end
end

function h = addConnPort(blk, name, side, pos)
% A physical connection port of a subsystem; returns the INSIDE port handle.
pb = [blk '/' name];
try
    add_block('nesl_utility/Connection Port', pb, 'Position', pos, 'Side', side);
catch
    add_block('built-in/PMIOPort', pb, 'Position', pos, 'Side', side);
end
h = ph(pb, 'any', 1);
end

function addPointSensor(sys, name, hPoint, hW, pos, outName)
sb = [sys '/' name ' position sensor'];
add_block('sm_lib/Frames and Transforms/Transform Sensor', sb, 'Position', pos, ...
    'SenseX', 'on', 'SenseY', 'on', 'SenseZ', 'on');
set_param(sb, 'Description', ['Where the ' name ' is, in world coordinates (m): X forward, Y left, Z up.']);
connect(sys, hW, ph(sb, 'L', 1));
connect(sys, hPoint, ph(sb, 'R', 1));
pS = get_param(sb, 'PortHandles');
fprintf('  %s sensor: %d left ports, %d right ports\n', name, numel(pS.LConn), numel(pS.RConn));
mx = [sys '/' name ' xyz'];
add_block('simulink/Signal Routing/Mux', mx, 'Inputs', '3', 'Position', box(pos(1) + 200, pos(2), 8, 60));
ax = 'xyz';
for i = 1:3
    cb = [sys '/' name ' ' ax(i)];
    add_block('nesl_utility/PS-Simulink Converter', cb, 'Position', box(pos(1) + 100, pos(2) + 22 * (i - 1), 30, 18), 'Unit', 'm');
    connect(sys, pS.RConn(1 + i), ph(cb, 'L', 1));
    add_line(sys, [name ' ' ax(i) '/1'], [name ' xyz/' num2str(i)], 'autorouting', 'smart');
end
add_line(sys, [name ' xyz/1'], [outName '/1'], 'autorouting', 'smart');
end

function h = addS2PS(sys, name, pos, unit, filtered)
b = [sys '/' name];
add_block('nesl_utility/Simulink-PS Converter', b, 'Position', pos, 'Unit', unit);
if filtered
    % Servo/linkage joints need a smooth angle with speed and acceleration:
    % a 2nd-order filter of 1 ms gives them (the servo model is already smooth).
    set_param(b, 'FilteringAndDerivatives', 'filter', 'SimscapeFilterOrder', '2', ...
        'InputFilterTimeConstant', 'smP.sm.num.motionFilter_s');
end
h = ph(b, 'R', 1);
end

function addPS2S(sys, name, pos, unit, hFrom, outName)
b = [sys '/' name];
add_block('nesl_utility/PS-Simulink Converter', b, 'Position', pos, 'Unit', unit);
connect(sys, hFrom, ph(b, 'L', 1));
add_line(sys, [name '/1'], [outName '/1'], 'autorouting', 'smart');
end

function addTerm(sys, name, pos, hFrom)
b = [sys '/' name];
add_block('nesl_utility/PS-Simulink Converter', b, 'Position', pos);
connect(sys, hFrom, ph(b, 'L', 1));
add_block('simulink/Sinks/Terminator', [b ' end'], 'Position', box(pos(1) + 60, pos(2), 20, 20));
add_line(sys, [name '/1'], [name ' end/1']);
end

function addFcn(sys, name, pos, expr)
add_block('simulink/User-Defined Functions/Fcn', [sys '/' name], 'Position', pos, 'Expr', expr);
end

function addMaskedMF(blk, pos, code, params, values, desc)
% A subsystem around one MATLAB Function block; the mask gives it its numbers.
add_block('built-in/Subsystem', blk, 'Position', pos, 'BackgroundColor', 'lightBlue');
% inputs/outputs of the function become the subsystem's ports
inner = [blk '/f'];
addMF(inner, box(150, 20, 180, 100), code, params);
pi_ = get_param(inner, 'PortHandles');
for k = 1:numel(pi_.Inport)
    add_block('simulink/Sources/In1', [blk '/in' num2str(k)], 'Position', box(30, 20 + 40 * (k - 1), 30, 14));
    add_line(blk, ['in' num2str(k) '/1'], ['f/' num2str(k)]);
end
for k = 1:numel(pi_.Outport)
    add_block('simulink/Sinks/Out1', [blk '/out' num2str(k)], 'Position', box(400, 20 + 40 * (k - 1), 30, 14));
    add_line(blk, ['f/' num2str(k)], ['out' num2str(k) '/1']);
end
mo = Simulink.Mask.create(blk);
for k = 1:numel(params)
    mo.addParameter('Name', params{k}, 'Value', values{k}, 'Type', 'edit', 'Prompt', 'Numbers (from sm_params)');
end
mo.Description = desc;
set_param(blk, 'Description', desc);
end

function addMF(path, pos, code, params)
% A MATLAB Function block with this code; the listed inputs become
% "parameters" (they come from the mask, not from wires).
add_block('simulink/User-Defined Functions/MATLAB Function', path, 'Position', pos);
rt = sfroot;
ch = rt.find('-isa', 'Stateflow.EMChart', 'Path', path);
ch.Script = code;
for k = 1:numel(params)
    d = ch.find('-isa', 'Stateflow.Data', 'Name', params{k});
    d.Scope = 'Parameter';
end
end

function connect(sys, h1, h2)
add_line(sys, h1, h2, 'autorouting', 'on');
end

function h = ph(blk, side, idx)
% Physical (frame) port handle: side 'L', 'R' or 'any'.
p = get_param(blk, 'PortHandles');
switch side
    case 'L', h = p.LConn(idx);
    case 'R', h = p.RConn(idx);
    otherwise
        all_ = [p.LConn, p.RConn];
        h = all_(idx);
end
end

function s = mergeStruct(s, t)
f = fieldnames(t);
for i = 1:numel(f), s.(f{i}) = t.(f{i}); end
end

function note(sys, pos, txt)
try
    a = Simulink.Annotation([sys '/note']);
    a.Text = txt;
    a.Position = pos;
catch err
    fprintf('  (note not added: %s)\n', err.message);
end
end

function p = box(x, y, w, h)
p = [x, y, x + w, y + h];
end

% =====================================================================
%  MATLAB Function code (the SAME equations as plant/AlzonaPlant.m)
% =====================================================================
function c = motorCode()
c = strjoin({
'function [di_dt, T] = motor_gearbox_friction(duty, w, i, Vbus, mp)'
'% One REV HD Hex motor + UltraPlanetary gearbox + friction at its output.'
'% The SAME equations as plant/AlzonaPlant.m (advanceJoint + gearTorque),'
'% except that the stick-slip friction is made smooth for Simulink''s solver.'
'%   duty  -100..100 %: what the BTS7960 driver gets'
'%   w     gearbox output speed, rad/s (from the 3D model)'
'%   i     motor current, A (the Integrator next to this block holds it)'
'%   Vbus  battery voltage at the driver, V'
'%   di_dt how fast the current changes, A/s;  T = torque on the joint, N*m'
'V  = mp.enabled * mp.wiring * duty / 100 * Vbus;   % average voltage of the 200 Hz PWM'
'wm = mp.N * w;                                      % motor shaft speed, rad/s'
'di_dt = (V - mp.Ke * wm - mp.R * i) / mp.L;         % L di/dt = V - R i - back-EMF'
'if mp.enabled == 0'
'    di_dt = -i / 1e-4;                              % driver off: the current dies out'
'end'
'Tm = mp.Kt * i - mp.bm * wm;                        % torque on the motor shaft'
'% Gearbox: torque x N x efficiency when the motor drives the load, / efficiency'
'% when the load drives the motor. A smooth switch (tanh) picks between them.'
's  = 0.5 * (1 + tanh(Tm * w / mp.blendW + 2));      % ~1 when the motor drives or at rest'
'Tg = mp.N * Tm * (s * mp.eta + (1 - s) / mp.eta);'
'% Friction at the output: break-away (stiction) -> sliding (Coulomb) + viscous,'
'% rising smoothly from 0 within the tiny speed band wStick.'
'Tf = (mp.Tc + (mp.Ts - mp.Tc) * exp(-(w / mp.wStribeck)^2)) * tanh(w / mp.wStick) + mp.b * w;'
'T  = Tg - Tf;'
}, newline);
end

function c = batteryCode()
c = strjoin({
'function Vbus = battery(dutyRight, dutyClimb, wRight, wClimb, bp)'
'% Battery voltage at the two drivers (the same as AlzonaPlant.step):'
'% each driver takes |d| * (Vbus - s*e) / R from the battery (e = back-EMF),'
'% and the battery drops Rint x (their sum). Solved for Vbus.'
'[aR, bR] = share(dutyRight / 100, bp.wr, bp.Ke * bp.Nr * wRight, bp.Rr);'
'[aC, bC] = share(dutyClimb / 100, bp.wc, bp.Ke * bp.Nc * wClimb, bp.Rc);'
'Vbus = (bp.Vbatt + bp.Rint * (bR + bC)) / (1 + bp.Rint * (aR + aC));'
'end'
''
'function [a, b] = share(d, wiring, e, R)'
'% One driver''s battery current = a*Vbus - b.'
'if d == 0'
'    a = 0;  b = 0;'
'else'
'    s = sign(wiring * d);'
'    a = abs(d) / R;'
'    b = abs(d) * s * e / R;'
'end'
'end'
}, newline);
end

function c = servoCode()
c = strjoin({
'function [rate, cmd] = servo_model(us, cmdPrev, angle, shoulderDeg, loadOn, k, sp)'
'% One servo (the same model as AlzonaPlant.stepServos):'
'% it follows the commanded angle like a first-order lag (time constant tau)'
'% with a speed limit. k = 1 D26, 2 D8, 3 D27 picks its pulse scale'
'% (sp.minUs(k) .. sp.maxUs(k) = sp.range_deg(k), 0 deg at sp.centerUs(k)).'
'% A pulse outside that range, or no pulse (NaN), is ignored: the servo'
'% keeps its last valid command. A frozen servo (sp.frozen(k) = 1) ignores'
'% every pulse and stays where it is.'
'%   rate = how fast the real angle changes, deg/s (integrated next to this block)'
'if sp.frozen(k) > 0'
'    cmd = cmdPrev;'
'    rate = 0;'
'    return'
'end'
'if isfinite(us) && us >= sp.minUs(k) && us <= sp.maxUs(k)'
'    cmd = (us - sp.centerUs(k)) * sp.range_deg(k) / (sp.maxUs(k) - sp.minUs(k));'
'else'
'    cmd = cmdPrev;'
'end'
'gap = cmd - angle;'
'maxRate = sp.rate_dps;'
'if loadOn > 0 && sp.elbowLoad > 0 && gap ~= 0'
'    % The forearm''s weight, felt by the elbow servo D26 (AlzonaPlant.elbowGravityTorque)'
'    b  = sp.bendSign * (angle - sp.straight_deg) * pi / 180;   % elbow bend, rad'
'    th = sp.armScale * shoulderDeg * pi / 180;                 % the REAL arm angle, rad (shoulderDeg = gearbox output)'
'    Tg = -sp.foreMass_kg * sp.g * sp.foreCom_m * (sin(b) * cos(th) + cos(b) * cos(sp.elbowPlane_deg * pi / 180) * sin(th));'
'    against = max(0, -sign(gap) * sp.bendSign * Tg);           % only a load that resists the motion slows it'
'    maxRate = sp.rate_dps * max(0, 1 - against / sp.stall_Nm); % straight speed-torque line'
'end'
'rate = min(max(gap / sp.tau_s, -maxRate), maxRate);'
}, newline);
end

function c = encoderCode()
c = strjoin({
'function [encRight, encClimb] = encoders(shoulderDeg, climbDeg, ep)'
'% Quadrature counts, whole counts only, 0 at power-on (AlzonaPlant.encoderCount):'
'% 28 counts per MOTOR turn = 28 x gear ratio counts per output turn.'
'encRight = floor(ep.encR * (shoulderDeg - ep.theta0R_deg) / 360 * ep.Nr * ep.cpr + ep.phase);'
'encClimb = floor(ep.encC * (climbDeg - ep.theta0C_deg) / 360 * ep.Nc * ep.cpr + ep.phase);'
}, newline);
end
