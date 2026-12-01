classdef AlzonaPlant < handle
%ALZONAPLANT  The physics (the "plant") of ALZONA's right arm, its 3 right-arm servos and the climb motor.
%   This file has NO firmware logic. It only answers: "if the motor drivers
%   get these duties and the servos get these pulses for 1 ms, where do the
%   arm and the climb go, and what do the encoders and switches report?"
%
%   plant = AlzonaPlant();            % uses the numbers in plant_params()
%   plant = AlzonaPlant(P);           % uses your own copy of those numbers
%   sens  = plant.sensors();          % what the firmware reads at power-on
%   sens  = plant.step(0.001, act);   % move 1 ms forward with the firmware's outputs
%   tr    = plant.truth();            % the real angles, speeds, currents (for plots)
%
%   SHARED INTERFACE (the firmware replica uses exactly these fields):
%   act  (firmware -> plant), one per 1 ms loop pass:
%     act.dutyRight, act.dutyClimb  double, -100..100 = the firmware's
%         m.current AFTER its invert flag = what the BTS7960 sees
%         (outputMotor, firmware lines 553-563): + = RPWM channel.
%     act.servoUs.d26, .d8, .d27    pulse width in microseconds the Servo
%         library sends; NaN = detached (no pulses).
%   sens (plant -> firmware), one per 1 ms:
%     sens.encRight, sens.encClimb  int32 raw quadrature counts, added up
%         the way the Timer2 ISR does (lines 499-513), BEFORE the firmware's
%         encoder-invert flag. Both are 0 at power-on. The plant never zeroes
%         them: when the firmware "zeroes" the climb (climbZeroHere, lines
%         633-645) it only changes ITS OWN copy, exactly like on the robot.
%     sens.topPressed, sens.bottomPressed  logical, true = switch closed =
%         pin LOW (firmware lines 614-615).
%
%   SIGNS (firmware lines 332 and 375; all invert flags are false today):
%     right arm: + duty -> + counts -> + angle = the arm rises forward/up;
%                0 deg = hanging straight down.
%     climb:     + duty -> + counts -> + angle = DOWN; climbing = negative
%                angle; 0 deg = where the BOTTOM switch closes.
%
%   WHAT IS MODELLED (each joint = HD Hex motor + UltraPlanetary + load):
%     1. Driver: the motor gets the AVERAGE voltage duty/100 * Vbattery.
%        The firmware's 200 Hz soft PWM (lines 499-527) shorts the motor
%        during the off-time (both low-side switches on, EN high), and for a
%        circuit like that the average current is exactly
%        (average voltage - back-EMF) / R. So no need to simulate each pulse.
%     2. Motor: L di/dt = V - R i - Ke w_motor ;  torque = Kt i.
%     3. Gearbox: output speed = motor speed / N; output torque =
%        efficiency * N * (motor torque - the motor's own friction) when
%        the motor drives the load, N * (...) / efficiency when the load
%        drives the motor (gravity back-driving it). The battery current
%        is |duty| * (Vbatt - backEMF)/R per motor (see step()).
%     4. Load: J dw/dt = gearbox torque + gravity + push - friction.
%        Right arm = a 2-part pendulum (upper arm + forearm) whose shape
%        changes with the elbow servo D26. Since 1 Dec 2026 the right arm
%        turns P.right.armAngleScale (0.76, ESTIMATE) degrees per degree of
%        the gearbox output (= the firmware's encoder degrees): a rigid
%        extra reduction, so the arm's gravity torque reaches the shaft x
%        armAngleScale and its inertia x armAngleScale^2 (plant_params).
%        The joint's own angle stays the gearbox output = what the firmware
%        reads; truth().right.armAngle_deg is the REAL arm angle (pictures,
%        the 3D model). Climb = a gravity torque
%        (constant, or a function of the angle) + friction + end stops.
%        Friction = viscous + sliding (Coulomb) + break-away (stiction).
%     5. Encoder: 28 counts per motor turn, whole counts only.
%        P.climb.connected = false (1 Dec 2026): the climb motor and its
%        encoder are NOT plugged in (as the team left them for the 30 Nov
%        video and the 1 Dec manos): no climb motor current, climb count 0.
%     6. Climb switches: angle thresholds with a small hysteresis.
%     7. Servos: follow the commanded angle like a first-order lag with a
%        speed limit; optionally slowed by the forearm's weight (elbow).
%   It integrates with a FIXED small step (0.1 ms, P.sim.maxSubstep_s), so
%   the same inputs always give exactly the same outputs.

    properties (SetAccess = private)
        P               % the parameter struct this plant was built with (plant_params)
        t_s = 0         % time since power-on, s
        Vbus_V          % battery voltage at the drivers during the last small step, V
        Right           % right shoulder joint: state + constants (see newJoint)
        Climb           % climb joint: state + constants
        Servo           % .d26 .d8 .d27, each with .angle_deg (real) and .cmd_deg (commanded), servo degrees (0 = the servo's centre pulse: 1500 us on the shared REV scale, 1472 us for D26)
        TopPressed      % TOP switch (D15) closed?
        BottomPressed   % BOTTOM switch (D14) closed?
    end

    properties (Constant)
        SERVO_NAMES = {'d26', 'd8', 'd27'}   % the 3 servo pins in act.servoUs
    end

    methods
        function obj = AlzonaPlant(P)
            % Build the plant at its power-on pose.
            if nargin < 1
                P = plant_params();
            end
            obj.P = P;
            obj.Vbus_V = P.battery.voltage_V;
            obj.Right = AlzonaPlant.newJoint(P, P.right, 'right');
            obj.Climb = AlzonaPlant.newJoint(P, P.climb, 'climb');
            % Servos start where setup() wrote them (firmware lines 2534-2549).
            for k = 1:numel(AlzonaPlant.SERVO_NAMES)
                name = AlzonaPlant.SERVO_NAMES{k};
                a = AlzonaPlant.servoUsToDeg(P.servo.initialUs.(name), P.servo, name);
                obj.Servo.(name) = struct('angle_deg', a, 'cmd_deg', a);
            end
            % Switches at power-on: no history yet, so just compare the angle.
            th = rad2deg(obj.Climb.theta);
            obj.BottomPressed = th >= P.climb.bottomSwitch_deg;
            obj.TopPressed = th <= P.climb.topSwitch_deg;
        end

        function sens = step(obj, dt_s, act)
            % Move the plant forward by dt_s seconds with the firmware outputs
            % in act (held constant during dt_s), and return the sensors.
            AlzonaPlant.checkInputs(dt_s, act);
            P_ = obj.P;

            % 1) Servos first (they change the arm's shape for this step).
            obj.stepServos(dt_s, act.servoUs);

            % 2) The arm's pendulum numbers for the current elbow bend.
            [gA, gB, Jarm] = obj.armGeometry();
            ks = obj.armScale();              % real arm deg per gearbox-output deg (1 Dec 2026)

            % 3) Many small fixed steps of the two motors + their loads.
            nSub = max(1, ceil(dt_s / P_.sim.maxSubstep_s - 1e-9));
            h = dt_s / nSub;
            r = obj.Right;
            c = obj.Climb;
            r.J = r.Jrotor + ks^2 * Jarm;     % total inertia at the shoulder's gearbox output (the arm's x ks^2)
            c.J = c.Jrotor + P_.climb.loadInertia_kgm2;
            decayR = AlzonaPlant.currentDecay(r, h);
            decayC = AlzonaPlant.currentDecay(c, h);
            dR = act.dutyRight / 100;         % -1..1
            dC = act.dutyClimb / 100;
            g = P_.gravity_mps2;
            Vbatt = P_.battery.voltage_V;
            Rint = P_.battery.internalR_ohm;
            climbFcn = P_.climb.gravityTorqueFcn;   % empty = constant gravity torque
            Tclimb = P_.climb.gravityTorque_Nm;
            for k = 1:nSub
                % Battery voltage: sags with the current both drivers draw.
                % The motor's electrical time constant L/R (0.35 ms) is much
                % shorter than the 5 ms PWM period (firmware 499-527), so the
                % current settles within each pulse: (Vbus - backEMF)/R while
                % the bridge is ON, and the battery gives nothing while it
                % brakes. So the battery current is |duty| * (Vbus - s*e)/R
                % (s = the sign the bridge applies, e = back-EMF), NOT
                % duty * (average motor current). Both drivers together:
                %   vbus = Vbatt - Rint * sum(|d| (vbus - s e) / R)
                % solved for vbus (it is linear in vbus):
                [aR, bR] = AlzonaPlant.batteryShare(r, dR);
                [aC, bC] = AlzonaPlant.batteryShare(c, dC);
                vbus = (Vbatt + Rint * (bR + bC)) / (1 + Rint * (aR + aC));
                % Right arm: gravity of the 2-part pendulum at the REAL arm
                % angle ks*theta, seen at the gearbox output (x ks), + an
                % outside push (at the gearbox output).
                Tg = -g * ks * (gA * sin(ks * r.theta) + gB * cos(ks * r.theta));
                r.Tload = Tg + r.Text;
                r = advanceJoint(r, r.wiring * dR * vbus, h, decayR);
                % Climb: gravity pulls DOWN (+) (+ an outside push).
                if ~isempty(climbFcn)
                    Tclimb = climbFcn(rad2deg(c.theta));
                end
                c.Tload = Tclimb + c.Text;
                c = advanceJoint(c, c.wiring * dC * vbus, h, decayC);
            end
            obj.Vbus_V = vbus;
            obj.Right = r;
            obj.Climb = c;
            obj.t_s = obj.t_s + dt_s;

            % 4) The climb's limit switches, with hysteresis.
            obj.updateSwitches();

            sens = obj.sensors();
        end

        function sens = sensors(obj)
            % What the firmware reads right now (no time passes).
            sens.encRight = AlzonaPlant.encoderCount(obj.Right);
            sens.encClimb = AlzonaPlant.encoderCount(obj.Climb);
            if ~obj.Climb.connected
                sens.encClimb = int32(0);         % climb NOT CONNECTED (P.climb.connected = false): its encoder sends no counts
            end
            sens.topPressed = obj.TopPressed;
            sens.bottomPressed = obj.BottomPressed;
        end

        function tr = truth(obj)
            % The "real" physical state, for plots and tests (the firmware
            % never sees this - it only sees sensors()).
            tr.t_s = obj.t_s;
            tr.Vbus_V = obj.Vbus_V;
            tr.right = AlzonaPlant.jointTruth(obj.Right);
            tr.climb = AlzonaPlant.jointTruth(obj.Climb);
            tr.climb.topPressed = obj.TopPressed;
            tr.climb.bottomPressed = obj.BottomPressed;
            tr.right.elbowBend_deg = obj.elbowBend_deg();
            tr.right.armAngle_deg = obj.armScale() * tr.right.angle_deg;   % the REAL arm angle (angle_deg = gearbox output = the firmware's degrees)
            tr.servo = obj.Servo;
        end

        function setLocked(obj, joint, tf)
            % Clamp a joint so it cannot move (a test bench vice, or a
            % visitor holding the hand firmly). joint = "right" or "climb".
            j = obj.jointByName(joint);
            j.locked = logical(tf);
            j.omega = 0;
            obj.(AlzonaPlant.fieldOf(joint)) = j;
        end

        function setExternalTorque(obj, joint, T_Nm)
            % An outside push on a joint, in N*m at the gearbox output, with
            % the joint's sign (right: + lifts the arm; climb: + pushes DOWN).
            % Stays on until you set it back to 0.
            j = obj.jointByName(joint);
            j.Text = T_Nm;
            obj.(AlzonaPlant.fieldOf(joint)) = j;
        end
    end

    methods (Access = private)
        function stepServos(obj, dt_s, us)
            % Each servo: a first-order follower of its commanded angle with a
            % speed limit. A pulse outside its scale's range (500-2500 us for
            % the shared REV scale, 544-2400 us for D26), or no pulse (NaN),
            % is ignored: the servo keeps its last valid command. A servo
            % with P.servo.frozen.(name) = true ignores every pulse and stays
            % where it is (a what-if switch; no scenario of the twin uses it).
            S = obj.P.servo;
            vScale = S.supply_V / S.ratedVoltage_V;     % speed and torque ~ voltage
            rate = 60 / S.speed_s_per60 * vScale;       % deg/s, no load
            stall = S.stallTorque_Nm * vScale;          % N*m
            follow = 1 - exp(-dt_s / S.timeConstant_s); % share of the gap closed in dt_s
            for k = 1:numel(AlzonaPlant.SERVO_NAMES)
                name = AlzonaPlant.SERVO_NAMES{k};
                sv = obj.Servo.(name);
                if AlzonaPlant.servoFrozen(S, name)
                    continue                                % commanded, but it does not move
                end
                pulse = us.(name);
                sc = AlzonaPlant.servoScale(S, name);
                if isfinite(pulse) && pulse >= sc.minUs && pulse <= sc.maxUs
                    sv.cmd_deg = AlzonaPlant.servoUsToDeg(pulse, S, name);
                end
                gap = sv.cmd_deg - sv.angle_deg;
                maxRate = rate;
                if strcmp(name, 'd26') && S.elbowLoad && gap ~= 0
                    % The forearm's weight, seen by the elbow servo D26.
                    Tservo = obj.P.right.elbowBendSign * obj.elbowGravityTorque();
                    against = max(0, -sign(gap) * Tservo);   % only a load that resists the motion slows it
                    maxRate = rate * max(0, 1 - against / stall);   % linear speed-torque line
                end
                move = gap * follow;
                move = min(max(move, -maxRate * dt_s), maxRate * dt_s);
                sv.angle_deg = sv.angle_deg + move;
                obj.Servo.(name) = sv;
            end
        end

        function beta = elbowBend_deg(obj)
            % Elbow bend in degrees: 0 = forearm in line with the upper arm,
            % + = bent toward the arm's + direction (forward/up).
            R = obj.P.right;
            straight = AlzonaPlant.servoUsToDeg(R.elbowStraight_us, obj.P.servo, 'd26');
            beta = R.elbowBendSign * (obj.Servo.d26.angle_deg - straight);
        end

        function ks = armScale(obj)
            % Real arm degrees per gearbox-output (firmware) degree,
            % P.right.armAngleScale (1 when the field is missing: an old P).
            if isfield(obj.P.right, 'armAngleScale')
                ks = obj.P.right.armAngleScale;
            else
                ks = 1;
            end
        end

        function [gA, gB, J] = armGeometry(obj)
            % The right arm as a 2-part pendulum. Its weight gives a torque
            % at the ARM of  -g * (gA*sin(a) + gB*cos(a)), a = the real arm
            % angle from hanging down (= armAngleScale x the joint angle;
            % step() turns it into the torque at the gearbox output). gA and
            % gB are "mass x distance" (kg*m) and change with the elbow bend.
            % J is the arm's inertia about the shoulder axle (at the arm).
            R = obj.P.right;
            b = deg2rad(obj.elbowBend_deg());
            cr = cosd(R.elbowPlane_deg);
            reach = R.upperLength_m + R.foreCom_m * cos(b);   % forearm CoM along the upper arm
            side = R.foreCom_m * sin(b) * cr;                 % forearm CoM across it, in the swing plane
            gA = R.upperMass_kg * R.upperCom_m + R.foreMass_kg * reach;
            gB = R.foreMass_kg * side;
            % Inertia about the shoulder axis: each part's own (rod) inertia
            % plus mass x distance^2 (parallel-axis rule).
            J = R.upperMass_kg * (R.upperLength_m^2 / 12 + R.upperCom_m^2) + ...
                R.foreMass_kg * (R.foreLength_m^2 / 12 + reach^2 + side^2);
        end

        function T = elbowGravityTorque(obj)
            % Torque of the forearm's weight about the elbow, N*m, in the
            % + bend direction (it pulls the forearm toward hanging down).
            R = obj.P.right;
            b = deg2rad(obj.elbowBend_deg());
            th = obj.armScale() * obj.Right.theta;   % the REAL arm angle
            T = -R.foreMass_kg * obj.P.gravity_mps2 * R.foreCom_m * ...
                (sin(b) * cos(th) + cos(b) * cosd(R.elbowPlane_deg) * sin(th));
        end

        function updateSwitches(obj)
            % BOTTOM closes at bottomSwitch_deg going down (+) and opens again
            % only hysteresis degrees back up. TOP closes at topSwitch_deg going
            % up (-) and opens again hysteresis degrees back down.
            C = obj.P.climb;
            th = rad2deg(obj.Climb.theta);
            if obj.BottomPressed
                obj.BottomPressed = th >= C.bottomSwitch_deg - C.switchHysteresis_deg;
            else
                obj.BottomPressed = th >= C.bottomSwitch_deg;
            end
            if obj.TopPressed
                obj.TopPressed = th <= C.topSwitch_deg + C.switchHysteresis_deg;
            else
                obj.TopPressed = th <= C.topSwitch_deg;
            end
        end

        function j = jointByName(obj, joint)
            j = obj.(AlzonaPlant.fieldOf(joint));
        end
    end

    methods (Static)
        function K = motorConstants(P)
            % The HD Hex motor model from its 4 datasheet numbers (at 12 V):
            %   R  = V / I_stall               winding + brush resistance, ohm
            %   Kt = T_stall / I_stall         torque per amp, N*m/A
            %   Ke = (V - I_free*R) / w_free   back-EMF per motor rad/s, V*s/rad
            %   b  = Kt * I_free / w_free      the motor's own friction, N*m*s/rad
            % With these, the bare motor reaches w_free at full voltage
            % (where Kt*I_free = b*w_free) and gives T_stall when held still.
            m = P.motor;
            K.wFree_rad_s = m.freeSpeed_rpm * 2 * pi / 60;
            K.R_ohm = m.ratedVoltage_V / m.stallCurrent_A;
            K.Kt_Nm_A = m.stallTorque_Nm / m.stallCurrent_A;
            K.Ke_Vs_rad = (m.ratedVoltage_V - m.freeCurrent_A * K.R_ohm) / K.wFree_rad_s;
            K.b_Nms = K.Kt_Nm_A * m.freeCurrent_A / K.wFree_rad_s;
        end

        function deg = servoUsToDeg(us, S, name)
            % Pulse width (us) -> the servo's real angle, degrees, 0 = the
            % centre pulse of that servo's scale.
            %   servoUsToDeg(us, S)        the SHARED scale (S.minUs ...): REV
            %                              Smart Robot Servo, 500..2500 us =
            %                              270 deg, 0.135 deg per us (D8, D27)
            %   servoUsToDeg(us, S, name)  servo 'd26', 'd8' or 'd27': its own
            %                              scale S.scale.(name) if it has one
            %                              (D26: 544..2400 us = 180 deg, since
            %                              1 Dec 2026), else the shared scale
            % Examples: 956 us (write 40) on D26 -> -50.0 deg (shared REV
            % scale: -73.4 deg); 1781 us (write 120) on D26 -> +30.0 deg.
            if nargin < 3
                sc = S;
            else
                sc = AlzonaPlant.servoScale(S, name);
            end
            deg = (us - sc.centerUs) * sc.range_deg / (sc.maxUs - sc.minUs);
        end

        function sc = servoScale(S, name)
            % The pulse scale of one servo: struct minUs, centerUs, maxUs,
            % range_deg. S.scale.(name) when given (only D26 today), else the
            % shared numbers S.minUs, S.centerUs, S.maxUs, S.range_deg.
            if isfield(S, 'scale') && isfield(S.scale, name)
                sc = S.scale.(name);
            else
                sc = struct('minUs', S.minUs, 'centerUs', S.centerUs, 'maxUs', S.maxUs, 'range_deg', S.range_deg);
            end
        end

        function tf = servoFrozen(S, name)
            % true when servo name ignores its pulses (P.servo.frozen.(name)).
            tf = isfield(S, 'frozen') && isfield(S.frozen, name) && logical(S.frozen.(name));
        end

        function act = idleAct()
            % Firmware outputs with every motor at 0 % (braked) and no
            % servo pulses (the servos hold where they are).
            act.dutyRight = 0;
            act.dutyClimb = 0;
            act.servoUs = struct('d26', NaN, 'd8', NaN, 'd27', NaN);
        end
    end

    methods (Static, Access = private)
        function j = newJoint(P, J, name)
            % One motor + gearbox + load, at its power-on pose.
            K = AlzonaPlant.motorConstants(P);
            j.name = name;
            j.N = J.ratio;                                     % gear ratio (motor turns per output turn)
            j.eta = P.gear.stageEfficiency ^ J.stages;         % whole-gearbox efficiency
            j.wiring = J.motorWiring;                          % +1 or -1
            j.encWiring = J.encoderWiring;                     % +1 or -1
            j.enabled = P.driver.enabled;
            % connected = false (P.climb.connected, 1 Dec 2026): the motor's
            % cable and its encoder are not plugged in (the team left the
            % climb so on purpose for the 30 Nov video and the 1 Dec manos):
            % no current reaches the motor (no torque; it coasts like a
            % bridge with EN low, its gearbox friction stays), and sensors()
            % reports a climb count of 0. Missing field = connected.
            j.connected = true;
            if isfield(J, 'connected'), j.connected = logical(J.connected); end
            if ~j.connected, j.enabled = false; end
            j.Kt = K.Kt_Nm_A;
            j.Ke = K.Ke_Vs_rad;
            j.bm = K.b_Nms;
            j.R = K.R_ohm + P.driver.pathR_ohm + P.driver.wireR_ohm;   % whole current loop, ohm
            j.L = P.motor.inductance_H;
            j.Jrotor = P.motor.rotorInertia_kgm2 * J.ratio^2;  % rotor inertia seen at the output
            j.J = j.Jrotor;                                    % total inertia (load added each step)
            j.Tc = J.coulomb_Nm;
            j.Ts = max(J.stiction_Nm, J.coulomb_Nm);
            j.b = J.viscous_Nms;
            % extra break-away while the joint rests on its upper end stop
            % (the climb on its BOTTOM stop: 27 Nov telemetry, fit_climb).
            % 0 = none (the arm has no end stop).
            j.TsStop = 0;
            if isfield(J, 'bottomStick_Nm'), j.TsStop = J.bottomStick_Nm; end
            if strcmp(name, 'right')
                stops = deg2rad(J.hardStop_deg);
            else
                stops = deg2rad([J.topStop_deg, J.bottomStop_deg]);
            end
            j.lo = stops(1);
            j.hi = stops(2);
            j.theta = deg2rad(J.initialAngle_deg);             % output angle, rad
            j.theta0 = j.theta;                                % the encoder reads 0 here
            j.omega = 0;                                       % output speed, rad/s
            j.i = 0;                                           % motor current, A
            j.V = 0;                                           % motor voltage, V
            j.stuck = true;                                    % held by stiction?
            j.locked = false;                                  % clamped by setLocked?
            j.Text = 0;                                        % outside push, N*m
            j.Tload = 0;                                       % gravity + outside push, N*m
            j.cpr = P.encoder.countsPerMotorRev;
            j.phase = P.encoder.startPhase;
        end

        function [a, b] = batteryShare(j, d)
            % One driver's battery current is a*vbus - b (see step()):
            %   |d| * (vbus - s*e) / R,  s = sign of the voltage the bridge
            %   applies (joint sign), e = back-EMF Ke*N*omega (joint sign).
            if ~j.enabled || d == 0
                a = 0;  b = 0;
                return
            end
            s = sign(j.wiring * d);
            a = abs(d) / j.R;
            b = abs(d) * s * (j.Ke * j.N * j.omega) / j.R;
        end

        function d = currentDecay(j, h)
            % How much of the gap to the steady current is left after h
            % seconds: exp(-h*R/L). The exact solution, so it never goes
            % unstable however small L is.
            if j.L > 0
                d = exp(-h * j.R / j.L);
            else
                d = 0;
            end
        end

        function n = encoderCount(j)
            % The quadrature count, as whole counts: 28 per motor turn, 0 at
            % power-on. floor() = the count changes exactly at each encoder
            % edge; phase = where between two edges the shaft started.
            motorTurns = j.encWiring * (j.theta - j.theta0) * j.N / (2 * pi);
            n = int32(floor(motorTurns * j.cpr + j.phase));
        end

        function t = jointTruth(j)
            t.angle_deg = rad2deg(j.theta);
            t.speed_dps = rad2deg(j.omega);
            t.motorSpeed_rpm = j.omega * j.N * 60 / (2 * pi);
            t.current_A = j.i;
            t.voltage_V = j.V;
            t.shaftTorque_Nm = j.Kt * j.i;                                   % motor's electromagnetic torque
            t.outputTorque_Nm = gearTorque(j, j.Kt * j.i - j.bm * j.N * j.omega);   % after the gearbox
            t.loadTorque_Nm = j.Tload;                                       % gravity + outside push
            t.stuck = j.stuck;
            t.locked = j.locked;
            t.count = AlzonaPlant.encoderCount(j);
        end

        function f = fieldOf(joint)
            switch lower(string(joint))
                case "right"
                    f = 'Right';
                case "climb"
                    f = 'Climb';
                otherwise
                    error('AlzonaPlant:joint', 'joint must be "right" or "climb", not "%s".', joint);
            end
        end

        function checkInputs(dt_s, act)
            % Catch interface mistakes early, with a clear message.
            if ~(isscalar(dt_s) && isfinite(dt_s) && dt_s > 0)
                error('AlzonaPlant:dt', 'dt_s must be one positive number of seconds (1 ms = 0.001).');
            end
            if ~isstruct(act) || ~isfield(act, 'dutyRight') || ~isfield(act, 'dutyClimb') || ~isfield(act, 'servoUs')
                error('AlzonaPlant:act', 'act needs the fields dutyRight, dutyClimb and servoUs (see the help of AlzonaPlant).');
            end
            duties = {act.dutyRight, act.dutyClimb};
            for k = 1:2
                d = duties{k};
                if ~(isnumeric(d) && isscalar(d) && isfinite(d) && abs(d) <= 100)
                    error('AlzonaPlant:duty', 'A duty must be one number from -100 to 100.');
                end
            end
            for k = 1:numel(AlzonaPlant.SERVO_NAMES)
                if ~isfield(act.servoUs, AlzonaPlant.SERVO_NAMES{k})
                    error('AlzonaPlant:servo', 'act.servoUs needs the field %s (NaN = no pulses).', AlzonaPlant.SERVO_NAMES{k});
                end
            end
        end
    end
