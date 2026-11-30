classdef ClimbLawTest < matlab.unittest.TestCase
    %CLIMBLAWTEST  The climb law of 27 Nov 2026 afternoon, version by version.
    %   The team changed the climb motor's law five times that afternoon
    %   (fw_versions.m). This class checks that the replica (fw/AlzonaFirmware.m)
    %   does what each version's .ino does, one branch at a time:
    %     4fae5dc7, 19f75294  gear 3:1+4:1+5:1 (54.83); the yuko's speed limit on runs
    %                         UP only: 28 deg/s = 12 counts / 100 ms
    %     70f999cd            the limit UP and DOWN, 20 deg/s = 9 counts; DOWN floor
    %                         -60 %; the bow's time-outs 60 s (messages "60 s")
    %     0079d570            + power cap "cap": climbSpeed (35) up, climbReturnSpeed
    %                         (now 30) down; holdI within +-fullOut
    %     2282fbf3 (default)  + "capUp": up never below the lift the move started
    %                         with; holdI within fullOut - spd; the stall guard
    %                         counts only the push in the run's direction
    %     7057ae73 (on disk)  + "capHold": that holdI limit is never below 0; real
    %                         progress resets the stall timer; a climb going UP
    %                         off the BOTTOM that stalls at its cap HOLDS
    %   LINE NUMBERS are those of spec/firmware/wro_puertorico_2282fbf3.ino.
    %
    %   NO PHYSICS HERE: the climb's encoder count and the two limit switches
    %   are SCRIPTED (functions of the time t in ms), so every number the
    %   firmware works out can be checked by hand. The climb rests on the
    %   BOTTOM switch at power-on (count 0) unless a test says otherwise.
    %   Most runs: "climb" (the bow) or "ch" at t = 1000 ms, a 10 ms motor
    %   tick at every multiple of 10 ms, so a speed window every 100 ms.
    %   Run:  results = runtests('ClimbLawTest')

    properties
        Pv     % struct: Pv.v<id> = fw_params(<id>) for every supported version
    end

    properties (Constant)
        NEW = ["4fae5dc7" "19f75294" "70f999cd" "0079d570" "2282fbf3" "7057ae73"]
    end

    methods (TestClassSetup)
        function setupOnce(tc)
            here = fileparts(which(class(tc)));                        % ...\digital_twin\tests
            tc.applyFixture(matlab.unittest.fixtures.PathFixture(fullfile(fileparts(here), 'fw')));
            V = fw_versions();
            for id = V.id(V.supported).'
                tc.Pv.("v" + id) = fw_params(id);
            end
        end
    end

    methods
        function P = Pof(tc, id)
            % the constants of firmware version id (read once, in setupOnce)
            P = tc.Pv.("v" + string(id));
        end
    end

    % =================================================================
    methods (Test)

        % ------------------------------------------- versions and constants
        function newVersionsArePinnedWithTheirFeatures(tc)
            V = fw_versions();
            want = { % id         speedLimit powerCap   telemetry uploadedAt
                "4fae5dc7", "up",     "none",    false, datetime(2026,11,27,13,52,25)
                "19f75294", "up",     "none",    true,  NaT
                "70f999cd", "updown", "none",    true,  datetime(2026,11,27,13,59,14)
                "0079d570", "updown", "cap",     true,  datetime(2026,11,27,14,12,11)
                "2282fbf3", "updown", "capUp",   true,  datetime(2026,11,27,14,22,11)
                "7057ae73", "updown", "capHold", true,  NaT};
            for i = 1:size(want, 1)
                id = want{i, 1};
                row = V(V.id == id, :);
                tc.assertEqual(height(row), 1, id);
                tc.verifyTrue(row.supported, id);
                tc.verifyTrue(row.bow, id);
                tc.verifyEqual(string(fw_params('-sha256', row.file)), row.sha256, ...
                    "The pinned copy of " + id + " is not that version.");
                tc.verifyEqual([row.speedLimit row.powerCap], [want{i, 2} want{i, 3}], id);
                tc.verifyEqual(row.telemetry, want{i, 4}, id);
                if isnat(want{i, 5})
                    tc.verifyTrue(isnat(row.uploadedAt), id);
                else
                    tc.verifyEqual(row.uploadedAt, want{i, 5}, id);
                end
                % the text says the same (fw_params), and the replica takes it
                P = tc.Pof(id);
                tc.verifyEqual([P.textSpeedLimit P.textPowerCap], [want{i, 2} want{i, 3}], id);
                tc.verifyEqual(P.textTelemetry, want{i, 4}, id);
                fw = AlzonaFirmware(struct('P', P));
                tc.verifyEqual([fw.speedLimit fw.powerCap], [want{i, 2} want{i, 3}], id);
                tc.verifyEqual(fw.hasTelemetry, want{i, 4}, id);
                tc.verifyEmpty(fw.notes, id);
            end
            % the older ones have none of it
            for id = ["a028a41b" "fab7a083" "dc737298"]
                P = tc.Pof(id);
                tc.verifyEqual([P.textSpeedLimit P.textPowerCap], ["none" "none"], id);
                tc.verifyFalse(P.textTelemetry, id);
            end
            % 0079d570 is the reconstructed copy (70f999cd + the power-cap diff)
            tc.verifySubstring(char(V.note(V.id == "0079d570")), 'RECONSTRUCTED');
            % the default is the newest upload; which version ran when
            tc.verifyEqual(fw_versions('default'), "2282fbf3");
            at = @(h, m, s) fw_versions('runningAt', datetime(2026, 11, 27, h, m, s));
            tc.verifyEqual([at(13,52,24) at(13,52,57) at(13,59,27) at(14,5,45) at(14,12,25) at(14,27,21)], ...
                ["dc737298" "4fae5dc7" "70f999cd" "70f999cd" "0079d570" "2282fbf3"]);
            % ... and before (the "Unknown command" reconnects of arduino.log):
            % 26 Nov 15:39:11 a028a41b, 15:58:45 fab7a083; 27 Nov 13:07:45
            % 155980e2 (no copy: not supported), 13:15:51 dc737298
            at26 = @(h, m, s) fw_versions('runningAt', datetime(2026, 11, 26, h, m, s));
            tc.verifyEqual([at26(15,39,10) at26(15,39,17) at26(15,40,57) at26(15,58,45) at(13,7,44) ...
                at(13,8,42) at(13,15,50) at(13,15,51)], ...
                ["" "a028a41b" "a028a41b" "fab7a083" "fab7a083" "155980e2" "155980e2" "dc737298"]);
            tc.verifyFalse(V.supported(V.id == "155980e2"));
            % a table that disagrees with the text is refused
            P = tc.Pof("2282fbf3");
            P.textPowerCap = "cap";
            tc.verifyError(@() AlzonaFirmware(struct('P', P)), 'AlzonaFirmware:versionTable');
        end

        function constantsComeFromTheIno(tc)
            gear = (single(84) / single(29)) * (single(76) / single(21)) * (single(68) / single(13));
            for id = tc.NEW
                P = tc.Pof(id);
                tc.verifyEqual(P.C_GEAR_RATIO, gear, id);                        % line 440
                tc.verifyEqual(double(P.C_GEAR_RATIO), 54.83, 'AbsTol', 0.005);
                tc.verifyEqual(P.C_GEAR_STAGES, 3, id);
                tc.verifyEqual(P.C_COUNTS_PER_DEG, single(28) * gear / single(360), id);
                tc.verifyEqual([P.C_RATE_MS P.C_RATE_RESTART], [100 4], id);    % (851, 858)
                tc.verifyEqual(P.C_EASE, single(0.5), id);                       % (854)
                tc.verifyEqual([P.C_MAX_COUNTS_DIV P.C_MAX_COUNTS_ADD], single([1000 0.5]), id);
                fw = AlzonaFirmware(struct('P', P));
                tc.verifyEqual(fw.climbMaxCounts(), P.C_MAX_COUNTS, id);
                if any(id == ["4fae5dc7" "19f75294"])
                    tc.verifyEqual(P.C_MAX_DEG_S, single(28), id);
                    tc.verifyEqual(P.C_MAX_COUNTS, 12, id);                      % 11.94 + 0.5 -> 12
                    tc.verifyEqual([P.MANO_CLIMB_UP_MAX_MS P.MANO_CLIMB_DOWN_MAX_MS], [35000 20000], id);
                    tc.verifyEqual(P.MANO_CLIMB_UP_MSG, 'no TOP switch (D15) in 35 s - going down in 3 s', id);
                    tc.verifyEqual(P.MANO_CLIMB_DOWN_MSG, 'no BOTTOM switch (D14) in 20 s - the climb holds there', id);
                else
                    tc.verifyEqual(P.C_MAX_DEG_S, single(20), id);
                    tc.verifyEqual(P.C_MAX_COUNTS, 9, id);                       % 8.53 + 0.5 -> 9
                    tc.verifyEqual([P.MANO_CLIMB_UP_MAX_MS P.MANO_CLIMB_DOWN_MAX_MS], [60000 60000], id);
                    tc.verifyEqual(P.MANO_CLIMB_UP_MSG, 'no TOP switch (D15) in 60 s - going down in 3 s', id);
                    tc.verifyEqual(P.MANO_CLIMB_DOWN_MSG, 'no BOTTOM switch (D14) in 60 s - the climb holds there', id);
                end
                if any(id == ["0079d570" "2282fbf3" "7057ae73"])
                    tc.verifyEqual([P.climbSpeed P.climbReturnSpeed], [35 30], id);   % (377-378)
                else
                    tc.verifyEqual([P.climbSpeed P.climbReturnSpeed], [35 35], id);
                end
                if id ~= "4fae5dc7"
                    tc.verifyEqual([P.TEL_MS P.TEL_BUF_SIZE P.TEL_LAYOUT], [50 64 1], id);
                end
            end
            % the old texts: their own numbers, and the messages they printed
            P = tc.Pof("dc737298");
            tc.verifyEqual(P.C_GEAR_STAGES, 2);
            tc.verifyEqual(P.MANO_CLIMB_UP_MSG, 'no TOP switch (D15) in 35 s - going down in 3 s');
            tc.verifyFalse(isfield(P, 'C_MAX_DEG_S'));
            tc.verifyFalse(isfield(P, 'TEL_MS'));
            P = tc.Pof("fab7a083");                                % "! MANO: ..." as one text there
            tc.verifyEqual(P.MANO_CLIMB_DOWN_MSG, 'no BOTTOM switch (D14) in 20 s - the climb holds there');
            % the line numbers point at the text
            P = tc.Pof("2282fbf3");
            ino = splitlines(fileread(P.file));
            tc.verifySubstring(ino{P.line.C_MAX_DEG_S}, 'C_MAX_DEG_S  = 20.0');
            tc.verifySubstring(ino{P.line.C_MAX_COUNTS}, 'C_MAX_COUNTS = (long)');
            tc.verifySubstring(ino{P.line.MANO_CLIMB_UP_MSG}, 'in 60 s');
            tc.verifyEqual(P.line.MANO_CLIMB_UP_MSG, 1891);
            tc.verifyEqual(P.line.C_MAX_DEG_S, 852);
        end

        % --------------------------------------------- the speed limit UP
        function speedLimitThresholdPerVersion(tc)
            % A climb going UP exactly 9, 10, 12 or 13 counts per 100 ms.
            % "moved > C_MAX_COUNTS" (868): 20 deg/s eases above 9 counts,
            % 28 deg/s (4fae5dc7, 19f75294) above 12. Each ease: holdI + 0.5 %.
            for id = tc.NEW
                P = tc.Pof(id);
                lim = P.C_MAX_COUNTS;
                for rate = [lim lim + 1]
                    r = climbRun(P, 1350, {1000, 'climb'}, @(t) -floor(rate * max(0, t - 1000) / 100), ...
                        @(t) false, @(t) t < 1000);
                    % windows at 1100, 1200, 1300 (the gap since power-on restarted timing at 1000)
                    if rate > lim, k = 3; else, k = 0; end
                    tc.verifyEqual(r.holdI(r.t == 1350), double(single(0.5) * k), sprintf('%s, %d counts', id, rate));
                    tc.verifyEqual(r.target(r.t == 1350), double(fix(-5 + 0.5 * k)), sprintf('%s, %d counts', id, rate));
                    tc.verifyEqual(r.rateAt(end), 1300, id);
                end
            end
        end

        function speedLimitUpNeverEasesPastTheStartPush(tc)
            % 20 counts / 100 ms (47 deg/s): every window eases holdI by 0.5,
            % but never past easeTo = min(moveStartOut, 0) + spd (867-869).
            for id = ["70f999cd" "2282fbf3"]
                P = tc.Pof(id);
                % (a) from rest: easeTo = 0 + 5, so the push ends at -5 + 5 = 0, never down
                r = climbRun(P, 2600, {1000, 'climb'}, @(t) -floor(20 * max(0, t - 1000) / 100), ...
                    @(t) false, @(t) t < 1000);
                h = arrayfun(@(t) r.holdI(r.t == t), 1100:100:2600);
                tc.verifyEqual(h, min(0.5 * (1:16), 5), id);
                tc.verifyEqual(r.target(end), 0, id);
                tc.verifyLessThanOrEqual(max(r.target(r.t >= 1000)), 0, id);
                % (b) from a raised hold at -20 % (holdI -20): the move keeps
                % holdI (734) and moveStartOut = -20, so easeTo = -15: the push
                % eases from -25 % to -20 % and stays there
                hold20 = {600, @(fw) holdHere(fw, -20)};
                r = climbRun(P, 2600, {1000, 'climb'}, @(t) -floor(20 * max(0, t - 1000) / 100), ...
                    @(t) false, @(t) t < 500, hold20);
                tc.verifyEqual(r.current(r.t == 999), -20, id);
                h = arrayfun(@(t) r.holdI(r.t == t), 1100:100:2600);
                tc.verifyEqual(h, min(-20 + 0.5 * (1:16), -15), id);
                tc.verifyLessThanOrEqual(max(r.target(r.t >= 1000)), -20, id);
                tc.verifyEqual(r.target(end), -20, id);
            end
        end

        % --------------------------------------------- the speed limit DOWN
        function speedLimitDownBrakesFrom70f999cdOn(tc)
            % "ch" from a raised position (no switch pressed), going DOWN 20
            % counts per 100 ms. From 70f999cd on every window brakes 0.5 %
            % more (876-878); 4fae5dc7 and 19f75294 never ease a run DOWN and
            % do not even touch their timing statics during it.
            for id = tc.NEW
                P = tc.Pof(id);
                [r, fw] = climbRun(P, 1500, {1000, 'ch'}, @(t) floor(20 * max(0, t - 1000) / 100), ...
                    @(t) false, @(t) false);
                tc.verifyEqual(fw.climbRunDir, 1, id);
                if P.textSpeedLimit == "updown"
                    tc.verifyEqual(r.holdI(end), -2.5, id);                     % 5 windows
                    tc.verifyEqual(r.target(end), 2, id);                       % (int)(5 - 2.5)
                    tc.verifyEqual(fw.rateAt, 1500, id);
                else
                    tc.verifyEqual(r.holdI(end), 0, id);
                    tc.verifyEqual(r.target(end), 5, id);
                    tc.verifyEqual([fw.rateAt fw.rateCount fw.rateRun], [0 0 0], id);   % as at power-on
                end
            end
            % the floor: never more than -60 % (876), however long it is too fast
            P = tc.Pof("2282fbf3");
            r = climbRun(P, 14000, {1000, 'ch'}, @(t) floor(20 * max(0, t - 1000) / 100), @(t) false, @(t) false);
            tc.verifyEqual(r.holdI(r.t == 12900), -59.5);
            tc.verifyEqual(r.holdI(r.t == 13000), -60);
            tc.verifyEqual(min(r.holdI), -60);
            tc.verifyEqual(r.holdI(end), -60);
            tc.verifyEqual(r.target(end), -55);                                  % 5 + (-60): braking is not capped
            tc.verifyEqual(r.current(end), -55);
            tc.verifyEqual(r.climbRunDir(end), 1, 'Braking hard is not a stall (919-920).');
        end

        % ----------------------------------------------- the power cap
        function powerCapPerVersion(tc)
            % A climb whose encoder counts nothing (as on the robot, 27 Nov):
            % its push grows 0.75 % per tick (821-825) until a cap stops it.
            % Plateau at t = 2800 ms (before the 1500 ms encoder guard stops it).
            % {id, UP holdI, UP target, DOWN holdI, DOWN target}
            want = {"70f999cd", -60, -60, 60, 60      % no cap: HOLD_MAX_SPEED
                    "0079d570", -35, -35, 30, 30      % holdI within +-fullOut
                    "2282fbf3", -30, -35, 25, 30      % holdI within fullOut - spd (spd = 5)
                    "7057ae73", -30, -35, 25, 30};
            for i = 1:size(want, 1)
                P = tc.Pof(want{i, 1});
                r = climbRun(P, 2800, {1000, 'climb'}, @(t) 0, @(t) false, @(t) true);
                tc.verifyEqual([r.holdI(end) r.target(end) r.current(end)], [want{i, 2:3} want{i, 3}], want{i, 1} + " up");
                r = climbRun(P, 2800, {1000, 'ch'}, @(t) 0, @(t) false, @(t) false);
                tc.verifyEqual([r.holdI(end) r.target(end) r.current(end)], [want{i, 4:5} want{i, 5}], want{i, 1} + " down");
            end
            % cspeed / crspeed set the caps at runtime, clamped to 5..60 (904)
            % {id, command, UP or DOWN run, holdI, target, look at t}
            % ("cspeed 0": the cap is 5 %, the climb pushes 5 % from the start,
            % so 1.5 s of "full power" while stuck stop it at 2520 ms: look before)
            runs = {"0079d570", 'cspeed 20',  'climb', -20, -20, 2800
                    "2282fbf3", 'cspeed 20',  'climb', -15, -20, 2800
                    "2282fbf3", 'cspeed 80',  'climb', -55, -60, 2800
                    "2282fbf3", 'cspeed 0',   'climb',   0,  -5, 2400
                    "0079d570", 'crspeed 20', 'ch',     20,  20, 2800
                    "2282fbf3", 'crspeed 20', 'ch',     15,  20, 2800};
            for i = 1:size(runs, 1)
                P = tc.Pof(runs{i, 1});
                onBottom = strcmp(runs{i, 3}, 'climb');
                r = climbRun(P, runs{i, 6}, {900, runs{i, 2}; 1000, runs{i, 3}}, @(t) 0, @(t) false, @(t) onBottom);
                tc.verifyEqual([r.holdI(end) r.target(end)], [runs{i, 4:5}], ...
                    sprintf('%s, %s, %s', runs{i, 1}, runs{i, 2}, runs{i, 3}));
            end
            [~, fw] = climbRun(tc.Pof("2282fbf3"), 2600, {900, 'cspeed 0'; 1000, 'climb'}, @(t) 0, @(t) false, @(t) true);
            tc.verifyEqual(findLog(fw, '! Climb angle move stopped: not moving even at full power*'), 2520);
        end

        function upCapKeepsTheLiftTheMoveStartedWith(tc)
            % (903) upCap = max(climbSpeed, -min(moveStartOut, 0)). The climb
            % holds at -20 % (holdI -20), "cspeed 10", then "climb". 0079d570
            % caps the run at 10 % at once: the push drops to -10 % and the
            % raised robot would sag. 2282fbf3: the cap is 20 % (the lift it
            % started with) and holdI may go to -(20 - 5) = -15: still -20 %.
            hold20 = {600, @(fw) holdHere(fw, -20)};
            cmds = {900, 'cspeed 10'; 1000, 'climb'};
            r = climbRun(tc.Pof("0079d570"), 1000, cmds, @(t) 0, @(t) false, @(t) t < 500, hold20);
            tc.verifyEqual([r.holdI(end) r.target(end)], [-10 -10]);
            r = climbRun(tc.Pof("2282fbf3"), 1000, cmds, @(t) 0, @(t) false, @(t) t < 500, hold20);
            tc.verifyEqual([r.holdI(end) r.target(end)], [-15 -20]);
            tc.verifyEqual(r.current(end), -20);
        end

        function holdILimitIsNeverBelowZeroFrom7057ae73(tc)
            % "ca -60 60": 40 deg UP at up to 60 % (C_TARGET_OFFSET 20), so
            % spd = 40 > fullOut = 35. 2282fbf3: iCap = 35 - 40 = -5, so
            % holdI is forced UP to +5 (a push against the run). 7057ae73
            % (905): iCap = max(-5, 0) = 0. 0079d570: iCap = 35.
            % First tick only; no switch pressed (BOTTOM would zero holdI > 0).
            P = tc.Pof("2282fbf3");
            fw = AlzonaFirmware(struct('P', P));
            tc.assertEqual(fw.positionSpeed(abs(single(-60) + P.C_TARGET_OFFSET), 60), 40);
            want = {"0079d570", 0; "2282fbf3", 5; "7057ae73", 0};
            for i = 1:size(want, 1)
                r = climbRun(tc.Pof(want{i, 1}), 1000, {1000, 'ca -60 60'}, @(t) 0, @(t) false, @(t) false);
                tc.verifyEqual(r.holdI(end), want{i, 2}, want{i, 1});
                tc.verifyEqual(r.target(end), -35, want{i, 1});                % run direction capped at 35 %
            end
        end

        % ---------------------------------------------- the stall guard
        function stallGuardCountsOnlyThePushInTheRunDirection(tc)
            % A climb run DOWN that brakes at -40 % (against the run), stuck
            % for 2.5 s. 0079d570: |current| = 40 >= fullOut 30 is "full
            % power" -> it stops the move mid-way (909-913 there). 2282fbf3
            % (919-920): its push DOWN is -40 < 30 -> not full power, no stop.
            % 70f999cd: full power is 60 % -> no stop either.
            inject = {2495, @(fw) brakingDownRun(fw)};
            want = {"70f999cd", true; "0079d570", false; "2282fbf3", true; "7057ae73", true};
            for i = 1:size(want, 1)
                [r, fw] = climbRun(tc.Pof(want{i, 1}), 2500, {}, @(t) 0, @(t) false, @(t) false, inject);
                tc.verifyEqual(logical(r.posMode(end)), want{i, 2}, want{i, 1});
                stopped = findLog(fw, '! Climb angle move stopped: not moving even at full power (blocked, or encoder unplugged).');
                tc.verifyEqual(~isempty(stopped), ~want{i, 2}, want{i, 1});
                if ~want{i, 2}, tc.verifyEqual(stopped, 2500); end
            end
        end

        function capHoldHoldsAStalledClimbOffTheBottom(tc)
            % The climb is off the BOTTOM switch and creeps 2 counts, then
            % nothing (blocked): its push grows to the 35 % cap and stays
            % there. 1.5 s later 2282fbf3 stops the move (motor off, the
            % raised robot drops); 7057ae73 HOLDS where it is (922-931 there),
            % and the bow comes down 3 s later as usual.
            % (2 counts after the move started at 1000: not "no count at all")
            count = @(t) -2 * (t >= 1050);
            [r, fw] = climbRun(tc.Pof("2282fbf3"), 3400, {1000, 'climb'}, count, @(t) false, @(t) t < 1000);
            tStop = findLog(fw, '! Climb angle move stopped: not moving even at full power (blocked, or encoder unplugged).');
            tc.assertNumElements(tStop, 1);
            tc.verifyEqual(tStop, 1700 + 1500 + 10, 'AbsTol', 20);               % at the cap from ~1700 ms
            tc.verifyEqual(logAt(fw, tStop), {['! Climb angle move stopped: not moving even at full power ' ...
                '(blocked, or encoder unplugged).'], '! CLIMB: the climb stopped before the TOP switch - down in 3 s'});
            tc.verifyFalse(logical(r.posMode(end)));
            tc.verifyEqual(r.dutyClimb(r.t == tStop), 0);
            [r, fw] = climbRun(tc.Pof("7057ae73"), 3400, {1000, 'climb'}, count, @(t) false, @(t) t < 1000);
            tc.verifyEmpty(findLog(fw, '*angle move stopped*'));
            tHold = findLog(fw, '! CLIMB: not moving at its power cap - holding here');
            tc.assertNumElements(tHold, 1);
            tc.verifyEqual(tHold, tStop);
            tc.verifyEqual(logAt(fw, tHold), {'! CLIMB: not moving at its power cap - holding here', ...
                '! CLIMB: no TOP switch (D15) after the full distance - holding here', ...
                '! CLIMB: the climb stopped before the TOP switch - down in 3 s'});
            k = r.t > tHold;
            tc.verifyTrue(all(r.posMode(k)) && all(r.posReached(k)), 'It holds (endMoveHere).');
            tc.verifyLessThan(max(r.current(k)), -20, 'Still lifting while it holds.');
            tc.verifyEqual(r.manoClimb(end), AlzonaFirmware.MC_TOP_WAIT);
            % still ON the BOTTOM switch: 7057ae73 stops the move as before
            [~, fw] = climbRun(tc.Pof("7057ae73"), 3400, {1000, 'climb'}, count, @(t) false, @(t) true);
            tc.verifyEqual(findLog(fw, '! Climb angle move stopped: not moving even at full power*'), tStop);
            tc.verifyEmpty(findLog(fw, '! CLIMB: not moving at its power cap*'));
        end

        function capHoldProgressRestartsTheStallTimer(tc)
            % The push reaches the 35 % cap while the climb is stuck (to
            % 1800 ms), then it climbs slowly at the cap (6 counts / 100 ms:
            % not slow, and not too fast), then it is blocked at 4000 ms.
            % 2282fbf3: "full power" since ~1700 ms -> stopped as soon as it is
            % stuck (300 ms after the last progress). 7057ae73 (816): each
            % real progress restarts the timer -> held 1.5 s after the last one.
            count = @(t) -2 * (t >= 1050) - floor(0.06 * min(max(t - 1800, 0), 2200));
            P = tc.Pof("2282fbf3");
            % the tick of the last real progress (>= 13 counts, 814-819), worked out by hand
            cp = 0;  tLast = 1000;
            for T = 1010:10:6000
                if cp - count(T) >= P.C_PROGRESS_COUNTS, cp = count(T); tLast = T; end
            end
            tc.assertGreaterThan(tLast, 3700);
            tc.assertLessThanOrEqual(tLast, 4000);
            [~, fw] = climbRun(P, 6000, {1000, 'climb'}, count, @(t) false, @(t) t < 1000);
            tStop = findLog(fw, '! Climb angle move stopped: not moving even at full power*');
            tc.verifyEqual(tStop, tLast + 310, 'Stopped on the first stuck tick (> 300 ms).');
            [~, fw] = climbRun(tc.Pof("7057ae73"), 6000, {1000, 'climb'}, count, @(t) false, @(t) t < 1000);
            tHold = findLog(fw, '! CLIMB: not moving at its power cap - holding here');
            tc.verifyEqual(tHold, tLast + 1510, 'Held on the first tick > 1500 ms after the last progress.');
            tc.verifyEmpty(findLog(fw, '*angle move stopped*'));
        end

        % ------------------------------------------------- 60 s time-outs
        function bowTimeoutsSay60s(tc)
            % From 70f999cd on the bow waits 60 s for each switch, and says so.
            % The climb keeps moving slowly (6 counts / 100 ms) so no guard stops it.
            P = tc.Pof("2282fbf3");
            slowUp = @(t) -floor(0.06 * max(0, t - 1000));
            [r, fw] = climbRun(P, 61100, {1000, 'climb'}, slowUp, @(t) false, @(t) t < 1000);
            tc.verifyEqual(findLog(fw, '! CLIMB: no TOP switch*'), 61000, 'Once, after 60 s.');
            tc.verifyTrue(matchAll(logAt(fw, 61000), {'> Climb -> * deg at up to 35%', 'CLIMB: holding where it is', ...
                '! CLIMB: no TOP switch (D15) in 60 s - going down in 3 s'}));
            tc.verifyEqual(r.manoClimb(r.t == 60999), AlzonaFirmware.MC_UP);
            tc.verifyEqual(r.manoClimb(r.t == 61000), AlzonaFirmware.MC_TOP_WAIT);
            % DOWN: the TOP switch is pressed already, so the bow waits 3 s
            % and goes down at 4000 ms; no BOTTOM switch for 60 s
            slowDown = @(t) floor(0.06 * max(0, t - 4000));
            [r, fw] = climbRun(P, 64100, {1000, 'climb'}, slowDown, @(t) t < 4100, @(t) false);
            tc.verifyEqual(logAt(fw, 4000), {'> Climb -> 100000.0 deg at up to 30%', ...
                'CLIMB: climb going down to the BOTTOM switch (D14)'});            % climbReturnSpeed 30
            tc.verifyTrue(matchAll(logAt(fw, 64000), {'> Climb -> * deg at up to 35%', 'CLIMB: holding where it is', ...
                '! CLIMB: no BOTTOM switch (D14) in 60 s - the climb holds there'}));
            tc.verifyEqual(r.manoClimb(r.t == 64000), AlzonaFirmware.MC_IDLE);
            tc.verifyTrue(logical(r.posMode(end)), 'It holds there.');
        end
    end
