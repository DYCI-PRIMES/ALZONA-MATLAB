%#group The mano's steps (sideService 1969-2111)
%#parent RightArmMano
% Source of chart MATLAB functions (see arithmetic.m for how it is used).
% These live INSIDE the RightArmMano subchart: the work one state of the
% mano does in one pass. The state machine itself (which state comes
% next) is drawn in the subchart.

function b = armFailed()
%#types b=boolean
% armFailed(rightMotor) (1026): the shoulder's angle move was aborted.
b = ~m_posMode(RIGHT);

function dest = sideFailed()
%#types dest=double
% sideFailed(rightSide) (1943-1967). Returns the phase the side goes to.
R = RIGHT;
manoRamping = false;                   % the climb carries on with its own part
if sidePhase ~= S_ARM_DOWN && motorAngle(R) - R_START_DEG > POS_TOLERANCE
    goToAngle(R, R_START_DEG, returnSpeed);
    dest = S_ARM_DOWN;                 % the arm goes back down first
    emit(EV_SIDE_FAIL_BACK, 0, 0);     % "Right arm move stopped - going back to the start"
    return
end
manoServosToRest();
stopMotor(R);
if manoClimb ~= MC_IDLE
    dest = S_CLIMB_WAIT;               % the climb still comes down
else
    dest = S_IDLE;
end
emit(EV_SIDE_FAIL_STOP, 0, 0);         % "Right arm move stopped - send STATUS, ..."

function ready = armUpStep(now)
%#types now=double ready=boolean
% S_ARM_UP (1981-2011): the shoulder's target rises at 30 deg/s; the elbow
% bends once the shoulder is past MANO_ELBOW_FROM_DEG; when the ramp is over
% and the servos have arrived, the wrist turns. ready = go to S_TOP_PAUSE.
R = RIGHT;  E = ELBOW;  W = WRIST;
ready = false;
if motorAngle(R) - R_START_DEG >= MANO_ELBOW_FROM_DEG
    servoTarget(E) = SERVO_UP(E);
end
swept = manoSweep(now);
if ~manoRampService(now)               % still rising (or a guard stopped it)
    return
end
if servoTarget(E) ~= SERVO_UP(E)       % ramp over, shoulder never at 40 deg
    servoTarget(E) = SERVO_UP(E);
    return
end
if ~swept                              % a servo still moving
    return
end
if servoTarget(W) ~= SERVO_UP(W)       % the wrist starts only now
    servoTarget(W) = SERVO_UP(W);
    return
end
ready = true;

function done = armDownStep(now)
%#types now=double done=boolean
% S_ARM_DOWN (2084-2103): elbow and wrist back to rest, the shoulder's
% target slides down at 6 deg/s. done = the arm is back at the start.
done = false;
servoTarget(ELBOW) = SERVO_REST(ELBOW);
servoTarget(WRIST) = SERVO_REST(WRIST);
manoSweep(now);                        % (its result is not used here)
if manoRamping
    if ~manoRampService(now)
        return
    end
elseif ~m_posReached(RIGHT)            % after sideFailed: goToAngle(0)
    return
end
done = true;
