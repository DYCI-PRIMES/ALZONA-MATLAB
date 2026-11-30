classdef TelemetryReplayTest < matlab.unittest.TestCase
    %TELEMETRYREPLAYTEST  The replica against the REAL robot: every bow of 27 Nov 2026, replayed line by line.
    %   sim/replay_telemetry.m gives the firmware replica (fw/AlzonaFirmware.m)
    %   of the version the robot ran ONLY what the robot sensed - its encoder
    %   counts and limit switches, line by line from its telemetry - and the
    %   same commands at the same moments (from the robot's answers in
    %   arduino.log). The replica prints its own telemetry lines, which must
    %   be the robot's lines. These tests pin the agreement reached on the
    %   14 bows of 27 Nov 2026 (13:59-14:27, firmware 70f999cd, 0079d570 and
    %   2282fbf3; the climb encoder was dead in all of them):
    %     11 runs   every line identical, all 13 fields (1154 lines)
    %     3 runs    every difference is the TIMING of the robot's 10 ms motor
    %               tick, which 50 ms lines only half show (runs 3, 4, 13):
    %               runs 4 and 13: around 350-400 ms the robot's tick ran
    %                 1 ms LATER than the replica's; with the AVR's millis()
    %                 skips (3 values of every 128) at one phase (1 of 10 and
    %                 2 of 10 possible phases) every line is identical. A
    %                 fitted phase: it shows a 1 ms timing difference is
    %                 enough, it does not prove that the skips were the cause.
    %               run 3: all 100 robot lines identical, but the replica's
    %                 END is 2 ms after the latest the robot's can be: the
    %                 bow's abort ran on a tick 2 ms EARLIER on the robot.
    %                 updateArmMotors reads millis() again (2282fbf3 line
    %                 969) after loop()'s now (3017), so a tick can run at
    %                 now + 1; with that in the pass just before the line gap
    %                 at 1905-1906 ms (tests/helpers/AlzonaFirmwareLateTick)
    %                 every line and the END are identical
    %     the log   the replica prints the robot's arduino.log lines, in order
    %     versions  each run matches the version it ran best; another one
    %               is caught ("NOT timing")
    %   The data are snapshots kept in the twin folder (the live files go on
    %   growing): data/telemetry_2026-11-27_snapshot.csv (13 runs),
    %   tests/data/telemetry_2282fbf3_2026-11-27_142721.csv (the 14th) and
    %   data/arduino_2026-11-27_snapshot.log (arduino.log, 13:52:25-14:27:26).
    %   Run:  results = runtests('TelemetryReplayTest')
    %   (about 30 replays of 1-15 s of robot time, 1 ms passes: about 2
    %   minutes on 28 Nov; 17 minutes on 27 Nov while the PC was busy)
    %   What the replica is GIVEN besides the sensed values: the robot's line
    %   times (the "robot clock" leaves out the ms where the robot provably
    %   had no loop pass). That is timing only, but it makes the ms field
    %   match by construction; the other 12 fields are the real test.

    properties
        root     % ...\digital_twin
        files    % the two telemetry snapshots
        logFile  % the arduino.log snapshot
        runs     % read_telemetry(files)
        S        % replay_telemetry summary, one row per run
        F        % one row per run and field
        R        % the details per run
    end

    properties (Constant)
        % the 14 runs: START (posix s), firmware by upload time, lines
        START = [1795759167.344 1795759173.582 1795759286.266 1795759377.960 1795759470.455 ...
                 1795759484.609 1795759493.148 1795759514.392 1795759545.739 1795759945.360 ...
                 1795759953.574 1795759998.958 1795760007.801 1795760841.486]
        FW = ["70f999cd" "70f999cd" "70f999cd" "70f999cd" "70f999cd" "70f999cd" "70f999cd" ...
              "70f999cd" "70f999cd" "0079d570" "0079d570" "0079d570" "0079d570" "2282fbf3"]
        LINES = [101 101 100 101 101 101 73 114 122 119 119 102 95 101]
        TICK_RUNS = [3 4 13]                % differ by the robot's motor-tick timing only
    end

    methods (TestClassSetup)
        function replayOnce(tc)
            tc.root = fileparts(fileparts(which(class(tc))));
            tc.applyFixture(matlab.unittest.fixtures.PathFixture(fullfile(tc.root, 'fw')));
            tc.applyFixture(matlab.unittest.fixtures.PathFixture(fullfile(tc.root, 'sim')));
            tc.applyFixture(matlab.unittest.fixtures.PathFixture(fullfile(tc.root, 'tests', 'helpers')));
            tc.files = {fullfile(tc.root, 'data', 'telemetry_2026-11-27_snapshot.csv'), ...
                        fullfile(tc.root, 'tests', 'data', 'telemetry_2282fbf3_2026-11-27_142721.csv')};
            tc.logFile = fullfile(tc.root, 'data', 'arduino_2026-11-27_snapshot.log');
            tc.runs = read_telemetry(tc.files);
            [tc.S, tc.F, tc.R] = replay_telemetry(struct('runs', tc.runs, 'logFile', tc.logFile, ...
                'idealClock', false, 'explain', false, 'versionCheck', false, 'write', false, ...
                'figures', false, 'quiet', true));
        end
    end

    % =================================================================
    methods (Test)

        function readsEveryRunOfTheSnapshots(tc)
            r = tc.runs;
            tc.assertNumElements(r, 14);
            tc.verifyEqual([r.startPc], tc.START, 'AbsTol', 0.0005);
            tc.verifyEqual([r.firmware], tc.FW, 'Firmware by upload time (fw_versions runningAt).');
            tc.verifyEqual(arrayfun(@(x) height(x.T), r), tc.LINES);
            tc.verifyTrue(all([r.complete]));
            tc.verifyEqual([r.skipped], zeros(1, 14), 'The robot never skipped a line.');
            tc.verifyEqual(unique([r.layout]), 1);
            tc.verifyEqual(unique([r.kind]), "bow");
            tc.verifyEqual(string(r(1).start, 'yyyy-MM-dd HH:mm:ss.SSS'), "2026-11-27 13:59:27.344");
            % a run in two files is read once
            tc.verifyNumElements(read_telemetry([tc.files, tc.files(1)]), 14);
            % the conversions use the gear of THAT version: 3:1+4:1+5:1 since 4fae5dc7
            for x = r
                P = fw_params(x.firmware);
                tc.verifyEqual(x.countsPerDeg.climb, double(P.C_COUNTS_PER_DEG));
                tc.verifyEqual(x.countsPerDeg.arm, double(P.R_COUNTS_PER_DEG));
                tc.verifyEqual(x.T.climb_deg, x.T.climbCnt / x.countsPerDeg.climb);
                tc.verifyEqual(x.T.climbHoldI_pct, x.T.climbHoldI10 / 10);
                tc.verifyEqual(x.T.bottom, bitand(x.T.sw, 2) > 0);
            end
            tc.verifyEqual(r(1).countsPerDeg.climb, 28 * 54.83 / 360, 'RelTol', 1e-3);
            tc.verifyEqual(unique(r(11).T.mcName).', ["down" "top wait" "up"]);
            tc.verifyEqual(max(abs(vertcat(r.T).climbCnt)), 0, 'The climb encoder was dead on 27 Nov.');
        end

        function commandsComeFromTheRobotsAnswers(tc)
            c = {tc.R.commands};
            for k = 1:14
                tc.verifyEqual(c{k}.text(1), "climb", sprintf('run %d starts with "climb"', k));
                tc.verifyEqual(c{k}.rel_ms(1), 0);
            end
            % "Already doing that" = "climb" again during the bow (13:59:29, 14:04:49)
            tc.verifyEqual(c{1}.text.', ["climb" "climb"]);
            tc.verifyEqual(c{1}.how(2), "log second");
            tc.verifyEqual(c{6}.text.', ["climb" "climb"]);
            % "CLIMB: already stopped" = cs; a run DOWN not the bow's own = ch: in the END pass
            tc.verifyEqual(c{7}.text.', ["climb" "cs"]);
            tc.verifyEqual(c{12}.text.', ["climb" "ch"]);
            tc.verifyEqual(c{13}.text.', ["climb" "ch"]);
            for k = [7 12 13]
                tc.verifyEqual(c{k}.how(2), "END");
                tc.verifyGreaterThan(c{k}.rel_ms(2), tc.runs(k).T.ms(end));
                tc.verifyLessThanOrEqual(c{k}.rel_ms(2), tc.runs(k).T.ms(end) + 50);
            end
            for k = setdiff(1:14, [1 6 7 12 13])
                tc.verifyEqual(height(c{k}), 1, sprintf('run %d: only "climb"', k));
            end
            tc.verifyTrue(startsWith(tc.R(11).how.what, "came down"), 'run 11 came down after its last line');
            tc.verifyEqual(tc.R(11).how.bottomAt, tc.runs(11).T.ms(end) + 19);
        end

        function elevenRunsAreIdenticalLineForLine(tc)
            for k = setdiff(1:14, tc.TICK_RUNS)
                c = tc.R(k).cmp;
                what = sprintf('run %d (%s, %s)', k, string(tc.runs(k).start, 'HH:mm:ss'), tc.FW(k));
                tc.verifyEqual([c.nTwin c.nRobot], [tc.LINES(k) tc.LINES(k)], what);
                tc.verifyEqual(c.identical, tc.LINES(k), what);
                tc.verifyEqual(c.fields.exactPct, 100 * ones(13, 1), what);
                tc.verifyTrue(c.endOk, [what ': END between the last line and the next']);
                tc.verifyEqual(tc.R(k).rep.lines.text(end), "T,END,0", what);
                tc.verifyEmpty(tc.R(k).rep.notes, what);
            end
            tc.verifyEqual(sum(arrayfun(@(x) x.cmp.identical, tc.R(setdiff(1:14, tc.TICK_RUNS)))), 1154);
        end

        function theOtherThreeDifferOnlyByOneMotorTick(tc)
            want = [100 85 86];                % identical lines reached (of 101, 101, 95)
            for j = 1:3
                k = tc.TICK_RUNS(j);
                c = tc.R(k).cmp;
                what = sprintf('run %d (%s)', k, string(tc.runs(k).start, 'HH:mm:ss'));
                tc.verifyGreaterThanOrEqual(c.identical, want(j), what);
                tc.verifyEqual(unique(c.whys).', "tick timing", [what ': every difference is the tick timing']);
                f = c.fields;
                sh = f.shift_ms(~isnan(f.shift_ms));
                tc.verifyTrue(all(abs(sh) <= 10), [what ': the twin had each robot value at most 10 ms away']);
                tc.verifyLessThanOrEqual(f.maxAbsDiff(f.field == "climbHoldI10"), 8, [what ': one tick of holdI (0.75 %)']);
                tc.verifyLessThanOrEqual(f.maxAbsDiff(f.field == "climbOut"), 1, what);
                if k == 3, mcPct = 100 * 100 / 101; else, mcPct = 100; end   % run 3: one extra line at the END
                tc.verifyEqual(f.exactPct(f.field == "mc"), mcPct, 'AbsTol', 1e-9, [what ': the bow state never differs']);
            end
            % run 3: the twin's END came 2 ms after the latest the robot's could be
            c = tc.R(3).cmp;
            tc.verifyEqual([c.nRobot c.nTwin], [100 101]);
            tc.verifyEqual(c.endRel, tc.R(3).how.endWindow(2) + 2);
            % runs 4 and 13: at 350 ms the robot had one tick of holdI less (-30 vs -37)
            for k = [4 13]
                first = tc.R(k).cmp.first;
                tc.verifyEqual([first.ms first.robot first.twin first.shift], [350 -30 -37 -1]);
                tc.verifyEqual(first.field, "climbHoldI10");
            end
        end

        function run3DiffersOnlyByTheTickPhaseAtItsEnd(tc)
            % Run 3: the robot's 100 lines are all identical, but the replica's
            % END (5017 ms) is 2 ms after the latest the robot's can be (5015):
            % its "no encoder count" abort ran on a 10 ms tick 2 ms later than
            % the robot's. The lines cannot show the tick phase there (climbOut
            % and holdI are at their limits, -60 % and -60 %). On the robot,
            % updateArmMotors reads millis() again (969) after loop()'s now
            % (3017): the tick runs at now + 1 when a pass straddles a
            % millisecond. With that in the pass at 1904 ms (just before the
            % 2-ms gap: the line due at 1905 came at 1907) every line AND the
            % END are the robot's. (Any of the 6 line gaps before the abort
            % does it; the 7 gaps after it do not.)
            [S3, ~, R3] = replay_telemetry(struct('runs', tc.runs, 'which', 3, 'logFile', tc.logFile, ...
                'fwClass', "AlzonaFirmwareLateTick", 'fwSetup', @(fw, t0) fw.setLate(t0 + 1904), ...
                'idealClock', false, 'explain', false, 'versionCheck', false, 'write', false, ...
                'figures', false, 'quiet', true));
            tc.verifyEqual(S3.identical_pct, 100);
            tc.verifyEqual([R3.cmp.nRobot R3.cmp.nTwin], [100 100]);
            tc.verifyTrue(R3.cmp.endOk, 'END between the last line and the next');
            tc.verifyEqual(R3.rep.endRel, 5015);
            tc.verifyTrue(R3.log.same);
            % the abort (and so the END) came 2 ms earlier, nothing else changed
            abortAt = @(r) r.rep.log.rel(startsWith(r.rep.log.text, "! Climb angle move stopped: no encoder count"));
            tc.verifyEqual([abortAt(R3) abortAt(tc.R(3))], [2015 2017]);
        end

        function millisSkipsMakeRuns4And13Identical(tc)
            % replay_telemetry's search (opts.explain) found these phases of
            % the AVR's millis() skips; with them every line is identical
            [S4, ~, R4] = replay_telemetry(struct('runs', tc.runs, 'which', [4 13], 'millisPhase', [31 106], ...
                'logFile', tc.logFile, 'idealClock', false, 'explain', false, 'versionCheck', false, ...
                'write', false, 'figures', false, 'quiet', true));
            tc.verifyEqual(S4.identical_pct, [100; 100]);
            tc.verifyEqual(S4.millis_phase, [31; 106]);
            for j = 1:2
                tc.verifyTrue(ismember(R4(j).phase.phi, R4(j).phase.feasible), 'no robot line on a skipped value');
                ms = R4(j).run.T.ms;
                skipped = ismember(mod((0:ms(end) + 100) + R4(j).phase.phi, 128), [42 85 127]);
                tc.verifyEqual(R4(j).rep.passesLeftOut, sum(gapMask(ms) | skipped), ...
                    'left out: the ms the robot provably had no pass, and the values millis() skips');
            end
            % the skipped values of the AVR core's millis(): 42, 85, 127 of every 128
            n = 0:1000;
            seen = unique(n + floor(3 * n / 125));
            tc.verifyEqual(setdiff(0:127, seen(seen < 128)), [42 85 127]);
        end

        function theReplicaPrintsWhatTheRobotLogged(tc)
            for k = 1:14
                lc = tc.R(k).log;
                what = sprintf('run %d', k);
                tc.verifyTrue(lc.same, what);
                tc.verifyLessThanOrEqual(lc.maxSecondDiff, 1, what);
                tc.verifyGreaterThanOrEqual(numel(lc.twin), 4, what);
                tc.verifyEqual(lc.twin(1), "CLIMB: up to the TOP switch, 3 s, down to the BOTTOM switch", what);
            end
            tc.verifyEqual(tc.R(14).log.twin, ["CLIMB: up to the TOP switch, 3 s, down to the BOTTOM switch"
                "> Climb -> -100000.0 deg at up to 35%"
                "! Climb angle move stopped: no encoder count at all - encoder cable loose, or the arm cannot move."
                "! CLIMB: the climb stopped before the TOP switch - down in 3 s"
                "! BOTTOM limit switch (D14) is pressed - cannot go down further"]);
            tc.verifyEqual(tc.R(12).log.twin(end - 2:end), ["> Climb -> 0.0 deg at up to 35%"
                "CLIMB: holding where it is"; "> Climb -> 100000.0 deg at up to 30%"], 'ch typed during the way down');
        end

        function theRobotsScheduleIsNeeded(tc)
            % With a pass every ms (the replica's own 50 ms schedule) the lines
            % come at other ms than the robot's, and around the events the
            % values differ too: the robot's clock must be followed.
            [S1, ~, R1] = replay_telemetry(struct('runs', tc.runs, 'which', 9, 'logFile', tc.logFile, ...
                'explain', false, 'versionCheck', false, 'write', false, 'figures', false, 'quiet', true));
            tc.verifyEqual(S1.identical_pct, 100);
            tc.verifyLessThan(S1.ideal_clock_identical_pct, 10);
            tc.verifyLessThan(S1.ideal_clock_identical_but_ms_pct, 90);
            tc.verifyEqual(R1.rep.passesLeftOut, sum(max(diff(tc.runs(9).T.ms) - 50, 0)), ...
                'The robot clock leaves out exactly the ms where the robot provably had no pass.');
        end

        function eachRunMatchesTheFirmwareItRan(tc)
            % (results/telemetry_replay_versions.csv has every run against every
            % version; here the two runs of the power-cap versions, which differ)
            [S2, ~, R2] = replay_telemetry(struct('runs', tc.runs, 'which', [11 14], 'logFile', tc.logFile, ...
                'idealClock', false, 'explain', false, 'versionCheck', true, ...
                'versions', ["0079d570" "2282fbf3" "7057ae73"], 'write', false, 'figures', false, 'quiet', true));
            for j = 1:2
                v = R2(j).versions;
                own = v.identicalPct(v.version == R2(j).firmware);
                tc.verifyEqual(own, 100);
                tc.verifyLessThan(v.identicalPct(v.identicalPct < 100), 30);
            end
            tc.verifyEqual(S2.best_versions, ["0079d570"; "2282fbf3 7057ae73"], ...
                ['7057ae73 = 2282fbf3 on this run: its new stall branch needs a climb that ' ...
                 'stalls at its cap for 1.5 s, and the dead encoder stops it at 2 s first']);
            % a run replayed with the wrong firmware: the differences are NOT timing
            wrong = tc.runs(11);
            wrong.firmware = "2282fbf3";                     % it ran 0079d570
            [~, ~, R3] = replay_telemetry(struct('runs', wrong, 'logFile', tc.logFile, 'idealClock', false, ...
                'explain', false, 'versionCheck', false, 'write', false, 'figures', false, 'quiet', true));
            tc.verifyLessThan(R3.cmp.identicalPct, 30);
            tc.verifyTrue(any(R3.cmp.whys == "NOT timing"));
            tc.verifyEqual(R3.cmp.first.field, "climbHoldI10");
            tc.verifyEqual(R3.cmp.first.twin, -300, '2282fbf3 stops holdI at -(35 - 5) %');
            tc.verifyLessThan(R3.cmp.first.robot, -300, '0079d570 lets it go on to -35 %');
            tc.verifyEqual(min(tc.runs(11).T.climbHoldI10), -350);
            tc.verifyEqual(min(R3.rep.X(:, 8)), -300, '2282fbf3 would stop it at -30 %');
        end

        function aManoWithTheArmReplaysExactly(tc)
            % No mano has telemetry yet (27 Nov): the replica itself makes one,
            % with an arm whose encoder count changes only at its telemetry
            % lines (so 50 ms lines carry ALL of its sensor history), filed
            % like robot_link.py does. Read and replayed, every line must
            % come back identical: the arm fields, the phases, the servos.
            P = fw_params("2282fbf3");
            [txt, tLine, dAt] = syntheticMano(P);
            tmp = tc.applyFixture(matlab.unittest.fixtures.TemporaryFolderFixture);
            file = fullfile(tmp.Folder, 'telemetry.csv');
            base = posixtime(datetime(2026, 11, 27, 14, 30, 0, 'TimeZone', '+08:00'));
            pc = base + (tLine - tLine(1)) / 1000;
            writelines(["pc_time,fields"; compose('%.3f,', pc) + extractAfter(txt, 2)], file);
            run = read_telemetry(file);
            tc.assertNumElements(run, 1);
            tc.verifyEqual(run.kind, "mano");
            tc.verifyEqual(run.firmware, "2282fbf3");
            tc.verifyEqual(run.T.arm_deg, run.T.armCnt / double(P.R_COUNTS_PER_DEG));
            tc.verifyGreaterThan(max(run.T.arm_deg), 100);
            tc.verifyLessThanOrEqual(abs(max(run.T.armGoal_deg) - double(P.rightSide.upDeg)), 1, ...
                'the target at the top: 120 deg (+ under one encoder count, 0.68 deg)');
            cmds = table([0; dAt], ["mano"; "d"], ["START"; "END"], ["", ""].', ...
                'VariableNames', {'rel_ms', 'text', 'how', 'logLine'});
            [S3, ~, R3] = replay_telemetry(struct('runs', run, 'logFile', "", 'commands', {{cmds}}, ...
                'idealClock', false, 'explain', false, 'versionCheck', false, 'write', false, ...
                'figures', true, 'resultsDir', tmp.Folder, 'quiet', true));
            tc.verifyEqual(S3.identical_pct, 100);
            tc.verifyEqual(R3.cmp.nTwin, height(run.T));
            tc.verifyEqual(R3.rep.lines.text(R3.rep.lines.kind == "DATA"), "T," + run.lines.text(run.lines.kind == "DATA"));
            tc.verifyTrue(all(ismember([2 3 4 10], run.T.phase)), 'arm up, top pause, elbow down, arm down');
            tc.verifyEqual(R3.rep.endRel, dAt, '"d" ends the mano: END in its pass');
            tc.verifyTrue(any(R3.rep.log.text == "STOP - arms going back to the start"));
            tc.verifyTrue(isfile(fullfile(tmp.Folder, 'telemetry_replay_mano.png')));
        end
    end
end


% =====================================================================
function [txt, tLine, dAt] = syntheticMano(P)
% A mano made by the replica, with the pass schedule replay_telemetry uses
% (START at 1024 ms, the 10 ms tick in the START pass). The arm's encoder
% count changes only in the passes that print a telemetry line: there it
% jumps to where the firmware aimed the arm one pass before. The climb
% rests on the BOTTOM switch with a dead encoder (as on 27 Nov). 2 s into
% the way down, "d" (STOP) is typed: it ends the mano (and keeps the test short).
% dAt = when, in ms since START.
fw = AlzonaFirmware(struct('P', P));
t0 = 1024;
cpd = double(P.R_COUNTS_PER_DEG);
sgn = 1 - 2 * double(P.motor.right.encInvert);
s = struct('encRight', 0, 'encClimb', 0, 'topPressed', false, 'bottomPressed', true);
for t = [0, t0 - 10 * (floor((t0 - 10) / 10):-1:1)]
    fw.loopPass(t, s);
end
cnt = 0;
dAt = NaN;
for t = t0:t0 + 90000
    if t == t0, fw.command(t, 'mano'); end
    if isnan(dAt) && fw.rightSide.phase == AlzonaFirmware.S_ARM_DOWN, dAt = t - t0 + 2000; end
    if t - t0 == dAt, fw.command(t, 'd'); end
    due = t == t0 || (fw.telOn && mod(t - fw.telAt, 2^32) >= 50);
    if due && fw.motor(2).posMode
        cnt = round(double(fw.motor(2).posTarget) * cpd);
    end
    s.encRight = sgn * cnt;
    fw.loopPass(t, s);
    if t > t0 && ~fw.telOn, break; end
end
txt = string({fw.telemetry.text}).';
tLine = [fw.telemetry.t_ms].';
end

function g = gapMask(ms)
% true for each ms (0..last + 100) where the robot provably had no loop pass
rel = 0:ms(end) + 100;
g = false(size(rel));
for k = 2:numel(ms)
    if ms(k) > ms(k - 1) + 50, g(rel >= ms(k - 1) + 50 & rel < ms(k)) = true; end
end
end
