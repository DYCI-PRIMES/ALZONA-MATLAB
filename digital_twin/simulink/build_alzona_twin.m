function mdlFile = build_alzona_twin()
%BUILD_ALZONA_TWIN  Build simulink/alzona_twin.slx: ALZONA's WHOLE digital twin as ONE Simulink model.
%   mdlFile = build_alzona_twin()      (re)creates simulink/alzona_twin.slx from scratch
%
%   Run it with:
%     matlab -batch "addpath('<digital_twin>/simulink'); build_alzona_twin"
%   (run_alzona_twin.m in the digital_twin folder calls it for you when needed.)
%
%   WHAT THE MODEL IS: a closed loop, like the real robot
%
%      +--------------------------------------------------------------+
%      |  CONTROLLER  (the Arduino program, firmware 2282fbf3)        |
%      |  Stateflow chart "FirmwareController", one loop() pass       |
%      |  every 1 ms                                                  |
%      +--------------------------------------------------------------+
%          ^ encoder counts, TOP/BOTTOM switches     | motor duties, servo pulses
%          |                                         v
%      +--------------------------------------------------------------+
%      |  PLANT  (the robot's body: Simscape Multibody 3D model)      |
%      |  motors, gearboxes, arm, elbow/wrist servos, climb + head    |
%      |  bow, encoders (whole counts) and limit switches             |
%      +--------------------------------------------------------------+
%
%   WHERE THE TWO HALVES COME FROM (both are COPIED in at build time)
%     Controller  stateflow/alzona_controller.slx (build_alzona_controller.m).
%                 Its chart is copied into the atomic subsystem
%                 "Controller ..." whose sample time is 1 ms.
%                 WHY A COPY AND NOT A MODEL REFERENCE: alzona_controller.slx
%                 counts time in loop PASSES (its fixed step is 1 = one pass,
%                 its inports have sample time 1, and millis() is an input).
%                 A referenced model keeps its own sample times, so inside a
%                 model that counts in SECONDS it would run once per second,
%                 not once per millisecond. Changing it would break the
%                 Stateflow lane's pass-by-pass equivalence tests. The chart
%                 itself has no sample time of its own (it inherits it), so a
%                 copy inside a 1 ms subsystem runs exactly once per ms.
%                 The copy is checked: compare_alzona_twin.m and
%                 tests/JoinedModelTest.m feed the inputs the copy saw to the
%                 ORIGINAL alzona_controller.slx and require every output,
%                 event and internal value to be identical in every pass.
%                 Its constants (fw_params("2282fbf3"), the motor/servo tables,
%                 the enumerations) are copied from alzona_controller.slx's
%                 model workspace into alzona_twin_controller_constants.mat.
%     Plant       simscape/alzona_arm_sm.slx (build_alzona_sm.m), copied block
%                 for block into the subsystem "Plant ..." (as
%                 simscape/make_alzona_sm_visuals.m does). Its numbers are NOT
%                 copied: the model workspace runs smP = sm_params() every time
%                 the model loads, and sm_params reads plant_params, so the
%                 FITTED arm and bow numbers (sim/fit_arm.m, sim/fit_climb.m,
%                 results/fit_summary.csv) are always the current ones.
%                 Encoders (whole counts, AlzonaPlant.encoderCount) and the
%                 TOP/BOTTOM switches (angle thresholds with hysteresis) are
%                 inside the plant's "Sensors" block, as in AlzonaPlant.
%
%   THE LOOP PERIOD: 1 ms
%     The firmware's loop() has no delay(): a real pass takes well under
%     1 ms, and everything inside it that changes the motors is timed with
%     millis() (motor law every 10 ms, servo sweep, time-outs). So what the
%     robot does depends on ONE pass per millis() value. The robot's own
%     telemetry shows this: replaying the 14 bows of 27 Nov with a pass at
%     every millisecond (sim/replay_telemetry.m, results/telemetry_replay_*.csv)
%     gives the robot's lines identically, apart from the AVR millis() skips
%     (its timer ticks every 1.024 ms, so one millis() value in ~43 is never
%     seen). sim/run_twin.m uses the same 1 ms pass, so the two twins can be
%     compared pass by pass. (Not modelled: the millis() skips; several real
%     passes inside one millisecond, which only re-read the same encoders.)
%
%   TIMING INSIDE ONE MILLISECOND (the same as sim/run_twin.m)
%     At t = k ms the controller reads the plant AS IT IS at t (encoders,
%     switches) and computes its outputs; the plant then runs 1 ms (10 fixed
%     steps of 0.1 ms, ode1 + Simscape's local Backward-Euler solver) with
%     those outputs held. Typed commands (the website's buttons) come from
%     the model workspace variable twinCmd = [millis code; ...]
%     (stateflow/sf_command_code.m: 1 = "mano", 2 = "climb", 3 = "d", ...).
%
%   OUTPUTS (root outports, all logged every 1 ms, Dataset format)
%     the plant: shoulder_deg, climb_deg, encRight, encClimb, topPressed,
%       bottomPressed, servo_d26_deg, servo_d8_deg, servo_d27_deg, bow_deg,
%       shoulderSpeed_dps, climbSpeed_dps, currentRight_A, currentClimb_A,
%       vbus_V, elbowTorque_Nm, neckTorque_Nm, palm_xyz_m, head_xyz_m,
%       elbowJoint_deg
%     the controller: ctlInputs (the 7 values it read: t_ms encLeft encRight
%       encClimb topPressed bottomPressed cmd), dutyRight, dutyClimb, usD26,
%       usD8, usD27 (-1 = no pulses), sidePhase, manoClimb, armPhase,
%       eventCodes / eventV1 / eventV2 (16 slots: the lines it printed,
%       stateflow/sf_event_codes.m), internals (stateflow/sf_io_layout.m)
%   simulink/sim_alzona_twin.m runs it and turns these into easy names.

here = fileparts(mfilename('fullpath'));            % ...\digital_twin\simulink
root = fileparts(here);                             % ...\digital_twin
twin_paths(root);
restore = twin_cache_folder(here); %#ok<NASGU> Simulink's build files go to simulink/cache

P = sm_params();                                    % only for the solver step here
Ts = 0.001;                                         % the controller loop period, s (see above)

%% 0) The two source models (built by their own scripts if missing)
ctlMdl = 'alzona_controller';
ctlFile = fullfile(root, 'stateflow', [ctlMdl '.slx']);
plantMdl = 'alzona_arm_sm';
plantFile = fullfile(root, 'simscape', [plantMdl '.slx']);
if ~isfile(ctlFile), build_alzona_controller(struct('pictures', false)); end
if ~isfile(plantFile), build_alzona_sm(); close_system(plantMdl, 0); end
load_system(ctlFile);
load_system(plantFile);

%% 1) A new, empty model
mdl = 'alzona_twin';
mdlFile = fullfile(here, [mdl '.slx']);
if bdIsLoaded(mdl), close_system(mdl, 0); end
if isfile(mdlFile), delete(mdlFile); end
new_system(mdl);
load_system(mdl);
% Fixed steps of 0.1 ms (the Simscape plant's step), single-tasking: the 1 ms
% controller simply runs on every 10th step.
set_param(mdl, 'SolverType', 'Fixed-step', 'SolverName', 'ode1', ...
    'FixedStep', num2str(P.sm.num.fixedStep_s), 'StopTime', '40', ...
    'EnableMultiTasking', 'off', 'AutoInsertRateTranBlk', 'on', ...
    'SaveOutput', 'on', 'SaveFormat', 'Dataset', 'Decimation', '1', ...
    'SaveState', 'off', 'SignalLogging', 'off', 'SaveTime', 'on', ...
    'ReturnWorkspaceOutputs', 'on');
set_param(mdl, 'Description', ['ALZONA digital twin, joined: the Stateflow firmware controller ' ...
    '(stateflow/alzona_controller.slx, 1 ms loop) + the Simscape Multibody plant ' ...
    '(simscape/alzona_arm_sm.slx, fitted numbers) in one closed loop. Built by simulink/build_alzona_twin.m.']);
save_system(mdl, mdlFile);                          % now it has a file name (used by its workspace code)

%% 2) The numbers: model workspace
% The firmware's constants, copied from the controller model's workspace.
cws = get_param(ctlMdl, 'ModelWorkspace');
w = cws.whos;
K = struct();
for i = 1:numel(w)
    K.(w(i).name) = cws.getVariable(w(i).name);
end
constFile = fullfile(here, 'alzona_twin_controller_constants.mat');
save(constFile, '-struct', 'K');
mws = get_param(mdl, 'ModelWorkspace');
mws.DataSource = 'MATLAB Code';
mws.MATLABCode = strjoin({
    '% All numbers of the joined twin. Change them in their own files, not here.'
    'twDir__ = fileparts(get_param(''alzona_twin'', ''FileName''));'
    'if isempty(twDir__), twDir__ = fileparts(which(''build_alzona_twin'')); end'
    'rt__ = fileparts(twDir__);'
    'addpath(fullfile(rt__, ''fw''), fullfile(rt__, ''plant''), fullfile(rt__, ''simscape''), fullfile(rt__, ''stateflow''), twDir__);'
    '% the PLANT: sm_params reads plant_params (the FITTED numbers)'
    'smP = sm_params();'
    '% the CONTROLLER: the firmware 2282fbf3 constants, copied from stateflow/alzona_controller.slx'
    'load(fullfile(twDir__, ''alzona_twin_controller_constants.mat''));'
    'FIX_CLIMB_OVERFLOW = false;      % false = the robot as it is (line 827 wraps); true = the proposed fix'
    '% the TEST: what is typed, and the climb encoder'
    'twinCmd = [1000 1];              % typed lines: [millis code; ...], sf_command_code (1 = "mano" at 1 s)'
    'twinClimbEncDeadFrom_ms = Inf;   % the climb encoder sends no counts from this millis() on (Inf = never; 0 = like 27 Nov)'
    'twinTs = 0.001;                  % the controller loop period, s. DO NOT CHANGE: millis() = round(t*1000) and the plant inports sample at 0.001 s'
    }, newline);
mws.reload;

%% 3) The controller: an atomic subsystem that runs every 1 ms
ctl = [mdl '/Controller - firmware 2282fbf3 (Stateflow, 1 ms loop)'];
add_block('built-in/Subsystem', ctl, 'Position', [420 60 700 420], 'BackgroundColor', 'cyan', ...
    'TreatAsAtomicUnit', 'on', 'SystemSampleTime', 'twinTs');
