classdef TelemetryTest < matlab.unittest.TestCase
    %TELEMETRYTEST  The firmware's telemetry for the twin, in the replica, and the replica against the robot.
    %   From 19f75294 on the firmware prints, while a mano or a bow runs
    %   (telemetryService, 2282fbf3 lines 2943-2997):
    %       T,START,1                       when it begins (1 = field layout 1)
    %       T,ms,armCnt,armOut,armGoal10,armHoldI10,climbCnt,climbOut,
    %         climbHoldI10,sw,phase,mc,elbow,wrist      every 50 ms (the first at once)
    %       T,END,skipped                   when it is over
    %   robot_link.py files those lines in alzona-final/static/telemetry.csv
    %   as "pc_time,<the line without T,>". The replica keeps them in
    %   fw.telemetry (fw.telemetryTable()), not in fw.log.
    %
    %   THE TRANSMIT BUFFER: a line is printed only if Serial.availableForWrite()
    %   has room for it + CR LF. The replica models the Mega's 64-byte buffer
    %   as always EMPTY (63 bytes free): it never skips a line shorter than
    %   62 characters. (On the robot all 15 runs of 27 Nov ended "T,END,0".)
    %   tests/helpers/AlzonaFirmwareTxRoom.m lets a test give less room.
    %
    %   THE REPLAYS feed the replica the robot's own sensor readings of
    %   27 Nov (its climb encoder was dead: climbCnt 0; the switches from
    %   the sw field) and the same "climb" command, then compare every
    %   field the replica would print with what the robot printed.
    %   Run:  results = runtests('TelemetryTest')

    properties
        P       % constants of the default firmware (2282fbf3)
        root    % ...\digital_twin
    end

    methods (TestClassSetup)
        function setupOnce(tc)
            tc.root = fileparts(fileparts(which(class(tc))));
            tc.applyFixture(matlab.unittest.fixtures.PathFixture(fullfile(tc.root, 'fw')));
            tc.applyFixture(matlab.unittest.fixtures.PathFixture(fullfile(tc.root, 'tests', 'helpers')));
            tc.P = fw_params();
        end
    end

    % =================================================================
    methods (Test)

        function formatIsTheInos(tc)
            ino = fileread(tc.P.file);
            % the snprintf format (2988) and the field list of layout 1 (2946)
            tc.verifySubstring(ino, 'snprintf(buf, sizeof(buf), "T,%lu,%ld,%d,%ld,%d,%ld,%d,%d,%d,%d,%d,%d,%d",');
            tc.verifySubstring(ino, ['//   T,' strjoin(AlzonaFirmware.telemetryFields(), ',') newline]);
            tc.verifySubstring(ino, '"T,START,1"');
            tc.verifySubstring(ino, '"T,END,%u"');
            tc.verifySubstring(ino, 'telemetryService(now);    // twin telemetry');   % last in loop() (3029)
            tc.verifyEqual([tc.P.TEL_MS tc.P.TEL_BUF_SIZE tc.P.TEL_LAYOUT], [50 64 1]);
            % the robot's file has the same fields
            L = readlines(fullfile(tc.root, 'data', 'telemetry_2026-11-27_snapshot.csv'), 'EmptyLineRule', 'skip');
            tc.verifyEqual(strip(L(1)), "pc_time,fields");
            T = AlzonaFirmware.parseTelemetry(extractAfter(strip(L(2:end)), ","));
            tc.verifyEqual(unique(T.kind).', ["DATA" "END" "START"]);
            tc.verifyFalse(any(any(isnan(T{T.kind == "DATA", AlzonaFirmware.telemetryFields()}))));
            tc.verifyEqual(unique(T.layout(T.kind == "START")), 1);
            tc.verifyEqual(unique(T.skipped(T.kind == "END")), 0, 'The robot never skipped a line on 27 Nov.');
        end

        function onlyVersionsWithTelemetryPrintIt(tc)
            for id = ["dc737298" "4fae5dc7" "19f75294" "70f999cd" "2282fbf3"]
                fw = bowRun(fw_params(id), 1500);
                if any(id == ["dc737298" "4fae5dc7"])
                    tc.verifyEmpty(fw.telemetry, id);
                else
                    tc.verifyNotEmpty(fw.telemetry, id);
                    tc.verifyEqual(fw.telemetry(1).text, 'T,START,1', id);
                end
            end
        end

        function bowLinesEvery50msFromStartToEnd(tc)
            % A bow with a dead climb encoder, on the BOTTOM switch (as on the
            % robot at 14:27:21): up (stopped after ~2 s), 3 s, down refused.
            % Then a second bow.
            [fw, rec] = bowRun(tc.P, 14000, {1000, 'climb'; 8000, 'climb'});
            T = fw.telemetryTable();
            iEnd = find(T.kind == "END");
            tc.assertNumElements(iEnd, 2);
            first = T(1:iEnd(1), :);
            tc.verifyEqual(first.kind(1), "START");
            tc.verifyEqual(first.text(1), "T,START,1");
            tc.verifyEqual(first.t(1), 1000, 'START in the pass of the "climb" command.');
            D = first(first.kind == "DATA", :);
            tc.verifyEqual(D.t(1), 1000, 'The first line at once (2984).');
            tc.verifyEqual(unique(diff(D.t)), 50);
            tc.verifyEqual(D.ms, D.t - 1000);
            tIdle = rec.t(find(rec.mc == AlzonaFirmware.MC_IDLE & rec.t > 1000, 1));
            tc.verifyEqual(first.t(end), tIdle, 'END in the pass the bow is over.');
            tc.verifyEqual(first.text(end), "T,END,0");
            tc.verifyLessThan(tIdle - D.t(end), 50);
            % every line is that pass's state, printed after everything else (3029)
            for j = 1:height(D)
                i = find(rec.t == D.t(j));
                tc.verifyEqual(D{j, AlzonaFirmware.telemetryFields()}, rec.fields(i, :), sprintf('row at %d ms', D.t(j)));
                tc.verifyEqual(D.text(j), "T," + strjoin(string(rec.fields(i, :)), ","));
            end
            tc.verifyEqual(D.climbOut(1), -3);                    % the first tick ran in the command's pass
            tc.verifyEqual(min(D.climbHoldI10), -300);            % holdI -30 % (capUp)
            % the second bow starts again from START, ms from 0
            second = T(iEnd(1) + 1:end, :);
            tc.verifyEqual(second.text(1), "T,START,1");
            tc.verifyEqual(second.t(1), 8000);
            tc.verifyEqual(second.ms(2), 0);
            % no T line in the serial log (robot_link files them apart)
            tc.verifyFalse(any(startsWith(string({fw.log.text}), "T,")));
            tc.verifyEqual(fw.telSkipped, 0);
        end

        function manoLinesCarryTheArm(tc)
            % A mano with a perfect arm (it is where the firmware wanted it one
            % pass before) and the dead climb: the T lines follow the arm's
            % ramp, the elbow and the wrist, and end when the arm is back.
            [fw, rec] = manoRun(tc.P, 40000);
            T = fw.telemetryTable();
            tBack = findLog(fw, 'Right arm back at the start');
            tc.assertNumElements(tBack, 1);
            tc.verifyEqual(T.t(end), tBack);
            tc.verifyEqual(T.kind(end), "END");
            D = T(T.kind == "DATA", :);
            for j = 1:height(D)
                i = find(rec.t == D.t(j));
                tc.verifyEqual(D{j, AlzonaFirmware.telemetryFields()}, rec.fields(i, :), sprintf('row at %d ms', D.t(j)));
            end
            top = D.phase == AlzonaFirmware.S_TOP_PAUSE;
            tc.verifyEqual(unique(D.armGoal10(top)), 1200, 'posTarget 120.0 deg x 10 during the top pause');
            tc.verifyEqual(D.armGoal10(1), 0, 'At the start the target is where the arm is (0 deg).');
            tc.verifyGreaterThan(max(D.armCnt), 170);
            tc.verifyEqual([min(D.elbow) max(D.elbow)], [40 120]);
            tc.verifyEqual([min(D.wrist) max(D.wrist)], [90 150]);
            S = [AlzonaFirmware.S_ARM_UP AlzonaFirmware.S_TOP_PAUSE AlzonaFirmware.S_ELBOW_DOWN AlzonaFirmware.S_ARM_DOWN];
            tc.verifyTrue(all(ismember(S, D.phase)));
            tc.verifyEqual(unique(D.mc).', [0 1 2]);                % the climb: up, top wait, then idle
            tc.verifyEqual(sum(T.kind == "START"), 1, 'One run: the climb ending early does not end it.');
        end

        function noRoomRetriesStartAndEndAndSkipsData(tc)
            % (a) 20 bytes free: "T,START,1" (9 + CR LF) fits, no data line
            %     does: each is skipped and counted, and the END says how many.
            fw = AlzonaFirmwareTxRoom(struct('P', tc.P));
            fw.roomFcn = @(t) 20;
            [fw, rec] = bowRun(fw, 7000);
            T = fw.telemetryTable();
            tIdle = rec.t(find(rec.mc == AlzonaFirmware.MC_IDLE & rec.t > 1000, 1));
            tc.verifyEqual(T.kind.', ["START" "END"]);
            tc.verifyEqual(T.skipped(end), numel(1000:50:tIdle - 1));
            % (b) no room at all until 1003: START is tried again every pass
            %     (2980) and comes at 1003, with the first line at once
            fw = AlzonaFirmwareTxRoom(struct('P', tc.P));
            fw.roomFcn = @(t) 63 * (t >= 1003);
            fw = bowRun(fw, 7000);
            T = fw.telemetryTable();
            tc.verifyEqual(T.t(1:2).', [1003 1003]);
            tc.verifyEqual(T.ms(2), 0);
            tc.verifyEqual(T.skipped(end), 0);
            % (c) no room when the bow is over: END is tried again (2974)
            fw = AlzonaFirmwareTxRoom(struct('P', tc.P));
            [~, rec0] = bowRun(tc.P, 7000);
            tIdle = rec0.t(find(rec0.mc == AlzonaFirmware.MC_IDLE & rec0.t > 1000, 1));
            fw.roomFcn = @(t) 63 * (t < tIdle | t >= tIdle + 3);
            fw = bowRun(fw, 7000);
            T = fw.telemetryTable();
            tc.verifyEqual(T.t(end), tIdle + 3);
            tc.verifyEqual(sum(T.kind == "START"), 1);
            % (d) the replica itself: 63 bytes, so at most 61 characters
            fw = AlzonaFirmware(struct('P', tc.P));
            tc.verifyEqual(fw.availableForWrite(), 63);
            tc.verifyFalse(fw.telPrint(repmat('x', 1, 62), 62));
            tc.verifyTrue(fw.telPrint(repmat('x', 1, 61), 61));
            tc.verifyNumElements(fw.telemetry, 1);
        end

        function replicaReplaysTheRobotsTelemetry(tc)
            % Four bows of 27 Nov, each on the firmware the robot ran then
            % (fw_versions 'runningAt'). The robot's climb encoder was dead;
            % the BOTTOM switch let go in two of them, and two came back down.
            snap = fullfile(tc.root, 'data', 'telemetry_2026-11-27_snapshot.csv');
            fix2282 = fullfile(tc.root, 'tests', 'data', 'telemetry_2282fbf3_2026-11-27_142721.csv');
            runs = {snap,    1795759167.344, "70f999cd"   % 13:59:27 never left the BOTTOM: up 60 %
                    snap,    1795759545.739, "70f999cd"   % 14:05:45 lifted at ~27 %, came down
                    snap,    1795759953.574, "0079d570"   % 14:12:33 cap 35 % up, 30 % down
                    fix2282, 1795760841.486, "2282fbf3"}; % 14:27:21 holdI -30, push -35
            for k = 1:size(runs, 1)
                R = readRun(runs{k, 1}, runs{k, 2});
                when = datetime(runs{k, 2}, 'ConvertFrom', 'posixtime', 'TimeZone', '+08:00');
                when.TimeZone = '';
                id = fw_versions('runningAt', when);
                tc.assertEqual(id, runs{k, 3}, string(when));
                D = R(R.kind == "DATA", :);
                [fw, X] = replayBow(fw_params(id), D);
                what = sprintf('%s run at %s', id, string(when, 'HH:mm:ss'));
                % (1) the first lines (exact 50 ms on the robot) are the same text
                n = find(D.ms ~= (0:height(D) - 1).' * 50, 1) - 1;
                if isempty(n), n = height(D); end
                tc.assertGreaterThanOrEqual(n, 7, what);
                Tw = fw.telemetryTable();
                Dw = Tw(Tw.kind == "DATA", :);
                tc.verifyEqual(extractAfter(Dw.text(1:n), 2), D.text(1:n), what);
                % (2) every field of every line: the replica printed / held
                % that value within +-25 ms (the robot's 10 ms ticks drift a
                % little against its 50 ms lines over 5-6 s)
                names = AlzonaFirmware.telemetryFields();
                for j = 1:height(D)
                    i = 1000 + D.ms(j) + 1;                      % the pass at the same ms
                    w = max(1, i - 25):min(size(X, 1), i + 25);
                    for f = 2:numel(names)
                        tc.verifyTrue(any(X(w, f) == D{j, names{f}}), sprintf('%s: %s = %d at %d ms (replica %s)', ...
                            what, names{f}, D{j, names{f}}, D.ms(j), mat2str(unique(X(w, f)).')));
                    end
                end
                % (3) the run ends when the robot's did, nothing skipped
                tEnd = Tw.t(Tw.kind == "END") - 1000;
                tc.verifyGreaterThan(tEnd, D.ms(end) - 30, what);
                tc.verifyLessThan(tEnd, D.ms(end) + 80, what);
                tc.verifyEqual(Tw.text(end), "T,END,0", what);
                tc.verifyEqual(R.skipped(end), 0, what);
                tc.verifyEmpty(fw.notes, what);
            end
        end
    end
end


% =====================================================================
%  RUNS
% =====================================================================

function [fw, rec] = bowRun(fwOrP, tEnd, cmds)
% "climb" at 1000 ms (or cmds); the climb rests on the BOTTOM switch and
% its encoder counts nothing. rec.fields(i, :) = the 13 fields as the
% firmware would print them after pass i.
if nargin < 3, cmds = {1000, 'climb'}; end
if isa(fwOrP, 'AlzonaFirmware'), fw = fwOrP; else, fw = AlzonaFirmware(struct('P', fwOrP)); end
s = struct('encRight', 0, 'encClimb', 0, 'topPressed', false, 'bottomPressed', true);
cmdT = cell2mat(cmds(:, 1));
n = tEnd + 1;
rec.t = (0:tEnd).';
rec.mc = zeros(n, 1);
rec.fields = zeros(n, 13);
for i = 1:n
    t = i - 1;
    for j = find(cmdT == t).'
        fw.command(t, cmds{j, 2});
    end
    fw.loopPass(t, s);
    rec.mc(i) = fw.manoClimb;
    rec.fields(i, :) = fieldsNow(fw);
end
end

function [fw, rec] = manoRun(P, tEnd)
% "mano" at 1000 ms: a perfect right arm (it is where the firmware's target
% was one pass before), the climb dead on the BOTTOM switch.
fw = AlzonaFirmware(struct('P', P));
cpd = double(P.R_COUNTS_PER_DEG);
armCount = 0;
n = tEnd + 1;
rec.t = (0:tEnd).';
rec.fields = zeros(n, 13);
for i = 1:n
    t = i - 1;
    if t == 1000, fw.command(t, 'mano'); end
    s = struct('encRight', armCount, 'encClimb', 0, 'topPressed', false, 'bottomPressed', true);
    fw.loopPass(t, s);
    rec.fields(i, :) = fieldsNow(fw);
    if fw.motor(2).posMode
        armCount = round(double(fw.motor(2).posTarget) * cpd) - fw.encOffset(2);
    end
end
end

function [fw, X] = replayBow(P, D)
% The robot's sensor readings of one bow (D: its DATA lines) fed to the
% replica: "climb" at 1000 ms = the robot's START. Between two lines the
% readings of the last line hold. A bow that was going DOWN at its last line
% reached the BOTTOM switch just after it (the robot's END came then).
% X(i, :) = the 13 fields as the replica would print them after pass i.
fw = AlzonaFirmware(struct('P', P));
t0 = 1000;
tEnd = t0 + D.ms(end) + 150;
X = zeros(tEnd + 1, 13);
for t = 0:tEnd
    if t == t0, fw.command(t, 'climb'); end
    m = t - t0;
    k = find(D.ms <= m, 1, 'last');
    if isempty(k), k = 1; end
    sw = D.sw(k);
    if m > D.ms(end) && D.mc(end) == AlzonaFirmware.MC_DOWN, sw = bitor(sw, 2); end
    s = struct('encRight', D.armCnt(k), 'encClimb', D.climbCnt(k), ...
               'topPressed', bitand(sw, 1) > 0, 'bottomPressed', bitand(sw, 2) > 0);
    fw.loopPass(t, s);
    X(t + 1, :) = fieldsNow(fw);
    X(t + 1, 1) = m;
end
end

function f = fieldsNow(fw)
% The 13 fields of a T line (2988-2995) from the replica's state now:
% ms (since this run's START), readCount / current / posTarget x10 / holdI x10
% of the right arm, readCount / current / holdI x10 of the climb, the
% switches (TOP 1 + BOTTOM 2), rightSide.phase, manoClimb, elbow, wrist.
R = AlzonaFirmware.RIGHT;  C = AlzonaFirmware.CLIMB;
f = [mod(fw.nowMs - fw.telStart, 2^32), ...
     fw.readCount(R), fw.motor(R).current, double(fix(fw.motor(R).posTarget * single(10))), ...
     double(fix(fw.motor(R).holdI * single(10))), ...
     fw.readCount(C), fw.motor(C).current, double(fix(fw.motor(C).holdI * single(10))), ...
     double(fw.topHit()) + 2 * double(fw.bottomHit()), fw.rightSide.phase, fw.manoClimb, ...
     fw.manoServos(fw.ELBOW).pos, fw.manoServos(fw.WRIST).pos];
end

function R = readRun(file, startPc)
% One run (START .. END) of a telemetry.csv, as AlzonaFirmware.parseTelemetry gives it.
L = strip(readlines(file, 'EmptyLineRule', 'skip'));
L = L(2:end);                                            % "pc_time,fields"
pc = str2double(extractBefore(L, ","));
T = AlzonaFirmware.parseTelemetry(extractAfter(L, ","), pc);
s = find(T.kind == "START" & abs(T.t - startPc) < 0.0005, 1);
if isempty(s), error('TelemetryTest:noRun', 'No run starts at %.3f in %s.', startPc, file); end
e = find(T.kind == "END" & (1:height(T)).' > s, 1);
R = T(s:e, :);
end

function t = findLog(fw, pattern)
% The times of the printed lines that match pattern ('*' = anything).
if isempty(fw.log), t = zeros(1, 0); return; end
re = ['^' regexptranslate('wildcard', pattern) '$'];
k = ~cellfun(@isempty, regexp({fw.log.text}, re, 'once'));
t = [fw.log(k).t_ms];
end
