%#group Pass start, typed commands, outputs (setup 2999-3011, serial 2779-2936)
% Source of chart MATLAB functions (see arithmetic.m for how it is used).
% A typed line reaches the chart as a number on the input "cmd"
% (stateflow/sf_command_code.m). The functions below do what the firmware
% does with it. They do NOT change the state machines themselves: they set
% a request (reqSideStart, reqBowCancel, ...) and the LoopPass state sends
% the matching event to the state machine right after, in the same pass.

function passStart()
% Start of one loop() pass: millis() and the sensors.
nowMs = t_ms;                          % millis() of this pass (input t_ms)
encRaw(LEFT) = encLeft;                % encoder totals since power-on
encRaw(RIGHT) = encRight;
encRaw(CLIMB) = encClimb;
topIn = topPressed ~= 0;               % digitalRead(LIMIT_TOP_PIN) == LOW
bottomIn = bottomPressed ~= 0;         % digitalRead(LIMIT_BOTTOM_PIN) == LOW
evN = 0;                               % no line printed yet in this pass
for i = 1:EV_MAX
    evCode(i) = 0;
    evV1(i) = 0;
    evV2(i) = 0;
end
reqSideStart = false;
reqSideCancel = false;
reqBowStart = false;
reqBowCancel = false;
reqArmsReturn = false;
reqArmsIdle = false;
if ~setupDone
    setupFirmware();
end

function setupFirmware()
% setup() (2999-3011), once, in the first pass.
setupDone = true;
for k = 1:3                            % encCount[] = 0 at power-on:
    encOffset(k) = -encRaw(k);         % "where they are now = 0 deg"
end
% servosSetup() (2623-2644): attach the servos and put them at rest
for p = 1:3
    if SLOT_ATTACH(p)
        pinAttached(p) = true;
    end
end
servoWriteSlot(LEFT_SERVO_SLOT, LEFT_REST_ANGLE);
servoWriteSlot(RIGHT_SERVO_SLOT, RIGHT_REST_ANGLE);
manoServosToRest();
servoWriteSlot(WRIST_SERVO_SLOT, WRIST_REST_ANGLE);
emit(EV_SETUP, 0, 0);                  % the boot text (one event for all of it)

function serialService()
% serialService (2927-2936) -> runLine (2884-2925): run the typed line.
if cmd == CMD_MANO
    startSide();
elseif cmd == CMD_CLIMB
    climbCommand();
elseif cmd == CMD_STOP
    stopCommand();
elseif cmd == CMD_ESTOP
    estopCommand();
elseif cmd == CMD_CSTOP
    cstopCommand();
elseif cmd == CMD_CH
    chCommand();
elseif cmd == CMD_RS
    rsCommand();
end

function startSide()
% "mano": startSide(rightSide) (1917-1941).
if armPhase ~= A_IDLE
    emit(EV_BUSY_D, 0, 0);             % "Busy - send d to stop first"
    return
end
if sidePhase ~= S_IDLE
    emit(EV_ALREADY, 0, 0);            % "Already doing that"
    return
end
% (the left side, the high five, is always idle in the chart)
if climbRunDir ~= 0 || manoClimb ~= MC_IDLE   % (1924) the climb is busy
    emit(EV_BUSY_CLIMB, 0, 0);
    return
end
emit(EV_MANO_START, 0, 0);             % "MANO: arm up with the elbow - and the climb up ..."
manoRampStart(MANO_UP_DEG, MANO_ARM_UP_DEG_S);
reqSideStart = true;                   % rightSide.phase = S_ARM_UP
bowAlone = false;                      % (1932) this bow is the mano's
manoClimbStart();

function manoClimbStart()
% manoClimbStart (1865-1873): the bow begins with the climb's run UP.
reqBowStart = true;
bowGoesUp = climbStartUp();
if ~bowGoesUp                          % TOP switch pressed already
    emitWho(EV_BOW_TOP_ALREADY);
end

function climbCommand()
% "climb" (2810-2836): the Climb button's bow, with no arm.
if manoClimb ~= MC_IDLE && bowAlone
    emit(EV_ALREADY, 0, 0);
    return
end
if manoClimb ~= MC_IDLE || sidePhase ~= S_IDLE
    emit(EV_BUSY_MANO, 0, 0);          % "Busy - the mano is running, wait ..."
    return
end
bowAlone = true;
emit(EV_CLIMB_BOW_START, 0, 0);        % "CLIMB: up to the TOP switch, 3 s, down ..."
manoClimbStart();

function takeClimbFromBow()
% (2817-2825) any other climb command takes the climb from the bow.
if manoClimb ~= MC_IDLE
    reqBowCancel = true;               % manoClimb = MC_IDLE
    bowAlone = false;
    climbHoldHere();
end

function stopCommand()
% "d", "x", "stop", "home": armsCommand('d') (1171-1177).
cancelServoMoves();
bothToStart();
climbHoldHere();                       % the climb holds, it does not drop
reqArmsReturn = true;                  % phase = A_RETURNING
emit(EV_STOP, 0, 0);

function estopCommand()
% "estop" (armLine): every servo show cancelled, then emergencyStop().
cancelServoMoves();
reqArmsIdle = true;                    % phase = A_IDLE
emergencyStop();

function cstopCommand()
% "cs" / "cstop" (climbLine 2802-2882).
takeClimbFromBow();
C = CLIMB;
if ~m_posMode(C) && m_current(C) == 0 && m_target(C) == 0
    emit(EV_CLIMB_ALREADY_STOPPED, 0, 0);
    return
