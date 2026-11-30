%#group Angle law, every 10 ms (updateArmMotors 968-981, updatePosition 773-936)
% Source of chart MATLAB functions (see arithmetic.m for how it is used).
% The motor control of the firmware: goToAngle starts an angle move, then
% every 10 ms updatePosition works out the motor's target output, the
% limits and the climb's switches may cut it, and rampMotor slews the
% real output toward it by 3 % per tick.

function ok = goToAngle(k, deg, spd)
%#types k=double deg=single spd=double ok=boolean
% bool goToAngle(Motor &m, float deg, int spd) (710-752): start an angle move.
ok = false;
target = deg;
if limitsOn                                              % (711) soft limits
    target = fclamp(target, M_MIN_DEG(k), M_MAX_DEG(k));
end
s = spd;
if s < 0                                                 % (713) -1 = the default speed
    if target == 0
        s = returnSpeed;
    else
        s = defaultSpeed;
    end
end
here = motorAngle(k);                                    % (715)
if k == CLIMB                                            % (721-730) the climb's switches
    if target < here - POS_TOLERANCE && topIn && topSamples >= SWITCH_SURE
        emit(EV_TOP_REFUSE, 0, 0);                       % "cannot climb further"
        return
    end
    if target > here + POS_TOLERANCE && bottomIn && bottomSamples >= SWITCH_SURE
        emit(EV_BOTTOM_REFUSE, 0, 0);                    % "cannot go down further"
        return
    end
    climbRunDir = 0;                                     % (732)
end
if ~m_posMode(k)                                         % (734) kept if already in angle mode
    m_holdI(k) = single(0);
end
m_posMode(k) = true;
m_posReached(k) = false;
m_posTarget(k) = target;
m_posMaxSpeed(k) = max(iclamp(s, 0, 100), POS_MIN_SPEED);   % (738)
m_posStartErr(k) = abs(target - here);
m_lastCount(k) = readCount(k);
m_moveStartCount(k) = m_lastCount(k);
m_moveStartOut(k) = m_current(k);
m_silentSince(k) = 0;
m_lastMoveMs(k) = nowMs;
m_maxSinceMs(k) = nowMs;
if k == CLIMB                                            % (746)
    cProgCount = m_lastCount(k);
    cProgMs = m_lastMoveMs(k);
end
emit(EV_GOTO + k, double(target), m_posMaxSpeed(k));    % "> Right -> 120.0 deg at up to 8%"
ok = true;

function spd = positionSpeed(aerr, maxSpd)
%#types aerr=single maxSpd=double spd=double
% Lines 827-828:  int spd = (int)(aerr * POS_KP);
%                 spd = constrain(spd, POS_MIN_SPEED, m.posMaxSpeed);
% "int" is 16 bits on the Mega: a climb run aims 100000 deg away, so
% (int)100000.0 = -31072 and constrain() gives POS_MIN_SPEED = 5 %
% (spec/finding_climb_speed_overflow.md). FIX_CLIMB_OVERFLOW = true runs the
% proposed fix instead:  int spd = (int)min(aerr * POS_KP, 100.0f);
x = aerr * POS_KP;
if FIX_CLIMB_OVERFLOW
    x = fmin2(x, FIX_SPD_CAP);
end
spd = iclamp(toInt(x), POS_MIN_SPEED, maxSpd);

function updatePosition(k)
%#types k=double
% void updatePosition(Motor &m) (773-936), every 10 ms tick.
if ~m_posMode(k)                                         % (774)
    return
end
% (775) leftHoldPaused is only set by the high five, which is not in the chart.
count = readCount(k);                                    % (777)
err = m_posTarget(k) - single(count) / M_COUNTS_PER_DEG(k);   % (778)
aerr = abs(err);
if ~m_posReached(k) && aerr <= POS_TOLERANCE             % (781-786) "reached ... (holding)"
    m_posReached(k) = true;
    emit(EV_REACHED + k, double(single(count) / M_COUNTS_PER_DEG(k)), 0);
end

