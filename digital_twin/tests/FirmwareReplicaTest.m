classdef FirmwareReplicaTest < matlab.unittest.TestCase
    %FIRMWAREREPLICATEST  Checks that fw/AlzonaFirmware.m behaves like the
    %   robot's Arduino program (wro_puertorico.ino), using the facts written
    %   in spec/firmware_spec.md and the pinned copies in spec/firmware.
    %   Most tests run dc737298, the FIRST bow firmware (27 Nov 13:12: "climb"
    %   = the mano's bow). The logic they check is the same in every version
    %   since, except the climb law of the afternoon (ClimbLawTest) and the
    %   telemetry (TelemetryTest); line numbers in this file are dc737298's.
    %   Tests marked "hold firmware" run fab7a083 (26 Nov: "climb" = up to TOP
    %   and hold), which the real manos of 26 Nov (a028a41b) share. The tests
    %   of WHICH firmware (the default, the pinned copies, the live .ino, the
    %   cited lines, the printed texts) use the twin's DEFAULT firmware,
    %   2282fbf3 (the robot since 27 Nov 14:22).
    %
    %   The robot itself is replaced by a tiny SCRIPTED FAKE PLANT (local
    %   functions at the bottom of this file, NOT the real plant model):
    %     * right arm: either a "perfect follower" (the arm is exactly where
    %       the firmware's target was one pass before) or a scripted count
    %     * climb: speed = k * (duty - dead band); the BOTTOM switch closes at
    %       0 deg, the TOP switch at topDeg (negative = climbed up)
    %   Run:  results = runtests('FirmwareReplicaTest')

    properties
        P      % constants of dc737298, the first "bow" firmware (27 Nov)
        Pold   % constants of the 26 Nov "hold" firmware fab7a083
        Pdef   % constants of the twin's default firmware, fw_params() (2282fbf3)
        nom    % one nominal mano run (perfect arm + moving climb), shared
    end

    methods (TestClassSetup)
        function setupOnce(tc)
            here = fileparts(which(class(tc)));                        % ...\digital_twin\tests
            tc.applyFixture(matlab.unittest.fixtures.PathFixture(fullfile(fileparts(here), 'fw')));
            tc.P = fw_params("dc737298");
            tc.Pold = fw_params("fab7a083");
            tc.Pdef = fw_params();
            % The nominal run: power-on at the BOTTOM, "mano" at t = 1000 ms.
            % A longer climb (TOP at -560 deg) so that the arm is back first and
            % the mano ends through S_CLIMB_WAIT ("MANO DONE"), while the run
            % down still beats the 20 s MANO_CLIMB_DOWN_MAX_MS.
            fw = AlzonaFirmware(struct('P', tc.P));
            p  = newPlant(tc.P, 'topDeg', -560);
            r  = simulate(fw, p, 0:60000, {1000, 'mano'});
            tc.nom = struct('fw', fw, 'r', r, 'tMano', 1000);
        end
    end

    % =================================================================
    methods (Test)

        % ---------------------------------------------------- constants
        function paramsAreReadFromTheIno(tc)
            P = tc.P;
            tc.verifyClass(P.POS_KP, 'single');
            tc.verifyEqual(P.MANO_TARGET_DEG, single(120));
            tc.verifyEqual(P.MANO_ARM_UP_DEG_S, single(30));
            tc.verifyEqual(P.MANO_ARM_DOWN_DEG_S, single(6));
            tc.verifyEqual(P.MANO_LEAD_DEG, single(8));
            tc.verifyEqual(P.MANO_LAG_MS, 1500);
            tc.verifyEqual(P.CLIMB_RUN_DEG, single(100000));
            tc.verifyEqual(P.C_MIN_DEG, single(-200000));
            tc.verifyEqual(P.SWITCH_SURE, 3);
            tc.verifyEqual(P.MANO_HOLD_MAX, 35);
            tc.verifyEqual(P.MANO_SWEEP_MS, 25);
            tc.verifyEqual(P.MANO_SWEEP_BACK_MS, 60);
            tc.verifyEqual([P.manoServos.pin], [26 27 8]);
            tc.verifyEqual([P.manoServos.rest], [40 90 90]);
            tc.verifyEqual([P.manoServos.up], [120 90 150]);
            tc.verifyEqual(P.servoObj.rightServo.minUs, 544);
            tc.verifyEqual(P.servoObj.rightServo.maxUs, 2400);
            tc.verifyEqual(P.SidePhase.S_CLIMB_WAIT, 11);
            tc.verifyEqual(numel(P.helpLines), 23);
            % countsPerDeg = ENCODER_CPR * R_GEAR_RATIO / 360.0, all in 32-bit float
            ratioR = (single(76) / single(21)) * (single(68) / single(13));
            tc.verifyEqual(P.R_COUNTS_PER_DEG, single(28) * ratioR / single(360));
            tc.verifyEqual(double(P.R_COUNTS_PER_DEG), 1.4723647, 'AbsTol', 1e-6);
            tc.verifyEqual(double(P.C_COUNTS_PER_DEG), 2.1280736, 'AbsTol', 1e-6);
            % the code literals (no names in the .ino)
            tc.verifyEqual(P.CLIMB_BOTTOM_WINDOW_DEG, single(30));
            tc.verifyEqual(P.MANO_PROGRESS_DEG, single(1));
            tc.verifyEqual(P.MANO_LAG_GAP_DEG, single(3));
            tc.verifyEqual(P.MANO_RAMP_EXTRA_MS, 3000);
            % the line numbers point at the right text
            ino = splitlines(fileread(P.file));
            tc.verifySubstring(ino{P.line.POS_KP}, 'POS_KP');
            tc.verifySubstring(ino{P.line.CLIMB_RUN_DEG}, 'CLIMB_RUN_DEG');
            tc.verifySubstring(ino{P.line.MANO_LEAD_DEG}, 'MANO_LEAD_DEG');
            tc.verifySubstring(ino{P.line.MANO_PROGRESS_DEG}, 'manoLastAngle');
        end

        % ------------------------------------------- which firmware (fw_versions)
        function defaultFirmwareIsThePinnedRobotVersion(tc)
            % fw_params() reads the pinned copy of the version the robot runs
            % (the newest UPLOADED version the replica models), never the
            % live file (which the team edits often).
            V = fw_versions();
            row = V(V.id == fw_versions('default'), :);
            tc.verifyEqual(tc.Pdef.fwId, "2282fbf3");
            tc.verifyEqual(string(tc.Pdef.sha256), row.sha256);
            tc.verifyEqual(string(tc.Pdef.file), row.file);
            tc.verifySubstring(char(tc.Pdef.file), fullfile('spec', 'firmware'));
            tc.verifyTrue(tc.Pdef.textHasBow);
            up = V(V.supported & ~isnat(V.uploadedAt), :);
            tc.verifyEqual(row.uploadedAt, max(up.uploadedAt), 'The default must be the newest upload.');
            fw = AlzonaFirmware();                                      % no options: the default
            tc.verifyEqual(fw.fwId, "2282fbf3");
            tc.verifyTrue(fw.hasBow);
            tc.verifyEqual([fw.speedLimit fw.powerCap], ["updown" "capUp"]);
            tc.verifyTrue(fw.hasTelemetry);
            tc.verifyEmpty(fw.notes);
        end

        function everyPinnedCopyIsTheVersionItSaysItIs(tc)
            V = fw_versions();
            S = V(V.supported, :);
            tc.verifyEqual(sort(S.id).', sort(["a028a41b" "fab7a083" "dc737298" "4fae5dc7" ...
                "19f75294" "70f999cd" "0079d570" "2282fbf3" "7057ae73"]));
            for i = 1:height(S)
                tc.verifyEqual(string(fw_params('-sha256', S.file(i))), S.sha256(i), ...
                    "The pinned copy of " + S.id(i) + " is not that version any more.");
                Q = fw_params(S.id(i));
                tc.verifyEqual(Q.fwId, S.id(i));
                tc.verifyEqual(Q.textHasBow, S.bow(i), "bow flag of " + S.id(i));
                tc.verifyEqual([Q.textSpeedLimit Q.textPowerCap], [S.speedLimit(i) S.powerCap(i)], S.id(i));
                tc.verifyEqual(Q.textTelemetry, S.telemetry(i), "telemetry flag of " + S.id(i));
                fw = AlzonaFirmware(struct('P', Q));
                tc.verifyEqual(fw.hasBow, S.bow(i));
            end
            % the time windows follow each other with no gap
            K = V(~isnat(V.editedAt), :);
            tc.verifyTrue(issorted(K.editedAt));
            tc.verifyEqual(K.until(1:end - 1), K.editedAt(2:end));
            tc.verifyTrue(isnat(K.until(end)));
            % an upload comes after the edit, and the uploads are in order
            U = V(~isnat(V.uploadedAt), :);
            tc.verifyTrue(all(U.uploadedAt >= U.editedAt));
            tc.verifyTrue(issorted(U.uploadedAt));
        end

        function liveInoIsTheTwinVersion(tc)
            % TRIPWIRE. The robot's live .ino must be a firmware the twin
            % models: the default (the robot's), or a newer version that is
            % pinned and supported but not uploaded yet (it waits on disk).
            % When this fails, the team has changed the .ino again: compare it
            % with the newest copy in spec/firmware/, port the change to
            % AlzonaFirmware.m and pin the new copy in fw_versions.m. When the
            % waiting version is uploaded, give it its uploadedAt (it then
            % becomes the default).
            % EXPECTED TO FAIL since 1 Dec 2026 (README, section 6): the live
            % file moved on to team versions the twin does not model. The team
            % says the robot ran this PC's 7057ae73, then 6e83347e (uploaded
            % 1 Dec 10:47: 3-s top wait, eased elbow/wrist return), then later
            % versions of 1 Dec (fd455f35 since 17:13: wheel enable pins
            % combined, full wheel speed, timed high five, MANO_RETURN_MS
            % 3000). No upload record pins them, so fw_versions.m does not
            % list them. The checks below are unchanged; only the message
            % says more (which file, when it was saved, what the twin models).
            f = fw_versions('liveFile');
            live = string(fw_params('-sha256', f));
            V = fw_versions();
            k = find(arrayfun(@(s) startsWith(live, s), V.sha256), 1);
            if isempty(k), what = "an unknown version (not in fw/fw_versions.m)"; else, what = "version " + V.id(k) + " (" + V.note(k) + ")"; end
            team = struct('id', {"6e83347e", "fd455f35"}, 'what', { ...
                "the team says: uploaded 1 Dec 2026 10:47 (3-s top wait, eased elbow/wrist return)", ...
                "the team's version of 1 Dec 2026 17:13 (wheel enable pins combined, full wheel speed, timed high five, MANO_RETURN_MS 3000)"});
            known = arrayfun(@(t) startsWith(live, t.id), team);
            if any(known), what = what + ", " + team(known).what + ", not modelled by the twin"; end
            d = dir(f);
            saved = "?";  if ~isempty(d), saved = string(datetime(d.datenum, 'ConvertFrom', 'datenum', 'Format', 'yyyy-MM-dd HH:mm')); end
            msg = sprintf(['TRIPWIRE (README section 6: an EXPECTED failure while the team''s firmware is not final). ' ...
                'The live %s (%s..., saved %s) is %s. The twin models %s; its default is %s. ' ...
                'To clear it: pin the final .ino in spec/firmware/, port its changes to fw/AlzonaFirmware.m ' ...
                '(and the Stateflow chart) and add it to fw/fw_versions.m.'], ...
                f, extractBefore(live, 9), saved, what, strjoin(V.id(V.supported), ", "), tc.Pdef.fwId);
            tc.assertNotEmpty(k, msg);
            tc.verifyEqual(V.sha256(k), live, msg);                     % the whole hash, not just its start
            tc.verifyTrue(V.supported(k), msg);
            if live ~= string(tc.Pdef.sha256)
                d = find(V.id == tc.Pdef.fwId);
                tc.verifyGreaterThan(V.editedAt(k), V.editedAt(d), [msg ' It is OLDER than the default.']);
                tc.verifyTrue(isnat(V.uploadedAt(k)), [msg ' It was uploaded: make it the default (uploadedAt).']);
            end
        end

        function unknownFirmwareIsRefused(tc)
            % A text the replica does not know (here: one number changed) is
            % an error, so new numbers never run with old logic by accident.
            txt = fileread(tc.P.file);
            bad = regexprep(txt, '(MANO_LEAD_DEG\s*=\s*)8\.0', '${$1}9.0', 'once');
            tc.assertNotEqual(bad, txt, 'the test text did not change');
            Pbad = fw_params('-text', bad);
            tc.verifyEqual(Pbad.fwId, "");
            tc.verifyEqual(Pbad.MANO_LEAD_DEG, single(9));
            tc.verifyError(@() AlzonaFirmware(struct('P', Pbad)), 'AlzonaFirmware:unknownFirmware');
            tc.verifyError(@() AlzonaFirmware(struct('fwVersion', "28e0dc7c")), 'fw_params:noCopy');
            % allowed on purpose: it runs, and says so in a twin note
            fw = AlzonaFirmware(struct('P', Pbad, 'allowOtherIno', true));
            tc.verifyTrue(fw.hasBow);
            tc.verifyNumElements(fw.notes, 1);
            tc.verifyTrue(startsWith(fw.notes(1).text, 'UNCHECKED FIRMWARE'));
        end

        function citedLinesAreTheFunctionsTheySay(tc)
            % A method whose first comment cites "(A-B)" and has the same
            % name as a firmware function must start at line A of the
            % default .ino (2282fbf3). This catches stale line numbers after an edit.
            src = splitlines(fileread(which('AlzonaFirmware')));
            ino = splitlines(fileread(tc.Pdef.file));
            code = fileread(tc.Pdef.file);
            nChecked = 0;
            for i = 1:numel(src) - 1
                f = regexp(src{i}, '^\s*function\s+(?:\[?[\w, ]*\]?\s*=\s*)?(\w+)\(', 'tokens', 'once');
                if isempty(f), continue; end
                c = regexp(src{i + 1}, '^\s*%.*?\((\d{2,4})(?:-\d{2,4})?\)', 'tokens', 'once');
                if isempty(c), continue; end
                name = f{1};
                if isempty(regexp(code, ['\n(?:void|bool|float|long|int)\s+' name '\('], 'once')), continue; end
                A = str2double(c{1});
                tc.verifyTrue(contains(ino{A}, [name '(']), ...
                    sprintf('AlzonaFirmware.%s cites line %d, but that line is: %s', name, A, strtrim(ino{A})));
                nChecked = nChecked + 1;
            end
            tc.verifyGreaterThan(nChecked, 25);
        end

        function missingConstantIsAClearError(tc)
            txt = fileread(tc.P.file);
            bad = strrep(txt, 'MANO_LEAD_DEG', 'MANO_LEAD_DEGREES');
            tc.verifyError(@() fw_params('-text', bad), 'fw_params:missingConstant');
            bad = strrep(txt, 'fabs(here - manoLastAngle) >= 1.0', 'fabs(here - manoLastAngle) >= step');
            tc.verifyError(@() fw_params('-text', bad), 'fw_params:missingConstant');
        end

        % ---------------------------------------- line 827: 16-bit overflow
        function overflowGivesSpd5AndFixGives35(tc)
            bug = AlzonaFirmware(struct('P', tc.P));
            fix = AlzonaFirmware(struct('P', tc.P, 'fixClimbOverflow', true));
            tc.verifyEqual(bug.positionSpeed(single(100000), 35), 5);    % -31072 -> constrain -> 5
            tc.verifyEqual(fix.positionSpeed(single(100000), 35), 35);
            tc.verifyEqual(bug.positionSpeed(single(98304), 35), 5);     % the band 98304..131071
            tc.verifyEqual(bug.positionSpeed(single(131071), 35), 5);
            tc.verifyEqual(bug.positionSpeed(single(70000), 35), 35);    % 65536..98303 wraps positive
            % arm-sized errors are the same with and without the fix
            for a = single([0 0.5 4.9 5 12.7 34.9 35 60 99.9 100 150 240])
                tc.verifyEqual(bug.positionSpeed(a, 35), fix.positionSpeed(a, 35));
                tc.verifyEqual(bug.positionSpeed(a, 8), fix.positionSpeed(a, 8));
            end
        end

        function overflowOnTheFirstTickOfAClimbRun(tc)
            % the same in both firmware kinds; only the "climb" lines differ
            first = {{'CLIMB: up to the TOP switch, 3 s, down to the BOTTOM switch', ...
                      '> Climb -> -100000.0 deg at up to 35%'}, ...        % bow (dc737298)
                     {'> Climb -> -100000.0 deg at up to 35%', 'CLIMB'}};  % hold (fab7a083)
            Ps = {tc.P, tc.Pold};
            for v = 1:2
                for useFix = [false true]
                    fw = AlzonaFirmware(struct('P', Ps{v}, 'fixClimbOverflow', useFix));
                    p  = newPlant(tc.P, 'climbDead', 100);                % a climb that cannot move
                    r  = simulate(fw, p, 0:100, {100, 'climb'});
                    tc.verifyEqual(logAt(fw, 100), first{v});
                    if useFix, expected = -35; else, expected = -5; end
                    tc.verifyEqual(fw.motor(3).target, expected);          % -/+spd + holdI(0)
                    tc.verifyEqual(fw.motor(3).current, -3);               % then the 3 %/tick slew
                    tc.verifyEqual(r.dutyClimb(end), -3);
                end
            end
        end

        % ----------------------------------------------------- the up ramp
        function upRampReaches120After4000ms(tc)
            r = tc.nom.r;  t0 = tc.nom.tMano;
            iReach = find(r.manoTarget == 120 & r.t >= t0, 1);
            % expected: +single(30*1/1000) per 1 ms pass, min(..., 120) in float
            adv = single(30) * single(1) / single(1000);
            x = single(0);  n = 0;
            while x ~= single(120)
                n = n + 1;
                x = x + adv;
                if ~(x < single(120)), x = single(120); end
            end
            tc.verifyEqual(r.t(iReach) - t0, n);
            tc.verifyLessThanOrEqual(abs(n - 4000), 5);
            tc.verifyEqual(r.posTargetR(iReach), 120);
            tc.verifyFalse(logical(r.manoRamping(iReach)));                % and the ramp ended there
            % the lead clamp never binds for a perfect follower
            k = r.t >= t0 & r.t < r.t(iReach);
            tc.verifyTrue(all(single(r.manoTarget(k)) < single(r.hereR(k)) + single(8)));
        end

        function leadClampKeepsTargetWithin8Deg(tc)
            % a slow arm (1 count / 50 ms = 13.6 deg/s) that drops 10 counts at t = 3000
            fw = AlzonaFirmware(struct('P', tc.P));
            p  = newPlant(tc.P, 'armMode', 'script', 'armScript', @(t) slowArm(t));
            r  = simulate(fw, p, 0:4000, {1000, 'mano'});
            k = r.t >= 1000 & r.phase == AlzonaFirmware.S_ARM_UP & r.manoRamping == 1;
            lead = single(r.hereR(k)) + tc.P.MANO_LEAD_DEG;
            tc.verifyTrue(all(single(r.manoTarget(k)) <= lead));          % never more than 8 deg ahead
            tc.verifyTrue(any(single(r.manoTarget(k)) == lead));          % and the clamp is used
            i = find(r.t == 3000);
            tc.verifyLessThan(r.manoTarget(i), r.manoTarget(i - 1));       % pulled BACK when the arm drops
            tc.verifyEqual(single(r.manoTarget(i)), single(r.hereR(i)) + tc.P.MANO_LEAD_DEG);
            tc.verifyEmpty(findLog(fw, '! Right angle move stopped*'));    % no guard fired
        end

        % ------------------------------------------------- elbow and wrist
        function elbowLatchesWhenArmCountReaches59(tc)
            cpd = tc.P.R_COUNTS_PER_DEG;
            tc.verifyLessThan(single(58) / cpd, tc.P.MANO_ELBOW_FROM_DEG);           % 39.39 deg
            tc.verifyGreaterThanOrEqual(single(59) / cpd, tc.P.MANO_ELBOW_FROM_DEG); % 40.07 deg
            fw = AlzonaFirmware(struct('P', tc.P));
            p  = newPlant(tc.P, 'armMode', 'script', 'armScript', @(t) latchArm(t));
            r  = simulate(fw, p, 0:3500, {1000, 'mano'});
            i59 = find(r.armCountSeen == 59 & r.t >= 1000, 1);
            tc.verifyEqual(r.armCountSeen(i59 - 1), 58);
            tc.verifyEqual(r.elbowTarget(i59 - 1), 40);                   % count 58: still at rest
            tc.verifyEqual(r.elbowTarget(i59), 120);                      % count 59: latched in that pass
            k = r.t >= r.t(i59) & r.t <= 3500;
            tc.verifyTrue(any(r.armCountSeen(k) == 58));                  % the arm sagged back to 58 ...
            tc.verifyTrue(all(r.elbowTarget(k) == 120));                  % ... and the target stayed latched
        end

        function servoSweepTiming(tc)
            r = tc.nom.r;
            [eUp, eBack] = stepTimes(r.elbowPos, r.t);
            [wUp, wBack] = stepTimes(r.wristPos, r.t);
            tc.verifyEqual(numel(eUp), 80);   tc.verifyEqual(unique(diff(eUp)), 25);   % 40 -> 120
            tc.verifyEqual(numel(wUp), 60);   tc.verifyEqual(unique(diff(wUp)), 25);   % 90 -> 150
            tc.verifyEqual(numel(wBack), 60); tc.verifyEqual(unique(diff(wBack)), 60); % 150 -> 90
            tc.verifyEqual(numel(eBack), 80); tc.verifyEqual(unique(diff(eBack)), 60); % 120 -> 40
            tc.verifyEqual(eUp(end) - eUp(1), 79 * 25);                   % 1975 ms
            tc.verifyEqual(wUp(end) - wUp(1), 59 * 25);                   % 1475 ms
            tc.verifyEqual(wBack(end) - wBack(1), 59 * 60);               % 3540 ms
            tc.verifyEqual(eBack(end) - eBack(1), 79 * 60);               % 4740 ms
            % one degree per pass at most; D27 never moves
            tc.verifyLessThanOrEqual(max(abs(diff(r.elbowPos))), 1);
            tc.verifyLessThanOrEqual(max(abs(diff(r.wristPos))), 1);
            tc.verifyEqual(unique(r.d27us), 1472);
            % the pulses Servo.write() gives
            tc.verifyEqual(unique(r.d26us(r.elbowPos == 40)), 956);
            tc.verifyEqual(unique(r.d26us(r.elbowPos == 120)), 1781);
            tc.verifyEqual(unique(r.d8us(r.wristPos == 90)), 1472);
            tc.verifyEqual(unique(r.d8us(r.wristPos == 150)), 2090);
            % going back: the first wrist step is immediate (stale stamp),
            % the elbow starts 60 ms after the last wrist step
            tElbowDown = r.t(find(r.phase == AlzonaFirmware.S_ELBOW_DOWN, 1));
            tc.verifyEqual(wBack(1), tElbowDown + 1);
            tc.verifyEqual(eBack(1) - wBack(end), 60);
        end

        function wristTurnsOnlyAfterElbowAndRamp(tc)
            r = tc.nom.r;
            iW = find(r.wristTarget == 150, 1);
            tc.verifyEqual(r.elbowPos(iW), 120);                % the elbow has arrived
            tc.verifyFalse(logical(r.manoRamping(iW)));         % the ramp is over
            tc.verifyGreaterThanOrEqual(r.hereR(iW), 118);      % the arm is up
            [eUp, ~] = stepTimes(r.elbowPos, r.t);
            [wUp, ~] = stepTimes(r.wristPos, r.t);
            tc.verifyGreaterThan(wUp(1), eUp(end));
            % S_TOP_PAUSE starts the pass after the last wrist step
            tTop = r.t(find(r.phase == AlzonaFirmware.S_TOP_PAUSE, 1));
            tc.verifyEqual(tTop, wUp(end) + 1);
        end

        function topPauseIs3s(tc)
            r = tc.nom.r;
            tTop  = r.t(find(r.phase == AlzonaFirmware.S_TOP_PAUSE, 1));
            tDown = r.t(find(r.phase == AlzonaFirmware.S_ELBOW_DOWN, 1));
            tc.verifyEqual(tDown - tTop, 3000);
            tc.verifyEqual(logAt(tc.nom.fw, tDown), {'MANO: wrist back, then the arm down with the elbow'});
            k = r.t >= tTop & r.t < tDown;
            tc.verifyEqual(unique(r.posTargetR(k)), 120);       % the arm holds 120 during the pause
            tc.verifyLessThanOrEqual(max(abs(r.currentR(k))), 35);
        end

        function downRampTakesAbout20s(tc)
            r = tc.nom.r;  fw = tc.nom.fw;
            iStart = find(r.phase == AlzonaFirmware.S_ARM_DOWN, 1);
            tStart = r.t(iStart);
            % manoRampStart(0, 6) printed where it starts from
            tc.verifyEqual(logAt(fw, tStart), {sprintf('> Right -> %s deg at up to 8%%', ...
                AlzonaFirmware.printFloat(single(r.hereR(iStart)), 1))});
            tEnd = findLog(fw, 'Right arm back at the start');
            tc.verifyNumElements(tEnd, 1);
            % exact: the target slides by single(6/1000) per pass from the start angle
            adv = single(6) * single(1) / single(1000);
            x = single(r.hereR(iStart));  n = 0;
            while x ~= 0
                n = n + 1;
                x = x - adv;
                if ~(x > 0), x = single(0); end
            end
            tc.verifyEqual(tEnd - tStart, n);
            tc.verifyGreaterThan(tEnd - tStart, 19900);
            tc.verifyLessThan(tEnd - tStart, 20200);
            % the elbow straightened in the first ~4.8 s of it
            [~, eBack] = stepTimes(r.elbowPos, r.t);
            tc.verifyLessThan(eBack(end) - tStart, 5000);
            % then: motor off (stopMotor), waiting for the climb
            i = find(r.t == tEnd);
            tc.verifyFalse(logical(r.rightPosMode(i)));
            tc.verifyEqual(r.phase(i), AlzonaFirmware.S_CLIMB_WAIT);
            tc.verifyEqual(logAt(fw, tEnd), {'Right arm back at the start', 'MANO: arm done - waiting for the climb'});
        end

        % ------------------------------------------------ the mano climb
        function climbSequence(tc)
            r = tc.nom.r;  fw = tc.nom.fw;  t0 = tc.nom.tMano;
            tc.verifyEqual(r.manoClimb(r.t == t0), AlzonaFirmware.MC_UP);
            tc.verifyEqual(logAt(fw, t0), {'MANO: arm up with the elbow - and the climb up to the TOP switch', ...
                '> Right -> 0.0 deg at up to 8%', '> Climb -> -100000.0 deg at up to 35%'});
            % TOP: the 3rd 10 ms sample with the switch pressed ends the run
            iTop = find(r.manoClimb == AlzonaFirmware.MC_TOP_WAIT, 1);
            tTop = r.t(iTop);
            tc.verifyEqual(r.topSamples(iTop), 3);
            iFirst = find(r.topSamples == 1 & r.t > t0, 1);
            tc.verifyEqual(tTop - r.t(iFirst), 20);
            tc.verifyEqual(r.dutyClimb(iFirst), 0);                       % power cut on the 1st sample
            tc.verifyLessThan(r.dutyClimb(iFirst - 1), 0);                % (it was climbing)
            tc.verifyTrue(matchAll(logAt(fw, tTop), {'! TOP limit switch (D15) - stopped climbing', ...
                'CLIMB DONE - at the TOP switch (D15) at * deg, holding just below it', ...
                'MANO: climb at the TOP switch - down in 3 s'}));
            % 3 s at the top, holding 4 deg below the switch
            iDown = find(r.manoClimb == AlzonaFirmware.MC_DOWN, 1);
            tc.verifyEqual(r.t(iDown) - tTop, 3000);
            tc.verifyTrue(matchAll(logAt(fw, r.t(iDown)), {'> Climb -> * deg at up to 35%', ...
                'MANO: climb going down to the BOTTOM switch (D14)'}));
            % BOTTOM: motor off, the angle is 0 again, MC_IDLE, mano done
            iIdle = find(r.manoClimb == AlzonaFirmware.MC_IDLE & r.t > r.t(iDown), 1);
            tB = r.t(iIdle);
            tc.verifyEqual(r.bottomSamples(iIdle), 3);
            tc.verifyEqual(logAt(fw, tB), {'! BOTTOM limit switch (D14) - stopped going down', ...
                '> Climb was at 0.0 deg, now set as 0 deg (initial angle)', ...
                'CLIMB DONE - at the BOTTOM switch (D14), motor off', ...
                'MANO DONE - arm and climb back'});
            tc.verifyFalse(logical(r.climbPosMode(iIdle)));
            tc.verifyEqual(r.climbAngle(iIdle), 0);
            tc.verifyEqual(unique(r.dutyClimb(iIdle:end)), 0);            % stays off
            tc.verifyEqual(unique(r.climbAngle(iIdle:end)), 0);
            tc.verifyEqual(r.phase(iIdle - 1), AlzonaFirmware.S_CLIMB_WAIT);
            tc.verifyEqual(r.phase(iIdle), AlzonaFirmware.S_IDLE);
            tc.verifyEmpty(findLog(fw, '! MANO:*'));                       % no timeout, no failure
            % the first BOTTOM sample of the run down also cut the power at once
            iB1 = find(r.bottomSamples == 1 & r.t > r.t(iDown), 1);
            tc.verifyGreaterThan(r.dutyClimb(iB1 - 1), 0);
            tc.verifyEqual(r.dutyClimb(iB1), 0);
            % the run up started with the 5 % minimum push (line 827), not 35 %
            k = find(r.t > t0, 15);
            tc.verifyEqual(min(r.targetC(k)), -5);
        end

        function manoEndsSilentlyWhenTheClimbIsBackFirst(tc)
            % open question 25: a short climb (TOP at -400 deg) is back at the
            % BOTTOM before the arm: S_ARM_DOWN goes straight to S_IDLE, and
            % "MANO DONE" is never printed
            fw = AlzonaFirmware(struct('P', tc.P));
            r  = simulate(fw, newPlant(tc.P, 'topDeg', -400), 0:36000, {1000, 'mano'});
            tB = findLog(fw, 'CLIMB DONE - at the BOTTOM switch (D14), motor off');
            tA = findLog(fw, 'Right arm back at the start');
            tc.verifyNumElements(tB, 1);
            tc.verifyNumElements(tA, 1);
            tc.verifyLessThan(tB, tA);
            tc.verifyEqual(logAt(fw, tA), {'Right arm back at the start'});
            tc.verifyEqual(r.phase(r.t == tA), AlzonaFirmware.S_IDLE);
            tc.verifyEmpty(findLog(fw, 'MANO DONE*'));
        end

        function topLatchDuringRunUp(tc)
            % pressed at 3 SEPARATE ticks (released between): the run up still ends
            fw = AlzonaFirmware(struct('P', tc.P));
            p  = newPlant(tc.P, 'climbDead', 0, 'topScript', @(t) double(ismember(t, [200 220 240])));
            simulate(fw, p, 0:300, {100, 'climb'});
            tc.verifyTrue(matchAll(logAt(fw, 240), {'! TOP limit switch (D15) - stopped climbing', ...
                'CLIMB DONE - at the TOP switch (D15) at * deg, holding just below it', ...
                'CLIMB: climb at the TOP switch - down in 3 s'}));     % the bow waits 3 s (bowWho = CLIMB:)
            tc.verifyEqual(fw.climbRunDir, 0);
            tc.verifyEqual(fw.manoClimb, AlzonaFirmware.MC_TOP_WAIT);
            % hold firmware: the same latch, and the run simply ends there
            fw = AlzonaFirmware(struct('P', tc.Pold));
            p  = newPlant(tc.P, 'climbDead', 0, 'topScript', @(t) double(ismember(t, [200 220 240])));
            simulate(fw, p, 0:300, {100, 'climb'});
            tc.verifyTrue(matchAll(logAt(fw, 240), {'! TOP limit switch (D15) - stopped climbing', ...
                'CLIMB DONE - at the TOP switch (D15) at * deg, holding just below it'}));
            tc.verifyEqual(fw.manoClimb, AlzonaFirmware.MC_IDLE);
            % the same presses with no run going: a release resets the count
            fw = AlzonaFirmware(struct('P', tc.P));
            p  = newPlant(tc.P, 'climbDead', 0, 'topScript', @(t) double(ismember(t, [200 220 240])));
            simulate(fw, p, 0:300, {});
            tc.verifyEmpty(findLog(fw, '! TOP limit switch (D15) - stopped climbing'));
            % BOTTOM has no latch: 3 separate presses during a run DOWN do not end it
            fw = AlzonaFirmware(struct('P', tc.P));
            p  = newPlant(tc.P, 'climbDead', 0, 'topDeg', -1000, 'startDeg', -50, ...
                'bottomScript', @(t) double(ismember(t, [600 620 640])));
            simulate(fw, p, 0:700, {500, 'ch'});
            tc.verifyEmpty(findLog(fw, '! BOTTOM limit switch (D14) - stopped going down'));
            tc.verifyEqual(fw.climbRunDir, 1);
        end

        function climbRunRefusedWhenSwitchSurelyPressed(tc)
            % on the BOTTOM since power-on (3 samples): "ch" is refused, motor stays off
            fw = AlzonaFirmware(struct('P', tc.P));
            simulate(fw, newPlant(tc.P), 0:200, {100, 'ch'});
            tc.verifyEqual(logAt(fw, 100), {'! BOTTOM limit switch (D14) is pressed - cannot go down further'});
            tc.verifyEqual(fw.climbRunDir, 0);
            tc.verifyFalse(fw.motor(3).posMode);
            % only 2 samples so far (t = 25): accepted, and the 3rd sample ends it at once
            fw = AlzonaFirmware(struct('P', tc.P));
            simulate(fw, newPlant(tc.P), 0:40, {25, 'ch'});
            tc.verifyEqual(logAt(fw, 25), {'> Climb -> 100000.0 deg at up to 35%'});
            tc.verifyEqual(logAt(fw, 30), {'! BOTTOM limit switch (D14) - stopped going down', ...
                '> Climb was at 0.0 deg, now set as 0 deg (initial angle)', ...
                'CLIMB DONE - at the BOTTOM switch (D14), motor off'});
            % TOP surely pressed, bow firmware: "climb" starts the bow, which
            % waits at the TOP (MC_TOP_WAIT, motor not commanded); "mano" is
            % then refused because a bow is running (startSide 1836)
            fw = AlzonaFirmware(struct('P', tc.P));
            p  = newPlant(tc.P, 'topScript', @(t) 1, 'bottomScript', @(t) 0);
            simulate(fw, p, 0:200, {100, 'climb'; 150, 'mano'});
            tc.verifyEqual(logAt(fw, 100), {'CLIMB: up to the TOP switch, 3 s, down to the BOTTOM switch', ...
                '! TOP limit switch (D15) is pressed - cannot climb further', ...
                'CLIMB: climb at the TOP switch already - down in 3 s'});
            tc.verifyEqual(logAt(fw, 150), {'Busy - the climb is moving, send cstop first'});
            tc.verifyEqual(fw.manoClimb, AlzonaFirmware.MC_TOP_WAIT);
            tc.verifyTrue(fw.bowAlone);
            tc.verifyEqual(fw.climbRunDir, 0);
            tc.verifyEqual(fw.rightSide.phase, AlzonaFirmware.S_IDLE);
            % hold firmware: "climb" is refused; "mano" goes straight to MC_TOP_WAIT
            fw = AlzonaFirmware(struct('P', tc.Pold));
            p  = newPlant(tc.P, 'topScript', @(t) 1, 'bottomScript', @(t) 0);
            simulate(fw, p, 0:200, {100, 'climb'; 150, 'mano'});
            tc.verifyEqual(logAt(fw, 100), {'! TOP limit switch (D15) is pressed - cannot climb further'});
            tc.verifyEqual(logAt(fw, 150), {'MANO: arm up with the elbow - and the climb up to the TOP switch', ...
                '> Right -> 0.0 deg at up to 8%', ...
                '! TOP limit switch (D15) is pressed - cannot climb further', ...
                'MANO: climb at the TOP switch already - down in 3 s'});
            tc.verifyEqual(fw.manoClimb, AlzonaFirmware.MC_TOP_WAIT);
            % the same "mano" with TOP pressed, on the bow firmware
            fw = AlzonaFirmware(struct('P', tc.P));
            p  = newPlant(tc.P, 'topScript', @(t) 1, 'bottomScript', @(t) 0);
            simulate(fw, p, 0:200, {150, 'mano'});
            tc.verifyEqual(logAt(fw, 150), {'MANO: arm up with the elbow - and the climb up to the TOP switch', ...
                '> Right -> 0.0 deg at up to 8%', ...
                '! TOP limit switch (D15) is pressed - cannot climb further', ...
                'MANO: climb at the TOP switch already - down in 3 s'});
            % a mano is refused while a climb run is going (both firmware kinds)
            for Q = {tc.P, tc.Pold}
                fw = AlzonaFirmware(struct('P', Q{1}));
                simulate(fw, newPlant(tc.P), 0:200, {100, 'climb'; 150, 'mano'});
                tc.verifyEqual(logAt(fw, 150), {'Busy - the climb is moving, send cstop first'});
                tc.verifyEqual(fw.rightSide.phase, AlzonaFirmware.S_IDLE);
            end
        end

        function manoClimbUpTimeout35s(tc)
            % the TOP switch never comes: hold after 35 s, down 3 s later
            fw = AlzonaFirmware(struct('P', tc.P));
            p  = newPlant(tc.P, 'topDeg', -100000);
            r  = simulate(fw, p, 0:39500, {1000, 'mano'});
            tc.verifyTrue(matchAll(logAt(fw, 36000), {'> Climb -> * deg at up to 35%', ...
                'CLIMB: holding where it is', '! MANO: no TOP switch (D15) in 35 s - going down in 3 s'}));
            tc.verifyEqual(r.manoClimb(r.t == 36000), AlzonaFirmware.MC_TOP_WAIT);
            tc.verifyTrue(matchAll(logAt(fw, 39000), {'> Climb -> * deg at up to 35%', ...
                'MANO: climb going down to the BOTTOM switch (D14)'}));
        end

        % ---------------------------- the Climb button's bow (dc737298 only)
        function bowRunsUpWaitsAndComesDown(tc)
            % "climb" = the mano's bow with no arm (2739-2748 + manoClimbService):
            % UP to TOP, 3 s there, DOWN to BOTTOM, motor off. Its lines say "CLIMB: ".
            fw = AlzonaFirmware(struct('P', tc.P));
            r  = simulate(fw, newPlant(tc.P, 'topDeg', -300), 0:40000, {100, 'climb 20'});
            tc.verifyEqual(logAt(fw, 100), {'CLIMB: up to the TOP switch, 3 s, down to the BOTTOM switch', ...
                '> Climb -> -100000.0 deg at up to 35%'});              % the [spd] is not read any more
            iTop = find(r.manoClimb == AlzonaFirmware.MC_TOP_WAIT, 1);
            tc.assertNotEmpty(iTop, 'the bow never reached the TOP');
            tc.verifyTrue(matchAll(logAt(fw, r.t(iTop)), {'! TOP limit switch (D15) - stopped climbing', ...
                'CLIMB DONE - at the TOP switch (D15) at * deg, holding just below it', ...
                'CLIMB: climb at the TOP switch - down in 3 s'}));
            iDown = find(r.manoClimb == AlzonaFirmware.MC_DOWN, 1);
            tc.verifyEqual(r.t(iDown) - r.t(iTop), 3000);
            tc.verifyTrue(matchAll(logAt(fw, r.t(iDown)), {'> Climb -> * deg at up to 35%', ...
                'CLIMB: climb going down to the BOTTOM switch (D14)'}));
            iEnd = find(r.manoClimb == AlzonaFirmware.MC_IDLE & r.t > r.t(iDown), 1);
            tc.assertNotEmpty(iEnd, 'the bow never came back down');
            tc.verifyEqual(logAt(fw, r.t(iEnd)), {'! BOTTOM limit switch (D14) - stopped going down', ...
                '> Climb was at 0.0 deg, now set as 0 deg (initial angle)', ...
                'CLIMB DONE - at the BOTTOM switch (D14), motor off'});
            tc.verifyEqual(unique(r.dutyClimb(iEnd:end)), 0);
            tc.verifyFalse(logical(r.climbPosMode(end)));
            % no arm: the right side never left S_IDLE and its motor never ran
            tc.verifyEqual(unique(r.phase), AlzonaFirmware.S_IDLE);
            tc.verifyEqual(unique(r.dutyRight), 0);
            tc.verifyEmpty(findLog(fw, 'MANO*'));
            tc.verifyEmpty(findLog(fw, '! MANO*'));
            tc.verifyFalse(fw.bowAlone);                                 % cleared once idle (1791)
        end

        function climbIsRefusedWhileABowOrAManoRuns(tc)
            % (2722-2728) "climb" during the bow: "Already doing that", and
            % the bow carries on untouched (no take-over, no hold)
            fw = AlzonaFirmware(struct('P', tc.P));
            r  = simulate(fw, newPlant(tc.P), 0:600, {100, 'climb'; 505, 'climb'});
            tc.verifyEqual(logAt(fw, 505), {'Already doing that'});
            tc.verifyEqual(r.manoClimb(r.t == 505), AlzonaFirmware.MC_UP);
            tc.verifyEqual(r.climbRunDir(r.t == 505), -1);
            % during a mano: "Busy - the mano is running ...", its climb carries on
            fw = AlzonaFirmware(struct('P', tc.P));
            r  = simulate(fw, newPlant(tc.P), 0:1600, {1000, 'mano'; 1505, 'climb'});
            tc.verifyEqual(logAt(fw, 1505), {'Busy - the mano is running, wait for it to finish'});
            tc.verifyEqual(r.manoClimb(r.t == 1505), AlzonaFirmware.MC_UP);
            tc.verifyEqual(r.phase(r.t == 1505), AlzonaFirmware.S_ARM_UP);
            % ... and after "cs" took the climb from the mano (the arm is still up)
            fw = AlzonaFirmware(struct('P', tc.P));
            simulate(fw, newPlant(tc.P), 0:1700, {1000, 'mano'; 1205, 'cs'; 1605, 'climb'});
            tc.verifyEqual(logAt(fw, 1605), {'Busy - the mano is running, wait for it to finish'});
            tc.verifyEqual(fw.manoClimb, AlzonaFirmware.MC_IDLE);
            % hold firmware: "climb" during a mano took the climb over and ran it up
            fw = AlzonaFirmware(struct('P', tc.Pold));
            r  = simulate(fw, newPlant(tc.P), 0:1600, {1000, 'mano'; 1505, 'climb'});
            tc.verifyTrue(matchAll(logAt(fw, 1505), {'> Climb -> * deg at up to 35%', 'CLIMB: holding where it is', ...
                '> Climb -> * deg at up to 35%', 'CLIMB'}));
            tc.verifyEqual(r.manoClimb(r.t == 1505), AlzonaFirmware.MC_IDLE);
            tc.verifyEqual(r.climbRunDir(r.t == 1505), -1);
        end

        function manoIsRefusedWhileTheBowWaitsAtTheTop(tc)
            % (1836) at the TOP the bow's run is over (climbRunDir 0) but it
            % still waits 3 s (MC_TOP_WAIT): "mano" is refused. The hold
            % firmware checked climbRunDir only.
            fw = AlzonaFirmware(struct('P', tc.P));
            p  = newPlant(tc.P, 'climbDead', 0, 'topScript', @(t) double(t >= 200 & t < 260));
            r  = simulate(fw, p, 0:1000, {100, 'climb'; 905, 'mano'});
            i = find(r.t == 905);
            tc.verifyEqual(r.manoClimb(i - 1), AlzonaFirmware.MC_TOP_WAIT);
            tc.verifyEqual(r.climbRunDir(i - 1), 0);
            tc.verifyEqual(logAt(fw, 905), {'Busy - the climb is moving, send cstop first'});
            tc.verifyEqual(fw.rightSide.phase, AlzonaFirmware.S_IDLE);
        end

        function lsAndManoInOnePassDuringTheTopWait(tc)
            % A mano's climb waits at the TOP. "ls" and "mano" arrive in the
            % same serialService call: "ls" idles the mano (cancelServoMoves),
            % but manoClimbService has not run yet, so manoClimb is still
            % MC_TOP_WAIT. The bow firmware refuses the new mano (1836); the
            % hold firmware (fab7a083 line 1827) started it.
            Ps = {tc.P, tc.Pold};
            for v = 1:2
                fw = AlzonaFirmware(struct('P', Ps{v}));
                p  = newPlant(tc.P, 'climbDead', 0, 'topScript', @(t) double(t >= 1200 & t < 1260));
                r  = simulate(fw, p, 0:1600, {1000, 'mano'; 1505, sprintf('ls\nmano')});
                tc.assertEqual(r.manoClimb(r.t == 1504), AlzonaFirmware.MC_TOP_WAIT);
                L = logAt(fw, 1505);
                tc.verifyEqual(L(1:2), {'> Left stop, returning to initial angle', '> Left -> 0.0 deg at up to 5%'});
                if v == 1
                    tc.verifyEqual(L(3:end), {'Busy - the climb is moving, send cstop first'});
                    tc.verifyEqual(r.phase(r.t == 1505), AlzonaFirmware.S_IDLE);
                else
                    tc.verifyEqual(L{3}, 'MANO: arm up with the elbow - and the climb up to the TOP switch');
                    tc.verifyEqual(r.phase(r.t == 1505), AlzonaFirmware.S_ARM_UP);
                end
            end
        end

        function stopCommandsEndTheBow(tc)
            % (2525-2532) d / x / stop / home / estop / ls / rs during the
            % bow's run UP: the bow ends in that same pass and its run is held
            % where it is (E-STOP then cuts the motor).
            for cmd = {'d', 'x', 'stop', 'home', 'estop', 'ls', 'rs'}
                fw = AlzonaFirmware(struct('P', tc.P));
                r  = simulate(fw, newPlant(tc.P), 0:1100, {100, 'climb'; 1005, cmd{1}});
                i = find(r.t == 1005);
                tc.verifyEqual(r.manoClimb(i - 1), AlzonaFirmware.MC_UP, cmd{1});
                tc.verifyEqual(r.manoClimb(i), AlzonaFirmware.MC_IDLE, cmd{1});
                tc.verifyFalse(fw.bowAlone, cmd{1});
                tc.verifyEqual(r.climbRunDir(i), 0, cmd{1});
                L = logAt(fw, 1005);
                tc.verifyTrue(matchAll(L(1:2), {'> Climb -> * deg at up to 35%', 'CLIMB: holding where it is'}), cmd{1});
                if strcmp(cmd{1}, 'estop')
                    tc.verifyFalse(logical(r.climbPosMode(i)));
                    tc.verifyEqual(r.dutyClimb(i), 0);
                else
                    tc.verifyTrue(logical(r.climbPosMode(i)), cmd{1});
                end
            end
            % during the run DOWN, "ls" ends the bow but the run goes on to BOTTOM
            fw = AlzonaFirmware(struct('P', tc.P));
            p  = newPlant(tc.P, 'startDeg', -50, 'climbDead', 0, 'topScript', @(t) double(t >= 200 & t < 260));
            r  = simulate(fw, p, 0:15000, {100, 'climb'; 3305, 'ls'});
            i = find(r.t == 3305);
            tc.verifyEqual(r.manoClimb(i - 1), AlzonaFirmware.MC_DOWN);
            tc.verifyEqual(r.manoClimb(i), AlzonaFirmware.MC_IDLE);
            tc.verifyEqual(r.climbRunDir(i), 1);                         % not held: it goes on down
            tc.verifyEqual(logAt(fw, 3305), {'> Left stop, returning to initial angle', '> Left -> 0.0 deg at up to 5%'});
            tB = findLog(fw, 'CLIMB DONE - at the BOTTOM switch (D14), motor off');
            tc.verifyNumElements(tB, 1);
            tc.verifyGreaterThan(tB, 3305);
            later = {fw.log([fw.log.t_ms] > 3305).text};
            tc.verifyFalse(any(startsWith(later, {'CLIMB: climb', '! CLIMB: no', '! CLIMB: the'})));
            % ... while "d" holds it half-way (armsCommand 1086)
            fw = AlzonaFirmware(struct('P', tc.P));
            p  = newPlant(tc.P, 'startDeg', -50, 'climbDead', 0, 'topScript', @(t) double(t >= 200 & t < 260));
            r  = simulate(fw, p, 0:6000, {100, 'climb'; 3305, 'd'});
            i = find(r.t == 3305);
            tc.verifyEqual(r.manoClimb(i - 1), AlzonaFirmware.MC_DOWN);
            tc.verifyTrue(matchAll(logAt(fw, 3305), {'> Left -> 0.0 deg at up to 5%', '> Right -> 0.0 deg at up to 5%', ...
                '> Climb -> * deg at up to 35%', 'CLIMB: holding where it is', 'STOP - arms going back to the start'}));
            tc.verifyEqual(r.climbRunDir(i), 0);
            tc.verifyEmpty(findLog(fw, 'CLIMB DONE - at the BOTTOM switch (D14), motor off'));
        end

        function anotherClimbCommandTakesTheBowOver(tc)
            % "ch" during the bow (as on the robot, 27 Nov 13:20:32): the bow
            % ends (2729-2737), its run is held, then "ch" runs it down
            fw = AlzonaFirmware(struct('P', tc.P));
            p  = newPlant(tc.P, 'startDeg', -50, 'climbDead', 0);
            r  = simulate(fw, p, 0:700, {100, 'climb'; 605, 'ch'});
            tc.verifyTrue(matchAll(logAt(fw, 605), {'> Climb -> * deg at up to 35%', 'CLIMB: holding where it is', ...
                '> Climb -> * deg at up to 35%'}));
            tc.verifyEqual(r.manoClimb(r.t == 605), AlzonaFirmware.MC_IDLE);
            tc.verifyFalse(fw.bowAlone);
            tc.verifyEqual(r.climbRunDir(r.t == 605), 1);
        end

        function bowTimeoutUsesTheClimbPrefix(tc)
            % no TOP switch in 35 s: the bow's own warning starts "! CLIMB: "
            fw = AlzonaFirmware(struct('P', tc.P));
            simulate(fw, newPlant(tc.P, 'topDeg', -100000), 0:35200, {100, 'climb'});
            tc.verifyTrue(matchAll(logAt(fw, 35100), {'> Climb -> * deg at up to 35%', ...
                'CLIMB: holding where it is', '! CLIMB: no TOP switch (D15) in 35 s - going down in 3 s'}));
        end

        function holdFirmwareClimbRunsUpAndHolds(tc)
            % fab7a083 (26 Nov): "climb [spd]" runs UP to TOP and HOLDS there (no bow)
            fw = AlzonaFirmware(struct('P', tc.Pold));
            r  = simulate(fw, newPlant(tc.P, 'topDeg', -300), 0:30000, {100, 'climb 20'});
            tc.verifyEqual(logAt(fw, 100), {'> Climb -> -100000.0 deg at up to 20%', 'CLIMB'});
            tc.verifyNumElements(findLog(fw, 'CLIMB DONE - at the TOP switch (D15) at * deg, holding just below it'), 1);
            tc.verifyEqual(unique(r.manoClimb), AlzonaFirmware.MC_IDLE);
            tc.verifyTrue(logical(r.climbPosMode(end)));                 % still holding at the end
            tc.verifyEmpty(findLog(fw, 'CLIMB: climb at the TOP switch*'));   % no bow messages
            tc.verifyEmpty(findLog(fw, 'CLIMB: climb going down*'));
            tc.verifyEmpty(findLog(fw, 'CLIMB DONE - at the BOTTOM switch (D14), motor off'));
        end

        % ------------------------------------- servo shows the twin leaves out
        function servoShowsAreRefusedDuringAMano(tc)
            % dance/talk/wrist/hifive/explain/servotest/sv... are not in the
            % twin, but their refusal during a mano is (startDance 1365,
            % startTalk 1457, startWrist 1515, startSide 1834, startExplain
            % 2110-2114, startServoTest 2244-2248, svCanStart 2383-2387).
            cmds = {'dance', 'talk', 'wrist', 'hifive', 'explain', 'servotest', 'servotest 26', ...
                    'svrest', 'svmano', 'svhifive', 'sv 26 90'};
            fw = AlzonaFirmware(struct('P', tc.P));
            list = [repmat({1505}, numel(cmds), 1), cmds(:)];
            simulate(fw, newPlant(tc.P), 0:1600, [{1000, 'mano'}; list]);
            tc.verifyEqual(logAt(fw, 1505), repmat({'Busy - send d to stop first'}, 1, numel(cmds)));
            tc.verifyEmpty(fw.notes, 'Refused commands are modelled exactly: no twin note.');
            tc.verifyEqual(fw.rightSide.phase, AlzonaFirmware.S_ARM_UP);
            % when idle the robot WOULD start them: the twin cannot, and says so
            fw = AlzonaFirmware(struct('P', tc.P));
            simulate(fw, newPlant(tc.P), 0:300, {100, 'dance'; 200, 'head'; 250, 'sv 99 10'});
            tc.verifyEqual(logAt(fw, 200), {'HEAD: looking left and right'});
            tc.verifyEqual(logAt(fw, 250), {'SV: pin must be 16, 8, 27, 26 or 28'});
            tc.verifyNumElements(fw.notes, 2);
        end

        % ------------------------------------------------- stop paths
        function stopDuringTheMano(tc)
            fw = AlzonaFirmware(struct('P', tc.P));
            % (3005 is not a 10 ms tick, so only the "d" lines are printed in that pass)
            r  = simulate(fw, newPlant(tc.P), 0:4000, {1000, 'mano'; 2000, 'mano'; 3005, 'd'});
            tc.verifyEqual(logAt(fw, 2000), {'Already doing that'});
            tc.verifyTrue(matchAll(logAt(fw, 3005), {'> Left -> 0.0 deg at up to 5%', ...
                '> Right -> 0.0 deg at up to 5%', '> Climb -> * deg at up to 35%', ...
                'CLIMB: holding where it is', 'STOP - arms going back to the start'}));
            i = find(r.t == 3005);
            tc.verifyEqual(r.phase(i), AlzonaFirmware.S_IDLE);
            tc.verifyEqual(r.manoClimb(i), AlzonaFirmware.MC_IDLE);   % idled in the same pass
            tc.verifyEqual(r.climbRunDir(i), 0);
            tc.verifyEqual(r.armPhase(i), AlzonaFirmware.A_RETURNING);
            tc.verifyEqual([r.d26us(i) r.d8us(i) r.d27us(i)], [956 1472 1472]);   % servos snap to rest
            tc.verifyEqual([r.elbowPos(i) r.wristPos(i)], [40 90]);
            tc.verifyTrue(logical(r.climbPosMode(end)));                % the climb holds, it does not drop
            tDone = findLog(fw, 'DONE - arms at the start');
            tc.verifyNumElements(tDone, 1);
            tc.verifyFalse(logical(r.rightPosMode(r.t == tDone)));      % arm back at 0, motor off
            tc.verifyEqual(r.armPhase(end), AlzonaFirmware.A_IDLE);
        end

        function estopCutsEverything(tc)
            fw = AlzonaFirmware(struct('P', tc.P));
            r  = simulate(fw, newPlant(tc.P), 0:3000, {1000, 'mano'; 2500, 'estop'});
            i = find(r.t == 2500);
            tc.verifyLessThan(r.dutyClimb(i - 1), 0);                   % climbing until then
            tc.verifyEqual(logAt(fw, 2500), ...
                {'!!! EMERGENCY STOP: all REV motors off (arms + climb). Send any move command to continue.'});
            tc.verifyEqual([r.dutyRight(i) r.dutyClimb(i)], [0 0]);     % at once, no ramp
            tc.verifyFalse(logical(r.rightPosMode(i)));
            tc.verifyFalse(logical(r.climbPosMode(i)));
            tc.verifyEqual(r.phase(i), AlzonaFirmware.S_IDLE);
            tc.verifyEqual(r.manoClimb(i), AlzonaFirmware.MC_IDLE);
            tc.verifyEqual(r.climbRunDir(i), 0);
            tc.verifyEqual(unique(r.dutyClimb(i:end)), 0);
        end

        function csStopsAndHoldsTheClimb(tc)
            % (commands at xx05 ms: not on a 10 ms tick, so no "reached" line in the same pass)
            % hold firmware: "cs" stops the run
            fw = AlzonaFirmware(struct('P', tc.Pold));
            simulate(fw, newPlant(tc.P), 0:1100, {100, 'climb'; 1005, 'cs'});
            tc.verifyTrue(matchAll(logAt(fw, 1005), {'> Climb -> * deg at up to 35%', 'CLIMB: stopped, holding where it is'}));
            % bow firmware: "cs" first takes the climb from the bow (its run
            % is held, 2729-2737), then holds it again itself
            fw = AlzonaFirmware(struct('P', tc.P));
            r  = simulate(fw, newPlant(tc.P), 0:2000, ...
                {100, 'climb'; 1005, 'cs'; 1505, 'cstop'; 1805, 'estop'; 1905, 'CS'});
            tc.verifyTrue(matchAll(logAt(fw, 1005), {'> Climb -> * deg at up to 35%', 'CLIMB: holding where it is', ...
                '> Climb -> * deg at up to 35%', 'CLIMB: stopped, holding where it is'}));
            tc.verifyEqual(r.manoClimb(r.t == 1005), AlzonaFirmware.MC_IDLE);
            tc.verifyFalse(fw.bowAlone);
            tc.verifyEqual(r.climbRunDir(r.t == 1005), 0);
            tc.verifyTrue(logical(r.climbPosMode(r.t == 1005)));
            tc.verifyTrue(matchAll(logAt(fw, 1505), {'> Climb -> * deg at up to 35%', 'CLIMB: stopped, holding where it is'}));
            tc.verifyEqual(logAt(fw, 1905), {'CLIMB: already stopped'});
            % during a mano, "cs" also ends the mano climb (the arm carries on)
            fw = AlzonaFirmware(struct('P', tc.P));
            r  = simulate(fw, newPlant(tc.P), 0:1500, {1000, 'mano'; 1205, 'cs'});
            tc.verifyTrue(matchAll(logAt(fw, 1205), {'> Climb -> * deg at up to 35%', 'CLIMB: holding where it is', ...
                '> Climb -> * deg at up to 35%', 'CLIMB: stopped, holding where it is'}));
            tc.verifyEqual(r.manoClimb(r.t == 1205), AlzonaFirmware.MC_IDLE);
            tc.verifyEqual(r.phase(r.t == 1205), AlzonaFirmware.S_ARM_UP);
        end

        % ------------------------------------------------------- guards
        function lagGuardAbortsAfter1500ms(tc)
            % the arm follows perfectly until 74 counts (~50 deg), then is blocked
            fw = AlzonaFirmware(struct('P', tc.P));
            p  = newPlant(tc.P, 'armFreezeCount', 74);
            r  = simulate(fw, p, 0:6000, {1000, 'mano'});
            tA = findLog(fw, '! Right angle move stopped: mano: the arm is not moving (blocked, or encoder loose).');
            tc.verifyNumElements(tA, 1);
            iA = find(r.t == tA);
            tc.verifyEqual(tA - r.manoLastMoveMs(iA - 1), 1501);        % > 1500 ms without 1 deg of progress
            tc.verifyEqual(r.dutyRight(iA), 0);                         % abortPosition: output 0 at once
            % the side fails on the NEXT pass and sends the arm home at returnSpeed
            tc.verifyEqual(logAt(fw, tA + 1), {'> Right -> 0.0 deg at up to 5%', ...
                'Right arm move stopped - going back to the start'});
            tc.verifyEqual(r.phase(iA + 1), AlzonaFirmware.S_ARM_DOWN);
            tc.verifyEqual(r.manoClimb(iA + 1), AlzonaFirmware.MC_UP);   % the climb carries on
        end

        function encoderSilentGuardAbortsAfter300ms(tc)
            % the arm encoder never counts
            fw = AlzonaFirmware(struct('P', tc.P));
            p  = newPlant(tc.P, 'armMode', 'script', 'armScript', @(t) 0);
            r  = simulate(fw, p, 0:3000, {1000, 'mano'});
            tA = findLog(fw, '! Right angle move stopped: mano: no encoder count - encoder cable loose?');
            tc.verifyNumElements(tA, 1);
            iS = find(r.silentSinceR > 0, 1);
            tc.verifyEqual(tA - r.silentSinceR(iS), 300);
            tc.verifyGreaterThanOrEqual(abs(r.currentR(iS)), 20);       % armed when |current - start| >= 20
            tc.verifyLessThan(abs(r.currentR(iS - 1)), 20);
            tc.verifyLessThan(tA, 1000 + 1501);                         % before the lag guard could
            % next pass: the angle is <= 1 deg, so no return move: motor off, servos at rest
            tc.verifyEqual(logAt(fw, tA + 1), {'Right arm move stopped - send STATUS, check the motor / encoder'});
            i = find(r.t == tA + 1);
            tc.verifyEqual(r.phase(i), AlzonaFirmware.S_CLIMB_WAIT);    % the climb still comes down
            tc.verifyFalse(logical(r.rightPosMode(i)));
            tc.verifyEqual([r.elbowPos(i) r.wristPos(i)], [40 90]);
        end

        function climbEncoderSilentGuard1500ms(tc)
            fw = AlzonaFirmware(struct('P', tc.P));
            p  = newPlant(tc.P, 'climbFrozen', true);
            r  = simulate(fw, p, 0:4000, {100, 'climb'});
            tA = findLog(fw, '! Climb angle move stopped: no encoder count at all - encoder cable loose, or the arm cannot move.');
            tc.verifyNumElements(tA, 1);
            iS = find(r.silentSinceC > 0, 1);
            tc.verifyEqual(tA - r.silentSinceC(iS), 1500);              % C_ENC_SILENT_MS for the climb
            tc.verifyEqual(r.climbRunDir(r.t == tA), 0);                % climbService ends the run
            tc.verifyEqual(r.dutyClimb(r.t == tA), 0);
            % the bow says so in the same pass (as the robot did, 27 Nov 13:12:16)
            tc.verifyEqual(logAt(fw, tA), {['! Climb angle move stopped: no encoder count at all - ' ...
                'encoder cable loose, or the arm cannot move.'], ...
                '! CLIMB: the climb stopped before the TOP switch - down in 3 s'});
        end

        % ------------------------------------------------ numerics
        function holdLawCastsTowardZero(tc)
            fw = AlzonaFirmware(struct('P', tc.P));
            s = sensAt(0, 0, false, true);
            fw.loopPass(0, s);                                         % setup()
            fw.motor(2).posMode = true;  fw.motor(2).posReached = true;
            fw.motor(2).posTarget = single(1.3);  fw.motor(2).holdI = single(0);
            fw.loopPass(10, s);                                        % one motor tick
            % i = 0.065, out = 0.065 + 2.6 = 2.665 -> (int) = 2 (not 3)
            tc.verifyEqual(fw.motor(2).holdI, single(1.3) * tc.P.HOLD_KI);
            tc.verifyEqual(fw.motor(2).target, 2);
            tc.verifyEqual(fw.motor(2).current, 2);
            fw.motor(2).posTarget = single(-1.3);  fw.motor(2).holdI = single(0);
            fw.loopPass(20, s);
            tc.verifyEqual(fw.motor(2).target, -2);                    % toward zero, not -3
            % within POS_TOLERANCE nothing is learnt: out = holdI
            fw.motor(2).posTarget = single(0.9);  fw.motor(2).holdI = single(-7.9);
            fw.loopPass(30, s);
            tc.verifyEqual(fw.motor(2).target, -7);
            tc.verifyEqual(fw.motor(2).holdI, single(-7.9));
        end

        function manoHoldCapFreezesLearning(tc)
            fw = AlzonaFirmware(struct('P', tc.P));
            cpd = tc.P.R_COUNTS_PER_DEG;
            fw.loopPass(0, sensAt(0, 0, false, true));                 % setup (arm count 0 = 0 deg)
            s = sensAt(147, 0, false, true);                           % then the arm is at ~99.8 deg
            fw.motor(2).posMode = true;  fw.motor(2).posReached = true;
            fw.motor(2).posTarget = single(120);  fw.motor(2).holdI = single(0);
            fw.rightSide.phase = AlzonaFirmware.S_TOP_PAUSE;           % in a mano: cap 35
            fw.rightSide.mark = 0;
            fw.loopPass(10, s);
            tc.verifyEqual(fw.motor(2).target, 35);
            tc.verifyEqual(fw.motor(2).holdI, single(0));              % no learning at the cap
            fw.rightSide.phase = AlzonaFirmware.S_IDLE;                % not in a mano: cap 60, learns
            fw.loopPass(20, s);
            err = single(120) - single(147) / cpd;
            i = err * tc.P.HOLD_KI;
            tc.verifyEqual(fw.motor(2).holdI, i);
            tc.verifyEqual(fw.motor(2).target, double(fix(i + err * tc.P.HOLD_KP)));
        end

        function motorTickRebasesOnTheFiringPass(tc)
            s = sensAt(0, 0, false, true);
            fw = AlzonaFirmware(struct('P', tc.P));
            fired = [];
            for t = 0:7:70
                before = fw.lastRampMs;
                fw.loopPass(t, s);
                if fw.lastRampMs ~= before, fired(end + 1) = t; end %#ok<AGROW>
            end
            tc.verifyEqual(fired, [14 28 42 56 70]);                   % no catching up
            fw = AlzonaFirmware(struct('P', tc.P));
            fired = [];
            for t = 0:50
                before = fw.lastRampMs;
                fw.loopPass(t, s);
                if fw.lastRampMs ~= before, fired(end + 1) = t; end %#ok<AGROW>
            end
            tc.verifyEqual(fired, [10 20 30 40 50]);
        end

        function servoPulseWidths(tc)
            f = @AlzonaFirmware.servoPulseUs;
            tc.verifyEqual([f(40) f(90) f(120) f(150)], [956 1472 1781 2090]);
            tc.verifyEqual([f(0) f(180) f(-10) f(200)], [544 2400 544 2400]);
            tc.verifyEqual(f(40, 544, 2400), 956);
            fw = AlzonaFirmware(struct('P', tc.P));
            act = fw.loopPass(0, sensAt(0, 0, false, true));
            tc.verifyEqual(act.servoUs, struct('d26', 956, 'd8', 1472, 'd27', 1472));
        end

        function serialFloatFormatting(tc)
            pf = @AlzonaFirmware.printFloat;
            tc.verifyEqual(pf(single(-100000), 1), '-100000.0');
            tc.verifyEqual(pf(single(120), 1), '120.0');
            tc.verifyEqual(pf(-single(0), 1), '0.0');                   % -0.0 is not < 0
            tc.verifyEqual(pf(single(-0.04), 1), '-0.0');
            tc.verifyEqual(pf(single(1.95), 1), '2.0');
            tc.verifyEqual(pf(single(-200000), 0), '-200000');
            tc.verifyEqual(pf(single(59) / tc.P.R_COUNTS_PER_DEG, 1), '40.1');
        end

        function dutyFollowsTheInvertFlag(tc)
            fw = AlzonaFirmware(struct('P', tc.P));
            fw.loopPass(0, sensAt(0, 0, false, true));
            fw.outputMotor(2, 7);
            tc.verifyEqual(fw.outputs().dutyRight, 7);
            fw.motor(2).invert = true;
            fw.outputMotor(2, 7);
            tc.verifyEqual(fw.outputs().dutyRight, -7);                % the BTS7960 sees the flipped sign
            tc.verifyEqual(fw.motor(2).current, 7);                    % m.current is before the flip
            fw.outputMotor(3, -12);
            tc.verifyEqual(fw.outputs().dutyClimb, -12);
        end

        function everyPrintedTextIsInTheIno(tc)
            % Every text the replica prints is in the default .ino (2282fbf3),
            % except the few that only the 26 Nov "hold" firmware printed
            % (whole F("...") texts of fab7a083 and not of the default) and
            % the one only the newer 7057ae73 prints. (The bow's time-out
            % texts are read from each .ino by fw_params: ClimbLawTest.)
            src = fileread(which('AlzonaFirmware'));
            ino = fileread(tc.Pdef.file);
            old = fileread(tc.Pold.file);
            newer = fileread(fw_params("7057ae73").file);
            holdOnly = {'CLIMB'};
            newerOnly = {'! CLIMB: not moving at its power cap - holding here'};
            toks = [regexp(src, '(?:serialPrintln|serialPrint|printSide)\(''((?:[^'']|'''')*)''', 'tokens'), ...
                    regexp(src, 'abortPosition\(\w+,\s*''((?:[^'']|'''')*)''', 'tokens')];
            tc.verifyGreaterThan(numel(toks), 60);
            for i = 1:numel(toks)
                s = strrep(toks{i}{1}, '''''', '''');
                if any(strcmp(s, holdOnly))
                    tc.verifyTrue(contains(old, ['F("' s '")']), sprintf('"%s" is not in fab7a083', s));
                    tc.verifyFalse(contains(ino, ['F("' s '")']), sprintf('"%s" is still in the default .ino', s));
                elseif any(strcmp(s, newerOnly))
                    tc.verifyTrue(contains(newer, ['F("' s '")']), sprintf('"%s" is not in 7057ae73', s));
                    tc.verifyFalse(contains(ino, ['F("' s '")']), sprintf('"%s" is in the default .ino now', s));
                else
                    tc.verifyTrue(contains(ino, s), sprintf('"%s" is not in the .ino', s));
                end
            end
            % the bow messages are bowWho() + one F("...") text each (1572)
            for s = {'climb going down to the BOTTOM switch (D14)', 'climb at the TOP switch - down in 3 s', ...
                     'the climb stopped before the TOP switch - down in 3 s', 'MANO: ', 'CLIMB: '}
                tc.verifyTrue(contains(ino, ['F("' s{1} '")']), sprintf('F("%s") is not in the .ino', s{1}));
            end
        end

        function bootPrintsAndPowerOnBottomZeroing(tc)
            r = tc.nom.r;  fw = tc.nom.fw;
            L = logAt(fw, 0);
            tc.verifyEqual(L{2}, 'Arms + climb (REV motors): where they are now = 0 deg');
            tc.verifyTrue(any(strcmp(L, 'Limit switches: TOP (D15) open   BOTTOM (D14) PRESSED')));
            tc.verifyEqual(logAt(fw, 30), {'! BOTTOM limit switch (D14) - stopped going down'});
            tc.verifyEqual(r.bottomSamples(r.t == 30), 3);           % the 3rd 10 ms tick
            tc.verifyEqual(r.climbAngle(r.t == 30), 0);
        end
    end
end


% =====================================================================
%  THE SCRIPTED FAKE PLANT
% =====================================================================

function p = newPlant(P, varargin)
% A tiny stand-in for the robot (NOT the real plant model).
p.cpdR = double(P.R_COUNTS_PER_DEG);
p.cpdC = double(P.C_COUNTS_PER_DEG);
p.armMode = 'perfect';      % 'perfect': the arm is where the firmware wanted it one pass ago
p.armScript = [];           % 'script': @(t) raw arm count
p.armFreezeCount = Inf;     % 'perfect' only: the arm cannot go above this count (blocked)
p.armCount = 0;
p.climbK = 0.004;           % climb counts per ms per % duty above the dead band (+ = down)
p.climbDead = 8;            % % duty that does not move the climb (friction, load)
p.topDeg = -400;            % the TOP switch closes at this climb angle (- = up)
p.startDeg = 0;             % where the climb is at power-on (0 = on the BOTTOM switch)
p.climbFrozen = false;      % true: the climb encoder is unplugged
p.topScript = [];           % @(t) 1/0 or NaN: overrides the TOP switch
p.bottomScript = [];        % same for BOTTOM
for i = 1:2:numel(varargin)
    p.(varargin{i}) = varargin{i + 1};
end
p.climbPos = p.startDeg * p.cpdC;      % climb position, in counts (0 = BOTTOM switch)
p.climbCount = round(p.climbPos);
end

function s = plantSens(p, t)
top    = p.climbPos <= p.topDeg * p.cpdC;
bottom = p.climbPos >= 0;
if ~isempty(p.topScript)
    v = p.topScript(t);
    if ~isnan(v), top = logical(v); end
end
if ~isempty(p.bottomScript)
    v = p.bottomScript(t);
    if ~isnan(v), bottom = logical(v); end
end
s = sensAt(p.armCount, p.climbCount, top, bottom);
end

function p = plantStep(p, act, fw, t)
switch p.armMode
    case 'perfect'
        if fw.motor(2).posMode
            c = round(double(fw.motor(2).posTarget) * p.cpdR) - fw.encOffset(2);
            p.armCount = min(c, p.armFreezeCount);
        end
    case 'script'
        p.armCount = p.armScript(t + 1);          % the count the next pass will see
end
d = act.dutyClimb;
v = sign(d) * max(0, abs(d) - p.climbDead) * p.climbK;            % counts per ms, + = down
p.climbPos = min(max(p.climbPos + v, p.topDeg * p.cpdC - 3), 2);  % hard stops just past the switches
if ~p.climbFrozen
    p.climbCount = round(p.climbPos);
end
end

function s = sensAt(armCount, climbCount, top, bottom)
s = struct('encRight', int32(armCount), 'encClimb', int32(climbCount), ...
           'topPressed', logical(top), 'bottomPressed', logical(bottom));
end

function c = slowArm(t)
% 1 count per 50 ms after the mano starts at 1000; drops 10 counts at 3000
c = max(0, floor((t - 1000) / 50));
if t >= 3000, c = c - 10; end
end

function c = latchArm(t)
% up to 59 counts, sags back to 58 for 100 ms, then on up to 177 (120 deg)
if t < 1000
    c = 0;
elseif t < 2600
    c = min(floor((t - 1000) / 25), 59);
elseif t < 2700
    c = 58;
else
    c = min(59 + floor((t - 2700) / 25), 177);
end
end


% =====================================================================
%  SIMULATION DRIVER AND LOG HELPERS
% =====================================================================

function r = simulate(fw, p, tVec, cmds)
% Run the firmware and the fake plant together, one pass per element of tVec.
% cmds: {t_ms, 'line'; ...}. Records what the tests look at, after each pass.
n = numel(tVec);
names = {'t', 'phase', 'manoClimb', 'manoTarget', 'posTargetR', 'hereR', 'armCountSeen', ...
    'elbowPos', 'elbowTarget', 'wristPos', 'wristTarget', 'd26us', 'd8us', 'd27us', ...
    'dutyRight', 'dutyClimb', 'currentR', 'targetC', 'topSamples', 'bottomSamples', ...
    'climbAngle', 'manoRamping', 'manoLastMoveMs', 'silentSinceR', 'silentSinceC', ...
    'climbRunDir', 'climbPosMode', 'rightPosMode', 'armPhase'};
for k = 1:numel(names), r.(names{k}) = zeros(n, 1); end
if isempty(cmds), cmdT = zeros(0, 1); else, cmdT = cell2mat(cmds(:, 1)); end
for i = 1:n
    t = tVec(i);
    for j = find(cmdT == t).'
        fw.command(t, cmds{j, 2});
    end
    sens = plantSens(p, t);
    act  = fw.loopPass(t, sens);
    p    = plantStep(p, act, fw, t);
    r.t(i) = t;
    r.phase(i) = fw.rightSide.phase;
    r.manoClimb(i) = fw.manoClimb;
    r.manoTarget(i) = fw.manoTarget;
    r.posTargetR(i) = fw.motor(2).posTarget;
    r.hereR(i) = fw.motorAngle(2);
    r.armCountSeen(i) = double(sens.encRight);
    r.elbowPos(i) = fw.manoServos(fw.ELBOW).pos;
    r.elbowTarget(i) = fw.manoServos(fw.ELBOW).target;
    r.wristPos(i) = fw.manoServos(fw.WRIST).pos;
    r.wristTarget(i) = fw.manoServos(fw.WRIST).target;
    r.d26us(i) = act.servoUs.d26;
    r.d8us(i) = act.servoUs.d8;
    r.d27us(i) = act.servoUs.d27;
    r.dutyRight(i) = act.dutyRight;
    r.dutyClimb(i) = act.dutyClimb;
    r.currentR(i) = fw.motor(2).current;
    r.targetC(i) = fw.motor(3).target;
    r.topSamples(i) = fw.topSamples;
    r.bottomSamples(i) = fw.bottomSamples;
    r.climbAngle(i) = fw.motorAngle(3);
    r.manoRamping(i) = fw.manoRamping;
    r.manoLastMoveMs(i) = fw.manoLastMoveMs;
    r.silentSinceR(i) = fw.motor(2).silentSince;
    r.silentSinceC(i) = fw.motor(3).silentSince;
    r.climbRunDir(i) = fw.climbRunDir;
    r.climbPosMode(i) = fw.motor(3).posMode;
    r.rightPosMode(i) = fw.motor(2).posMode;
    r.armPhase(i) = fw.phase;
end
end

function L = logAt(fw, t)
% The lines printed in the pass at t_ms, in order.
if isempty(fw.log), L = {}; return; end
k = [fw.log.t_ms] == t;
L = {fw.log(k).text};
end

function t = findLog(fw, pattern)
% The times of the printed lines that match pattern ('*' = anything).
if isempty(fw.log), t = zeros(1, 0); return; end
re = ['^' regexptranslate('wildcard', pattern) '$'];
k = ~cellfun(@isempty, regexp({fw.log.text}, re, 'once'));
t = [fw.log(k).t_ms];
end

function ok = matchAll(lines, patterns)
% true when lines and patterns have the same length and each line matches
ok = numel(lines) == numel(patterns);
for i = 1:min(numel(lines), numel(patterns))
    re = ['^' regexptranslate('wildcard', patterns{i}) '$'];
    ok = ok && ~isempty(regexp(lines{i}, re, 'once'));
end
end

function [tUp, tDown] = stepTimes(pos, t)
% The times at which a servo position went up / down by one degree.
d = diff(pos);
tUp = t(find(d > 0) + 1).';
tDown = t(find(d < 0) + 1).';
end
