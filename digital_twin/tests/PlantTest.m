classdef PlantTest < matlab.unittest.TestCase
%PLANTTEST  Sanity checks of the digital twin's physics (plant/AlzonaPlant.m, plant/plant_params.m).
%   Run (from the alzona-matlab folder):
%     runtests('digital_twin/tests/PlantTest.m')
%   Each test builds a fresh plant, drives it with simple inputs and checks a
%   number we can work out by hand from the datasheets:
%     - a free motor spins at the datasheet free speed x duty;
%     - a held motor gives the datasheet stall torque x duty;
%     - the arm hanging with no power stays at 0; dropped at 90 deg it falls back;
%     - the climb switches close and open at their angles (with hysteresis);
%     - one output turn = 28 x gear ratio encoder counts;
%     - the servos follow their pulses, ignore bad pulses, and the forearm's
%       weight slows the elbow;
%     - the interface fields are exactly the shared ones, and every run is identical.

    properties (Constant)
        DT = 0.001   % the co-simulation's step: 1 ms
    end

    methods (TestClassSetup)
        function add_plant_folder(testCase)
            plantDir = fullfile(fileparts(fileparts(mfilename('fullpath'))), 'plant');
            testCase.applyFixture(matlab.unittest.fixtures.PathFixture(plantDir));
        end
    end

    methods (Test)
        function free_motor_reaches_free_speed_times_duty(testCase)
            % A motor with nothing on its gearbox: after a while it spins at
            % 6000 rpm x duty (REV-41-1291), whatever the duty and direction.
            P = PlantTest.unloaded(plant_params());
            P.driver.pathR_ohm = 0;            % the datasheet was measured without our driver
            for duty = [100 50 20 -60]
                plant = AlzonaPlant(P);
                PlantTest.drive(plant, 0.6, duty, duty);
                tr = plant.truth();
                expected = duty / 100 * P.motor.freeSpeed_rpm;
                testCase.verifyEqual(tr.right.motorSpeed_rpm, expected, "RelTol", 1e-3, ...
                    sprintf('right motor at %d %%', duty));
                testCase.verifyEqual(tr.climb.motorSpeed_rpm, expected, "RelTol", 1e-3, ...
                    sprintf('climb motor at %d %%', duty));
                % ... and the output turns N times slower.
                testCase.verifyEqual(tr.right.speed_dps, expected * 6 / P.right.ratio, RelTol=1e-3);
            end
            % With the BTS7960's 16 mohm in the loop it is only a hair slower.
            plant = AlzonaPlant(PlantTest.unloaded(plant_params()));
            PlantTest.drive(plant, 0.6, 100, 100);
            testCase.verifyEqual(plant.truth().right.motorSpeed_rpm, 6000, RelTol=2e-3);
        end

        function held_motor_gives_stall_torque_times_duty(testCase)
            % Clamp the output: the motor shaft torque is 0.105 N*m x duty
            % (REV-41-1291), the current 8.5 A x duty, and after the gearbox
            % the torque is N x efficiency times bigger.
            P = plant_params();
            P.driver.pathR_ohm = 0;
            for duty = [100 35 -100]
                plant = AlzonaPlant(P);
                plant.setLocked("right", true);
                plant.setLocked("climb", true);
                PlantTest.drive(plant, 0.02, duty, duty);
                tr = plant.truth();
                d = duty / 100;
                testCase.verifyEqual(tr.right.shaftTorque_Nm, d * P.motor.stallTorque_Nm, RelTol=1e-6);
                testCase.verifyEqual(tr.right.current_A, d * P.motor.stallCurrent_A, RelTol=1e-6);
                testCase.verifyEqual(tr.climb.shaftTorque_Nm, d * P.motor.stallTorque_Nm, RelTol=1e-6);
                % efficiency per cartridge: the shoulder has 2, the climb the
                % firmware's C_GEAR_STAGES (3 since 4fae5dc7: 3:1+4:1+5:1)
                etaR = P.gear.stageEfficiency ^ P.right.stages;
                etaC = P.gear.stageEfficiency ^ P.climb.stages;
                testCase.verifyEqual(tr.right.outputTorque_Nm, d * 0.105 * P.right.ratio * etaR, RelTol=1e-6);
                testCase.verifyEqual(tr.climb.outputTorque_Nm, d * 0.105 * P.climb.ratio * etaC, RelTol=1e-6);
                testCase.verifyEqual(tr.right.angle_deg, 0, 'a locked joint must not move');
            end
            % With the driver's 16 mohm the stall torque is ~1 % lower.
            plant = AlzonaPlant();
            plant.setLocked("right", true);
            PlantTest.drive(plant, 0.02, 100, 0);
            testCase.verifyEqual(plant.truth().right.shaftTorque_Nm, 0.105, RelTol=0.02);
        end

        function hanging_arm_stays_at_zero_without_power(testCase)
            % Power-on pose, motors braked (0 %), 5 s: nothing moves at all.
            plant = AlzonaPlant();
            sens = PlantTest.drive(plant, 5, 0, 0);
            tr = plant.truth();
            testCase.verifyEqual(tr.right.angle_deg, 0);
            testCase.verifyEqual(sens.encRight, int32(0));
            testCase.verifyEqual(sens.encClimb, int32(0));
            testCase.verifyTrue(tr.right.stuck);
            testCase.verifyTrue(sens.bottomPressed, 'the climb rests on its BOTTOM switch');
            testCase.verifyFalse(sens.topPressed);
        end

        function arm_falls_back_when_power_is_cut_at_90(testCase)
            % Start with the arm held out at 90 deg and the motor braked
            % (0 % = motor leads shorted): gravity brings it back down, it
            % swings a little and comes to rest near 0, inside the band where
            % stiction beats gravity.
            P = plant_params();
            P.right.initialAngle_deg = 90;
            plant = AlzonaPlant(P);
            [~, log] = PlantTest.drive(plant, 4, 0, 0);
            a = log.rightDeg;
            % 60 deg: with the FITTED arm (gravity 22 %, friction 12 % of T100,
            % sim/fit_arm.m, 28 Nov) the braked fall is slower than with the
            % placeholder arm (49 deg after 0.5 s instead of < 45 deg).
            testCase.verifyLessThan(a(500), 60, 'it must be well on the way down after 0.5 s');
            testCase.verifyLessThan(max(a(2:end)), 90, 'it must never rise above where it started');
            % The rest band: gravity torque <= stiction. (Angles here are the
            % plant's joint = gearbox-output angle; since 1 Dec 2026 gravity
            % acts at the real arm angle armAngleScale x that and reaches the
            % shaft x armAngleScale, plant_params.)
            gA = P.right.upperMass_kg * P.right.upperCom_m + ...
                 P.right.foreMass_kg * (P.right.upperLength_m + P.right.foreCom_m);
            ks = P.right.armAngleScale;
            band = asind(P.right.stiction_Nm / (P.gravity_mps2 * ks * gA)) / ks;
            testCase.verifyLessThan(abs(a(end)), band + 0.1);
            testCase.verifyTrue(plant.truth().right.stuck, 'it must come to rest');
            testCase.verifyLessThan(abs(log.rightDps(end)), 1e-9);

            % The braked motor slows the fall: an open bridge (EN low) falls faster.
            P.driver.enabled = false;
            coasting = AlzonaPlant(P);
            [~, logCoast] = PlantTest.drive(coasting, 0.3, 0, 0);
            testCase.verifyLessThan(logCoast.rightDeg(end), a(300));
        end

        function climb_switches_close_and_open_at_their_angles(testCase)
            % Drive the climb up (-) from the bottom to the top, then back
            % down. Each switch must change state exactly when the angle
            % crosses its threshold (BOTTOM 0, TOP -350, hysteresis 0.5).
            P = plant_params();
            C = P.climb;
            plant = AlzonaPlant(P);
            s0 = plant.sensors();
            testCase.verifyTrue(s0.bottomPressed, 'power-on: resting on BOTTOM');
            testCase.verifyFalse(s0.topPressed);

            [~, up] = PlantTest.drive(plant, 2.5, 0, -60);
            [~, down] = PlantTest.drive(plant, 2.5, 0, 40);
            ang = [C.initialAngle_deg; up.climbDeg; down.climbDeg];
            bot = [true; up.bottom; down.bottom];
            top = [false; up.top; down.top];

            % BOTTOM opens going up, once the angle is below 0 - 0.5.
            k = find(~bot, 1);
            testCase.verifyLessThan(ang(k), C.bottomSwitch_deg - C.switchHysteresis_deg);
            testCase.verifyGreaterThanOrEqual(ang(k - 1), C.bottomSwitch_deg - C.switchHysteresis_deg);
            % TOP closes at -350.
            k = find(top, 1);
            testCase.verifyLessThanOrEqual(ang(k), C.topSwitch_deg);
            testCase.verifyGreaterThan(ang(k - 1), C.topSwitch_deg);
            % It stops at the top end stop, past the switch.
            testCase.verifyEqual(min(ang), C.topStop_deg, AbsTol=1e-9);
            % TOP opens going down, once the angle is above -350 + 0.5.
            n = numel(up.climbDeg) + 1;
            k = n + find(~top(n + 1:end), 1);
            testCase.verifyGreaterThan(ang(k), C.topSwitch_deg + C.switchHysteresis_deg);
            testCase.verifyLessThanOrEqual(ang(k - 1), C.topSwitch_deg + C.switchHysteresis_deg);
            % BOTTOM closes again at 0, and the climb ends on its bottom stop.
            k = n + find(bot(n + 1:end), 1);
            testCase.verifyGreaterThanOrEqual(ang(k), C.bottomSwitch_deg);
            testCase.verifyLessThan(ang(k - 1), C.bottomSwitch_deg);
            testCase.verifyEqual(ang(end), C.bottomStop_deg, AbsTol=1e-9);
            % Climbing is - angle, so - counts; never both switches at once.
            testCase.verifyLessThan(up.encClimb(end), 0);
            testCase.verifyFalse(any(bot & top));
        end

        function encoder_counts_28_x_ratio_per_output_turn(testCase)
            % Spin each output several whole turns: the count must be
            % 28 x gear ratio per output turn (right 530.05; climb 1535.32 with the default firmware's 54.83:1),
            % in whole counts, and + duty must give + counts.
            P = PlantTest.unloaded(plant_params());
            plant = AlzonaPlant(P);
            [sens, log] = PlantTest.drive(plant, 3, 30, 30);
            tr = plant.truth();
            turnsR = tr.right.angle_deg / 360;
            turnsC = (tr.climb.angle_deg - P.climb.initialAngle_deg) / 360;
            testCase.verifyGreaterThan(turnsR, 2);
            testCase.verifyGreaterThan(turnsC, 1);
            testCase.verifyEqual(double(sens.encRight) / turnsR, 28 * P.right.ratio, AbsTol=1 / turnsR);
            testCase.verifyEqual(double(sens.encClimb) / turnsC, 28 * P.climb.ratio, AbsTol=1 / turnsC);
            % Every sample is a whole count (int32) and the count only rises.
            testCase.verifyClass(log.encRight, 'int32');
            testCase.verifyGreaterThanOrEqual(diff(double(log.encRight)), 0);
            % At most 1 count from the exact angle (the start phase is 0.5).
            exact = log.rightDeg / 360 * 28 * P.right.ratio;
            testCase.verifyLessThanOrEqual(abs(double(log.encRight) - exact), 0.5 + 1e-9);

            % A swapped encoder cable (encoderWiring = -1) counts the other way.
            P.right.encoderWiring = -1;
            flipped = AlzonaPlant(P);
            s = PlantTest.drive(flipped, 0.5, 30, 0);
            testCase.verifyLessThan(s.encRight, 0);
        end

        function servo_pulses_become_angles(testCase)
            % D8, D27 (the shared scale): Smart Robot Servo, 500..2500 us =
            % 270 deg, 1500 us = centre. D26 (its own scale since 1 Dec 2026,
            % plant_params S.scale.d26): a 180-deg hobby servo, 544..2400 us
            % = 180 deg, 1472 us = centre. (Until 30 Nov D26 was on the REV
            % scale too: 956 us was -73.44 deg and the mano bend 111.4 deg.)
            S = plant_params().servo;
            testCase.verifyEqual(AlzonaPlant.servoUsToDeg([500 1500 2500], S), [-135 0 135], AbsTol=1e-12);
            testCase.verifyEqual(AlzonaPlant.servoUsToDeg([500 1500 2500], S, 'd8'), [-135 0 135], AbsTol=1e-12);
            testCase.verifyEqual(AlzonaPlant.servoUsToDeg([500 1500 2500], S, 'd27'), [-135 0 135], AbsTol=1e-12);
            testCase.verifyEqual(AlzonaPlant.servoUsToDeg([544 1472 2400], S, 'd26'), [-90 0 90], AbsTol=1e-12);
            testCase.verifyEqual(AlzonaPlant.servoUsToDeg(956, S, 'd26'), (956 - 1472) * 180 / 1856, AbsTol=1e-12);   % -50.04
            % the mano's elbow write 40 -> 120 (956 -> 1781 us) bends 80.0 deg
            % (the team video of 30 Nov 2026 says about 75-105 deg, rough)
            testCase.verifyEqual(diff(AlzonaPlant.servoUsToDeg([956 1781], S, 'd26')), 80.01, AbsTol=0.01);
            % Power-on: the servos are where setup() put them.
            plant = AlzonaPlant();
            tr = plant.truth();
            testCase.verifyEqual(tr.servo.d26.angle_deg, (956 - 1472) * 180 / 1856, AbsTol=1e-9);
            testCase.verifyEqual(tr.servo.d8.angle_deg, -3.78, AbsTol=1e-9);
            testCase.verifyEqual(tr.right.elbowBend_deg, 0, 'rest = straight elbow');
        end

        function frozen_servo_ignores_its_pulses(testCase)
            % P.servo.frozen.d8 = true (a what-if switch: no scenario of the
            % twin uses it since the "30-Nov video" setting was removed on
            % 1 Dec 2026): the wrist is commanded 90 -> 150 but stays at rest,
            % while the elbow still follows its pulses.
            P = plant_params();
            P.servo.frozen.d8 = true;
            plant = AlzonaPlant(P);
            a0 = plant.truth().servo.d8.angle_deg;
            act = AlzonaPlant.idleAct();
            act.servoUs.d8 = 2090;
            act.servoUs.d26 = 1781;
            PlantTest.runAct(plant, 0.5, act);
            tr = plant.truth();
            testCase.verifyEqual(tr.servo.d8.angle_deg, a0, 'the frozen wrist does not move');
            testCase.verifyEqual(tr.servo.d26.angle_deg, AlzonaPlant.servoUsToDeg(1781, P.servo, 'd26'), ...
                "AbsTol", 0.01, 'the elbow is not frozen');
            % the default plant has no frozen servo
            Pd = plant_params();
            testCase.verifyFalse(any(cell2mat(struct2cell(Pd.servo.frozen))), 'nothing is frozen by default');
        end

        function servo_follows_with_a_speed_limit(testCase)
            % Wrist D8 from 1472 us to 2090 us (the mano's 90 -> 150):
            % 83.4 deg of travel, no faster than 461.5 deg/s (0.13 s/60 deg).
            P = plant_params();
            plant = AlzonaPlant(P);
            act = AlzonaPlant.idleAct();
            act.servoUs.d8 = 2090;
            n = 400;
            a = zeros(n, 1);
            for k = 1:n
                plant.step(PlantTest.DT, act);
                a(k) = plant.truth().servo.d8.angle_deg;
            end
            target = AlzonaPlant.servoUsToDeg(2090, P.servo);
            rate = 60 / P.servo.speed_s_per60;
            testCase.verifyLessThanOrEqual(max(diff([AlzonaPlant.servoUsToDeg(1472, P.servo); a])), ...
                rate * PlantTest.DT + 1e-9, 'never faster than the datasheet speed');
            testCase.verifyEqual(a(end), target, "AbsTol", 0.01, 'it arrives');
            travel = target - AlzonaPlant.servoUsToDeg(1472, P.servo);
            k90 = find(a >= target - 0.1 * travel, 1);
            testCase.verifyEqual(k90 * PlantTest.DT, 0.9 * travel / rate, "AbsTol", 0.03, ...
                'most of the move is at full speed');
        end

        function servo_ignores_bad_or_missing_pulses(testCase)
            % Pulses outside 500..2500 us, and no pulse at all (NaN =
            % detached), leave the servo where it was told to go last.
            P = plant_params();
            plant = AlzonaPlant(P);
            act = AlzonaPlant.idleAct();
            act.servoUs.d27 = 1800;
            PlantTest.runAct(plant, 0.5, act);
            goal = AlzonaPlant.servoUsToDeg(1800, P.servo);   % +40.5 deg
            for bad = [NaN 400 2600 -1]
                act.servoUs.d27 = bad;
                PlantTest.runAct(plant, 0.3, act);
                sv = plant.truth().servo.d27;
                testCase.verifyEqual(sv.cmd_deg, goal, ...
                    sprintf('pulse %g us must be ignored', bad));
                testCase.verifyEqual(sv.angle_deg, goal, "AbsTol", 1e-6, ...
                    sprintf('the servo stays at its last good command (%g us)', bad));
            end
        end

        function elbow_load_slows_the_elbow(testCase)
            % Bending the elbow (D26 956 -> 1781 us) with the arm hanging lifts
            % the forearm, so with elbowLoad on the move takes longer.
            T = zeros(1, 2);
            for k = 1:2
                P = plant_params();
                P.servo.elbowLoad = (k == 1);
                plant = AlzonaPlant(P);
                act = AlzonaPlant.idleAct();
                act.servoUs.d26 = 1781;
                target = AlzonaPlant.servoUsToDeg(1781, P.servo, 'd26');   % D26's own scale
                n = 0;
                while plant.truth().servo.d26.angle_deg < target - 1 && n < 2000
                    plant.step(PlantTest.DT, act);
                    n = n + 1;
                end
                T(k) = n;
            end
            testCase.verifyGreaterThan(T(1), T(2), 'loaded must be slower');
            testCase.verifyLessThan(T(1), 1.2 * T(2), 'but only a little (forearm << servo torque)');
        end

        function elbow_bend_changes_the_arm_load(testCase)
            % The same shoulder angle needs a different hold torque with the
            % elbow bent: check the gravity torque the plant reports.
            P = plant_params();
            P.right.initialAngle_deg = 90;
            plant = AlzonaPlant(P);
            plant.setLocked("right", true);
            PlantTest.drive(plant, 0.002, 0, 0);
            straight = plant.truth().right.loadTorque_Nm;
            gA = P.right.upperMass_kg * P.right.upperCom_m + ...
                 P.right.foreMass_kg * (P.right.upperLength_m + P.right.foreCom_m);
            ks = P.right.armAngleScale;              % gravity at the REAL angle ks*90, seen at the shaft x ks (1 Dec 2026)
            testCase.verifyEqual(straight, -P.gravity_mps2 * ks * gA * sind(ks * 90), "RelTol", 1e-9, 'straight arm at 90 firmware deg');
            act = AlzonaPlant.idleAct();
            act.servoUs.d26 = 1781;                  % mano elbow
            PlantTest.runAct(plant, 1, act);
            bent = plant.truth().right.loadTorque_Nm;
            testCase.verifyLessThan(abs(bent), abs(straight), 'a bent forearm is closer to the shoulder');
        end

        function interface_is_exactly_the_shared_one(testCase)
            plant = AlzonaPlant();
            sens = plant.step(PlantTest.DT, AlzonaPlant.idleAct());
            testCase.verifyEqual(sort(fieldnames(sens)), ...
                sort({'encRight'; 'encClimb'; 'topPressed'; 'bottomPressed'}));
            testCase.verifyClass(sens.encRight, 'int32');
            testCase.verifyClass(sens.encClimb, 'int32');
            testCase.verifyClass(sens.topPressed, 'logical');
            testCase.verifyClass(sens.bottomPressed, 'logical');
            % Mistakes in act are caught with a clear error.
            act = AlzonaPlant.idleAct();
            testCase.verifyError(@() plant.step(PlantTest.DT, rmfield(act, 'servoUs')), 'AlzonaPlant:act');
            bad = act; bad.dutyRight = 101;
            testCase.verifyError(@() plant.step(PlantTest.DT, bad), 'AlzonaPlant:duty');
            bad = act; bad.dutyClimb = NaN;
            testCase.verifyError(@() plant.step(PlantTest.DT, bad), 'AlzonaPlant:duty');
            bad = act; bad.servoUs = rmfield(bad.servoUs, 'd8');
            testCase.verifyError(@() plant.step(PlantTest.DT, bad), 'AlzonaPlant:servo');
            testCase.verifyError(@() plant.step(0, act), 'AlzonaPlant:dt');
        end

        function battery_current_is_duty_times_the_on_current(testCase)
            % The motor's L/R (0.35 ms) is much shorter than the 5 ms PWM
            % period, so the current settles inside each pulse. A stalled
            % motor at 35 % then draws (Vbus/R) for 35 % of the time: the
            % battery gives 0.35 * Vbus/R, about 2.9 A. The old formula
            % (duty x average current) gave 0.35 * 0.35 * Vbus/R, ~1 A.
            P = plant_params();
            P.battery.internalR_ohm = 0.1;
            plant = AlzonaPlant(P);
            plant.setLocked("climb", true);
            plant.setLocked("right", true);
            PlantTest.drive(plant, 0.05, 0, 35);
            K = AlzonaPlant.motorConstants(P);
            R = K.R_ohm + P.driver.pathR_ohm + P.driver.wireR_ohm;
            d = 0.35;
            vbus = P.battery.voltage_V / (1 + P.battery.internalR_ohm * d / R);
            testCase.verifyEqual(plant.Vbus_V, vbus, RelTol=1e-9);
            Iin = (P.battery.voltage_V - plant.Vbus_V) / P.battery.internalR_ohm;
            testCase.verifyEqual(Iin, d * vbus / R, RelTol=1e-9);
            testCase.verifyGreaterThan(Iin, 2.8);
            % ... while the motor's own (average) current is duty * Vbus / R.
            testCase.verifyEqual(plant.truth().climb.current_A, d * vbus / R, RelTol=1e-6);
        end

        function backdriven_gearbox_brakes_by_one_over_efficiency(testCase)
            % Gravity pulls the climb down while its braked motor (0 %) holds
            % back: the power flows from the load into the motor, so the
            % gearbox gives N*Tmotor/eta at the output (not eta*N*Tmotor).
            P = PlantTest.unloaded(plant_params());
            P.climb.gravityTorque_Nm = 1.0;           % pulls DOWN (+)
            P.climb.loadInertia_kgm2 = 0.01;
            plant = AlzonaPlant(P);
            PlantTest.drive(plant, 0.2, 0, 0);
            c = plant.Climb;
            tr = plant.truth();
            Tm = c.Kt * c.i - c.bm * c.N * c.omega;
            testCase.verifyGreaterThan(c.omega, 0, 'the climb must be falling');
            testCase.verifyLessThan(Tm, 0, 'the braked motor must hold back');
            testCase.verifyEqual(tr.climb.outputTorque_Nm, c.N * Tm / c.eta, RelTol=1e-12);
            % Driven the normal way (motor pushes the way it moves): eta*N*Tm.
            plant = AlzonaPlant(PlantTest.unloaded(plant_params()));
            PlantTest.drive(plant, 0.2, 0, 50);
            c = plant.Climb;
            Tm = c.Kt * c.i - c.bm * c.N * c.omega;
            testCase.verifyEqual(plant.truth().climb.outputTorque_Nm, c.eta * c.N * Tm, RelTol=1e-12);
        end

        function every_run_is_identical(testCase)
            % Same inputs -> exactly the same outputs (fixed-step integrator,
            % nothing random).
            out = cell(1, 2);
            for r = 1:2
                plant = AlzonaPlant();
                act = AlzonaPlant.idleAct();
                n = 1500;
                log = zeros(n, 4);
                for k = 1:n
                    act.dutyRight = 35 * sin(k / 200);
                    act.dutyClimb = -50 * (k < 900) + 20 * (k >= 900);
                    act.servoUs.d26 = 956 + floor(k / 3);
                    s = plant.step(PlantTest.DT, act);
                    tr = plant.truth();
                    log(k, :) = [double(s.encRight), double(s.encClimb), tr.right.angle_deg, tr.servo.d26.angle_deg];
                end
                out{r} = log;
            end
            testCase.verifyEqual(out{1}, out{2});
        end
    end

    methods (Static)
        function P = unloaded(P)
            % A motor + gearbox with nothing on the output: no arm, no climb
            % load, no joint friction, no end stops.
            P.right.upperMass_kg = 0;
            P.right.foreMass_kg = 0;
            P.right.coulomb_Nm = 0;
            P.right.stiction_Nm = 0;
            P.right.viscous_Nms = 0;
            P.climb.loadInertia_kgm2 = 0;
            P.climb.gravityTorque_Nm = 0;
            P.climb.coulomb_Nm = 0;
            P.climb.stiction_Nm = 0;
            P.climb.viscous_Nms = 0;
            P.climb.topStop_deg = -Inf;
            P.climb.bottomStop_deg = Inf;
        end

        function [sens, log] = drive(plant, T_s, dutyRight, dutyClimb)
            % Run T_s seconds at fixed duties (servos: no pulses).
            act = AlzonaPlant.idleAct();
            act.dutyRight = dutyRight;
            act.dutyClimb = dutyClimb;
            [sens, log] = PlantTest.runAct(plant, T_s, act);
        end

        function [sens, log] = runAct(plant, T_s, act)
            % Run T_s seconds with the same act every 1 ms; log each step.
            n = round(T_s / PlantTest.DT);
            log.rightDeg = zeros(n, 1);
            log.rightDps = zeros(n, 1);
            log.climbDeg = zeros(n, 1);
            log.encRight = zeros(n, 1, 'int32');
            log.encClimb = zeros(n, 1, 'int32');
            log.top = false(n, 1);
            log.bottom = false(n, 1);
            for k = 1:n
                sens = plant.step(PlantTest.DT, act);
                tr = plant.truth();
                log.rightDeg(k) = tr.right.angle_deg;
                log.rightDps(k) = tr.right.speed_dps;
                log.climbDeg(k) = tr.climb.angle_deg;
                log.encRight(k) = sens.encRight;
                log.encClimb(k) = sens.encClimb;
                log.top(k) = sens.topPressed;
                log.bottom(k) = sens.bottomPressed;
            end
        end
    end
end