% inputs from the plant
ctlIn = {'encRight', 'encClimb', 'topPressed', 'bottomPressed'};
for k = 1:numel(ctlIn)
    add_block('simulink/Sources/In1', [ctl '/' ctlIn{k}], 'Position', box(30, 60 + 50 * k, 30, 14));
end
add_block('simulink/Sources/Digital Clock', [ctl '/clock'], 'SampleTime', 'twinTs', 'Position', box(30, 40, 40, 24));
% the Arduino's pins and serial port, as the chart reads them
ard = [ctl '/Arduino inputs (millis, encoders, switches, typed line)'];
addMF(ard, box(170, 40, 210, 260), arduinoInputsCode(), {'twinCmd', 'twinClimbEncDeadFrom_ms'});
% the chart, copied from the Stateflow model
add_block([ctlMdl '/FirmwareController'], [ctl '/FirmwareController'], 'Position', box(500, 30, 260, 420));
% servo pins: the chart says -1 for "no pulses", the plant wants NaN
pins = [ctl '/Servo pins (-1 = no pulses -> NaN)'];
addMF(pins, box(860, 120, 200, 110), servoPinsCode(), {});
add_block('simulink/Signal Routing/Mux', [ctl '/ctlInputs mux'], 'Inputs', '7', 'Position', box(500, 500, 6, 160));
outs = {'dutyRight', 'dutyClimb', 'usD26', 'usD8', 'usD27', 'sidePhase', 'manoClimb', 'armPhase', ...
        'eventCodes', 'eventV1', 'eventV2', 'internals', 'servoUs_d26', 'servoUs_d8', 'servoUs_d27', 'ctlInputs'};