end


% =====================================================================
%  THE SCRIPTED CLIMB (no physics) AND SMALL HELPERS
% =====================================================================

function [r, fw] = climbRun(P, tEnd, cmds, count, top, bottom, inject)
% Run the replica alone, one pass per ms from 0 to tEnd.
%   cmds     {t_ms, 'line'; ...} typed into the serial port
%   count    @(t) the climb's raw encoder count (the arm stays at 0)
%   top, bottom   @(t) true when that switch is pressed
%   inject   {t_ms, @(fw) ...}: change the firmware's state after that pass
if nargin < 7, inject = {}; end
fw = AlzonaFirmware(struct('P', P));
n = tEnd + 1;
names = {'t', 'holdI', 'target', 'current', 'climbRunDir', 'manoClimb', 'posMode', ...
         'posReached', 'rateAt', 'dutyClimb'};
for k = 1:numel(names), r.(names{k}) = zeros(n, 1); end
if isempty(cmds), cmdT = zeros(0, 1); else, cmdT = cell2mat(cmds(:, 1)); end
C = AlzonaFirmware.CLIMB;
for i = 1:n
    t = i - 1;
    for j = find(cmdT == t).'
        fw.command(t, cmds{j, 2});
    end
    s = struct('encRight', 0, 'encClimb', count(t), 'topPressed', logical(top(t)), ...
               'bottomPressed', logical(bottom(t)));
    act = fw.loopPass(t, s);
    if ~isempty(inject) && t == inject{1}
        inject{2}(fw);
    end
    m = fw.motor(C);
    r.t(i) = t;
    r.holdI(i) = m.holdI;
    r.target(i) = m.target;
    r.current(i) = m.current;
    r.climbRunDir(i) = fw.climbRunDir;
    r.manoClimb(i) = fw.manoClimb;
    r.posMode(i) = m.posMode;
    r.posReached(i) = m.posReached;
    r.rateAt(i) = fw.rateAt;
    r.dutyClimb(i) = act.dutyClimb;
