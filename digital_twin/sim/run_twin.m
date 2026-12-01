function out = run_twin(opts)
%RUN_TWIN  Run ALZONA's digital twin: the firmware replica + the plant, together, 1 ms at a time.
%   out = run_twin()        a full "mano": the command "mano" at t = 1 s, 50 s long
%   out = run_twin(opts)    opts is a struct; any field you leave out keeps its default
%
%   HOW IT WORKS (a "co-simulation")
%     The robot's Arduino program runs loop() over and over, about once per
%     millisecond. The twin does the same, with two parts that only talk
%     through the SHARED INTERFACE (see AlzonaFirmware / AlzonaPlant):
%       fw    = AlzonaFirmware   the Arduino program, copied 1:1 (fw/)
%       plant = AlzonaPlant      the physics: motors, arm, climb, servos (plant/)
%     Every millisecond t:
%       1. typed commands due at t go into the firmware's serial input
%       2. act  = fw.loopPass(t, sens)      one pass of loop(); act = what
%                                           the pins do (motor duties, servo pulses)
%       3. sens = plant.step(0.001, act)    1 ms of physics; sens = what the
%                                           encoders and switches report
%     So the firmware always sees the plant as it is at the START of its pass.
%
%   OPTIONS (fields of opts)
%     duration_s        50            how long to simulate, seconds
%     commands          {1.0, "mano"} N x 2 cell: {time_s, "line"; ...} typed into
%                                     the serial port (like the robot's website)
%     fixClimbOverflow  false         false = the firmware AS IT IS (line 827 wraps
%                                     to 16 bits: every climb run starts at 5 %)
%                                     true  = with the proposed fix (35 %)
%     fwVersion         ""            which pinned firmware (fw_versions.m): "" = the
%                                     default 2282fbf3 (the robot since 27 Nov 14:22),
%                                     "dc737298" = the first bow firmware (27 Nov),
%                                     "fab7a083" / "a028a41b" = 26 Nov
%     fwClass           "AlzonaFirmware"  the replica class; a test can give a
%                                     subclass that changes one line on purpose
%     plantParams       []            a struct from plant_params(P) (empty =
%                                     plant_params(<the run's firmware>): the
%                                     climb's gearbox is then the firmware's
%                                     C_GEAR_RATIO / C_GEAR_STAGES, the single
%                                     source). A plant whose climb gear differs
%                                     from the run's firmware gives the warning
%                                     run_twin:climbGear (on purpose only, e.g.
%                                     26 Nov: a028a41b said 54.83 while the
%                                     gearbox was 5:1+5:1); out.info.climbGear says it.
%     encoderDead       false         the climb ENCODER sends no counts (a dead
%                                     encoder or a loose cable on pins 42/43,
%                                     as in every bow of 27 Nov): the plant's
%                                     climb moves, but the count the firmware
%                                     reads stays where it was. true = dead
%                                     from power-on (reads 0, like 27 Nov);
%                                     a number = dead from that time (s) on
%                                     (frozen at the count it had then)
%     climbConnected    true          false = the climb (head bow) is NOT
%                                     CONNECTED: neither its motor nor its
%                                     encoder is plugged in, as the team left
%                                     it ON PURPOSE for the mano video of
%                                     30 Nov 2026 and the manos of 1 Dec 2026
%                                     (not a robot fault). The firmware still
%                                     runs its climb logic; the plant's climb
%                                     gets no motor current (no torque: the
%                                     head stays still on its bottom stop) and
%                                     reads 0 counts (plant_params
%                                     climb.connected = false, set on a copy of
%                                     plantParams). So the firmware prints
%                                     "! Climb angle move stopped: no encoder
%                                     count at all" 2 s after the start and
%                                     "! BOTTOM limit switch (D14) is pressed"
%                                     when the mano sends the climb down, as in
%                                     the robot's log of 1 Dec 2026.
%     scenario          ""            a ready-made robot condition (it sets the
%                                     options below unless you gave them yourself):
%                                       "nominal"       nothing wrong
%                                       "climbBlocked"  the climb locked from power-on
%                                                       (adds a plantEvents entry)
%                                       "encoderDead"   encoderDead = true (the 14
%                                                       bows of 27 Nov: the head moved,
%                                                       the climb count stayed 0)
%                                       "climbUnplugged" climbConnected = false (the
%                                                       climb not connected, on purpose:
%                                                       30 Nov video, 1 Dec manos)
%                                     label = the scenario's name unless given
%     plantEvents       {}            N x 2 cell: {time_s, @(plant) ...; ...} things
%                                     that happen to the robot, e.g.
%                                     {0, @(p) p.setLocked("climb", true)}
%     recordEvery_ms    1             keep one sample every this many ms
%     fwParams          []            constants from fw_params() (saves ~1 s)
%     label             "nominal"     a name for this run (plots, files)
%
%   OUT (all time series are column vectors, one row per recorded ms)
%     out.ts            the time series (struct). Each sample k is:
%                       the plant AT t (what the sensors read in that pass)
%                       and the firmware AFTER its pass at t (what it sends).
%       t_s               time, s
%       armAngle_deg      shoulder angle at the gearbox OUTPUT (plant), 0 = hanging,
%                         + = up: the firmware's degrees, without its whole counts
%       armReal_deg       the REAL arm angle = P.right.armAngleScale x armAngle_deg
%                         (plant_params, since 1 Dec 2026: 0.76, ESTIMATE; before,
%                         the two were the same)
%       armMeasured_deg   the firmware's motorAngle(rightMotor) (whole counts)
%       armTarget_deg     the firmware's posTarget for the arm (NaN = not in angle mode)
%       armDuty_pct       what the right BTS7960 gets, -100..100 %
%       armHoldI_pct      the firmware's integral term holdI of the arm, %
%       armCurrent_A      motor current (plant)
%       climbAngle_deg    real climb angle (plant): 0 = where BOTTOM closes,
%                         climbing = negative
%       climbMeasured_deg the firmware's motorAngle(climbMotor) (it is zeroed at BOTTOM)
%       climbTarget_deg   the firmware's posTarget for the climb, in ITS frame
%                         (like climbMeasured_deg; a run aims +/-100000 deg away;
%                         NaN = not in angle mode)
%       climbDuty_pct     what the climb BTS7960 gets, %
%       climbHoldI_pct    the firmware's holdI of the climb, %
%       climbCurrent_A    climb motor current (plant)
%       topPressed, bottomPressed   the limit switches (true = pressed)
%       climbEncPlant     the climb encoder count the plant makes (raw, before
%                         the firmware's invert flag)
%       climbEncSeen      the count the firmware READ (= climbEncPlant unless
%                         encoderDead; both 0 when climbConnected = false)
%       d26_us, d8_us, d27_us       servo pulses, microseconds (NaN = no pulses)
%       d26_deg, d8_deg, d27_deg    real servo angles (plant), servo degrees,
%                                   0 = the servo's centre pulse (D8, D27: 1500 us,
%                                   REV 270 deg over 500-2500 us; D26 since 1 Dec
%                                   2026: 1472 us, 180 deg over 544-2400 us)
%       d26Cmd_deg, d8Cmd_deg       the angle each pulse ASKS for, same scale
%       elbowWrite_deg, wristWrite_deg  the firmware's write() value (0-180)
%       sidePhase         rightSide.phase (S_IDLE=0 ... S_CLIMB_WAIT=11)
%       manoClimb         MC_IDLE=0, MC_UP=1, MC_TOP_WAIT=2, MC_DOWN=3
%       climbRunDir       -1 run up, +1 run down, 0 none
%       manoRamping       true while the arm's target slides
%       armPhase          the "u"/"d" phase (A_IDLE=0 ... A_RETURNING=5)
%     out.log           table: t_s, t_ms, text = every line the firmware printed
%     out.events        the mano's events (mano_events.m): event, rel_s, abs_s, line
%     out.phaseNames    names of sidePhase 0..11;  out.manoClimbNames: 0..3
%     out.opts          the options used;  out.info: run time, firmware sha256, ...
%     out.plantParams   the plant_params struct this run used
%     out.fw, out.plant the two objects at the end (for a closer look)
%
%   EXAMPLES
%     out = run_twin();                                   % the robot as it is
%     out = run_twin(struct('fixClimbOverflow', true));    % with the line-827 fix
%     out = run_twin(struct('commands', {{1, "mano"; 9, "stop"}}, 'duration_s', 20));
%     out = run_twin(struct('scenario', "encoderDead", 'commands', {{1, "climb"}}, 'duration_s', 12));
%                                                         % a bow with the dead encoder of 27 Nov
%     out = run_twin(struct('climbConnected', false));     % a mano as on 30 Nov / 1 Dec 2026:
%                                                         % the climb not connected (team, on purpose)
%     plot_twin(out);
%
%   See also AlzonaFirmware, AlzonaPlant, plot_twin, real_mano_timeline.

if nargin < 1, opts = struct(); end
o = mergeOptions(opts);
addTwinPaths();


% ---- build the two halves of the twin
fwOpts = struct('fixClimbOverflow', o.fixClimbOverflow, 'P', o.fwParams, 'fwVersion', o.fwVersion);
fw = feval(char(o.fwClass), fwOpts);
% Is the robot's live .ino still the version this run models? (The team
% edits it often; a run on an older version is fine, but it must say so.)
live = liveFileStatus(fw);
if ~live.same
    warning('run_twin:liveIno', '%s', live.text);
end
if isempty(o.plantParams)
    pp = plant_params(fw.P);               % the climb's gearbox of THIS firmware (single source)
else
    pp = o.plantParams;
end
if ~o.climbConnected
    pp.climb.connected = false;            % the climb motor and encoder not plugged in (1 Dec 2026)
end
gear = climbGearCheck(pp, fw);
if ~gear.same
    warning('run_twin:climbGear', '%s', gear.text);
end
plant = AlzonaPlant(pp);
ksArm = 1;                                 % real arm deg per gearbox-output deg (plant_params, 1 Dec 2026)
if isfield(pp.right, 'armAngleScale'), ksArm = pp.right.armAngleScale; end
% the climb encoder: dead from this pass on (Inf = never)
if islogical(o.encoderDead) && o.encoderDead
    deadFrom = 0;
elseif islogical(o.encoderDead)
    deadFrom = Inf;
else
    deadFrom = round(double(o.encoderDead) * 1000);
end
frozenCount = int32(0);                    % what a dead encoder keeps sending

% ---- the typed commands: the firmware keeps them until their time comes
% (serialService reads every line due at or before millis(), 2839-2848)
cmdT = commandTimes(o.commands);
for i = 1:numel(cmdT)
    fw.command(cmdT(i), o.commands{i, 2});
end
% ---- the plant events (a hand holding the arm, a jammed climb, ...)
evT = commandTimes(o.plantEvents);

% ---- room for the time series
nPass = round(o.duration_s * 1000);
rec   = o.recordEvery_ms;
nRec  = floor((nPass - 1) / rec) + 1;
names = {'t_s', 'armAngle_deg', 'armMeasured_deg', 'armTarget_deg', 'armDuty_pct', ...
    'armHoldI_pct', 'armCurrent_A', 'climbAngle_deg', 'climbMeasured_deg', ...
    'climbTarget_deg', 'climbDuty_pct', 'climbHoldI_pct', 'climbCurrent_A', 'topPressed', 'bottomPressed', ...
    'd26_us', 'd8_us', 'd27_us', 'd26_deg', 'd8_deg', 'd27_deg', 'd26Cmd_deg', 'd8Cmd_deg', ...
    'elbowWrite_deg', 'wristWrite_deg', 'sidePhase', 'manoClimb', 'climbRunDir', ...
    'manoRamping', 'armPhase', 'climbEncPlant', 'climbEncSeen', 'armReal_deg'};
X = NaN(nRec, numel(names));               % one column per name, filled below
col = cell2struct(num2cell(1:numel(names)), names, 2);
R = AlzonaFirmware.RIGHT;  C = AlzonaFirmware.CLIMB;
E = fw.ELBOW;  W = fw.WRIST;

% ---- the co-simulation loop: one firmware pass + 1 ms of physics per t
sens = plant.sensors();                    % power-on: what the firmware reads first
tic;
k = 0;
for t = 0:nPass - 1
    for j = find(evT == t).'               % something happens to the robot now
        o.plantEvents{j, 2}(plant);
    end
    plantCount = sens.encClimb;            % the count the plant's climb encoder makes
    if t == deadFrom, frozenCount = sens.encClimb; end
    if t >= deadFrom
        sens.encClimb = frozenCount;       % a dead encoder: no new counts reach the Arduino
    end
    act = fw.loopPass(t, sens);            % 1 pass of loop() at millis() = t

    if mod(t, rec) == 0                    % keep a sample (plant at t, firmware after t)
        k = k + 1;
        mr = fw.motor(R);  mc = fw.motor(C);
        pr = plant.Right;  pc = plant.Climb;  sv = plant.Servo;
        X(k, col.t_s)               = t / 1000;
        X(k, col.armAngle_deg)      = pr.theta * 180 / pi;
        X(k, col.armReal_deg)       = ksArm * pr.theta * 180 / pi;
        X(k, col.armMeasured_deg)   = fw.motorAngle(R);
        if mr.posMode, X(k, col.armTarget_deg) = mr.posTarget; end
        X(k, col.armDuty_pct)       = act.dutyRight;
        X(k, col.armHoldI_pct)      = mr.holdI;
        X(k, col.armCurrent_A)      = pr.i;
        X(k, col.climbAngle_deg)    = pc.theta * 180 / pi;
        X(k, col.climbMeasured_deg) = fw.motorAngle(C);
        if mc.posMode, X(k, col.climbTarget_deg) = mc.posTarget; end
        X(k, col.climbDuty_pct)     = act.dutyClimb;
        X(k, col.climbHoldI_pct)    = mc.holdI;
        X(k, col.climbCurrent_A)    = pc.i;
        X(k, col.topPressed)        = sens.topPressed;
        X(k, col.bottomPressed)     = sens.bottomPressed;
        X(k, col.d26_us)            = act.servoUs.d26;
        X(k, col.d8_us)             = act.servoUs.d8;
        X(k, col.d27_us)            = act.servoUs.d27;
        X(k, col.d26_deg)           = sv.d26.angle_deg;
        X(k, col.d8_deg)            = sv.d8.angle_deg;
        X(k, col.d27_deg)           = sv.d27.angle_deg;
        X(k, col.elbowWrite_deg)    = fw.manoServos(E).pos;
        X(k, col.wristWrite_deg)    = fw.manoServos(W).pos;
        X(k, col.sidePhase)         = fw.rightSide.phase;
        X(k, col.manoClimb)         = fw.manoClimb;
        X(k, col.climbRunDir)       = fw.climbRunDir;
        X(k, col.manoRamping)       = fw.manoRamping;
        X(k, col.armPhase)          = fw.phase;
        X(k, col.climbEncPlant)     = double(plantCount);
        X(k, col.climbEncSeen)      = double(sens.encClimb);
    end

    sens = plant.step(0.001, act);         % 1 ms of physics with those outputs
end
wall = toc;

% ---- pack the results
for i = 1:numel(names)
    ts.(names{i}) = X(1:k, i);
end
ts.topPressed    = logical(ts.topPressed);
ts.bottomPressed = logical(ts.bottomPressed);
ts.manoRamping   = logical(ts.manoRamping);
% the angle each pulse ASKS for (the plant's own pulse -> angle rule)
S = plant.P.servo;
ts.d26Cmd_deg = AlzonaPlant.servoUsToDeg(ts.d26_us, S, 'd26');
ts.d8Cmd_deg  = AlzonaPlant.servoUsToDeg(ts.d8_us, S, 'd8');
out.ts = ts;

L = fw.logTable();
L.t_s = L.t_ms / 1000;
out.log = L(:, {'t_s', 't_ms', 'text'});
out.events = mano_events(out.log.t_s, out.log.text, [], mano_events('window', fw.P));
out.phaseNames = {'S_IDLE', 'S_ELBOW_UP', 'S_ARM_UP', 'S_TOP_PAUSE', 'S_ELBOW_DOWN', ...
    'S_ARM_SETTLE', 'S_SERVO_UP', 'S_WRIST_TURN', 'S_WRIST_BACK', 'S_SERVO_BACK', ...
    'S_ARM_DOWN', 'S_CLIMB_WAIT'};
out.manoClimbNames = {'MC_IDLE', 'MC_UP', 'MC_TOP_WAIT', 'MC_DOWN'};
o.fwParams = [];                           % do not carry the big constants struct around
out.opts = o;
out.info = struct('wall_s', wall, 'passes', nPass, 'fwSha256', fw.P.sha256, ...
    'fwId', fw.fwId, 'hasBow', fw.hasBow, 'liveIno', live, 'climbGear', gear, ...
    'encoderDeadFrom_s', deadFrom / 1000, 'climbConnected', logical(o.climbConnected), ...
    'inoFile', fw.P.file, 'manoTarget_deg', double(fw.P.MANO_TARGET_DEG), ...
    'twinNotes', {{fw.notes.text}}, 'matlab', version, ...
    'created', char(datetime('now', 'Format', 'yyyy-MM-dd HH:mm:ss')));
out.plantParams = plant.P;                 % the physical numbers this run used
out.fw = fw;
out.plant = plant;
end


% =====================================================================
function o = mergeOptions(given)
% The defaults, overwritten by the fields the caller gave.
o = struct('duration_s', 50, 'commands', {{1.0, "mano"}}, 'fixClimbOverflow', false, ...
    'fwVersion', "", 'fwClass', "AlzonaFirmware", ...
    'plantParams', [], 'plantEvents', {cell(0, 2)}, 'recordEvery_ms', 1, ...
    'fwParams', [], 'label', "nominal", 'encoderDead', false, 'scenario', "", ...
    'climbConnected', true);
f = fieldnames(given);
for i = 1:numel(f)
    if ~isfield(o, f{i})
        error('run_twin:badOption', 'Unknown option "%s". Known: %s.', f{i}, ...
            strjoin(fieldnames(o), ', '));
    end
    o.(f{i}) = given.(f{i});
end
if ~(isscalar(o.duration_s) && o.duration_s > 0)
    error('run_twin:duration', 'duration_s must be one positive number of seconds.');
end
if ~(isscalar(o.recordEvery_ms) && o.recordEvery_ms >= 1 && o.recordEvery_ms == round(o.recordEvery_ms))
    error('run_twin:record', 'recordEvery_ms must be a whole number >= 1.');
end
if isempty(o.commands), o.commands = cell(0, 2); end
if isempty(o.plantEvents), o.plantEvents = cell(0, 2); end
if ~iscell(o.commands) || size(o.commands, 2) ~= 2
    error('run_twin:commands', 'commands must be an N x 2 cell: {time_s, "line"; ...}.');
end
if ~iscell(o.plantEvents) || size(o.plantEvents, 2) ~= 2 || ...
        ~all(cellfun(@(f) isa(f, 'function_handle'), o.plantEvents(:, 2)))
    error('run_twin:plantEvents', 'plantEvents must be an N x 2 cell: {time_s, @(plant) ...; ...}.');
end
o.label = string(o.label);
% ---- a ready-made scenario fills in what the caller did not give
o.scenario = string(o.scenario);
switch o.scenario
    case {"", "nominal"}
    case "climbBlocked"
        o.plantEvents = [{0, @(p) p.setLocked("climb", true)}; o.plantEvents];
    case "encoderDead"
        if ~isfield(given, 'encoderDead'), o.encoderDead = true; end
    case "climbUnplugged"
        if ~isfield(given, 'climbConnected'), o.climbConnected = false; end
    otherwise
        error('run_twin:scenario', 'Unknown scenario "%s". Known: nominal, climbBlocked, encoderDead, climbUnplugged.', o.scenario);
end
if ~(isscalar(o.climbConnected) && (islogical(o.climbConnected) || isnumeric(o.climbConnected)))
    error('run_twin:climbConnected', 'climbConnected must be true or false.');
end
o.climbConnected = logical(o.climbConnected);
if strlength(o.scenario) > 0 && ~isfield(given, 'label'), o.label = o.scenario; end
d = o.encoderDead;
if ~(isscalar(d) && (islogical(d) || (isnumeric(d) && isfinite(d) && d >= 0)))
    error('run_twin:encoderDead', 'encoderDead must be true/false or a time in seconds (>= 0).');
end
end


function tMs = commandTimes(list)
% The times of a {time_s, ...} list as whole milliseconds (loop passes).
if isempty(list)
    tMs = zeros(0, 1);
    return
end
tMs = round(cell2mat(list(:, 1)) * 1000);
if any(tMs < 0)
    error('run_twin:time', 'Command and event times must be >= 0 s.');
end
end


function g = climbGearCheck(pp, fw)
% Does the plant's climb gearbox match the firmware's C_GEAR_RATIO (line 440)?
% The firmware turns counts into degrees with ITS number; a different real
% gearbox makes every printed climb angle wrong by the ratio of the two.
g.plantRatio = pp.climb.ratio;
g.fwRatio = double(fw.P.C_GEAR_RATIO);
g.plantStages = pp.climb.stages;
g.fwStages = double(fw.P.C_GEAR_STAGES);
g.same = abs(g.plantRatio - g.fwRatio) <= 1e-6 * g.fwRatio && g.plantStages == g.fwStages;
g.text = "";
if ~g.same
    g.text = sprintf(['The plant''s climb gearbox (%.2f:1, %d stages) is not the one firmware %s says ', ...
        '(C_GEAR_RATIO %.2f:1, %d stages): the twin''s climb angles will be off by %.2fx. ', ...
        'Build the plant with plant_params(P) for the run''s firmware P, unless this is on purpose.'], ...
        g.plantRatio, g.plantStages, fw.fwId, g.fwRatio, g.fwStages, g.plantRatio / g.fwRatio);
end
end


function live = liveFileStatus(fw)
% The robot's live .ino (alzona-final) next to the firmware this run uses.
live = struct('file', "", 'sha256', "", 'id', "", 'same', true, 'text', "");
f = fw_versions('liveFile');
if ~isfile(f)
    live.text = "The live .ino was not found: " + f;
    return
end
live.file = f;
live.sha256 = string(fw_params('-sha256', f));         % its fingerprint only
V = fw_versions();
k = find(arrayfun(@(s) startsWith(live.sha256, s), V.sha256), 1);
if ~isempty(k), live.id = V.id(k); end
live.same = strcmp(live.sha256, fw.P.sha256);
if ~live.same
    if strlength(live.id) == 0, what = "an unknown version"; else, what = "version " + live.id; end
    live.text = sprintf(['The robot''s live .ino (%s...) is %s, not the firmware this run models (%s). ', ...
        'See fw_versions.m.'], extractBefore(live.sha256, 9), what, fw.fwId);
end
end


function addTwinPaths()
% fw/ and plant/ are next to this sim/ folder.
here = fileparts(mfilename('fullpath'));
root = fileparts(here);
if isempty(which('AlzonaFirmware')), addpath(fullfile(root, 'fw')); end
if isempty(which('AlzonaPlant')),    addpath(fullfile(root, 'plant')); end
end
