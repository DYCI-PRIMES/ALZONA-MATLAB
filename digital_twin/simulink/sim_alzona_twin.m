function out = sim_alzona_twin(opts)
%SIM_ALZONA_TWIN  Run the joined Simulink twin (simulink/alzona_twin.slx) once.
%   out = sim_alzona_twin()        a full "mano": typed at t = 1 s, 50 s long
%   out = sim_alzona_twin(opts)    opts is a struct; any field you leave out keeps its default
%
%   OPTIONS (the same names as sim/run_twin.m where they mean the same)
%     duration_s        50            how long to simulate, seconds
%     commands          {1.0, "mano"} N x 2 cell {time_s, "line"; ...}: what is typed
%                                     (only the lines the Stateflow chart knows,
%                                     stateflow/sf_command_code.m: mano, climb, d, ...)
%     encoderDead       false         true = the climb encoder sends no counts from
%                                     power-on (every bow of 27 Nov); a number = dead
%                                     from that time (s) on
%     climbConnected    true          false = the climb is NOT CONNECTED, as the
%                                     team left it on purpose for the 30 Nov video
%                                     and the 1 Dec 2026 manos: its motor gets no
%                                     current (the model workspace's smP is
%                                     replaced by sm_params(pp) with plant_params
%                                     climb.connected = false: smx.climb.enabled 0,
%                                     no battery current) and the Arduino reads
%                                     no climb counts (held at 0 from power-on,
%                                     like encoderDead = true). The head stays still.
%     fixClimbOverflow  false         true = the proposed line-827 fix
%     label             "mano"        a name for this run
%
%   OUT
%     out.Y        every logged outport, one row per 1 ms loop pass (twin_dataset)
%     out.ts       the main traces with run_twin's names (so plots and comparisons
%                  can use the same code): t_s, armAngle_deg, armTarget_deg,
%                  armDuty_pct, armHoldI_pct, armCurrent_A, climbAngle_deg,
%                  climbDuty_pct, climbHoldI_pct, climbCurrent_A, topPressed,
%                  bottomPressed, d26_us, d8_us, d27_us (NaN = no pulses),
%                  d26_deg, d8_deg, d27_deg, sidePhase, manoClimb, climbRunDir,
%                  manoRamping, armPhase, climbEncPlant, climbEncSeen,
%                  elbowJoint_deg, bow_deg, vbus_V
%     out.events   table: every line the firmware printed, as an event
%                  (twin_events.m): t_ms, t_s, code, name, v1, v2
%     out.wall_s   how long the simulation took (wall clock)
%     out.opts, out.info
%
%   The model is (re)built first when it is missing or older than its sources
%   (twin_ensure_built.m).

if nargin < 1, opts = struct(); end
o = struct('duration_s', 50, 'commands', {{1.0, "mano"}}, 'encoderDead', false, ...
    'fixClimbOverflow', false, 'label', "mano", 'climbConnected', true);
f = fieldnames(opts);
for i = 1:numel(f)
    if ~isfield(o, f{i})
        error('sim_alzona_twin:badOption', 'Unknown option "%s". Known: %s.', f{i}, strjoin(fieldnames(o), ', '));
    end
    o.(f{i}) = opts.(f{i});
end
here = fileparts(mfilename('fullpath'));
root = twin_paths();
restore = twin_cache_folder(here); %#ok<NASGU>
mdl = twin_ensure_built();
load_system(fullfile(here, [mdl '.slx']));

% typed lines -> [millis code]
if isempty(o.commands), o.commands = cell(0, 2); end
cmd = zeros(0, 2);
for i = 1:size(o.commands, 1)
    cmd(end + 1, :) = [round(o.commands{i, 1} * 1000), sf_command_code(o.commands{i, 2})]; %#ok<AGROW>
end
if isempty(cmd), cmd = [-1 0]; end                  % (never matches a pass)
if numel(unique(cmd(:, 1))) < size(cmd, 1)
    error('sim_alzona_twin:twoLines', 'Two typed lines in the same millisecond: the chart reads one per pass.');
end
% the climb encoder
d = o.encoderDead;
if islogical(d) && d
    deadFrom = 0;
elseif islogical(d)
    deadFrom = Inf;
else
    deadFrom = round(double(d) * 1000);
