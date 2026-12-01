classdef TwinScenarioTest < matlab.unittest.TestCase
    %TWINSCENARIOTEST  Whole-robot scenarios: the firmware replica and the plant run together (sim/run_twin.m).
    %   FirmwareReplicaTest checks the firmware alone, PlantTest the physics
    %   alone. These tests check that the two parts FIT: a full mano runs
    %   through, the events come in the right order, the arm, servos and
    %   climb do what the firmware asks, and "stop" in the middle of a mano
    %   behaves like the .ino says. All runs use the firmware dc737298
    %   (fw_versions.m) unless they say otherwise: the first bow firmware,
    %   the one these scenarios and the plant's placeholders were made for.
    %   run_twin gives the plant the climb gearbox of the run's firmware
    %   (plant_params(P): 5:1+5:1 for dc737298). The twin's default is now
    %   2282fbf3 (3:1+4:1+5:1, speed limit, power cap); its climb law is
    %   checked in ClimbLawTest and against the robot's own telemetry in
    %   TelemetryTest / TelemetryReplayTest; here it runs the 27 Nov bow with
    %   the dead climb encoder (scenario "encoderDead") and a mano with the
    %   climb not connected (scenario "climbUnplugged", as the team left it on
    %   purpose for the 30 Nov video and the 1 Dec 2026 manos).
    %   Run:  results = runtests('TwinScenarioTest')      (about 2 minutes)
    %
    %   Many numbers of the plant are placeholders (plant_params.m, "ESTIMATE").
    %   Tests that depend on them say so; they check the twin's STRUCTURE
    %   (what causes what), not the robot's real values.

    properties
        P        % firmware constants (fw_params), shared
        nom      % the nominal mano: "mano" at 1 s, 50 s simulated
        fixd     % the same with the line-827 fix, 12 s
        stp      % "mano" at 1 s, "stop" at 3 s (the climb is going UP), 15 s
        stpDown  % "mano" at 1 s, "stop" half-way through the climb's run DOWN, 15 s
        no696    % the nominal mano with line 696 taken out (tests/helpers), 9 s
        bow      % the Climb button: "climb" at 1 s, 15 s
        dead     % default firmware (2282fbf3), scenario "encoderDead": "climb" at 1 s, 10 s
    end

    methods (TestClassSetup)
        function runScenarios(tc)
            root = fileparts(fileparts(mfilename('fullpath')));          % ...\digital_twin
            tc.applyFixture(matlab.unittest.fixtures.PathFixture(fullfile(root, 'fw')));
            tc.applyFixture(matlab.unittest.fixtures.PathFixture(fullfile(root, 'plant')));
            tc.applyFixture(matlab.unittest.fixtures.PathFixture(fullfile(root, 'sim')));
            tc.applyFixture(matlab.unittest.fixtures.PathFixture(fullfile(root, 'tests', 'helpers')));
            tc.applyFixture(matlab.unittest.fixtures.SuppressedWarningsFixture('run_twin:liveIno'));
            tc.P = fw_params("dc737298");
            tc.nom = run_twin(struct('duration_s', 50, 'fwParams', tc.P));
            tc.fixd = run_twin(struct('duration_s', 12, 'fwParams', tc.P, ...
                'fixClimbOverflow', true, 'label', "fixClimbOverflow"));
            tc.stp = run_twin(struct('duration_s', 15, 'fwParams', tc.P, 'label', "stop", ...
                'commands', {{1, "mano"; 3, "stop"}}));
            % "stop" in the middle of the climb's run DOWN of the nominal mano
            E = tc.nom.events;
            tDown = E.abs_s(E.event == "climb run down starts");
            tBottom = E.abs_s(E.event == "BOTTOM switch");
            tStop = round((tDown + tBottom) / 2, 3);
            tc.stpDown = run_twin(struct('duration_s', 15, 'fwParams', tc.P, 'label', "stopDown", ...
                'commands', {{1, "mano"; tStop, "stop"}}));
            tc.stpDown.tStop = tStop;
            tc.no696 = run_twin(struct('duration_s', 9, 'fwParams', tc.P, 'label', "no696", ...
                'fwClass', "AlzonaFirmwareNo696"));
            tc.bow = run_twin(struct('duration_s', 15, 'fwParams', tc.P, 'label', "bow", ...
                'commands', {{1, "climb"}}));
            tc.dead = run_twin(struct('duration_s', 10, 'scenario', "encoderDead", ...
                'commands', {{1, "climb"}}));
        end
    end

    methods (Test)

        function fullManoCompletes(tc)
            out = tc.nom;  fw = out.fw;
            tc.verifyEqual(out.info.fwId, "dc737298");
            tc.verifyEqual(fw.rightSide.phase, AlzonaFirmware.S_IDLE, 'The mano did not end.');
            tc.verifyEqual(fw.manoClimb, AlzonaFirmware.MC_IDLE, 'The mano climb did not end.');
            tc.verifyEqual(fw.climbRunDir, 0);
            tc.verifyFalse(fw.rightMotor.posMode, 'restAtStart (2007) leaves angle mode.');
            tc.verifyFalse(fw.climbMotor.posMode, 'climbService (1011) turns the climb off at BOTTOM.');
            tc.verifyEqual(out.ts.armDuty_pct(end), 0);
            tc.verifyEqual(out.ts.climbDuty_pct(end), 0);
            txt = out.log.text(out.log.t_s > 0.1);
            tc.verifyTrue(any(txt == "Right arm back at the start"));
            tc.verifyFalse(any(contains(txt, "angle move stopped")), 'A guard fired in the nominal mano.');
            tc.verifyFalse(any(startsWith(txt, "! MANO")), 'A mano warning in the nominal mano.');
            % The twin's notes are empty: the mano uses nothing the twin leaves
            % out, and the firmware is a version the replica models.
            tc.verifyEmpty(out.info.twinNotes);
        end

        function eventsInTheRightOrder(tc)
            E = tc.nom.events;
            ev = @(name) E.rel_s(E.event == name);
            need = ["mano start", "arm ramp up starts", "climb run up starts", "TOP switch", ...
                "climb done at TOP", "mano: climb at TOP", "climb run down starts", ...
                "BOTTOM switch", "climb done at BOTTOM", "wrist back (pause over)", ...
                "arm ramp down starts", "arm back at start"];
            for n = need
                tc.verifyFalse(isnan(ev(n)), "Missing event: " + n);
            end
            tc.verifyEqual(ev("arm ramp up starts"), 0);              % same pass as "mano" (startSide)
            tc.verifyEqual(ev("climb run up starts"), 0);
            % the climb: up, TOP (3 lines in one pass), 3 s wait, down, BOTTOM (2 lines in one pass)
            tc.verifyGreaterThan(ev("TOP switch"), 0);
            tc.verifyEqual(ev("climb done at TOP"), ev("TOP switch"));
            tc.verifyEqual(ev("mano: climb at TOP"), ev("TOP switch"));
            tc.verifyEqual(ev("climb run down starts") - ev("mano: climb at TOP"), ...
                tc.P.MANO_CLIMB_TOP_MS / 1000, 'AbsTol', 1e-9);       % MC_TOP_WAIT (1814)
            tc.verifyGreaterThan(ev("BOTTOM switch"), ev("climb run down starts"));
            tc.verifyEqual(ev("climb done at BOTTOM"), ev("BOTTOM switch"));
            % the arm: up, (wrist up), 3 s pause, wrist back, down, back
            tc.verifyGreaterThan(ev("wrist back (pause over)"), ev("arm ramp up starts"));
            tc.verifyGreaterThan(ev("arm ramp down starts"), ev("wrist back (pause over)"));
            tc.verifyGreaterThan(ev("arm back at start"), ev("arm ramp down starts"));
            ts = tc.nom.ts;
            tPause = ts.t_s(find(ts.sidePhase == AlzonaFirmware.S_TOP_PAUSE, 1));
            tWristBack = E.abs_s(E.event == "wrist back (pause over)");
            tc.verifyEqual(tWristBack - tPause, tc.P.MANO_TOP_PAUSE_MS / 1000, 'AbsTol', 1e-9);   % (1926)
            % The climb is back before the arm, so the mano ends WITHOUT
            % "MANO DONE" (S_ARM_DOWN goes straight to S_IDLE, 2012-2013;
            % spec open question 25). The twin must show that too.
            tc.verifyLessThan(ev("BOTTOM switch"), ev("arm back at start"));
            tc.verifyTrue(isnan(ev("arm done, climb pending")));
            tc.verifyTrue(isnan(ev("mano done")));
        end

        function armReaches120(tc)
            ts = tc.nom.ts;
            up = double(tc.P.MANO_TARGET_DEG);
            tc.verifyGreaterThan(max(ts.armAngle_deg), up - 2);
            tc.verifyLessThan(max(ts.armAngle_deg), up + 6, 'Too much overshoot.');
            atTop = ts.sidePhase == AlzonaFirmware.S_TOP_PAUSE;
            tc.verifyTrue(any(atTop));
            % 3 deg: with the FITTED shoulder stiction (12 % of T100, sim/fit_arm.m,
            % 28 Nov) the arm stops up to ~2.9 deg from the target before the
            % hold law settles (it was 2 deg with the placeholder arm). The
            % real run 102 (26 Nov) began its descent at 120.9 deg.
            tc.verifyLessThanOrEqual(max(abs(ts.armAngle_deg(atTop) - up)), 3, ...
                'The arm must hold about 120 deg during the 3 s top pause.');
            tc.verifyEqual(unique(ts.armTarget_deg(atTop)), up);
            % the mano hold cap (795-796): never more than 35 % on the arm
            inMano = ts.sidePhase ~= AlzonaFirmware.S_IDLE;
            tc.verifyLessThanOrEqual(max(abs(ts.armDuty_pct(inMano))), double(tc.P.MANO_HOLD_MAX));
            % and back down at the end (it rests on the gearbox friction)
            tc.verifyLessThan(abs(ts.armAngle_deg(end)), 6);
        end

        function heavierArmStallsUnderTheManoCap(tc)
            % The arm's timing "matches" the robot only while gravity +
            % friction need less than the 35 % mano cap (789-790). With both
            % arm masses doubled (the FITTED masses x2: gravity 52 % of T100
            % since the fit of 1 Dec 2026, above the 35 % cap) the twin stalls
            % and aborts like the real mano of 26 Nov 15:39:17 (a what-if: the
            % cause of that real stop is not established): lag guard about
            % 3 s after the start, back within one encoder count of the
            % start, back at the start. (The climb's own lines, e.g. its TOP
            % event, may come in between: they are left out of the arm's
            % sequence.)
            % CHANGED 1 Dec 2026 (arm-angle scale 0.76 and the refit), two
            % checks that were not robot data:
            %  - "reached 0.7 deg" exactly -> any value within one encoder
            %    count (0.68 deg) of the start. The firmware looks at the arm
            %    every 10 ms (RAMP_INTERVAL_MS) while it falls back at about
            %    200 deg/s, so which count it prints is the luck of that
            %    phase: after the 22 mano lag-guard aborts in arduino.log the
            %    robot printed 0.0 (11 times), 0.7 (7, 15:39:20 among them)
            %    and -0.7 (4). The twin prints 0.0 (x2), 0.0 (x2.2), 0.7 (x2.5).
            %  - "stalls below the 40 deg elbow latch" -> below the highest
            %    angle the log allows: the guard fired 3 s (whole seconds)
            %    after the start, so the arm last moved 1 deg within 0.5-2.5 s
            %    (data/past_tests, last_progress_window_s), when the 30 deg/s
            %    ramp target was at most 75 deg. The x2 arm now stalls at
            %    41.9 firmware deg, just past the latch (it was below it with
            %    the fit of 28 Nov), so its elbow starts to bend before the
            %    abort; the log cannot show where the real arm stalled or
            %    whether its elbow moved.
            % NOT ROBOT DATA EITHER (said 1 Dec 2026, check unchanged): the
            % abort-time check below, 3.158 +- 0.2 s after the start, is the
            % old placeholder-arm twin's own value (results/
            % arm_margin_sweep_dc737298.csv, mass factor 2). The robot's log
            % says 3 s, in whole seconds (+-1 s).
            pp = plant_params(tc.P);                   % the climb gearbox of dc737298
            pp.right.upperMass_kg = 2 * pp.right.upperMass_kg;
            pp.right.foreMass_kg  = 2 * pp.right.foreMass_kg;
            out = run_twin(struct('duration_s', 6, 'fwParams', tc.P, 'plantParams', pp, 'label', "heavy"));
            L = out.log(out.log.t_s > 0.1, :);
            k = find(L.text == "! Right angle move stopped: mano: the arm is not moving (blocked, or encoder loose).", 1);
            tc.assertNotEmpty(k, 'The heavy arm did not trip the lag guard.');
            tc.verifyEqual(L.t_s(k) - 1, 3.158, 'AbsTol', 0.2);
            armTxt = L.text(k + 1:end);
            armTxt = armTxt(~contains(armTxt, "climb", 'IgnoreCase', true) & ~contains(armTxt, ["TOP limit", "BOTTOM limit"]));
            tc.assertGreaterThanOrEqual(numel(armTxt), 4, 'the arm did not finish going back');
            tc.verifyEqual(armTxt([1 2 4]), ["> Right -> 0.0 deg at up to 5%"; ...
                "Right arm move stopped - going back to the start"; "Right arm back at the start"]);
            tc.verifyTrue(ismember(armTxt(3), "> Right reached " + ["-0.7", "0.0", "0.7"] + " deg (holding)"), ...
                "back within one encoder count of the start, as the robot (0.7 deg at 15:39:20): " + armTxt(3));
            ts = out.ts;
            lastMove_s = 2.5;                          % data/past_tests: run 101 last moved 1 deg within 0.5-2.5 s
            tc.verifyLessThan(max(ts.armAngle_deg), lastMove_s * double(tc.P.MANO_ARM_UP_DEG_S), ...
                'It must stall where the log allows: the ramp target at 2.5 s.');
            if max(ts.armAngle_deg) >= double(tc.P.MANO_ELBOW_FROM_DEG)   % past the latch: the elbow started (1902)
                tc.verifyGreaterThan(max(ts.elbowWrite_deg), double(tc.P.MANO_ELBOW_FROM_DEG));
            end
            tc.verifyEqual(ts.d26_us(end), 956, 'the abort puts the elbow back at rest');
            up = ts.sidePhase == AlzonaFirmware.S_ARM_UP;
            tc.verifyEqual(max(abs(ts.armDuty_pct(up))), double(tc.P.MANO_HOLD_MAX), ...
                'It stalls AT the 35 % cap.');
            % the nominal arm finishes: no guard fires, and it touches the cap
            % only briefly. CHANGED 1 Dec 2026: until then "it stays under the
            % cap" (the 28 Nov fit peaked at 34 %). The fit of 1 Dec (arm-angle
            % scale 0.76) gives g + c = 35 % = the cap: the nominal arm rides
            % the cap for ~0.3 s as it passes level and still finishes.
            ts = tc.nom.ts;
            up = ts.sidePhase == AlzonaFirmware.S_ARM_UP;
            tc.verifyLessThanOrEqual(max(abs(ts.armDuty_pct(up))), double(tc.P.MANO_HOLD_MAX));
            tc.verifyLessThan(nnz(up & abs(ts.armDuty_pct) >= double(tc.P.MANO_HOLD_MAX)) * median(diff(ts.t_s)), 1.0, ...
                'the nominal arm rides the cap for less than 1 s');
            tc.verifyFalse(any(contains(tc.nom.log.text, "angle move stopped")), 'no guard fires in the nominal mano');
        end

        function elbowAndWristSequence(tc)
            ts = tc.nom.ts;  P = tc.P;
            tE = stepTimes(ts.elbowWrite_deg, ts.t_s);
            tW = stepTimes(ts.wristWrite_deg, ts.t_s);
            % elbow 40 -> 120 starts only once the shoulder is at 40 deg (1902)
            iE = find(ts.t_s == tE.up(1), 1);
            tc.verifyGreaterThanOrEqual(ts.armMeasured_deg(iE), double(P.MANO_ELBOW_FROM_DEG));
            % wrist 90 -> 150 starts after the elbow arrived and the ramp ended (1916-1920)
            tc.verifyGreaterThan(tW.up(1), tE.up(end));
            iW = find(ts.t_s == tW.up(1), 1);
            tc.verifyFalse(ts.manoRamping(iW));
            % back: wrist first (150 -> 90), then the elbow, 60 ms after the last wrist step
            tc.verifyGreaterThan(tW.down(1), tW.up(end));
            tc.verifyEqual(round((tE.down(1) - tW.down(end)) * 1000), double(P.MANO_SWEEP_BACK_MS));
            tc.verifyEqual(numel(tE.up), 80);  tc.verifyEqual(numel(tE.down), 80);
            tc.verifyEqual(numel(tW.up), 60);  tc.verifyEqual(numel(tW.down), 60);
            % the pulses (Servo.write) and D27 that never moves
            tc.verifyEqual(ts.d26_us(1), 956);
            tc.verifyEqual(max(ts.d26_us), 1781);
            tc.verifyEqual(max(ts.d8_us), 2090);
            tc.verifyEqual(unique(ts.d27_us), 1472);
            % the plant's servos follow: at the top they are where they were asked
            atTop = ts.sidePhase == AlzonaFirmware.S_TOP_PAUSE;
            S = tc.nom.plant.P.servo;
            iEnd = find(atTop, 1, 'last');
            % (each servo on its own pulse scale: D26 180-deg hobby, D8 REV 270-deg)
            tc.verifyEqual(ts.d26_deg(iEnd), AlzonaPlant.servoUsToDeg(1781, S, 'd26'), 'AbsTol', 1);
            tc.verifyEqual(ts.d8_deg(iEnd), AlzonaPlant.servoUsToDeg(2090, S, 'd8'), 'AbsTol', 1);
            % and back at rest at the end
            tc.verifyEqual(ts.d26_deg(end), AlzonaPlant.servoUsToDeg(956, S, 'd26'), 'AbsTol', 0.5);
            tc.verifyEqual(ts.d8_deg(end), AlzonaPlant.servoUsToDeg(1472, S, 'd8'), 'AbsTol', 0.5);
        end

        function climbReachesTopThenBottom(tc)
            ts = tc.nom.ts;
            C = tc.nom.plant.P.climb;
            tMano = 1.0;
            after = ts.t_s > tMano;
            tTop = ts.t_s(find(after & ts.topPressed, 1));
            tc.verifyNotEmpty(tTop, 'The TOP switch was never pressed.');
            tBot = ts.t_s(find(ts.t_s > tTop & ts.bottomPressed, 1));
            tc.verifyNotEmpty(tBot, 'The BOTTOM switch was not pressed after the TOP.');
            tc.verifyFalse(any(ts.topPressed & ts.bottomPressed));
            tc.verifyLessThanOrEqual(min(ts.climbAngle_deg), C.topSwitch_deg);
            wait = find(ts.manoClimb == AlzonaFirmware.MC_TOP_WAIT);
            tc.verifyNotEmpty(wait);
            tc.verifyGreaterThan(min(ts.climbAngle_deg(wait)), C.topStop_deg);
            last = wait(end);                                        % holding by the end of the wait
            tc.verifyLessThanOrEqual(abs(ts.climbMeasured_deg(last) - ts.climbTarget_deg(last)), 3);
            % at the end it rests on the bottom, off, re-zeroed (setInitialAngle, 1012)
            tc.verifyTrue(ts.bottomPressed(end));
            tc.verifyEqual(ts.climbAngle_deg(end), C.bottomStop_deg, 'AbsTol', 0.5);
            tc.verifyLessThan(abs(ts.climbMeasured_deg(end)), 5);
        end

        function topSagComesFromThePowerCutNotLine696(tc)
            % After the TOP event the climb holds 4 deg below the switch (679).
            % But while TOP is still pressed, enforceSwitches cuts any push UP
            % (694-695) and throws the learned lift away (696). If gravity can
            % back-drive the climb (placeholder 0.8 N*m - not known), it SAGS
            % below its hold target before the hold law catches it.
            % Which line causes the sag? Run the same mano with line 696 taken
            % out (tests/helpers/AlzonaFirmwareNo696.m) and compare.
            s696 = topSag(tc.nom);
            sNo  = topSag(tc.no696);
            % line 696 is a firmware fact: holdI is zeroed right after TOP ...
            tc.verifyGreaterThan(s696.holdIZeroSamples, 0, 'holdI must be zeroed while TOP is pressed (696).');
            % ... and the copy without it never does that
            tc.verifyEqual(sNo.holdIZeroSamples, 0);
            % both sag well below the hold target (measured from the target,
            % in the plant frame: firmware target + the frame offset) ...
            tc.verifyGreaterThan(s696.sag_deg, 4);
            tc.verifyGreaterThan(sNo.sag_deg, 4);
            tc.verifyLessThan(s696.sag_deg, 60, 'The climb must not fall far: the hold law catches it.');
            % ... by about the same amount: the power cut (694-695) causes it,
            % not line 696
            tc.verifyLessThan(abs(s696.sag_deg - sNo.sag_deg), 0.5 * s696.sag_deg);
            % the hold target is 4 deg below where the firmware saw the TOP event
            tc.verifyEqual(s696.target_fw_deg, s696.topEvent_fw_deg + double(tc.P.SWITCH_BACKOFF_DEG), 'AbsTol', 1e-3);
        end

        function overflowShowsInTheClimbDuty(tc)
            % Line 827: (int)100000.0 keeps the low 16 bits -> spd = 5 %.
            % The firmware's output during the first 300 ms of the run (before
            % holdI starts to learn, 817-825): -5 % on the robot's firmware,
            % -35 % with the fix.
            k = tc.nom.ts.t_s > 1.05 & tc.nom.ts.t_s < 1.29;
            tc.verifyEqual(unique(tc.nom.ts.climbDuty_pct(k)), -5);
            kf = tc.fixd.ts.t_s > 1.15 & tc.fixd.ts.t_s < 1.29;
            tc.verifyEqual(unique(tc.fixd.ts.climbDuty_pct(kf)), -35);
            % The PLANT sees it: about 7 times more motor current with the fix
            % (35/5), i.e. ~5 % versus ~35 % of the stall current (the climb is
            % still at rest: I = duty * V / R).
            iBug = mean(abs(tc.nom.ts.climbCurrent_A(k & tc.nom.ts.t_s > 1.15)));
            iFix = mean(abs(tc.fixd.ts.climbCurrent_A(kf)));
            K = AlzonaPlant.motorConstants(tc.nom.plant.P);
            Rloop = K.R_ohm + tc.nom.plant.P.driver.pathR_ohm;
            V = tc.nom.plant.P.battery.voltage_V;
            tc.verifyEqual(iBug, 0.05 * V / Rloop, 'RelTol', 0.02);
            tc.verifyEqual(iFix, 0.35 * V / Rloop, 'RelTol', 0.02);
            % BUT with the placeholder climb load (gravity 0.8 + stiction 0.25
            % N*m) even 35 % does not break the climb free (it needs ~39 %):
            % in both runs it is still at rest here. So how much sooner the
            % fixed climb reaches the TOP depends on those placeholders.
            tc.verifyLessThan(max(tc.nom.ts.climbAngle_deg(k)) - min(tc.nom.ts.climbAngle_deg(k)), 1e-6);
            tc.verifyLessThan(max(tc.fixd.ts.climbAngle_deg(kf)) - min(tc.fixd.ts.climbAngle_deg(kf)), 1e-6);
            top = @(o) o.events.rel_s(o.events.event == "TOP switch");
            tc.verifyLessThan(top(tc.fixd), top(tc.nom));
        end

        function stopDuringTheRunUpHoldsTheClimb(tc)
            out = tc.stp;  ts = out.ts;  fw = out.fw;
            tStop = 3.0;
            L = out.log;
            atStop = L.text(abs(L.t_s - tStop) < 1e-9);
            i = find(abs(ts.t_s - tStop) < 1e-9, 1);
            % the climb was going UP when "stop" came
            tc.verifyEqual(ts.manoClimb(i - 1), AlzonaFirmware.MC_UP);
            tc.verifyEqual(ts.climbRunDir(i - 1), -1);
            climbAtStop = ts.climbAngle_deg(i);
            tc.verifyLessThan(climbAtStop, -20);
            tc.verifyFalse(ts.bottomPressed(i) || ts.topPressed(i));
            % The hold is printed BEFORE "STOP - ...": it comes from "d"
            % itself (armsCommand 1086). manoClimbService (1792-1796) would
            % also hold a run UP, but later in the pass, after the STOP line.
            iHold = find(atStop == "CLIMB: holding where it is");
            iStop = find(atStop == "STOP - arms going back to the start");
            tc.verifyNumElements(iHold, 1);
            tc.verifyNumElements(iStop, 1);
            tc.verifyLessThan(iHold, iStop);
            % the mano ended in that same pass (cancelServoMoves + manoClimbService)
            tc.verifyEqual(ts.sidePhase(i), AlzonaFirmware.S_IDLE);
            tc.verifyEqual(ts.manoClimb(i), AlzonaFirmware.MC_IDLE);
            tc.verifyEqual(ts.climbRunDir(i), 0);
            tc.verifyFalse(any(startsWith(L.text(L.t_s > tStop), "MANO")), 'No mano line after the stop.');
            % the servos snapped to rest (manoServosToRest 1607-1613)
            k = ts.t_s >= tStop;
            tc.verifyEqual(unique(ts.d26_us(k)), 956);
            tc.verifyEqual(unique(ts.d8_us(k)), 1472);
            % the climb HOLDS where it was: it does not fall back to the bottom
            tc.verifyTrue(fw.climbMotor.posMode);
            tc.verifyTrue(fw.climbMotor.posReached);
            tc.verifyFalse(any(ts.bottomPressed(k)));
            tc.verifyLessThan(abs(ts.climbAngle_deg(end) - climbAtStop), 15);
            % and the arm goes back to the start (A_RETURNING, 1149-1156)
            tc.verifyTrue(any(L.text == "DONE - arms at the start"));
            tc.verifyLessThan(abs(ts.armAngle_deg(end)), 8);
            tc.verifyEqual(fw.phase, AlzonaFirmware.A_IDLE);
        end

        function stopDuringTheRunDownHoldsItHalfway(tc)
            % Spec open question 9: "d"/"x"/"stop"/"home" hold the climb with
            % climbHoldHere() (armsCommand 1086) whatever it is doing, so a
            % mano climb going DOWN is held half-way, NOT finished at the
            % BOTTOM. (manoClimbService would leave a run DOWN going: 1792-1796.)
            out = tc.stpDown;  ts = out.ts;  fw = out.fw;  tStop = out.tStop;
            L = out.log;
            i = find(abs(ts.t_s - tStop) < 1e-9, 1);
            tc.verifyEqual(ts.manoClimb(i - 1), AlzonaFirmware.MC_DOWN, 'The stop must land in the run DOWN.');
            tc.verifyEqual(ts.climbRunDir(i - 1), 1);
            tc.verifyFalse(ts.bottomPressed(i));
            atStop = L.text(abs(L.t_s - tStop) < 1e-9);
            iHold = find(atStop == "CLIMB: holding where it is");
            iStop = find(atStop == "STOP - arms going back to the start");
            tc.verifyNumElements(iHold, 1, 'd must hold the climb (1086).');
            tc.verifyNumElements(iStop, 1);
            tc.verifyLessThan(iHold, iStop, 'The hold comes from "d" itself, before its STOP line.');
            tc.verifyEqual(ts.manoClimb(i), AlzonaFirmware.MC_IDLE);
            tc.verifyEqual(ts.climbRunDir(i), 0);
            % it holds there: never reaches the BOTTOM, stays near where it was
            k = ts.t_s >= tStop;
            tc.verifyFalse(any(ts.bottomPressed(k)), 'The run down must not finish.');
            tc.verifyFalse(any(L.text == "CLIMB DONE - at the BOTTOM switch (D14), motor off" & L.t_s > tStop));
            tc.verifyTrue(fw.climbMotor.posMode);
            tc.verifyTrue(fw.climbMotor.posReached);
            tc.verifyLessThan(max(abs(ts.climbAngle_deg(k) - ts.climbAngle_deg(i))), 15);
            tc.verifyLessThan(ts.climbAngle_deg(end), -100, 'It must stay far from the bottom.');
        end

        function climbButtonRunsTheWholeBow(tc)
            % The Climb button ("climb", dc737298 2739-2748): the same bow as
            % the mano's, with no arm. Its lines start with "CLIMB: " (bowWho, 1572).
            out = tc.bow;  L = out.log(out.log.t_s > 0.1, :);  ts = out.ts;
            pat = ["CLIMB: up to the TOP switch, 3 s, down to the BOTTOM switch"
                   "> Climb -> -100000.0 deg at up to 35%"
                   "! TOP limit switch (D15) - stopped climbing"
                   "CLIMB DONE - at the TOP switch (D15) at * deg, holding just below it"
                   "CLIMB: climb at the TOP switch - down in 3 s"
                   "> Climb -> * deg at up to 35%"
                   "CLIMB: climb going down to the BOTTOM switch (D14)"
                   "! BOTTOM limit switch (D14) - stopped going down"
                   "> Climb was at 0.0 deg, now set as 0 deg (initial angle)"
                   "CLIMB DONE - at the BOTTOM switch (D14), motor off"];
            tc.assertEqual(height(L), numel(pat), strjoin(L.text, newline));
            for j = 1:numel(pat)
                tc.verifyNotEmpty(regexp(L.text(j), "^" + regexptranslate('wildcard', pat(j)) + "$", 'once'), ...
                    "line " + j + ": " + L.text(j));
            end
            % the same timing as the nominal mano's climb (same code, same plant)
            tTop = L.t_s(L.text == "! TOP limit switch (D15) - stopped climbing") - 1;
            tc.verifyEqual(tTop, tc.nom.events.rel_s(tc.nom.events.event == "TOP switch"), 'AbsTol', 1e-9);
            % no arm, nothing left running, motor off on the BOTTOM
            tc.verifyEqual(unique(ts.armDuty_pct), 0);
            tc.verifyEqual(unique(ts.sidePhase), AlzonaFirmware.S_IDLE);
            tc.verifyEqual(out.fw.manoClimb, AlzonaFirmware.MC_IDLE);
            tc.verifyFalse(out.fw.bowAlone);
            tc.verifyFalse(out.fw.climbMotor.posMode);
            tc.verifyTrue(ts.bottomPressed(end));
            tc.verifyEmpty(out.info.twinNotes);
        end

        function catalogueTextsAreInTheIno(tc)
            % Every message of the event catalogue is built from F("...")
            % texts, and exactly the firmware versions its fw column names can
            % print it (mano_events 'printedBy': its pieces, or the whole line,
            % are in that version's pinned .ino). Its line number points at
            % that text in the DEFAULT copy (2282fbf3); NaN = the default does
            % not print it.
            V = fw_versions();
            S = V(V.supported, :);
            [~, known] = mano_events();
            printed = false(height(known), height(S));          % row x version
            is35 = false(1, height(S));
            for v = 1:height(S)
                printed(:, v) = mano_events('printedBy', fileread(S.file(v), 'Encoding', 'UTF-8'));
                Pv = fw_params(S.id(v));
                is35(v) = contains(Pv.MANO_CLIMB_UP_MSG, "in 35 s");
                tc.verifyEqual(contains(Pv.MANO_CLIMB_DOWN_MSG, "in 20 s"), is35(v), S.id(v));
            end
            isBow = S.bow.';
            tag = struct('all', true(1, height(S)), 'hold', ~isBow, 'bow', isBow, 'x35s', is35, ...
                'bow35s', isBow & is35, 'x60s', ~is35, 'capHold', S.powerCap.' == "capHold");
            tc.verifyEqual(S.id(~is35).', ["70f999cd" "0079d570" "2282fbf3" "7057ae73"], ...
                'the 60 s time-outs came with 70f999cd');
            for r = 1:height(known)
                name = matlab.lang.makeValidName(char(known.fw(r)), 'Prefix', 'x');
                tc.assertTrue(isfield(tag, name), "unknown fw tag " + known.fw(r));
                tc.verifyEqual(printed(r, :), tag.(name), sprintf('"%s" (fw "%s"): printed by %s', ...
                    known.pattern(r), known.fw(r), strjoin(S.id(printed(r, :)), ' ')));
            end
            % the line numbers: in the default copy, at the text
            Pdef = fw_params();
            tc.verifyEqual(Pdef.fwId, "2282fbf3");
            inoLines = splitlines(fileread(Pdef.file));
            def = S.id == Pdef.fwId;
            for r = 1:height(known)
                tc.verifyEqual(~isnan(known.inoLine(r)), printed(r, def), ...
                    sprintf('"%s": a line number exactly when the default prints it', known.pattern(r)));
                if ~isnan(known.inoLine(r))
                    lineText = inoLines{known.inoLine(r)};
                    anchors = [known.inoText{r}, {'MANO_ARM_SPEED', 'CLIMB_RUN_DEG', 'MANO_ARM_DOWN_DEG_S'}];
                    tc.verifyTrue(any(cellfun(@(a) contains(lineText, a), anchors)), ...
                        sprintf('Line %d is not where "%s" is printed: %s', known.inoLine(r), ...
                        known.pattern(r), strtrim(lineText)));
                end
            end
            % ... every line the twin printed during the mano is in it ...
            out = tc.nom;
            [~, ~, win] = mano_events(out.log.t_s, out.log.text);
            for msg = out.log.text(win).'
                hit = false;
                for p = known.pattern.'
                    hit = hit || ~isempty(regexp(char(msg), ...
                        ['^' regexptranslate('wildcard', char(p)) '$'], 'once'));
                end
                tc.verifyTrue(hit, "Not in the catalogue: " + msg);
            end
            % ... and the longest mano: 35 + 3 + 20 + 2 s, or 60 + 3 + 60 + 2 s
            tc.verifyEqual(mano_events('window', tc.P), 60);
            tc.verifyEqual(mano_events('window', Pdef), 125);
        end

        function realTimelineUsesOnlyManosOfTheTwinsFirmware(tc)
            % A small made-up log: a mano before any known upload, one with
            % a message the firmware does not print, one good mano (all three
            % on 26 Nov, firmware a028a41b, uploaded 15:39:11), one on 27 Nov
            % after dc737298 was SAVED (13:12:55) but before it was UPLOADED
            % (13:15:51), so it ran 155980e2, and one that ran dc737298.
            folder = tc.createTemporaryFolder();
            logFile = fullfile(folder, 'arduino.log');
            lines = [
                "2026-11-26 15:39:05  MANO: arm up with the elbow - and the climb up to the TOP switch"
                "2026-11-26 15:39:09  MANO: wrist back, then the arm down with the elbow"
                "2026-11-26 15:40:00  MANO: arm up with the elbow - and the climb up to the TOP switch"
                "2026-11-26 15:40:02  MANO: climb at the top, waiting"
                "2026-11-26 15:45:00  MANO: arm up with the elbow - and the climb up to the TOP switch"
                "2026-11-26 15:45:00  > Right -> 0.0 deg at up to 8%"
                "2026-11-26 15:45:01  HEAD: looking left and right"
                "2026-11-26 15:45:09  MANO: wrist back, then the arm down with the elbow"
                "2026-11-26 15:45:12  > Right -> 120.9 deg at up to 8%"
                "2026-11-26 15:45:33  Right arm back at the start"
                "2026-11-26 15:47:00  ! BOTTOM limit switch (D14) - stopped going down"
                "2026-11-27 13:15:00  MANO: arm up with the elbow - and the climb up to the TOP switch"
                "2026-11-27 13:15:09  MANO: wrist back, then the arm down with the elbow"
                "2026-11-27 13:20:00  MANO: arm up with the elbow - and the climb up to the TOP switch"
                "2026-11-27 13:20:01  Busy - the mano is running, wait for it to finish"
                "2026-11-27 13:20:09  MANO: wrist back, then the arm down with the elbow"];
            writelines(lines, logFile);
            % 1. the twins run dc737298: only the 13:20 mano ran that firmware
            % (the firmware is the one the robot was RUNNING: fw_versions runningAt)
            [C, manos] = real_mano_timeline(struct('nominal', tc.nom), ...
                struct('logFile', logFile, 'from', datetime(2026, 11, 26, 15, 0, 0)));
            tc.verifyEqual(numel(manos), 5);
            tc.verifyEqual([manos.firmware], ["", "a028a41b", "a028a41b", "155980e2", "dc737298"]);
            tc.verifyEqual([manos.used], [false false false false true]);
            tc.verifySubstring(char(manos(1).why), 'before every firmware version');
            tc.verifySubstring(char(manos(3).why), 'ran firmware a028a41b');
            tc.verifySubstring(char(manos(4).why), 'ran firmware 155980e2');
            tc.verifyEqual(unique(C.mano), "2026-11-27 13:20:00");
            tc.verifyEqual(unique(C.firmware), "dc737298");
            % every catalogue event is a row, also the ones that never happened
            [~, known] = mano_events();
            tc.verifyEqual(height(C), nnz(known.event ~= ""));
            k = C.event == "mano done";
            tc.verifyEqual(C.nominal_agree(k), "both absent");
            tc.verifyTrue(C.nominal_match(k));
            k = C.event == "TOP switch";
            tc.verifyEqual(C.nominal_agree(k), "twin only");
            tc.verifyFalse(C.nominal_match(k));
            k = C.event == "wrist back (pause over)";
            tc.verifyEqual(C.real_s(k), 9);
            tc.verifyEqual(C.nominal_diff_s(k), round(C.nominal_s(k) - 9, 1));
            tc.verifyEqual(C.nominal_agree(k), "match");
            % 2. asked for the 26 Nov firmware: the 15:40 mano has an unknown
            % line, the 15:45 one is used (the 15:39:05 one came before the
            % first known upload, 15:39:11)
            [C, manos] = real_mano_timeline(struct('nominal', tc.nom), ...
                struct('logFile', logFile, 'from', datetime(2026, 11, 26, 15, 0, 0), ...
                'to', datetime(2026, 11, 27), 'firmware', "a028a41b"));
            tc.verifyEqual(numel(manos), 3);
            tc.verifyFalse(manos(2).used, 'An unknown MANO text must exclude the mano.');
            tc.verifyEqual(manos(2).unknownLines, "MANO: climb at the top, waiting");
            tc.verifyTrue(manos(3).used);
            tc.verifyEqual(unique(C.mano), "2026-11-26 15:45:00");
            realAt = @(name) C.real_s(C.event == name);
            tc.verifyEqual(realAt("wrist back (pause over)"), 9);
            tc.verifyEqual(realAt("arm ramp down starts"), 12);
            tc.verifyEqual(realAt("arm back at start"), 33);
            tc.verifyTrue(isnan(realAt("BOTTOM switch")), 'A line 2 minutes later is not part of the mano.');
            % 3. twins on different firmware cannot share one table
            other = tc.nom;  other.info.fwId = "fab7a083";
            tc.verifyError(@() real_mano_timeline(struct('a', tc.nom, 'b', other), ...
                struct('logFile', logFile)), 'real_mano_timeline:mixedFirmware');
        end

        function plantGearboxFollowsTheFirmware(tc)
            % plant_params(P) takes the climb gearbox from the firmware text
            % (C_GEAR_RATIO / C_GEAR_STAGES, line 440): one source for both.
            for id = ["dc737298" "2282fbf3"]
                Pfw = fw_params(id);
                pp = plant_params(Pfw);
                tc.verifyEqual(pp.climb.ratio, double(Pfw.C_GEAR_RATIO), id);
                tc.verifyEqual(pp.climb.stages, Pfw.C_GEAR_STAGES, id);
                tc.verifyEqual(pp.climb.gearFrom, id);
                tc.verifyEqual(plant_params(id).climb.ratio, pp.climb.ratio, 'by id too');
            end
            tc.verifyEqual(plant_params("dc737298").climb.ratio, (68/13)^2, 'RelTol', 1e-6);   % 5:1 + 5:1
            tc.verifyEqual(plant_params().climb.ratio, (84/29) * (76/21) * (68/13), 'RelTol', 1e-6);
            tc.verifyEqual(plant_params().climb.gearFrom, fw_versions('default'));
            % run_twin builds its plant with its own firmware ...
            tc.verifyTrue(tc.nom.info.climbGear.same);
            tc.verifyEqual(tc.nom.plantParams.climb.ratio, double(tc.P.C_GEAR_RATIO));
            tc.verifyEqual(tc.dead.plantParams.climb.stages, 3);
            % ... and says so when a plant with another gearbox is given
            other = plant_params("2282fbf3");
            tc.verifyWarning(@() run_twin(struct('duration_s', 0.01, 'fwParams', tc.P, ...
                'plantParams', other, 'commands', {cell(0, 2)})), 'run_twin:climbGear');
        end

        function climbNotConnectedManoLikeOn1Dec(tc)
            % NEW 1 Dec 2026. Scenario "climbUnplugged" (run_twin option
            % climbConnected = false): the team left the climb (the head bow)
            % NOT CONNECTED on purpose for the 30 Nov video and the 1 Dec
            % manos. Its motor gets no current and its encoder sends no
            % counts, so the head stays still; the firmware still runs its
            % climb logic. The robot's log of 1 Dec (alzona-final/static/
            % arduino.log, whole seconds) has, in every mano: "! Climb angle
            % move stopped: no encoder count at all" +2 s after the start and
            % "! BOTTOM limit switch (D14) is pressed - cannot go down further"
            % +5 s (e.g. 10:49:14 -> 10:49:16 and 10:49:19). The default
            % firmware 2282fbf3, "mano" at 1 s, 8 s.
            out = run_twin(struct('duration_s', 8, 'scenario', "climbUnplugged"));
            ts = out.ts;  L = out.log(out.log.t_s > 0.1, :);
            tc.verifyEqual(out.opts.label, "climbUnplugged");
            tc.verifyFalse(out.info.climbConnected);
            tc.verifyFalse(out.plantParams.climb.connected);
            tc.verifyTrue(plant_params().climb.connected, 'connected is the default');
            % the plant: no climb current, no motion, no counts, BOTTOM pressed
            tc.verifyEqual(max(abs(ts.climbCurrent_A)), 0, 'no current reaches an unplugged motor');
            tc.verifyEqual(max(abs(ts.climbAngle_deg - ts.climbAngle_deg(1))), 0, 'AbsTol', 1e-9, ...
                'the head stays still');
            tc.verifyEqual(unique(ts.climbEncPlant), 0);
            tc.verifyEqual(unique(ts.climbEncSeen), 0);
            tc.verifyTrue(all(ts.bottomPressed));
            % ... while the firmware drives the climb as written (5 % at the start, line 827)
            up = ts.manoClimb == AlzonaFirmware.MC_UP;
            tc.verifyLessThan(min(ts.climbDuty_pct(up)), 0, 'the firmware still sends the climb up');
            % the log's lines and times (+2 s and +5 s, whole seconds on the robot)
            k = find(startsWith(L.text, "! Climb angle move stopped: no encoder count at all"), 1);
            tc.assertNotEmpty(k, 'no "no encoder count at all"');
            tc.verifyEqual(L.t_s(k) - 1, 2.0, 'AbsTol', 0.05);
            tc.verifyEqual(L.text(k + 1), "! MANO: the climb stopped before the TOP switch - down in 3 s");
            b = find(startsWith(L.text, "! BOTTOM limit switch (D14) is pressed - cannot go down further"), 1);
            tc.assertNotEmpty(b, 'the way down was not refused');
            tc.verifyEqual(L.t_s(b) - L.t_s(k), 3.0, 'AbsTol', 0.05);
            tc.verifyEqual(out.fw.manoClimb, AlzonaFirmware.MC_IDLE, 'the mano''s climb part ends at BOTTOM');
            % the arm goes on with its mano as with the climb connected
            tc.verifyNotEqual(out.fw.rightSide.phase, AlzonaFirmware.S_IDLE, 'the arm is still in its mano');
            tc.verifyGreaterThan(max(ts.armAngle_deg), 100);
        end

        function deadClimbEncoderAbortsTheBowLikeOn27Nov(tc)
            % Scenario "encoderDead" (the video of 27 Nov 14:13: the head bowed
            % while climbCnt stayed 0 in every telemetry line). The plant's
            % climb moves, the firmware reads no count. On the robot every bow
            % of 27 Nov stopped with "no encoder count at all" 2.016-2.017 s
            % after START (14 runs). The twin must do the same (its 10 ms tick
            % starts on the command's ms: 2.010 s); the lines before and after
            % come from the firmware alone, the sag after the stop from the
            % placeholder plant (see the last check).
            out = tc.dead;  ts = out.ts;  L = out.log(out.log.t_s > 0.1, :);
            tc.verifyEqual(out.info.fwId, fw_versions('default'));
            tc.verifyEqual(out.opts.label, "encoderDead");
            tc.verifyEqual(out.info.encoderDeadFrom_s, 0);
            tc.verifyEqual(unique(ts.climbEncSeen), 0, 'the firmware never sees a count');
            tc.verifyEqual(unique(ts.climbMeasured_deg), 0);
            % ... while the plant's climb moved (the placeholder load lifts at
            % the 35 % cap; on the robot runs 10-13 left the BOTTOM, 14 did not)
            tc.verifyLessThan(min(ts.climbEncPlant), -50, 'but the plant climb moved');
            tc.verifyLessThan(min(ts.climbAngle_deg), -5);
            T = out.fw.telemetryTable();
            tc.verifyEqual(unique(T.climbCnt(T.kind == "DATA")), 0, 'climbCnt 0 in every line, as on 27 Nov');
            k = find(startsWith(L.text, "! Climb angle move stopped: no encoder count at all"), 1);
            tc.assertNotEmpty(k, 'the encoder-silence guard did not stop the run');
            tc.verifyEqual(L.t_s(k) - 1, 2.010, 'AbsTol', 1e-9);
            tc.verifyEqual(L.text(1:3), ["CLIMB: up to the TOP switch, 3 s, down to the BOTTOM switch"
                "> Climb -> -100000.0 deg at up to 35%"
                "! Climb angle move stopped: no encoder count at all - encoder cable loose, or the arm cannot move."]);
            tc.verifyEqual(L.text(k + 1), "! CLIMB: the climb stopped before the TOP switch - down in 3 s");
            tc.verifyEqual(L.t_s(k + 1), L.t_s(k));
            % the 2282fbf3 power cap: holdI stops at -(35 - 5) %, the push at -35 %
            up = ts.manoClimb == AlzonaFirmware.MC_UP;
            tc.verifyEqual(min(ts.climbHoldI_pct(up)), -30, 'AbsTol', 1e-4);
            tc.verifyEqual(min(ts.climbDuty_pct(up)), -35);
            % 3 s later (MANO_CLIMB_TOP_MS) the way down. With the placeholder
            % plant of 28 Nov the climb has sagged back onto the BOTTOM switch
            % by then (gravity 0.8 N*m > stiction 0.25 N*m, motor braked), so
            % the way down is refused, as in the robot's runs that never left
            % the BOTTOM. The video shows the real bow HOLDING with the motor
            % off: when the climb plant is fitted it may not sag, and then the
            % way down starts instead. Both are the firmware's answer.
            iDown = find(L.t_s >= L.t_s(k) + 3 - 1e-9, 1);
            tc.assertNotEmpty(iDown, 'nothing 3 s after the stop');
            tc.verifyEqual(L.t_s(iDown) - L.t_s(k), 3.0, 'AbsTol', 1e-9);
            onBottom = ts.bottomPressed(find(ts.t_s >= L.t_s(iDown), 1));
            if onBottom
                tc.verifyEqual(L.text(iDown), "! BOTTOM limit switch (D14) is pressed - cannot go down further");
                tc.verifyEqual(out.fw.manoClimb, AlzonaFirmware.MC_IDLE, 'the bow is over');
            else
                % (the firmware prints the move line "> Climb -> ..." and this
                % line in the same loop pass; their order is the .ino's)
                sameT = L.text(abs(L.t_s - L.t_s(iDown)) < 1e-9);
                tc.verifyTrue(any(sameT == "CLIMB: climb going down to the BOTTOM switch (D14)"), ...
                    "the way down did not start: " + strjoin(sameT, ' | '));
            end
        end
    end
end


% =====================================================================
function s = stepTimes(pos, t)
% When a servo's write() value went up / down by one degree.
d = diff(pos);
s.up = t(find(d > 0) + 1);
s.down = t(find(d < 0) + 1);
end


function s = topSag(out)
% How far the climb sags BELOW its hold target after the TOP event.
% The plant's 0 is where BOTTOM closes; the firmware's 0 is where the climb
% rested at power-on (2 deg lower) and its angle is in whole counts. So the
% target in the plant frame = the firmware's target + (plant - firmware)
% angle at the TOP event. Climb angles: + = DOWN, so a sag is a + difference.
ts = out.ts;
wait = find(ts.manoClimb == AlzonaFirmware.MC_TOP_WAIT);
first = wait(1);                                               % the TOP-event pass
offset = ts.climbAngle_deg(first) - ts.climbMeasured_deg(first);
s.topEvent_fw_deg = ts.climbMeasured_deg(first);
s.target_fw_deg = ts.climbTarget_deg(first);
targetPlant = ts.climbTarget_deg(wait) + offset;
s.sag_deg = max(ts.climbAngle_deg(wait) - targetPlant);
s.holdIZeroSamples = sum(ts.climbHoldI_pct(first:min(first + 50, numel(ts.t_s))) == 0);
end