% ---------------- HOLD: PI with gravity compensation (788-800)
if m_posReached(k)
    mano = (k == RIGHT) && sidePhase ~= S_IDLE;          % (789) a mano is running
    if mano
        cap = MANO_HOLD_MAX;                             % (790) 35 % during a mano
    else
        cap = HOLD_MAX_SPEED;                            % 60 % otherwise
    end
    out = m_holdI(k);                                    % (791)
    if aerr > POS_TOLERANCE                              % (792)
        iNew = fclamp(m_holdI(k) + err * HOLD_KI, single(-cap), single(cap));   % (793)
        out = iNew + err * HOLD_KP;                      % (794)
        if ~mano || abs(out) < cap                       % (795)
            m_holdI(k) = iNew;
        else
            out = m_holdI(k) + err * HOLD_KP;            % (796) no learning at the cap
        end
    end
    m_target(k) = iclamp(toInt(out), -cap, cap);         % (798)
    return
end

% ---------------- MOVING toward posTarget (802-935)
if aerr > m_posStartErr(k) + POS_RUNAWAY_DEG             % (802) runaway guard
    abortPosition(k, EV_ABORT_RUNAWAY);
    return
end
now = nowMs;                                             % (807)
if count ~= m_lastCount(k)                               % (808-811)
    m_lastCount(k) = count;
    m_lastMoveMs(k) = now;
end
stuck = u32(now - m_lastMoveMs(k)) > HOLD_STUCK_MS;      % (812)
slow = stuck;                                            % (813)
if k == CLIMB                                            % (814-819) real progress of the climb
    if err < 0
        toward = cProgCount - count;
    else
        toward = count - cProgCount;
    end
    if toward >= C_PROGRESS_COUNTS
        cProgCount = count;
        cProgMs = now;
    end
    slow = u32(now - cProgMs) > HOLD_STUCK_MS;
    stuck = slow;
end
if aerr < HOLD_I_ZONE || slow                            % (821-825) integral
    if k == CLIMB
        e = fclamp(err, -HOLD_I_ZONE, HOLD_I_ZONE);      % the climb: error clamped
    else
        e = err;                                         % the arms: not clamped
    end
    m_holdI(k) = fclamp(m_holdI(k) + e * HOLD_KI, single(-HOLD_MAX_SPEED), single(HOLD_MAX_SPEED));
end
spd = positionSpeed(aerr, m_posMaxSpeed(k));             % (827-828) 16-bit!
if err > 0                                               % (829) err == 0 -> -spd
    sspd = spd;
else
    sspd = -spd;
end
out = single(sspd) + m_holdI(k);
m_target(k) = iclamp(toInt(out), -HOLD_MAX_SPEED, HOLD_MAX_SPEED);   % (830)

if k == CLIMB                                            % (832-884) the yuko's speed limit
    climbSpeedLimit(count, err, spd, now);               % 2282fbf3: UP and DOWN
end
fullOut = HOLD_MAX_SPEED;                                % (901) the arms: 60 %
if k == CLIMB
    fullOut = climbPowerCap(err, spd);                   % (902-913) the climb's power cap
end
% ---------------- stall guard (915-924): no progress at full power
if k == CLIMB                                            % (919) the climb: push IN its direction
    if err < 0
        push = -m_current(k);
    else
        push = m_current(k);
    end
else
    push = abs(m_current(k));
end
if push < fullOut                                        % (920)
    m_maxSinceMs(k) = now;
end
if stuck && u32(now - m_maxSinceMs(k)) > POS_STALL_MS    % (921-924)
    abortPosition(k, EV_ABORT_STALL);
    return
end
% ---------------- encoder-silent guard (926-935)
if abs(count - m_moveStartCount(k)) <= SILENT_COUNT_BAND && ...
        m_posStartErr(k) >= HOLD_I_ZONE && ...
        abs(m_current(k) - m_moveStartOut(k)) >= ENC_SILENT_OUT
    if m_silentSince(k) == 0                             % (928)
        if now ~= 0
            m_silentSince(k) = now;
        else
            m_silentSince(k) = 1;
        end
    end
    if k == CLIMB
        silentMs = C_ENC_SILENT_MS;
    else
        silentMs = ENC_SILENT_MS;
    end
    if wrap32(now - m_silentSince(k)) >= silentMs        % (930)
        abortPosition(k, EV_ABORT_SILENT);
    end
