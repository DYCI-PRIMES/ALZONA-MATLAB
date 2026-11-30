function mdlFile = build_alzona_controller(opts)
%BUILD_ALZONA_CONTROLLER  Build alzona_controller.slx: the robot's firmware (2282fbf3) as a Stateflow controller.
%   mdlFile = build_alzona_controller()
%   mdlFile = build_alzona_controller(struct('pictures', false))   no chart pictures
%
%   WHAT IT MAKES
%     stateflow/alzona_controller.slx, a Simulink model with ONE Stateflow
%     chart, "FirmwareController". It is a second, independent
%     implementation of what wro_puertorico.ino (version 2282fbf3, the robot
%     since 27 Nov 14:22) does for the right arm's mano, the climb's bow
%     and their motor control. It does NOT call the MATLAB replica
%     (fw/AlzonaFirmware.m): compare_with_replica.m runs the two side by
%     side and checks that they give the same outputs, pass by pass.
%
%   ONE MODEL STEP = ONE loop() PASS
%     Inputs (one value per pass): t_ms = millis(), the three encoder
%     totals, the TOP / BOTTOM switches and cmd = the line typed in this
%     pass (sf_command_code.m). Outputs: the two motor duties, the three
%     servo pulses, rightSide.phase, manoClimb, the arm phase, the event
%     codes of the lines the firmware prints (sf_event_codes.m) and the
%     chart's inside ("internals", sf_io_layout.m).
%
%   THE CHART (parallel states, run in this order every pass)
%     1 LoopPass      loop() itself: reads the sensors, runs the typed
%                     command, the 10 ms motor law, and sends TICK to the
%                     three state machines in the firmware's order
%     2 ArmGesture    the arms' phase: A_IDLE / A_RETURNING ("d")
%     3 Bow           manoClimbService: IDLE / UP / TOP_WAIT / DOWN
%     4 RightArmMano  sideService(rightSide): IDLE / ARM_UP / TOP_PAUSE /
%                     ELBOW_DOWN / ARM_DOWN / CLIMB_WAIT
%     The arithmetic (angle law with the line-827 overflow, hold law,
%     ramp, speed limit, power cap, guards, switch debouncing, servo sweep,
%     arm ramp) is in MATLAB functions inside the chart; their source is
%     stateflow/chart_src/*.m (one chart function per "function").
%
%   NUMBERS
%     Every firmware constant comes from fw_params("2282fbf3") (the pinned
%     .ino) into the model workspace - none is typed here. The only
%     numbers this file adds are the chart's own bookkeeping (motor index
%     1/2/3, 16 event slots, the command and event codes) and the proposed
%     fix's 100.0f (FIX_CLIMB_OVERFLOW, off by default = the robot as it is).
%
%   PICTURES (pictures = true): results/stateflow_loop_chart.png (the
%   whole chart), stateflow_mano_chart.png, stateflow_bow_chart.png,
%   stateflow_arms_chart.png and stateflow_model.png (print_alzona_charts.m).

if nargin < 1, opts = struct(); end
o = struct('pictures', true);
f = fieldnames(opts);
for i = 1:numel(f), o.(f{i}) = opts.(f{i}); end

here = fileparts(mfilename('fullpath'));            % ...\digital_twin\stateflow
root = fileparts(here);                             % ...\digital_twin
if isempty(which('fw_params')), addpath(fullfile(root, 'fw')); end
if isempty(which('sf_event_codes')), addpath(here); end

% ------------------------------------------------------------------
% 1) The firmware's numbers, and a check that this IS the logic drawn
% ------------------------------------------------------------------
fwId = "2282fbf3";
P = fw_params(fwId);
assert(P.textHasBow, 'build_alzona_controller: %s has no bow logic.', fwId);
assert(P.textSpeedLimit == "updown" && P.textPowerCap == "capUp", ...
    'build_alzona_controller: the chart draws the "updown" speed limit and the "capUp" power cap.');
K = constantsFrom(P);                               % name/value pairs for the model workspace

% ------------------------------------------------------------------
% 2) A new, empty model with one chart
% ------------------------------------------------------------------
mdl = 'alzona_controller';
restore = sf_cache_folder(); %#ok<NASGU> build files go to stateflow/cache
mdlFile = fullfile(here, [mdl '.slx']);
if bdIsLoaded(mdl), close_system(mdl, 0); end
if isfile(mdlFile), delete(mdlFile); end
new_system(mdl);
chartPath = [mdl '/FirmwareController'];
add_block('sflib/Chart', chartPath, 'Position', [330 40 650 620]);
ch = sfroot().find('-isa', 'Stateflow.Chart', 'Path', chartPath);
ch.ActionLanguage = 'MATLAB';
ch.Decomposition = 'PARALLEL_AND';
ch.ExecuteAtInitialization = true;                  % so the 1st step is already a full pass
try %#ok<TRYNC> (always on in newer releases)
    ch.UserSpecifiedStateTransitionExecutionOrder = true;
end
ch.Description = sprintf(['ALZONA firmware %s (wro_puertorico.ino) as a Stateflow controller: ' ...
    'the mano, the bow and their motor control. One step = one loop() pass. Built by ' ...
    'stateflow/build_alzona_controller.m - do not edit by hand.'], fwId);

% ------------------------------------------------------------------
% 3) Chart data
% ------------------------------------------------------------------
L = sf_io_layout();
for i = 1:numel(L.inputs)                           % inputs, one value per pass
    d = addData(ch, L.inputs{i}, 'Input', 'double', '1', '');
    d.Port = i;
end
outs = [L.outputs, {'eventCodes', 'eventV1', 'eventV2', 'internals'}];
for i = 1:numel(outs)
    if i <= numel(L.outputs)
        sz = '1';
    elseif i <= numel(L.outputs) + 3
        sz = sprintf('%d', L.nEv);                   % 1-D vectors (Array logging)
    else
        sz = sprintf('%d', numel(L.internals));
    end
    d = addData(ch, outs{i}, 'Output', 'double', sz, '');
    d.Port = i;
end
% the firmware's variables (chart locals)
loc = {
    % name             type       size    initial value
    'nowMs'            'double'   '1'     '0'          % millis() of the pass
    'topIn'            'boolean'  '1'     '0'          % TOP switch closed in this pass
    'bottomIn'         'boolean'  '1'     '0'
    'setupDone'        'boolean'  '1'     '0'
    'encRaw'           'double'   '[1 3]' 'zeros(1,3)' % encoder inputs, per motor
    'encOffset'        'double'   '[1 3]' 'zeros(1,3)' % encCount = encRaw + encOffset
    'pwmDuty'          'double'   '[1 6]' 'zeros(1,6)' % soft-PWM duty per channel (469)
    'm_current'        'double'   '[1 3]' 'zeros(1,3)' % struct Motor (139-170), one element per motor
    'm_target'         'double'   '[1 3]' 'zeros(1,3)'
    'm_posMode'        'boolean'  '[1 3]' 'zeros(1,3)'
    'm_posReached'     'boolean'  '[1 3]' 'zeros(1,3)'
    'm_posTarget'      'single'   '[1 3]' 'zeros(1,3)'
    'm_posMaxSpeed'    'double'   '[1 3]' 'zeros(1,3)'
    'm_posStartErr'    'single'   '[1 3]' 'zeros(1,3)'
    'm_lastCount'      'double'   '[1 3]' 'zeros(1,3)'
    'm_lastMoveMs'     'double'   '[1 3]' 'zeros(1,3)'
    'm_atLimit'        'boolean'  '[1 3]' 'zeros(1,3)'
    'm_holdI'          'single'   '[1 3]' 'zeros(1,3)'
    'm_maxSinceMs'     'double'   '[1 3]' 'zeros(1,3)'
    'm_moveStartCount' 'double'   '[1 3]' 'zeros(1,3)'
    'm_silentSince'    'double'   '[1 3]' 'zeros(1,3)'
    'm_moveStartOut'   'double'   '[1 3]' 'zeros(1,3)'
    'lastRampMs'       'double'   '1'     '0'          % (540)
    'climbRunDir'      'double'   '1'     '0'          % (605) -1 UP, +1 DOWN, 0 none
    'topSamples'       'double'   '1'     '0'          % (606) switch debouncing
    'bottomSamples'    'double'   '1'     '0'
    'climbOnBottom'    'boolean'  '1'     '0'          % (609)
    'cProgCount'       'double'   '1'     '0'          % (610)
    'cProgMs'          'double'   '1'     '0'          % (611)
    'rateAt'           'double'   '1'     '0'          % (855-857) statics of the speed limit
    'rateCount'        'double'   '1'     '0'
    'rateRun'          'double'   '1'     '0'
    'servoPos'         'double'   '[1 3]' 'zeros(1,3)' % manoServos[].pos  (elbow, D27, wrist)
    'servoTarget'      'double'   '[1 3]' 'zeros(1,3)' % manoServos[].target
    'pinAttached'      'boolean'  '[1 3]' 'zeros(1,3)' % output pins D26, D8, D27
    'pinUs'            'double'   '[1 3]' sprintf('%d*ones(1,3)', P.SERVO_LIB_DEFAULT_PULSE)
    'sideMark'         'double'   '1'     '0'          % rightSide.mark
    'manoSweepAt'      'double'   '1'     '0'          % (1692)
    'manoBackAt'       'double'   '1'     '0'          % (1693)
    'manoRampFrom'     'single'   '1'     '0'          % (1735-1738) the arm's ramp
    'manoRampTo'       'single'   '1'     '0'
    'manoRampRate'     'single'   '1'     '0'
    'manoLastAngle'    'single'   '1'     '0'
    'manoTarget'       'single'   '1'     '0'
    'manoRampAt'       'double'   '1'     '0'
    'manoLastMoveMs'   'double'   '1'     '0'
    'manoTickAt'       'double'   '1'     '0'
    'manoRamping'      'boolean'  '1'     '0'
    'manoClimbAt'      'double'   '1'     '0'          % (1654)
    'bowAlone'         'boolean'  '1'     '0'          % (1659) the Climb button's bow
    'bowGoesUp'        'boolean'  '1'     '0'          % manoClimbStart: the run UP started
    'reqSideStart'     'boolean'  '1'     '0'          % requests of a command to the state machines
    'reqSideCancel'    'boolean'  '1'     '0'
    'reqBowStart'      'boolean'  '1'     '0'
    'reqBowCancel'     'boolean'  '1'     '0'
    'reqArmsReturn'    'boolean'  '1'     '0'
    'reqArmsIdle'      'boolean'  '1'     '0'
    'evN'              'double'   '1'     '0'          % lines printed in this pass
    'evCode'           'double'   sprintf('[1 %d]', L.nEv) sprintf('zeros(1,%d)', L.nEv)
    'evV1'             'double'   sprintf('[1 %d]', L.nEv) sprintf('zeros(1,%d)', L.nEv)
    'evV2'             'double'   sprintf('[1 %d]', L.nEv) sprintf('zeros(1,%d)', L.nEv)
};
for i = 1:size(loc, 1)
    addData(ch, loc{i, 1}, 'Local', loc{i, 2}, loc{i, 3}, loc{i, 4});
end
% the constants: chart parameters, their values in the model workspace
hws = get_param(mdl, 'ModelWorkspace');
for i = 1:numel(K)
    v = K(i).value;
    if islogical(v), ty = 'boolean'; else, ty = class(v); end
    if isscalar(v), sz = '1'; else, sz = sprintf('[%d %d]', size(v, 1), size(v, 2)); end
    addData(ch, K(i).name, 'Parameter', ty, sz, '');
    hws.assignin(K(i).name, v);
end

% ------------------------------------------------------------------
% 4) Events: TICK = "run your service function of this pass"; the others
%    are what a typed command does to a state machine
% ------------------------------------------------------------------
for e = {'TICK', 'MANO_START', 'SIDE_CANCEL', 'BOW_START', 'BOW_CANCEL', 'ARMS_RETURN', 'ARMS_IDLE'}
    ev = Stateflow.Event(ch);
    ev.Name = e{1};
    ev.Scope = 'Local';
end

% ------------------------------------------------------------------
% 5) The states
% ------------------------------------------------------------------
loop = addState(ch, 'LoopPass', loopLabel(), [20 20 520 440]);
arms = buildArmGesture(ch, [1700 0]);
bow  = buildBow(ch, [1700 700]);
mano = buildRightArmMano(ch, [1700 1900]);
loop.ExecutionOrder = 1;
arms.ExecutionOrder = 2;
bow.ExecutionOrder  = 3;
mano.ExecutionOrder = 4;
% each machine becomes a subchart: a box on the top level, its drawing inside
boxes = {arms, [580 20 260 80]; bow, [580 130 260 80]; mano, [580 240 260 80]};
for i = 1:size(boxes, 1)
    boxes{i, 1}.IsSubchart = true;
    boxes{i, 1}.Position = boxes{i, 2};
end
addNote(ch, [580 345 600 200], sprintf([ ...
    'ONE CHART STEP = ONE loop() PASS of wro_puertorico.ino (2282fbf3)\n' ...
    'The four parallel states run in the order 1-4. LoopPass is loop() itself.\n' ...
    'The three state machines (double-click a box) move only on the events\n' ...
    'LoopPass sends them: TICK = their service function of this pass, in the\n' ...
    'firmware''s order (armsService, manoClimbService, sideService); the\n' ...
    'others = what a typed command does to them (startSide, cancelServoMoves, ...).\n' ...
    'Below: the firmware''s functions, one MATLAB function each, named as in the .ino.']));

% ------------------------------------------------------------------
% 6) The firmware's functions (stateflow/chart_src/*.m)
% ------------------------------------------------------------------
srcDir = fullfile(here, 'chart_src');
files = {'arithmetic', 'events', 'motors', 'angle_law', 'climb', 'mano', 'commands', ...
         'mano_states', 'bow_states', 'arm_states'};
parents = struct('RightArmMano', mano, 'Bow', bow, 'ArmGesture', arms);
y = 500;                                            % the grid of chart-level functions
inside = struct('RightArmMano', [40 1290], 'Bow', [40 880], 'ArmGesture', [40 380]);   % subchart canvas coordinates
for i = 1:numel(files)
    [funcs, group, parentName] = readChartSource(fullfile(srcDir, [files{i} '.m']));
    if strlength(parentName) == 0
        addNote(ch, [20 y 900 22], upper(group));
        y = y + 30;
        for j = 1:numel(funcs)
            col = mod(j - 1, 5);  row = floor((j - 1) / 5);
            addFunction(ch, funcs(j), [20 + 230 * col, y + 60 * row, 215, 45]);
        end
        y = y + 60 * ceil(numel(funcs) / 5) + 25;
    else
        par = parents.(parentName);
        xy = inside.(parentName);
        addNote(par, [xy(1) xy(2) 900 22], upper(group));
        for j = 1:numel(funcs)
            addFunction(par, funcs(j), [xy(1) + 230 * (j - 1), xy(2) + 30, 215, 45]);
        end
    end
end

% ------------------------------------------------------------------
% 7) Simulink: inports -> chart -> outports
% ------------------------------------------------------------------
for i = 1:numel(L.inputs)
    b = [mdl '/' L.inputs{i}];
    add_block('simulink/Sources/In1', b, 'Position', [60, 40 + 70 * i, 90, 54 + 70 * i], ...
        'OutDataTypeStr', 'double', 'SampleTime', '1', 'Interpolate', 'off');
    add_line(mdl, [L.inputs{i} '/1'], sprintf('FirmwareController/%d', i));
end
for i = 1:numel(outs)
    b = [mdl '/' outs{i}];
    add_block('simulink/Sinks/Out1', b, 'Position', [800, 30 + 46 * i, 830, 44 + 46 * i]);
    add_line(mdl, sprintf('FirmwareController/%d', i), [outs{i} '/1']);
end
set_param(chartPath, 'Description', ch.Description);

% ------------------------------------------------------------------
% 8) Simulation settings: discrete, one step = one pass
% ------------------------------------------------------------------
set_param(mdl, 'SolverType', 'Fixed-step', 'Solver', 'FixedStepDiscrete', 'FixedStep', '1', ...
    'StartTime', '0', 'StopTime', '99', 'SaveFormat', 'Array', 'SaveOutput', 'on', ...
    'SaveTime', 'on', 'SignalLogging', 'off', 'SaveState', 'off', 'LimitDataPoints', 'off', ...
    'ReturnWorkspaceOutputs', 'on');
try %#ok<TRYNC> unused constants (e.g. a phase the chart does not use) are fine
    set_param(mdl, 'SFUnusedDataAndEventsDiag', 'none');
end
save_system(mdl, mdlFile);

% ------------------------------------------------------------------
% 9) Smoke test: 30 quiet passes must give the boot event and rest pulses
% ------------------------------------------------------------------
n = 30;
u = [(0:n - 1)', (0:n - 1)', zeros(n, numel(L.inputs) - 1)];
in = Simulink.SimulationInput(mdl);
in = in.setExternalInput(u);
in = in.setModelParameter('StopTime', num2str(n - 1));
so = sim(in);
Y = so.yout;
assert(size(Y, 1) == n && size(Y, 2) == L.nCols, 'build_alzona_controller: unexpected output size.');
assert(Y(1, L.col.ev(1)) == 1, 'build_alzona_controller: the first pass must give the SETUP event.');
fprintf('build_alzona_controller: %s built, smoke test passed (%d passes).\n', mdlFile, n);

if o.pictures
    print_alzona_charts(mdl, fullfile(root, 'results'));
end
end


% =====================================================================
%  THE STATE MACHINES
% =====================================================================

function txt = loopLabel()
txt = sprintf([ ...
    'LoopPass\n' ...
    'du:\n' ...
    '%% one pass of loop() (2282fbf3 lines 3013-3030)\n' ...
    'passStart();      %% millis(), sensors; setup() on the first pass\n' ...
    'serialService();  %% the line typed in this pass (input cmd)\n' ...
    '%% what that command does to the state machines:\n' ...
    'if reqSideCancel\n' ...
    '    send(SIDE_CANCEL, RightArmMano);  %% rightSide.phase = S_IDLE\n' ...
    'end\n' ...
    'if reqBowCancel\n' ...
    '    send(BOW_CANCEL, Bow);            %% manoClimb = MC_IDLE\n' ...
    'end\n' ...
    'if reqArmsReturn\n' ...
    '    send(ARMS_RETURN, ArmGesture);    %% phase = A_RETURNING\n' ...
    'end\n' ...
    'if reqArmsIdle\n' ...
    '    send(ARMS_IDLE, ArmGesture);      %% phase = A_IDLE\n' ...
    'end\n' ...
    'if reqSideStart\n' ...
    '    send(MANO_START, RightArmMano);   %% rightSide.phase = S_ARM_UP\n' ...
    'end\n' ...
    'if reqBowStart\n' ...
    '    send(BOW_START, Bow);             %% manoClimbStart()\n' ...
    'end\n' ...
    'updateArmMotors();          %% every 10 ms: angle law, limits, switches, ramp\n' ...
    'send(TICK, ArmGesture);     %% armsService()\n' ...
    'climbService();             %% how a climb run to a switch ended\n' ...
    'send(TICK, Bow);            %% manoClimbService()\n' ...
    'send(TICK, RightArmMano);   %% servosService() -> sideService(rightSide)\n' ...
    'writeOutputs();             %% pins -> outputs']);
end

function s = buildArmGesture(ch, o)
% The arms' phase (armsService 1201-1246). Only "d" (A_RETURNING) touches the mano.
s = addState(ch, 'ArmGesture', 'ArmGesture', [o(1) o(2) 900 480]);
idle = addState(s, 'IDLE', sprintf('IDLE\nen: armPhase = A_IDLE;'), [o(1)+60 o(2)+140 200 80]);
ret  = addState(s, 'RETURNING', sprintf('RETURNING\nen: armPhase = A_RETURNING;'), [o(1)+560 o(2)+140 240 80]);
addDefault(s, idle, [o(1)+160 o(2)+90]);
t = addTrans(s, idle, ret, 'ARMS_RETURN', 1, 11, [o(1)+430 o(2)+95]);
placeLabel(t, o + [370 100]);                       % under the arc, off the note
t = addTrans(s, ret, idle, 'ARMS_IDLE', 9, 3, []);
placeLabel(t, o + [380 163]);
t = addTrans(s, ret, idle, sprintf('TICK[armsStopped()]\n{restAtStart(LEFT); restAtStart(RIGHT);\nemit(EV_ARMS_DONE, 0, 0);}'), ...
    7, 5, [o(1)+430 o(2)+300]);
placeLabel(t, o + [330 310]);                       % just under its arc
addNote(s, [o(1)+40 o(2)+30 820 50], sprintf([ ...
    'armsService(): "d" / "stop" sends both arms back (A_RETURNING); when both have\n' ...
    'arrived they are switched off and the phase is A_IDLE again. "estop" and "rs" set A_IDLE.\n' ...
    'The "u" gesture (A_LEFT_UP ... A_HOLD_RIGHT) is not in the chart.']));
end

function s = buildBow(ch, o)
% manoClimbService (1878-1915): the bow, for a mano and for the Climb button.
s = addState(ch, 'Bow', 'Bow', [o(1) o(2) 1700 1000]);
idle = addState(s, 'IDLE', sprintf('IDLE\nen: manoClimb = MC_IDLE;\non TICK: bowAlone = false;'), ...
    [o(1)+40 o(2)+400 240 100]);
bowing = addState(s, 'BOWING', 'BOWING', [o(1)+440 o(2)+110 1220 760]);
up = addState(bowing, 'UP', sprintf('UP\nen:\nmanoClimb = MC_UP;\nmanoClimbAt = nowMs;'), ...
    [o(1)+490 o(2)+230 230 110]);
top = addState(bowing, 'TOP_WAIT', sprintf('TOP_WAIT\nen:\nmanoClimb = MC_TOP_WAIT;\nmanoClimbAt = nowMs;'), ...
    [o(1)+1330 o(2)+230 260 110]);
down = addState(bowing, 'DOWN', sprintf('DOWN\nen: manoClimb = MC_DOWN;'), ...
    [o(1)+1330 o(2)+690 260 100]);
addDefault(s, idle, [o(1)+160 o(2)+360]);
% start: the run UP began, or the TOP switch was pressed already
j0 = addJunction(s, [o(1)+360 o(2)+285]);
addTrans(s, idle, j0, 'BOW_START', 1, 7, []);
t = addTrans(s, j0, up, '[bowGoesUp]', 3, 9, []);
placeLabel(t, o + [390 293]);                       % between the junction and UP
addTrans(s, j0, top, '[~bowGoesUp]', 0, 11, [o(1)+930 o(2)+80]);
% the mano was stopped (its side is idle): the climb's run UP holds there
addTrans(s, bowing, idle, sprintf('TICK[~bowAlone && sidePhase == S_IDLE]\n{manoStoppedHold();}'), ...
    8, 5, [o(1)+330 o(2)+700]);
addTrans(s, bowing, idle, 'BOW_CANCEL', 9, 3, [o(1)+360 o(2)+470]);
% UP: the run ends at TOP, early (a guard stopped it) or after 60 s
ju = addJunction(bowing, [o(1)+930 o(2)+285]);
t = addTrans(bowing, up, ju, 'TICK[climbRunDir >= 0 || elapsedMs(manoClimbAt) >= MANO_CLIMB_UP_MAX_MS]', 3, 9, []);
placeLabel(t, o + [480 360]);                       % under UP, off the junction's branches
t1 = addTrans(bowing, ju, top, sprintf('[climbRunDir < 0]\n{climbHoldHere();\nemitWho(EV_BOW_NO_TOP);}'), ...
    1, 10, [o(1)+1130 o(2)+175]);
t2 = addTrans(bowing, ju, top, sprintf('[topSamples >= SWITCH_SURE || topIn]\n{emitWho(EV_BOW_AT_TOP);}'), 3, 9, []);
t3 = addTrans(bowing, ju, top, sprintf('{emitWho(EV_BOW_STOPPED_EARLY);}'), 5, 8, [o(1)+1130 o(2)+400]);
t1.ExecutionOrder = 1;  t2.ExecutionOrder = 2;  t3.ExecutionOrder = 3;   % first true branch wins
placeLabel(t1, o + [1060 205]);                     % inside the upper arc
placeLabel(t2, o + [1000 296]);                     % between the straight branch and the lower arc
% TOP_WAIT: 3 s, then DOWN (or stay off if the way down is refused)
jt = addJunction(bowing, [o(1)+1460 o(2)+530]);
addTrans(bowing, top, jt, sprintf('TICK[elapsedMs(manoClimbAt) >= MANO_CLIMB_TOP_MS]\n{manoClimbAt = nowMs;\ndownOk = climbStartDown();}'), 6, 0, []);
t4 = addTrans(bowing, jt, down, sprintf('[downOk]\n{emitWho(EV_BOW_GOING_DOWN);}'), 6, 0, []);
t5 = addTrans(s, jt, idle, '{bowCouldNotGoDown();}', 9, 2, [o(1)+870 o(2)+455]);
placeLabel(t5, o + [1250 497]);                    % next to its junction, clear of the DOWN labels
t4.ExecutionOrder = 1;  t5.ExecutionOrder = 2;
% DOWN: ends at BOTTOM (or a guard), or after 60 s
addTrans(s, down, idle, sprintf(['TICK[climbRunDir > 0 && elapsedMs(manoClimbAt) >= MANO_CLIMB_DOWN_MAX_MS]\n' ...
    '{climbHoldHere();\nemitWho(EV_BOW_NO_BOTTOM);}']), 7, 6, [o(1)+800 o(2)+840]);
t = addTrans(s, down, idle, 'TICK[climbRunDir <= 0]', 9, 4, [o(1)+860 o(2)+740]);
placeLabel(t, o + [1150 622]);
addData(s, 'downOk', 'Local', 'boolean', '1', '0');
addNote(s, [o(1)+40 o(2)+20 1600 60], sprintf([ ...
    'manoClimbService(): the bow. UP to the TOP switch (D15), 3 s at the top, DOWN to the BOTTOM switch (D14).\n' ...
    'Every run starts at 5 %% because of the line-827 int16 overflow (positionSpeed). The same bow serves a mano\n' ...
    'and the Climb button (bowAlone = true: its lines say "CLIMB:" instead of "MANO:").']));
end

function s = buildRightArmMano(ch, o)
% sideService(rightSide) (1969-2111): the mano of the right arm.
% Layout (28 Nov evening): the main path runs clockwise, IDLE -> ARM_UP ->
% TOP_PAUSE -> ELBOW_DOWN -> ARM_DOWN -> (CLIMB_WAIT) -> IDLE; the failure
% junction sits in the free strip under ARM_MOVING, and every label is
% placed by hand (placeLabel) so no text lies on a box or on other text.
% Only positions changed - the labels, guards, actions and orders did not.
s = addState(ch, 'RightArmMano', 'RightArmMano', [o(1) o(2) 1600 1400]);
mano = addState(s, 'MANO', 'MANO', [o(1)+40 o(2)+90 1500 940]);
moving = addState(mano, 'ARM_MOVING', 'ARM_MOVING', [o(1)+200 o(2)+150 700 740]);
armUp = addState(moving, 'ARM_UP', sprintf('ARM_UP\nen: sidePhase = S_ARM_UP;'), [o(1)+250 o(2)+200 260 90]);
elbowDown = addState(moving, 'ELBOW_DOWN', sprintf('ELBOW_DOWN\nen: sidePhase = S_ELBOW_DOWN;'), [o(1)+250 o(2)+400 260 90]);
armDown = addState(moving, 'ARM_DOWN', sprintf('ARM_DOWN\nen: sidePhase = S_ARM_DOWN;'), [o(1)+250 o(2)+650 260 90]);
topPause = addState(mano, 'TOP_PAUSE', sprintf('TOP_PAUSE\nen: sidePhase = S_TOP_PAUSE;'), [o(1)+1150 o(2)+200 300 90]);
climbWait = addState(mano, 'CLIMB_WAIT', sprintf('CLIMB_WAIT\nen: sidePhase = S_CLIMB_WAIT;'), [o(1)+1150 o(2)+600 300 90]);
idle = addState(s, 'IDLE', sprintf('IDLE\nen: sidePhase = S_IDLE;'), [o(1)+600 o(2)+1140 260 90]);
addDefault(s, idle, [o(1)+730 o(2)+1095]);
% start and cancel (the work is done by the command functions in LoopPass)
t = addTrans(s, idle, armUp, 'MANO_START', 8, 10, [o(1)+15 o(2)+900]);
placeLabel(t, o + [50 560]);
t = addTrans(s, mano, idle, 'SIDE_CANCEL', 6, 1, []);
placeLabel(t, o + [825 1075]);
% the shoulder's angle move was aborted -> sideFailed()
jf = addJunction(mano, [o(1)+550 o(2)+960]);
t = addTrans(mano, moving, jf, sprintf('TICK[armFailed()]\n{failDest = sideFailed();}'), 6, 0, []);
placeLabel(t, o + [565 898]);
t = addTrans(mano, jf, armDown, '[failDest == S_ARM_DOWN]', 9, 9, [o(1)+190 o(2)+900]);
placeLabel(t, o + [240 942]);
t = addTrans(s, jf, idle, '[failDest == S_IDLE]', 6, 11, []);
placeLabel(t, o + [447 1040]);
t = addTrans(mano, jf, climbWait, '[failDest == S_CLIMB_WAIT]', 3, 5, [o(1)+1000 o(2)+950]);
placeLabel(t, o + [727 938]);
% ARM_UP -> TOP_PAUSE when the ramp is over and elbow + wrist are up
ju = addJunction(moving, [o(1)+760 o(2)+245]);
t = addTrans(moving, armUp, ju, sprintf('TICK\n{armUpReady = armUpStep(nowMs);}'), 3, 9, []);
placeLabel(t, o + [525 252]);
t = addTrans(mano, ju, topPause, sprintf('[armUpReady]\n{sideMark = nowMs;}'), 3, 9, []);
placeLabel(t, o + [935 252]);
% TOP_PAUSE (3 s, no guard) -> ELBOW_DOWN: the wrist goes back first
t = addTrans(mano, topPause, elbowDown, sprintf(['TICK[u32(nowMs - sideMark) >= MANO_TOP_PAUSE_MS]\n' ...
    '{servoTarget(WRIST) = SERVO_REST(WRIST);\nemit(EV_MANO_WRIST_BACK, 0, 0);}']), 7, 3, [o(1)+840 o(2)+420]);
placeLabel(t, o + [915 430]);
% ELBOW_DOWN -> ARM_DOWN once the wrist is back: elbow back, the arm's ramp down
je = addJunction(moving, [o(1)+380 o(2)+565]);
t = addTrans(moving, elbowDown, je, sprintf('TICK\n{wristBack = manoSweep(nowMs);}'), 6, 0, []);
placeLabel(t, o + [392 508]);
t = addTrans(moving, je, armDown, sprintf(['[wristBack]\n{servoTarget(ELBOW) = SERVO_REST(ELBOW);\n' ...
    'manoRampStart(R_START_DEG, MANO_ARM_DOWN_DEG_S);}']), 6, 0, []);
placeLabel(t, o + [392 585]);
% ARM_DOWN -> back at the start: wait for the climb, or idle
jd1 = addJunction(moving, [o(1)+380 o(2)+845]);
jd2 = addJunction(mano, [o(1)+1000 o(2)+845]);
t = addTrans(moving, armDown, jd1, sprintf('TICK\n{armDownDone = armDownStep(nowMs);}'), 6, 0, []);
placeLabel(t, o + [392 758]);
t = addTrans(mano, jd1, jd2, sprintf(['[armDownDone]\n{restAtStart(RIGHT); manoServosToRest();\n' ...
    'emit(EV_SIDE_BACK_AT_START, 0, 0);}']), 3, 9, []);
placeLabel(t, o + [640 793]);
t6 = addTrans(mano, jd2, climbWait, sprintf('[manoClimb ~= MC_IDLE]\n{emit(EV_MANO_ARM_DONE_WAIT, 0, 0);}'), 0, 9, [o(1)+1030 o(2)+690]);
placeLabel(t6, o + [1035 765]);
t7 = addTrans(s, jd2, idle, '', 6, 3, [o(1)+1010 o(2)+1110]);
t6.ExecutionOrder = 1;  t7.ExecutionOrder = 2;
% CLIMB_WAIT -> IDLE when the bow is over
t = addTrans(s, climbWait, idle, sprintf('TICK[manoClimb == MC_IDLE]\n{emit(EV_MANO_DONE, 0, 0);}'), 3, 4, [o(1)+1510 o(2)+1080]);
placeLabel(t, o + [1150 1060]);
addData(s, 'failDest', 'Local', 'double', '1', '0');
addData(s, 'armUpReady', 'Local', 'boolean', '1', '0');
addData(s, 'wristBack', 'Local', 'boolean', '1', '0');
addData(s, 'armDownDone', 'Local', 'boolean', '1', '0');
addNote(s, [o(1)+40 o(2)+15 1500 60], sprintf([ ...
    'sideService(rightSide): the MANO. ARM_UP: the shoulder''s target rises at 30 deg/s to 120 deg under the 35 %% hold cap,\n' ...
    'the elbow bends past 40 deg, then the wrist turns. TOP_PAUSE 3 s. ELBOW_DOWN: wrist back. ARM_DOWN: elbow back, the target\n' ...
    'slides down at 6 deg/s. CLIMB_WAIT: until the bow is over. A failed shoulder move (any guard) -> sideFailed().']));
end


% =====================================================================
%  THE CONSTANTS (all from fw_params, except the chart's bookkeeping)
% =====================================================================

function K = constantsFrom(P)
K = struct('name', {}, 'value', {});
    function add(name, value)
        K(end + 1) = struct('name', name, 'value', value);
    end
fromP = {'ARM_INITIAL_DEG', 'R_START_DEG', 'MANO_ARM_SPEED', 'MANO_ARM_UP_DEG_S', 'MANO_ARM_DOWN_DEG_S', ...
    'MANO_ELBOW_FROM_DEG', 'MANO_LEAD_DEG', 'MANO_LAG_MS', 'defaultSpeed', 'returnSpeed', 'rampStep', ...
    'limitsOn', 'climbSpeed', 'climbReturnSpeed', 'CLIMB_RUN_DEG', 'C_ENC_SILENT_MS', 'SWITCH_SURE', ...
    'SWITCH_BACKOFF_DEG', 'PWM_STEPS', 'RAMP_INTERVAL_MS', 'POS_KP', 'POS_MIN_SPEED', 'POS_TOLERANCE', ...
    'HOLD_KP', 'HOLD_KI', 'HOLD_I_ZONE', 'HOLD_STUCK_MS', 'HOLD_MAX_SPEED', 'POS_RUNAWAY_DEG', ...
    'POS_STALL_MS', 'ENC_SILENT_OUT', 'ENC_SILENT_MS', 'C_PROGRESS_COUNTS', 'MANO_HOLD_MAX', ...
    'LIMIT_HOLD_MARGIN', 'MANO_TOP_PAUSE_MS', 'MANO_CLIMB_TOP_MS', 'MANO_CLIMB_UP_MAX_MS', ...
    'MANO_CLIMB_DOWN_MAX_MS', 'LEFT_REST_ANGLE', 'RIGHT_REST_ANGLE', 'WRIST_REST_ANGLE', ...
    'MANO_SWEEP_MS', 'MANO_SWEEP_BACK_MS', 'CLIMB_BOTTOM_WINDOW_DEG', 'CLIMB_REST_WINDOW_DEG', ...
    'MANO_PROGRESS_DEG', 'MANO_LAG_GAP_DEG', 'MANO_RAMP_EXTRA_MS', 'MANO_END_TOL_FACTOR', ...
    'MANO_ADV_DIVISOR', 'MANO_RAMPMS_FACTOR', 'SILENT_COUNT_BAND', 'MANO_SILENT_COUNT_BAND', ...
    'SWITCH_SAMPLES_MAX', 'C_RATE_MS', 'C_MAX_DEG_S', 'C_EASE', 'C_MAX_COUNTS_DIV', 'C_MAX_COUNTS_ADD', ...
    'C_RATE_RESTART', 'SERVO_LIB_MIN_PULSE_WIDTH', 'SERVO_LIB_MAX_PULSE_WIDTH', ...
    'MC_IDLE', 'MC_UP', 'MC_TOP_WAIT', 'MC_DOWN'};
for i = 1:numel(fromP)
    add(fromP{i}, P.(fromP{i}));
end
% enum SidePhase (118) and ArmPhase (116): the values the chart uses
for nm = {'S_IDLE', 'S_ARM_UP', 'S_TOP_PAUSE', 'S_ELBOW_DOWN', 'S_ARM_DOWN', 'S_CLIMB_WAIT'}
    add(nm{1}, double(P.SidePhase.(nm{1})));
end
for nm = {'A_IDLE', 'A_RETURNING'}
    add(nm{1}, double(P.ArmPhase.(nm{1})));
end
add('MANO_UP_DEG', P.rightSide.upDeg);               % rightSide's upDeg (1717)
% the motor table (532-537): one element per motor, LEFT RIGHT CLIMB
mt = [P.motor.left, P.motor.right, P.motor.climb];
add('M_CH_FWD', double([mt.chFwd]));
add('M_CH_REV', double([mt.chRev]));
add('M_INVERT', logical([mt.invert]));
add('M_ENC_INVERT', logical([mt.encInvert]));
add('M_COUNTS_PER_DEG', single([mt.countsPerDeg]));
add('M_MIN_DEG', single([mt.minDeg]));
add('M_MAX_DEG', single([mt.maxDeg]));
% the mano servo table (1592-1597) and which Servo object drives which
% output pin: slot 1 = D26, 2 = D8, 3 = D27 (0 = not an output of the chart)
outPins = [26 8 27];
names = fieldnames(P.servoObj);
slotOf = struct();
slotMin = zeros(1, 3);  slotMax = zeros(1, 3);  driven = zeros(1, 3);
for i = 1:numel(names)
    so = P.servoObj.(names{i});
    sl = find(outPins == so.pin);
    if isempty(sl), sl = 0; end
    slotOf.(names{i}) = sl;
    if sl > 0
        driven(sl) = driven(sl) + 1;
        slotMin(sl) = so.minUs;  slotMax(sl) = so.maxUs;
    end
end
assert(all(driven == 1), 'build_alzona_controller: each output pin must have exactly one Servo object.');
% servosSetup() (2623-2644): which Servo objects are attached at boot
attached = struct('leftServo', P.LEFT_SERVO_PIN >= 0, 'rightServo', logical(P.RIGHT_ELBOW_ON), ...
    'rightElbowServo', true, 'rightWristServo', P.RIGHT_WRIST_PIN >= 0, 'wristServo', P.WRIST_SERVO_PIN >= 0);
slotAttach = false(1, 3);
for i = 1:numel(names)
    sl = slotOf.(names{i});
    if sl > 0, slotAttach(sl) = attached.(names{i}); end
end
ms = P.manoServos;
add('SERVO_REST', double([ms.rest]));
add('SERVO_UP', double([ms.up]));
add('MANO_SLOT', arrayfun(@(s) slotOf.(s.servoName), ms));
add('LEFT_SERVO_SLOT', slotOf.leftServo);
add('RIGHT_SERVO_SLOT', slotOf.rightServo);
add('WRIST_SERVO_SLOT', slotOf.wristServo);
add('SLOT_MIN_US', slotMin);
add('SLOT_MAX_US', slotMax);
add('SLOT_ATTACH', slotAttach);
add('ELBOW', P.MANO_ELBOW + 1);                      % index in manoServos (MANO_ELBOW + 1)
add('WRIST', P.MANO_WRIST + 1);
% the chart's bookkeeping
add('LEFT', 1);  add('RIGHT', 2);  add('CLIMB', 3);
add('EV_MAX', 16);
E = sf_event_codes(P);
for i = 1:height(E)
    if E.name(i) ~= "UNKNOWN", add(char("EV_" + E.name(i)), E.code(i)); end
end
C = sf_command_code();
for nm = fieldnames(C).'
    add(['CMD_' nm{1}], C.(nm{1}));
end
% the proposed fix of line 827 (spec/finding_climb_speed_overflow.md):
%   int spd = (int)min(aerr * POS_KP, 100.0f);   -- not in the .ino, so OFF
add('FIX_CLIMB_OVERFLOW', false);
add('FIX_SPD_CAP', single(100));
end


% =====================================================================
%  SMALL HELPERS FOR THE STATEFLOW API
% =====================================================================

function d = addData(parent, name, scope, type, sz, init)
d = Stateflow.Data(parent);
d.Name = name;
d.Scope = scope;
d.DataType = type;
d.Props.Array.Size = sz;
if ~isempty(init), d.Props.InitialValue = init; end
end

function s = addState(parent, name, label, pos)
s = Stateflow.State(parent);
s.Name = name;
s.LabelString = label;
s.Position = pos;
end

function j = addJunction(parent, center)
j = Stateflow.Junction(parent);
j.Position.Center = center;
j.Position.Radius = 7;
end

function t = addTrans(parent, src, dst, label, srcClock, dstClock, mid)
t = Stateflow.Transition(parent);
t.Source = src;
t.Destination = dst;
t.SourceOClock = srcClock;
t.DestinationOClock = dstClock;
if ~isempty(mid), t.MidPoint = mid; end
t.LabelString = label;
end

function placeLabel(t, xy)
% Put a transition's label with its top-left corner at xy (chart
% coordinates), where it does not lie on a box or on another label.
p = t.LabelPosition;
t.LabelPosition = [xy(1) xy(2) p(3) p(4)];
end

function t = addDefault(parent, dst, from)
t = Stateflow.Transition(parent);
t.Destination = dst;
t.DestinationOClock = 0;
t.SourceEndpoint = from;
t.MidPoint = [from(1), from(2) + 10];
end

function a = addNote(parent, pos, txt)
a = Stateflow.Annotation(parent);
a.Text = char(txt);
a.Position = pos;

end

function f = addFunction(parent, fn, pos)
f = Stateflow.EMFunction(parent);
f.Position = pos;
f.LabelString = fn.signature;
f.Script = fn.code;
for i = 1:size(fn.types, 1)
    d = f.find('-isa', 'Stateflow.Data', 'Name', fn.types{i, 1});
    if isempty(d)
        error('build_alzona_controller:arg', 'Argument %s of %s not found.', fn.types{i, 1}, fn.signature);
    end
    d(1).DataType = fn.types{i, 2};
end
end

function [funcs, group, parentName] = readChartSource(file)
% Split a chart_src file into its functions: each one starts at a line
% "function ..." and ends before the next one.
txt = fileread(file);
lines = splitlines(string(txt));
group = "";  parentName = "";
g = lines(startsWith(lines, "%#group "));
if ~isempty(g), group = strtrim(extractAfter(g(1), "%#group ")); end
p = lines(startsWith(lines, "%#parent "));
if ~isempty(p), parentName = strtrim(extractAfter(p(1), "%#parent ")); end
starts = find(startsWith(lines, "function "));
funcs = struct('signature', {}, 'code', {}, 'types', {});
for i = 1:numel(starts)
    if i < numel(starts), stop = starts(i + 1) - 1; else, stop = numel(lines); end
    chunk = lines(starts(i):stop);
    while ~isempty(chunk) && strlength(strtrim(chunk(end))) == 0
        chunk(end) = [];
    end
    sig = strtrim(extractAfter(chunk(1), "function "));
    types = cell(0, 2);
    tl = chunk(startsWith(strtrim(chunk), "%#types "));
    if ~isempty(tl)
        toks = split(strtrim(extractAfter(strtrim(tl(1)), "%#types ")));
        for k = 1:numel(toks)
            kv = split(toks(k), "=");
            types(end + 1, :) = {char(kv(1)), char(kv(2))}; %#ok<AGROW>
        end
    end
    funcs(end + 1) = struct('signature', char(sig), 'code', char(strjoin(chunk, newline)), 'types', {types}); %#ok<AGROW>
end
end