for k = 1:numel(outs)
    add_block('simulink/Sinks/Out1', [ctl '/' outs{k}], 'Position', box(1150, 20 + 40 * k, 30, 14));
end
Lc = @(a, b) add_line(ctl, a, b, 'autorouting', 'smart');
A = 'Arduino inputs (millis, encoders, switches, typed line)';
Lc('clock/1', [A '/1']);
for k = 1:numel(ctlIn)
    Lc([ctlIn{k} '/1'], sprintf('%s/%d', A, k + 1));
end
for k = 1:7
    Lc(sprintf('%s/%d', A, k), sprintf('FirmwareController/%d', k));
    Lc(sprintf('%s/%d', A, k), sprintf('ctlInputs mux/%d', k));
end
for k = 1:12
    Lc(sprintf('FirmwareController/%d', k), [outs{k} '/1']);
end
S = 'Servo pins (-1 = no pulses -> NaN)';
for k = 1:3
    Lc(sprintf('FirmwareController/%d', 2 + k), sprintf('%s/%d', S, k));
    Lc(sprintf('%s/%d', S, k), [outs{12 + k} '/1']);
end
Lc('ctlInputs mux/1', 'ctlInputs/1');
set_param(ctl, 'Description', ['One loop() pass of the firmware 2282fbf3 every 1 ms: the Stateflow chart ' ...
    'copied from stateflow/alzona_controller.slx (see build_alzona_twin.m: why a copy).']);