else
    m_silentSince(k) = 0;                                % (934)
end

function c = climbMaxCounts()
%#types c=double
% const long C_MAX_COUNTS = (long)(C_MAX_DEG_S * m.countsPerDeg
%                                  * C_RATE_MS / 1000.0 + 0.5);   (853)
% worked out in 32-bit float from left to right, like on the Mega.
x = C_MAX_DEG_S * M_COUNTS_PER_DEG(CLIMB);
x = x * single(C_RATE_MS);
x = x / C_MAX_COUNTS_DIV;
x = x + C_MAX_COUNTS_ADD;
c = wrap32(double(fix(x)));

function climbSpeedLimit(count, err, spd, now)
%#types count=double err=single spd=double now=double
% The yuko's top speed (850-884). Every C_RATE_MS it looks how far the climb
% moved; faster than C_MAX_COUNTS toward the switch -> the push eases off
% by C_EASE. rateAt / rateCount / rateRun are the "static" variables of
% updatePosition() (855-857): set to 0 at power-on, kept between calls.
C = CLIMB;
maxCounts = climbMaxCounts();
if rateRun ~= m_moveStartCount(C) || wrap32(now - rateAt) > C_RATE_RESTART * C_RATE_MS   % (858)
    rateRun = m_moveStartCount(C);                       % (859) a new move, or a long gap
    rateAt = u32(now);
    rateCount = count;
elseif wrap32(now - rateAt) >= C_RATE_MS                 % (862)
    if err < 0                                           % (863) UP: the count falls
        moved = rateCount - count;
        easeTo = single(imin2(m_moveStartOut(C), 0)) + single(spd);   % (867)
        if moved > maxCounts && m_holdI(C) < easeTo      % (868)
            m_holdI(C) = fmin2(m_holdI(C) + C_EASE, easeTo);
            out = single(-spd) + m_holdI(C);
            m_target(C) = iclamp(toInt(out), -HOLD_MAX_SPEED, HOLD_MAX_SPEED);
        end
    else                                                 % (873) DOWN: the count rises
        moved = count - rateCount;
        if moved > maxCounts
            m_holdI(C) = fmax2(m_holdI(C) - C_EASE, single(-HOLD_MAX_SPEED));
            out = single(spd) + m_holdI(C);
            m_target(C) = iclamp(toInt(out), -HOLD_MAX_SPEED, HOLD_MAX_SPEED);
        end
    end
    rateAt = u32(now);                                   % (881)
    rateCount = count;
end

function fullOut = climbPowerCap(err, spd)
%#types err=single spd=double fullOut=double
% The climb's power cap (2282fbf3, 901-913): a climb run never pushes harder
% IN its direction than fullOut; going UP it may use at least the push the
% move started with (upCap). holdI is kept within fullOut - spd.
C = CLIMB;
upCap = imax2(climbSpeed, -imin2(m_moveStartOut(C), 0));   % (903)
if err < 0
    runSpd = upCap;
else
    runSpd = climbReturnSpeed;
end
fullOut = iclamp(runSpd, POS_MIN_SPEED, HOLD_MAX_SPEED);    % (904)
iCap = single(fullOut - spd);                               % (905)
if err < 0                                                  % (906-908)
    m_holdI(C) = fmax2(m_holdI(C), -iCap);
    m_target(C) = imax2(m_target(C), -fullOut);
else                                                        % (909-912)
    m_holdI(C) = fmin2(m_holdI(C), iCap);
    m_target(C) = imin2(m_target(C), fullOut);
end

function enforceLimits(k)
%#types k=double
% enforceLimits (948-965): the soft angle limits.
if ~limitsOn
    m_atLimit(k) = false;
    return
