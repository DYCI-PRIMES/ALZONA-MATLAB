%#group Climb helpers (1056-1111)
% Source of chart MATLAB functions (see arithmetic.m for how it is used).
% climbRunDir says which run to a switch is going on: -1 = UP to the TOP
% switch (D15), +1 = DOWN to the BOTTOM switch (D14), 0 = none. A run aims
% CLIMB_RUN_DEG (100000 deg) away, so only a switch (or a guard) ends it.

function climbHoldHere()
% climbHoldHere (1059-1064): stop and hold where it is - silent if the
% climb is already off.
C = CLIMB;
if ~m_posMode(C) && m_current(C) == 0 && m_target(C) == 0
    return
end
goToAngle(C, motorAngle(C), climbSpeed);
emit(EV_CLIMB_HOLD, 0, 0);

function ok = climbStartUp()
%#types ok=boolean
% climbStartUp (1069-1074): aim CLIMB_RUN_DEG up (minus = climbing).
C = CLIMB;
ok = goToAngle(C, motorAngle(C) - CLIMB_RUN_DEG, climbSpeed);
if ok
    climbRunDir = -1;
end

function ok = climbStartDown()
%#types ok=boolean
% climbStartDown (1075-1080): aim CLIMB_RUN_DEG down.
C = CLIMB;
ok = goToAngle(C, motorAngle(C) + CLIMB_RUN_DEG, climbReturnSpeed);
if ok
    climbRunDir = 1;
end

function b = climbRestsOnBottom()
%#types b=boolean
% climbRestsOnBottom (1083-1085): BOTTOM confirmed at the real bottom.
b = climbOnBottom && bottomSamples >= SWITCH_SURE && ...
    abs(motorAngle(CLIMB)) < CLIMB_REST_WINDOW_DEG;

function climbService()
% climbService (1090-1111), every pass: says how a run to a switch ended.
C = CLIMB;
if climbRunDir == 0
    return
end
if ~m_posMode(C)                       % aborted / E-STOP / stopped
    climbRunDir = 0;
    return
end
if ~m_posReached(C)                    % still going
    return
end
down = climbRunDir > 0;
if down
    sure = bottomSamples >= SWITCH_SURE;
else
    sure = topSamples >= SWITCH_SURE;
end
climbRunDir = 0;
if sure && down
    stopMotor(C);
    setInitialAngle(C);
    emit(EV_CLIMB_DONE_BOTTOM, 0, 0);  % "CLIMB DONE - at the BOTTOM switch (D14), motor off"
elseif sure
    emit(EV_CLIMB_DONE_TOP, double(motorAngle(C)), 0);
elseif down
    emit(EV_CLIMB_NO_BOTTOM, 0, 0);
else
    emit(EV_CLIMB_NO_TOP, 0, 0);
end