end
end

function holdHere(fw, out)
% The climb holds where it is, already pushing `out` % (all of it in holdI).
C = AlzonaFirmware.CLIMB;
fw.motor(C).posMode = true;
fw.motor(C).posReached = true;
fw.motor(C).posTarget = fw.motorAngle(C);
fw.motor(C).holdI = single(out);
fw.motor(C).target = out;
fw.outputMotor(C, out);
end

function brakingDownRun(fw)
% A climb run DOWN (aimed far below) that brakes at -40 % and has not made
% progress for 2.5 s: stuck, and "maxSinceMs" is 2.5 s old.
C = AlzonaFirmware.CLIMB;
fw.motor(C).posMode = true;
fw.motor(C).posReached = false;
fw.motor(C).posTarget = single(100000);
fw.motor(C).posStartErr = single(100000);
fw.motor(C).posMaxSpeed = 30;
fw.motor(C).holdI = single(-45);
fw.motor(C).target = -40;
fw.outputMotor(C, -40);
fw.motor(C).lastCount = 0;
fw.motor(C).lastMoveMs = 0;
fw.motor(C).maxSinceMs = 0;
fw.motor(C).moveStartCount = -100;        % far from the count: the encoder guard stays out of it
fw.motor(C).moveStartOut = -40;
fw.motor(C).silentSince = 0;
fw.cProgCount = 0;
fw.cProgMs = 0;
fw.climbRunDir = 1;
end

function L = logAt(fw, t)
% The lines printed in the pass at t_ms, in order.
if isempty(fw.log), L = {}; return; end
L = {fw.log([fw.log.t_ms] == t).text};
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
