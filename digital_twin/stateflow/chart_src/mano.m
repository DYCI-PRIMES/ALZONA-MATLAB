%#group Mano servos and the arm's ramp (1680-1803)
% Source of chart MATLAB functions (see arithmetic.m for how it is used).
% The three mano servos are kept as arrays, index i = the firmware's
% manoServos[i-1]: ELBOW (D26), D27 (below the shoulder), WRIST (D8).
% servoPos is the angle written now, servoTarget where it sweeps to.
% The three output pins are "slots": 1 = D26, 2 = D8, 3 = D27.

function us = servoPulse(value, minUs, maxUs)
%#types value=double minUs=double maxUs=double us=double
% The pulse Servo::write(value) sets (Arduino Servo library, avr/Servo.cpp)
% for a servo attached with attach(pin, minUs, maxUs). Values below
% MIN_PULSE_WIDTH are angles: 0..180, then map() with whole-number division.
libMin = SERVO_LIB_MIN_PULSE_WIDTH;
libMax = SERVO_LIB_MAX_PULSE_WIDTH;
sMin = libMin - fix((libMin - minUs) / 4) * 4;      % attach() keeps it in steps of 4 us
sMax = libMax - fix((libMax - maxUs) / 4) * 4;
v = value;
if v < libMin
    v = min(max(v, 0), 180);
    v = fix(v * (sMax - sMin) / 180) + sMin;        % map(value, 0, 180, min, max)
end
us = min(max(v, sMin), sMax);                       % writeMicroseconds() clamp

function servoWriteSlot(slot, value)
%#types slot=double value=double
% Servo::write(value) on the Servo object that drives output slot "slot"
% (0 = a servo that is not one of the three outputs: nothing to show).
if slot > 0
    pinUs(slot) = servoPulse(value, SLOT_MIN_US(slot), SLOT_MAX_US(slot));
end

function manoServosToRest()
% manoServosToRest (1695-1701): all three at rest at once (no sweep).
for i = 1:3
    r = SERVO_REST(i);
    servoPos(i) = r;
    servoTarget(i) = r;
    servoWriteSlot(MANO_SLOT(i), r);
end

function arrived = manoSweep(now)
%#types now=double arrived=boolean
% manoSweep (1703-1719): one degree per step, every MANO_SWEEP_MS (25 ms)
% toward "up", every MANO_SWEEP_BACK_MS (60 ms) toward "rest".
% "arrived" is decided BEFORE the steps.
arrived = true;
tickUp = u32(now - manoSweepAt) >= MANO_SWEEP_MS;
tickBack = u32(now - manoBackAt) >= MANO_SWEEP_BACK_MS;
if tickUp
    manoSweepAt = now;
end
if tickBack
    manoBackAt = now;
end
for i = 1:3
    if servoPos(i) ~= servoTarget(i)
        arrived = false;
        if servoTarget(i) == SERVO_REST(i)
            go = tickBack;
        else
            go = tickUp;
        end
        if go
            if servoTarget(i) > servoPos(i)
                servoPos(i) = servoPos(i) + 1;
            else
                servoPos(i) = servoPos(i) - 1;
            end
            servoWriteSlot(MANO_SLOT(i), servoPos(i));
        end
    end
end

function manoRampStart(to, rate)
%#types to=single rate=single
% manoRampStart (1740-1753): the shoulder holds where it is while its
% target slides to "to" at "rate" deg/s (the hold law tracks the target).
R = RIGHT;
goToAngle(R, motorAngle(R), MANO_ARM_SPEED);
m_posReached(R) = true;
manoRampFrom = motorAngle(R);
manoRampTo = to;
manoRampRate = rate;
manoRampAt = nowMs;
manoLastAngle = manoRampFrom;
manoLastMoveMs = manoRampAt;
manoTarget = manoRampFrom;
manoTickAt = manoRampAt;
manoRamping = true;

function ok = manoRampService(now)
%#types now=double ok=boolean
% manoRampService (1758-1803): slide the target on. true = the ramp is
% over and the arm is there. Two guards stop the mano's arm: no encoder
% count (1769-1778) and the arm lagging behind its target (1791-1795).
R = RIGHT;
ok = false;
if ~manoRamping
    ok = true;
    return
end
dt = wrap32(now - manoRampAt);                                     % (1763-1764)
if dt < 0
    dt = 0;
end
tick = wrap32(now - manoTickAt);                                   % (1765-1766)
if tick > 0
    manoTickAt = now;
else
    tick = 0;
end
% encoder-silent guard, measured from the ramp start (1769-1778)
if abs(readCount(R) - m_moveStartCount(R)) <= MANO_SILENT_COUNT_BAND && ...
        abs(m_current(R) - m_moveStartOut(R)) >= ENC_SILENT_OUT
    if m_silentSince(R) == 0
        if now ~= 0
            m_silentSince(R) = now;
        else
            m_silentSince(R) = 1;
        end
    elseif wrap32(now - m_silentSince(R)) >= ENC_SILENT_MS
        manoRamping = false;
        abortPosition(R, EV_ABORT_MANO_SILENT);
        return
    end
else
    m_silentSince(R) = 0;
end
here = motorAngle(R);                                              % (1779)
dist = manoRampTo - manoRampFrom;                                  % (1780)
adv = manoRampRate * single(tick) / MANO_ADV_DIVISOR;              % (1781)
if dist > 0                                                        % (1784-1785)
    manoTarget = fmin2(fmin2(manoTarget + adv, manoRampTo), here + MANO_LEAD_DEG);
else
    manoTarget = fmax2(fmax2(manoTarget - adv, manoRampTo), here - MANO_LEAD_DEG);
end
target = manoTarget;                                               % (1786)
isEnd = (manoTarget == manoRampTo);                                % (1787) exact float compare
m_posTarget(R) = target;                                           % (1788)
if abs(here - manoLastAngle) >= MANO_PROGRESS_DEG                  % (1790)
    manoLastAngle = here;
    manoLastMoveMs = now;
end
if abs(target - here) > MANO_LAG_GAP_DEG && wrap32(now - manoLastMoveMs) > MANO_LAG_MS   % (1791)
    manoRamping = false;
    abortPosition(R, EV_ABORT_MANO_LAG);
    return
end
rampMs = wrap32(double(fix(abs(dist) / manoRampRate * MANO_RAMPMS_FACTOR)));   % (1796)
if isEnd && (abs(manoRampTo - here) <= single(MANO_END_TOL_FACTOR) * POS_TOLERANCE || ...
        dt > rampMs + MANO_RAMP_EXTRA_MS)                          % (1797)
    m_posTarget(R) = manoRampTo;
    manoRamping = false;
    ok = true;
end