end
goToAngle(C, motorAngle(C), climbSpeed);
emit(EV_CLIMB_STOPPED_HOLD, 0, 0);

function chCommand()
% "ch" (climbLine 2802-2882): DOWN until the BOTTOM switch, then motor off.
takeClimbFromBow();
C = CLIMB;
if goToAngle(C, motorAngle(C) + CLIMB_RUN_DEG, climbReturnSpeed)
    climbRunDir = 1;
elseif climbRestsOnBottom()
    stopMotor(C);
else
    emit(EV_CH_BOTTOM_AWAY, 0, 0);
end

function rsCommand()
% "rs": armWordCommand(rightMotor, "s") (2734-2777): stop, back to 0.
cancelServoMoves();
reqArmsIdle = true;                    % phase = A_IDLE
emit(EV_RS_STOP, 0, 0);                % "> Right stop, returning to initial angle"
goToAngle(RIGHT, R_START_DEG, returnSpeed);

function cancelServoMoves()
% cancelServoMoves (2600-2621).
reqSideCancel = true;                  % rightSide.phase = S_IDLE
servoWriteSlot(LEFT_SERVO_SLOT, LEFT_REST_ANGLE);     % servoPose()
servoWriteSlot(RIGHT_SERVO_SLOT, RIGHT_REST_ANGLE);
servoWriteSlot(WRIST_SERVO_SLOT, WRIST_REST_ANGLE);
manoServosToRest();
% (2613-2620) the Climb button's bow ends too (a mano's bow is ended
% by manoClimbService, later in this pass, because the side is idle)
if bowAlone && manoClimb ~= MC_IDLE
    if climbRunDir < 0
        climbHoldHere();
    end
    reqBowCancel = true;
    bowAlone = false;
end
% NOT touched here: the motors and manoRamping.

function bothToStart()
% bothToStart (1138-1141).
goToAngle(LEFT, ARM_INITIAL_DEG, returnSpeed);
goToAngle(RIGHT, R_START_DEG, returnSpeed);

function writeOutputs()
% What the pins do after this pass, and the chart's inside for the test.
dutyRight = dutyOf(RIGHT);
dutyClimb = dutyOf(CLIMB);
usD26 = pinOut(1);
usD8 = pinOut(2);
usD27 = pinOut(3);
for i = 1:EV_MAX
    eventCodes(i) = evCode(i);
    eventV1(i) = evV1(i);
    eventV2(i) = evV2(i);
end
L = LEFT;  R = RIGHT;  C = CLIMB;
x = zeros(1, 68);
x(1) = double(m_holdI(R));       x(2) = double(m_holdI(C));
x(3) = double(m_posTarget(R));   x(4) = double(m_posTarget(C));
x(5) = double(m_holdI(L));       x(6) = double(m_posTarget(L));
x(7) = m_current(L);   x(8) = m_current(R);   x(9) = m_current(C);
x(10) = m_target(L);   x(11) = m_target(R);   x(12) = m_target(C);
x(13) = double(m_posMode(L));    x(14) = double(m_posMode(R));    x(15) = double(m_posMode(C));
x(16) = double(m_posReached(L)); x(17) = double(m_posReached(R)); x(18) = double(m_posReached(C));
x(19) = climbRunDir;   x(20) = double(bowAlone);   x(21) = double(manoRamping);
x(22) = topSamples;    x(23) = bottomSamples;      x(24) = double(climbOnBottom);
x(25) = servoPos(1);   x(26) = servoPos(2);        x(27) = servoPos(3);
x(28) = servoTarget(1); x(29) = servoTarget(2);    x(30) = servoTarget(3);
x(31) = double(manoTarget);
x(32) = readCount(R);  x(33) = readCount(C);
x(34) = m_silentSince(R);  x(35) = m_silentSince(C);
x(36) = m_maxSinceMs(R);   x(37) = m_maxSinceMs(C);
x(38) = cProgCount;    x(39) = cProgMs;
x(40) = rateAt;        x(41) = rateCount;          x(42) = rateRun;
x(43) = lastRampMs;
x(44) = m_lastMoveMs(R);      x(45) = m_lastMoveMs(C);
x(46) = m_moveStartCount(R);  x(47) = m_moveStartCount(C);
x(48) = m_moveStartOut(R);    x(49) = m_moveStartOut(C);
x(50) = manoClimbAt;   x(51) = double(manoLastAngle);  x(52) = manoLastMoveMs;
x(53) = double(m_posStartErr(R));  x(54) = double(m_posStartErr(C));
x(55) = m_lastCount(R);       x(56) = m_lastCount(C);
x(57) = m_posMaxSpeed(R);     x(58) = m_posMaxSpeed(C);
x(59) = sideMark;
x(60) = double(manoRampFrom); x(61) = double(manoRampTo);
x(62) = manoSweepAt;   x(63) = manoBackAt;
x(64) = double(m_atLimit(R)); x(65) = double(m_atLimit(C));
x(66) = encOffset(R);  x(67) = encOffset(C);
x(68) = evN;
for i = 1:68
    internals(i) = x(i);
end

function us = pinOut(slot)
%#types slot=double us=double
% The pulse on output slot (1 = D26, 2 = D8, 3 = D27), microseconds;
% -1 = the pin gives no pulses (servo not attached).
if pinAttached(slot)
    us = pinUs(slot);
else
    us = -1;
end