end
a = motorAngle(k);
if m_posMode(k)
    margin = LIMIT_HOLD_MARGIN;
else
    margin = single(0);
end
pastMax = a >= M_MAX_DEG(k) + margin && (m_target(k) > 0 || m_current(k) > 0);
pastMin = a <= M_MIN_DEG(k) - margin && (m_target(k) < 0 || m_current(k) < 0);
if pastMax || pastMin
    m_target(k) = 0;
    outputMotor(k, 0);
    if ~m_atLimit(k)
        emit(EV_AT_LIMIT + k, double(a), 0);
    end
    m_atLimit(k) = true;
elseif a > M_MIN_DEG(k) && a < M_MAX_DEG(k)
    m_atLimit(k) = false;
end

function enforceSwitches()
% enforceSwitches (656-706), climb only, every 10 ms tick after
% updatePosition and enforceLimits, before rampMotor. A switch is SURE
% after SWITCH_SURE (3) samples in a row (the debouncing).
k = CLIMB;
top = topIn;
bottom = bottomIn;
here = motorAngle(k);                                               % (661)
running = m_posMode(k) && ~m_posReached(k);                         % (662)
goingUp = m_target(k) < 0 || m_current(k) < 0 || ...
    (running && m_posTarget(k) < here - POS_TOLERANCE);             % (663-664)
goingDown = m_target(k) > 0 || m_current(k) > 0 || ...
    (running && m_posTarget(k) > here + POS_TOLERANCE);             % (665-666)
if top                                                              % (671-672) TOP latch:
    topSamples = min(topSamples + 1, SWITCH_SAMPLES_MAX);           % during a run UP a short
elseif ~(running && goingUp)                                        % release keeps the count
    topSamples = 0;
end
if bottom                                                           % (673)
    bottomSamples = min(bottomSamples + 1, SWITCH_SAMPLES_MAX);
else
    bottomSamples = 0;
end
if ~bottom                                                          % (674)
    climbOnBottom = false;
end
if topSamples == SWITCH_SURE                                        % (675) TOP is sure now
    emit(EV_TOP_STOP, 0, 0);
    if goingUp
        endMoveHere(k);
        if m_posMode(k)                                             % hold just below it
            m_posTarget(k) = m_posTarget(k) + SWITCH_BACKOFF_DEG;
        end
    end
end
if bottomSamples == SWITCH_SURE                                     % (682) BOTTOM is sure now
    emit(EV_BOTTOM_STOP, 0, 0);
    climbOnBottom = goingDown || ~m_posMode(k) || abs(here) < CLIMB_BOTTOM_WINDOW_DEG;   % (684)
    climbZeroHere(k);                                               % (685)
    if goingDown
        endMoveHere(k);
        if m_posMode(k)                                             % hold just above it
            m_posTarget(k) = m_posTarget(k) - SWITCH_BACKOFF_DEG;
        end
    end
end
if top                                                              % (693-697)
    if m_target(k) < 0
        m_target(k) = 0;
    end
    if m_current(k) < 0
        outputMotor(k, 0);
    end
    if m_holdI(k) < 0 && ~running
        m_holdI(k) = single(0);
    end
end
if bottom                                                           % (698-702)
    if m_target(k) > 0
        m_target(k) = 0;
    end
    if m_current(k) > 0
        outputMotor(k, 0);
    end
    if m_holdI(k) > 0
        m_holdI(k) = single(0);
    end
end

function updateArmMotors()
% updateArmMotors (968-981): called every pass, works every
% RAMP_INTERVAL_MS (10 ms). It re-bases on the pass that fires.
now = nowMs;
if u32(now - lastRampMs) < RAMP_INTERVAL_MS
    return
end
lastRampMs = now;
for k = 1:3                              % leftMotor, rightMotor, climbMotor
    updatePosition(k);
    enforceLimits(k);
    if k == CLIMB
        enforceSwitches();               % the limit switches win over everything
    end
    rampMotor(k);
end