end

function T = gearTorque(j, Tmotor)
%GEARTORQUE  The motor's torque as it arrives at the gearbox output.
%   A gearbox loses power whichever way the power flows:
%     motor drives the load (Tmotor and the speed have the same sign, or
%     the joint is still):  T = eta * N * Tmotor
%     the load drives the motor (gravity pulls the climb or the arm while
%     the motor holds back, e.g. the climb sagging at the TOP):
%                           T = N * Tmotor / eta   (a bit MORE braking)
if Tmotor * j.omega < 0
    T = j.N * Tmotor / j.eta;
else
    T = j.eta * j.N * Tmotor;
end
end

function j = advanceJoint(j, V, h, decay)
%ADVANCEJOINT  One small step h of one joint (motor + gearbox + load). V = motor voltage (joint sign).
%   A local function (not a method) because it runs 20 000 times per
%   simulated second and plain functions are called faster.
    % --- electrical: L di/dt = V - R i - Ke*w_motor
    if j.enabled
        iSteady = (V - j.Ke * j.N * j.omega) / j.R;
        j.i = iSteady + (j.i - iSteady) * decay;
        j.V = V;
    else
        j.i = 0;              % EN low: bridge open, no current, coasting
        j.V = j.Ke * j.N * j.omega;
    end
    % --- torque at the output before sliding friction
    Tmotor = j.Kt * j.i - j.bm * j.N * j.omega;        % net torque on the motor shaft
    Tdrive = gearTorque(j, Tmotor) + j.Tload - j.b * j.omega;
    % --- mechanics with stiction (stick-slip):
    if j.locked
        j.omega = 0;
    elseif j.stuck || j.omega == 0
        Ts = j.Ts;
        if j.theta >= j.hi - 1e-9
            Ts = Ts + j.TsStop;   % resting on the end stop: it sticks a little more (climb bottom)
        end
        if abs(Tdrive) <= Ts
            j.stuck = true;   % not enough to break free: stays still
            j.omega = 0;
        else
            j.stuck = false;  % breaks free; sliding friction from now on
            j.omega = h * (Tdrive - j.Tc * sign(Tdrive)) / j.J;
        end
    else
        w = j.omega + h * (Tdrive - j.Tc * sign(j.omega)) / j.J;
        if w * j.omega <= 0
            % The speed crossed zero this step: stop here, and let
            % stiction decide on the next step.
            j.omega = 0;
            j.stuck = abs(Tdrive) <= j.Ts;
        else
            j.omega = w;
        end
    end
    j.theta = j.theta + h * j.omega;
    % --- mechanical end stops: the joint stops dead against them
    if j.theta > j.hi
        j.theta = j.hi;
        j.omega = min(j.omega, 0);
    elseif j.theta < j.lo
        j.theta = j.lo;
        j.omega = max(j.omega, 0);
    end
end