end
o.climbConnected = logical(o.climbConnected);
if ~o.climbConnected
    deadFrom = 0;                                   % no encoder cable: the Arduino reads 0 counts from power-on
end

in = Simulink.SimulationInput(mdl);
in = in.setVariable('twinCmd', cmd, 'Workspace', mdl);
in = in.setVariable('twinClimbEncDeadFrom_ms', deadFrom, 'Workspace', mdl);
in = in.setVariable('FIX_CLIMB_OVERFLOW', logical(o.fixClimbOverflow), 'Workspace', mdl);
if ~o.climbConnected                                % the plant's numbers with the climb motor unplugged
    ppU = plant_params();
    ppU.climb.connected = false;
    in = in.setVariable('smP', sm_params(ppU), 'Workspace', mdl);
end
% passes 0 .. duration-1 ms, like run_twin
in = in.setModelParameter('StopTime', sprintf('%.4f', o.duration_s - 0.001));
% (In "matlab -batch" Simscape warns once that it cannot open its 3D
% Mechanics Explorer window without Java: harmless, nothing is missing.)
wall = tic;
so = sim(in);
out.wall_s = toc(wall);
if ~isempty(so.ErrorMessage)
    error('sim_alzona_twin:sim', 'Simulation failed: %s', so.ErrorMessage);
end
Y = twin_dataset(so.yout);
out.Y = Y;

% ---- run_twin-like traces
L = sf_io_layout();
I = @(name) Y.internals(:, strcmp(L.internals, name));
ts.t_s = Y.t_s;
ts.armAngle_deg = Y.shoulder_deg;
tgt = I('posTarget_R');  tgt(I('posMode_R') == 0) = NaN;
ts.armTarget_deg = tgt;
ts.armDuty_pct = Y.dutyRight;
ts.armHoldI_pct = I('holdI_R');
ts.armCurrent_A = Y.currentRight_A;
ts.climbAngle_deg = Y.climb_deg;
ts.climbDuty_pct = Y.dutyClimb;
ts.climbHoldI_pct = I('holdI_C');
ts.climbCurrent_A = Y.currentClimb_A;
ts.topPressed = Y.topPressed > 0.5;
ts.bottomPressed = Y.bottomPressed > 0.5;
us = [Y.usD26, Y.usD8, Y.usD27];
us(us < 0) = NaN;
ts.d26_us = us(:, 1);  ts.d8_us = us(:, 2);  ts.d27_us = us(:, 3);
ts.d26_deg = Y.servo_d26_deg;  ts.d8_deg = Y.servo_d8_deg;  ts.d27_deg = Y.servo_d27_deg;
ts.sidePhase = Y.sidePhase;
ts.manoClimb = Y.manoClimb;
ts.climbRunDir = I('climbRunDir');
ts.manoRamping = I('manoRamping') > 0.5;
ts.armPhase = Y.armPhase;
ts.climbEncPlant = Y.encClimb;
ts.climbEncSeen = Y.ctlInputs(:, 4);
ts.elbowJoint_deg = Y.elbowJoint_deg;
ts.bow_deg = Y.bow_deg;
ts.vbus_V = Y.vbus_V;
out.ts = ts;
P = fw_params("2282fbf3");
out.events = twin_events(Y, P);
out.opts = o;
out.info = struct('model', fullfile(here, [mdl '.slx']), 'root', root, 'passes', numel(Y.t_s), ...
    'loopPeriod_s', 0.001, 'solverStep_s', str2double(get_param(mdl, 'FixedStep')), ...
    'created', char(datetime('now', 'Format', 'yyyy-MM-dd HH:mm:ss')), 'matlab', version);
out.phaseNames = {'S_IDLE', 'S_ELBOW_UP', 'S_ARM_UP', 'S_TOP_PAUSE', 'S_ELBOW_DOWN', ...
    'S_ARM_SETTLE', 'S_SERVO_UP', 'S_WRIST_TURN', 'S_WRIST_BACK', 'S_SERVO_BACK', ...
    'S_ARM_DOWN', 'S_CLIMB_WAIT'};
out.manoClimbNames = {'MC_IDLE', 'MC_UP', 'MC_TOP_WAIT', 'MC_DOWN'};
end