%% 4) The plant: a copy of the Simscape Multibody model
plant = [mdl '/Plant - ALZONA 3D (Simscape Multibody, fitted)'];
add_block('built-in/Subsystem', plant, 'Position', [900 60 1180 760], 'BackgroundColor', 'yellow');
Simulink.BlockDiagram.copyContentsToSubsystem(plantMdl, plant);
try   % only exists once the model holds Multibody blocks; no 3D window in batch mode
    set_param(mdl, 'SimMechanicsOpenEditorOnUpdate', 'off');
catch
end
set_param(plant, 'Description', ['A copy of simscape/alzona_arm_sm.slx (build_alzona_sm.m). ' ...
    'Numbers: smP = sm_params() (fitted values from plant/plant_params.m).']);
mws.reload;

%% 5) Wires: the closed loop
L = @(a, b) add_line(mdl, a, b, 'autorouting', 'smart');
C = 'Controller - firmware 2282fbf3 (Stateflow, 1 ms loop)';
Pn = 'Plant - ALZONA 3D (Simscape Multibody, fitted)';
pIn = portNumbers(plant, 'Inport');
pOut = portNumbers(plant, 'Outport');
% controller -> plant
L([C '/' num2str(outPort(outs, 'dutyRight'))], [Pn '/' num2str(pIn.dutyRight)]);
L([C '/' num2str(outPort(outs, 'dutyClimb'))], [Pn '/' num2str(pIn.dutyClimb)]);
L([C '/' num2str(outPort(outs, 'servoUs_d26'))], [Pn '/' num2str(pIn.servoUs_d26)]);
L([C '/' num2str(outPort(outs, 'servoUs_d8'))], [Pn '/' num2str(pIn.servoUs_d8)]);
L([C '/' num2str(outPort(outs, 'servoUs_d27'))], [Pn '/' num2str(pIn.servoUs_d27)]);
% plant -> controller (the sensors the Arduino reads)
for k = 1:numel(ctlIn)
    L([Pn '/' num2str(pOut.(ctlIn{k}))], sprintf('%s/%d', C, k));
end

%% 6) Logging: every plant output (sampled every 1 ms) and the controller's outputs
pNames = fieldnames(pOut);
[~, ord] = sort(cellfun(@(f) pOut.(f), pNames));
pNames = pNames(ord);
for k = 1:numel(pNames)
    nm = pNames{k};
    y = 20 + 32 * (k - 1);
    add_block('simulink/Discrete/Zero-Order Hold', [mdl '/1 ms ' nm], 'SampleTime', 'twinTs', ...
        'ShowName', 'off', 'Position', box(1300, y, 30, 22));   % name hidden: it was drawn over the wires
    add_block('simulink/Sinks/Out1', [mdl '/' nm], 'Position', box(1400, y + 4, 30, 14));
    L([Pn '/' num2str(pOut.(nm))], ['1 ms ' nm '/1']);
    L(['1 ms ' nm '/1'], [nm '/1']);
end
logC = [outs(1:12), {'ctlInputs'}];
for k = 1:numel(logC)
    add_block('simulink/Sinks/Out1', [mdl '/' logC{k}], 'Position', box(760, 480 + 32 * k, 30, 14));
    L([C '/' num2str(outPort(outs, logC{k}))], [logC{k} '/1']);
end

%% 7) A note on the canvas, save, and a smoke test
note = Simulink.Annotation([mdl '/note']);
note.Text = sprintf(['ALZONA DIGITAL TWIN - ONE CLOSED LOOP (built by simulink/build_alzona_twin.m)\n' ...
    'Cyan: the firmware 2282fbf3 as a Stateflow chart, one loop() pass every 1 ms.\n' ...
    'Yellow: the robot''s body in Simscape Multibody (fitted numbers, sm_params -> plant_params).\n' ...
    'Typed commands: model workspace twinCmd = [millis code]. Run it with run_alzona_twin.m.']);
