classdef ArmAngleScaleTest < matlab.unittest.TestCase
    %ARMANGLESCALETEST  The arm's encoder-to-real angle scale (plant_params R.armAngleScale, 1 Dec 2026) and the mano pose it gives.
    %   Two sources, one arm: the robot's own log of 1 Dec 2026 prints
    %   "> Right -> 120.9 deg" at the top of every mano (the ENCODER reached
    %   the 120 deg target), and the team's video of 30 Nov 2026
    %   (Video_20261130_151010_675.mp4) shows the REAL upper arm at ~92 deg
    %   (75-110) with the hand resting at the visor. The plant links them:
    %   real arm angle = armAngleScale x firmware angle (0.76, ESTIMATE), a
    %   rigid extra reduction after the gearbox. Checked here:
    %     * the firmware keeps its own numbers (target 120); the scale is a
    %       plant number inside the video's range
    %     * the plant: gravity acts at the REAL angle and reaches the gearbox
    %       output x scale; the encoder counts the gearbox angle only;
    %       truth().right.armAngle_deg = scale x angle_deg; scale 1 = the
    %       plant as it was until 30 Nov
    %     * the default MATLAB twin (firmware 2282fbf3 as written): the
    %       firmware's angle holds ~120 at the top, the real arm ~91, inside
    %       the video's 75-110
    %     * the 3D pose (sm_fk + the look's meshes): at that real angle the
    %       hand is at the visor glass, not inside the helmet; with scale 1
    %       (the arm really at 120) the same layout puts it INTO the helmet
    %     * the joined Simulink model: its shoulder_deg is the firmware's
    %       angle and its Simscape palm sensor sits where sm_fk puts the
    %       palm at the REAL angle (scale x shoulder_deg)
    %   About 2 minutes. Run:  results = runtests('ArmAngleScaleTest')

    properties
        root
        run      % run_twin, default (2282fbf3), 30 s
        J        % sim_alzona_twin, default, 12 s
    end

    methods (TestClassSetup)
        function runIt(tc)
            tc.root = fileparts(fileparts(mfilename('fullpath')));
            for d = {'fw', 'plant', 'sim', 'simscape', 'simulink'}
                tc.applyFixture(matlab.unittest.fixtures.PathFixture(fullfile(tc.root, d{1})));
            end
            twin_paths(tc.root);
            tc.applyFixture(matlab.unittest.fixtures.SuppressedWarningsFixture('run_twin:liveIno'));
            tc.run = run_twin(struct('duration_s', 30, 'recordEvery_ms', 5));
            tc.J = sim_alzona_twin(struct('duration_s', 12, 'label', "testScale"));
            tc.addTeardown(@() closeModels());
        end
    end

    methods (Test)
        function firmwareKeepsItsNumbersPlantHasTheScale(tc)
            fw = fw_params();
            tc.verifyEqual(double(fw.MANO_TARGET_DEG), 120, 'firmware 2282fbf3 line 336: the twin does not change it');
            tc.verifyEqual(double(fw.rightSide.upDeg), 120);
            pp = plant_params();
            ks = pp.right.armAngleScale;
            tc.verifyGreaterThanOrEqual(ks, 75 / 120.9, 'inside the video''s range (upper arm 75-110 deg at 120.9 encoder deg)');
            tc.verifyLessThanOrEqual(ks, 110 / 120.9);
            tc.verifyEqual(ks, 0.76, 'AbsTol', 1e-12, 'the ESTIMATE 92 / 120.9');
            tc.verifyFalse(any(cell2mat(struct2cell(pp.servo.frozen))), 'no frozen servo by default');
            tc.verifyGreaterThan(pp.climb.bowLinkRatio, 0, 'the head follows the climb by default');
        end

        function gravityActsAtTheRealAngle(tc)
            % Arm locked at 100 firmware deg, elbow straight: the load torque
            % at the gearbox output is -g*ks*Mt*sin(ks*100 deg).
            for ks = [1, 0.76]
                P = plant_params();
                P.right.armAngleScale = ks;
                P.right.initialAngle_deg = 100;
                plant = AlzonaPlant(P);
                plant.setLocked("right", true);
                act = AlzonaPlant.idleAct();
                for k = 1:5, plant.step(0.001, act); end
                tr = plant.truth();
                R = P.right;
                Mt = R.upperMass_kg * R.upperCom_m + R.foreMass_kg * (R.upperLength_m + R.foreCom_m);
                tc.verifyEqual(tr.right.loadTorque_Nm, -P.gravity_mps2 * ks * Mt * sind(ks * 100), 'RelTol', 1e-9, ...
                    sprintf('load torque with armAngleScale %.2f', ks));
                tc.verifyEqual(tr.right.armAngle_deg, ks * tr.right.angle_deg, 'AbsTol', 1e-12);
            end
        end

        function encoderCountsTheGearboxAngle(tc)
            % The same gearbox angle gives the same count whatever the scale.
            n = zeros(1, 2);
            ksList = [1, 0.76];
            for i = 1:2
                P = plant_params();
                P.right.armAngleScale = ksList(i);
                P.right.initialAngle_deg = 0;
                plant = AlzonaPlant(P);
                act = AlzonaPlant.idleAct();
                act.dutyRight = 40;
                for k = 1:400, plant.step(0.001, act); end
                tr = plant.truth();
                n(i) = double(tr.right.count) / tr.right.angle_deg;   % counts per gearbox degree
            end
            tc.verifyEqual(n(2), n(1), 'RelTol', 0.02, 'counts per gearbox degree');
            P = plant_params();
            tc.verifyEqual(n(1), P.encoder.countsPerMotorRev * P.right.ratio / 360, 'RelTol', 0.02);
        end

        function defaultTwinHoldsRealArmNear91(tc)
            ts = tc.run.ts;  L = tc.run.log;
            tc.verifyFalse(any(contains(L.text, "angle move stopped")), 'no guard fires');
            atTop = ts.sidePhase == AlzonaFirmware.S_TOP_PAUSE;
            tc.assertTrue(any(atTop), 'the mano reaches its top pause');
            ks = tc.run.plantParams.right.armAngleScale;
            tc.verifyLessThanOrEqual(max(abs(ts.armAngle_deg(atTop) - 120)), 3, 'the firmware''s angle holds about 120 (log: 120.9)');
            tc.verifyEqual(ts.armReal_deg, ks * ts.armAngle_deg, 'AbsTol', 1e-9);
            aReal = median(ts.armReal_deg(atTop));
            tc.verifyGreaterThanOrEqual(aReal, 75, 'video: upper arm 75-110 deg');
            tc.verifyLessThanOrEqual(aReal, 110);
            tc.verifyEqual(aReal, ks * 120, 'AbsTol', 3);
            % the elbow bends 80 deg (40 -> 120 on the 180-deg scale; video 75-105)
            S = tc.run.plantParams.servo;
            bend = max(ts.d26_deg) - AlzonaPlant.servoUsToDeg(956, S, 'd26');
            tc.verifyEqual(bend, 80.0, 'AbsTol', 0.2);
        end

        function handIsAtTheVisorNotInTheHelmet(tc)
            P = sm_params();  geo = sm_geometry(P);
            ts = tc.run.ts;
            atTop = ts.sidePhase == AlzonaFirmware.S_TOP_PAUSE;
            q = struct('shoulder', median(ts.armReal_deg(atTop)), 'elbow', 80.0, 'wrist', 0, ...
                'd27', P.right.elbowPlane_deg, 'bow', 0, 'climb', 0);
            [rhoMin, rhoTip, front, zTip, dTip] = handVsHelmet(geo, q);
            tc.verifyGreaterThan(rhoMin, 0.93, 'no part of the hand through the visor glass (it sits 6 mm behind the shell line, rho ~0.95)');
            % the video: the hand 0-8 cm in front of the glass, fingertips on it
            % (rough). The twin's fingertips at the median hold angle (91.9 real
            % deg, wrist not yet turned): about 3.4 cm in front of the shell line.
            tc.verifyGreaterThan(rhoTip, 1, 'the fingertips are in front of the shell, not inside it');
            tc.verifyLessThan(dTip, 0.08, 'the fingertips are at most 8 cm in front of the shell (video: 0-8 cm)');
            tc.verifyGreaterThan(front, 0.5, 'in front of the visor (toward the visor''s centre direction)');
            tc.verifyLessThan(abs(zTip), 0.04, 'at about the helmet centre''s height (video: 3-5 cm below the brim)');
            % without the scale the arm would really be at the firmware's 120:
            % the same layout puts the hand INTO the helmet
            q.shoulder = 120;
            tc.verifyLessThan(handVsHelmet(geo, q), 0.9, 'at a real 120 deg the hand goes into the helmet (contact not modelled)');
        end

        function joinedModelUsesTheRealAngleIn3D(tc)
            Y = tc.J.Y;
            P = sm_params();  geo = sm_geometry(P);
            ks = P.right.armAngleScale;
            tc.verifyGreaterThan(max(Y.shoulder_deg), 110, 'shoulder_deg is the firmware''s angle (target 120)');
            k = find(Y.shoulder_deg >= max(Y.shoulder_deg) - 0.5, 1);
            q.shoulder = ks * Y.shoulder_deg(k);
            q.climb = Y.climb_deg(k);  q.bow = Y.bow_deg(k);  q.elbow = Y.elbowJoint_deg(k);
            q.wrist = P.sm.wristSign * (Y.servo_d8_deg(k) - P.smx.servoInit_deg(2));
            q.d27 = P.sm.d27Sign * (Y.servo_d27_deg(k) - P.smx.servoInit_deg(3)) + P.right.elbowPlane_deg;
            T = sm_fk(geo, q);
            pt = geo.points(strcmp({geo.points.name}, 'palm'));
            p = T.hand * [pt.pos_m(:); 1];
            tc.verifyLessThan(norm(p(1:3)' - Y.palm_xyz_m(k, :)), 1e-6, ...
                'the Simscape palm sensor = sm_fk at armAngleScale x shoulder_deg');
        end
    end
end

function [rhoMin, rhoTip, front, zTip, dTip] = handVsHelmet(geo, q)
% The hand's vertices against the helmet ellipsoid (alzona_look: radii
% 0.124 / 0.119 / 0.140 m about the helmet centre; rho < 1 = inside).
L = alzona_look(geo);
hand = L.parts(strcmp({L.parts.body}, 'hand'));
V = vertcat(hand.V);
T = sm_fk(geo, q);
W = V * T.hand(1:3, 1:3)' + T.hand(1:3, 4)';
hd = geo.shapes(strcmp({geo.shapes.name}, 'head'));
Rh = T.head(1:3, 1:3);  ph = T.head(1:3, 4)';
Ph = (W - ph) * Rh - hd.pos_m(:)';           % hand in the head frame, relative to the helmet centre
u = Ph ./ [0.124 0.119 0.140];
rho = sqrt(sum(u .^ 2, 2));
rhoMin = min(rho);
tip = V(:, 3) < min(V(:, 3)) + 0.012;        % the fingertips (most distal 12 mm)
rhoTip = mean(rho(tip));
m = [cosd(30) 0 -sind(30)];                  % visor centre direction (alzona_look visorTilt 30 deg)
pt = mean(Ph(tip, :), 1);
front = (pt / norm(pt)) * m';
zTip = pt(3);
dTip = norm(pt) * (1 - 1 / rhoTip);          % m, the fingertips' distance outside the shell along the ray from the helmet centre
end

function closeModels()
for m = {'alzona_twin', 'alzona_controller'}
    if bdIsLoaded(m{1}), close_system(m{1}, 0); end
end
end
