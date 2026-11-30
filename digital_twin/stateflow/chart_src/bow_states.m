%#group The bow's helpers (manoClimbService 1878-1915)
%#parent Bow
% Source of chart MATLAB functions (see arithmetic.m for how it is used).
% These live INSIDE the Bow subchart.

function t = elapsedMs(since)
%#types since=double t=double
% (long)(now - manoClimbAt): the bow's times are signed (1881).
t = wrap32(nowMs - since);

function bowCouldNotGoDown()
% manoClimbDown (1849-1863) when climbStartDown() refused.
if climbRestsOnBottom()
    stopMotor(CLIMB);                  % really at the BOTTOM: off, as after "ch"
else
    climbHoldHere();                   % silent if the climb is off
    emitWho(EV_BOW_CANNOT_DOWN);       % "! MANO: the climb could not go down ..."
end

function manoStoppedHold()
% (1880-1883) the mano was stopped (its side is idle): a climb still
% running UP holds where it is; the bow is over.
if climbRunDir < 0
    climbHoldHere();
end