note.Position = [420 -60 1000 0];
try   % no Mechanics Explorer window (batch mode has no Java); the plant copy can switch it on
    set_param(mdl, 'SimMechanicsOpenEditorOnUpdate', 'off');
catch
end
try %#ok<TRYNC> unused firmware constants (e.g. CMD_NONE) are fine
    set_param(mdl, 'SFUnusedDataAndEventsDiag', 'none');
end
save_system(mdl, mdlFile);

in = Simulink.SimulationInput(mdl);
in = in.setModelParameter('StopTime', '0.05');
so = sim(in);
if ~isempty(so.ErrorMessage)
    error('build_alzona_twin:smoke', 'The smoke test failed: %s', so.ErrorMessage);
end
Y = twin_dataset(so.yout);
assert(Y.eventCodes(1, 1) == 1, 'build_alzona_twin: the first pass must print the SETUP event.');
fprintf('build_alzona_twin: %s built, smoke test passed (50 ms).\n', mdlFile);
end


% =====================================================================
function c = arduinoInputsCode()
c = strjoin({
'function [t_ms, encLeft, encRight, encClimb, topPressed, bottomPressed, cmd] = arduino_inputs(t_s, encR, encC, top, bottom, twinCmd, twinClimbEncDeadFrom_ms)'
'% What the firmware reads in this loop() pass (the same as sim/run_twin.m):'
'%   t_ms      millis(): one pass every millisecond'
'%   encLeft   0 (the left arm is not in the twin)'
'%   encRight, encClimb   the raw encoder totals (whole counts) the plant makes;'
'%             a DEAD climb encoder (27 Nov) keeps the count it had at'
'%             millis() = twinClimbEncDeadFrom_ms (model workspace; Inf = never)'
'%   topPressed, bottomPressed   the limit switches, 1 = pressed'
'%   cmd       the line typed in this pass (sf_command_code), 0 = nothing;'
'%             twinCmd = [millis code; ...] (model workspace)'
'persistent frozen'
'if isempty(frozen), frozen = 0; end'
't_ms = round(t_s * 1000);'
'encLeft = 0;'
'encRight = double(encR);'
'if t_ms == twinClimbEncDeadFrom_ms, frozen = double(encC); end'
'if t_ms >= twinClimbEncDeadFrom_ms'
'    encClimb = frozen;'
'else'
'    encClimb = double(encC);'
'end'
'topPressed = double(top > 0.5);'
'bottomPressed = double(bottom > 0.5);'
'cmd = 0;'
'for i = 1:size(twinCmd, 1)'
'    if twinCmd(i, 1) == t_ms, cmd = twinCmd(i, 2); end'
'end'
}, newline);
end

function c = servoPinsCode()
c = strjoin({
'function [us26, us8, us27] = servo_pins(u26, u8, u27)'
'% The chart gives -1 when a servo pin sends no pulses (detached);'
'% the plant (like AlzonaPlant) wants NaN for that.'
'us26 = u26;  us8 = u8;  us27 = u27;'
'if u26 < 0, us26 = NaN; end'
'if u8 < 0, us8 = NaN; end'
'if u27 < 0, us27 = NaN; end'
}, newline);
end

function addMF(blk, pos, code, params)
% A MATLAB Function block with this code; "params" are inputs of the code
% that become Parameter data = the model workspace variables of that name.
add_block('simulink/User-Defined Functions/MATLAB Function', blk, 'Position', pos);
rt = sfroot;
ch = rt.find('-isa', 'Stateflow.EMChart', 'Path', blk);
ch.Script = code;
for k = 1:numel(params)
    d = ch.find('-isa', 'Stateflow.Data', 'Name', params{k});
    d.Scope = 'Parameter';
end
end

function p = portNumbers(sys, type)
% name -> port number of the Inport / Outport blocks directly inside sys
b = find_system(sys, 'SearchDepth', 1, 'BlockType', type);
p = struct();
for k = 1:numel(b)
    p.(get_param(b{k}, 'Name')) = str2double(get_param(b{k}, 'Port'));
end
end

function k = outPort(outs, name)
k = find(strcmp(outs, name));
end

function b = box(x, y, w, h)
b = [x, y, x + w, y + h];
end
