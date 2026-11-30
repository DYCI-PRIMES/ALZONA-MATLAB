%#group Motors: struct Motor, outputs, ramp (531-596, 633-652, 994-1023)
% Source of chart MATLAB functions (see arithmetic.m for how it is used).
% The three REV HD Hex motors are kept as arrays with one element per
% motor: index LEFT = 1 (leftMotor), RIGHT = 2 (rightMotor, the shoulder of
% the mano), CLIMB = 3 (climbMotor, the bow). m_<field>(k) is the firmware's
% motor.<field>. Line numbers are those of wro_puertorico_2282fbf3.ino.

function c = readCount(k)
%#types k=double c=double
% long readCount(const Motor &m) (542-547): the encoder count, with the
% encoder-invert flag. encRaw is what the encoder input says, encOffset is
% where the firmware set "0" (power-on, BOTTOM switch, cset).
c = encRaw(k) + encOffset(k);
if M_ENC_INVERT(k)
    c = -c;
end

function a = motorAngle(k)
%#types k=double a=single
% float motorAngle(const Motor &m) (549-551): count / countsPerDeg.
a = single(readCount(k)) / M_COUNTS_PER_DEG(k);

function setEncCount(k, value)
%#types k=double value=double
% encCount[m.id] = value: the encoder input keeps counting, so the chart
% remembers the shift between the two.
encOffset(k) = value - encRaw(k);

function outputMotor(k, speed)
%#types k=double speed=double
% void outputMotor(Motor &m, int speed) (553-563): the BTS7960 driver gets
% the speed on its RPWM (forward) or LPWM (reverse) soft-PWM channel.
% pwmDuty[] is uint8 (0-255).
m_current(k) = speed;
s = speed;
if M_INVERT(k)
    s = -speed;
end
fwd = M_CH_FWD(k) + 1;               % C channel 0..5 -> MATLAB index 1..6
rev = M_CH_REV(k) + 1;
if s > 0
    pwmDuty(rev) = 0;
    pwmDuty(fwd) = mod(s, 256);
else
    pwmDuty(fwd) = 0;
    pwmDuty(rev) = mod(-s, 256);
end

function runMotor(k, speed)
%#types k=double speed=double
% runMotor(m, speed, 0) (573-579): leave angle mode; the output ramps to
% speed. (The firmware only ever calls it with duration 0, so the "timed"
% move of updateTimed (938-944) is never active and is not in the chart.)
m_posMode(k) = false;
m_target(k) = iclamp(speed, -100, 100);

function stopMotor(k)
%#types k=double
% stopMotor (581-583): angle mode off, the output ramps down to 0.
runMotor(k, 0);

function rampMotor(k)
%#types k=double
% rampMotor (590-596): move the output toward the target by at most
% rampStep (3 %) per 10 ms tick.
cur = m_current(k);
tgt = m_target(k);
if cur ~= tgt
    d = tgt - cur;
    if d > rampStep
        d = rampStep;
    end
    if d < -rampStep
        d = -rampStep;
    end
    outputMotor(k, cur + d);
end

function d = dutyOf(k)
%#types k=double d=double
% What the driver of motor k sees, -100..100 %: the soft PWM (499-506) is
% HIGH while its counter (0..99) is below the duty, so above 100 is 100 %.
fwd = min(pwmDuty(M_CH_FWD(k) + 1), PWM_STEPS);
rev = min(pwmDuty(M_CH_REV(k) + 1), PWM_STEPS);
d = fwd - rev;

function abortPosition(k, why)
%#types k=double why=double
% abortPosition (754-760): angle mode off, output 0 at once (no ramp).
% why = the event code of the reason (EV_ABORT_...), + k for the motor.
m_posMode(k) = false;
m_target(k) = 0;
outputMotor(k, 0);
emit(why + k, 0, 0);

function endMoveHere(k)
%#types k=double
% endMoveHere (648-652): the motor holds where it is now.
if m_posMode(k)
    m_posTarget(k) = motorAngle(k);
    m_posReached(k) = true;
end

function climbZeroHere(k)
%#types k=double
% climbZeroHere (633-645): the BOTTOM switch is 0 deg.
old = motorAngle(k);
setEncCount(k, 0);
if m_posMode(k)
    m_posTarget(k) = m_posTarget(k) - old;
    m_posStartErr(k) = abs(m_posTarget(k));
    m_lastCount(k) = 0;
    m_moveStartCount(k) = 0;
end
cProgCount = 0;

function setInitialAngle(k)
%#types k=double
% setInitialAngle (994-1010): "here is 0 deg" (moveStartCount is kept).
old = motorAngle(k);
setEncCount(k, 0);
if m_posMode(k)
    m_posTarget(k) = m_posTarget(k) - old;
    m_posStartErr(k) = abs(m_posTarget(k));
    m_lastCount(k) = 0;
    if k == CLIMB
        cProgCount = 0;
    end
end
emit(EV_SET_ZERO + k, double(old), 0);

function emergencyStop()
% emergencyStop (1013-1023): all three motors off at once (braked).
for k = 1:3
    m_posMode(k) = false;
    m_target(k) = 0;
    outputMotor(k, 0);
end
emit(EV_ESTOP, 0, 0);

function restAtStart(k)
%#types k=double
% restAtStart (1124-1126): an arm whose start angle is the initial angle
% is switched off (no holding) once it is back.
if k == RIGHT
    startDeg = R_START_DEG;
else
    startDeg = ARM_INITIAL_DEG;
end
if startDeg == ARM_INITIAL_DEG
    stopMotor(k);
end
