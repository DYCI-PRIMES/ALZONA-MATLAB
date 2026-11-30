function [S, F, R] = replay_telemetry(opts)
%REPLAY_TELEMETRY  The firmware replica driven by the robot's REAL sensor history, compared line by line with the robot's own telemetry.
%
%   [S, F, R] = replay_telemetry()        every run in alzona-final/static/telemetry.csv,
%                                         commands from alzona-final/static/arduino.log;
%                                         writes results/telemetry_replay_*.csv and one
%                                         figure per run type (results/telemetry_replay_bow.png, ...)
%   [S, F, R] = replay_telemetry(opts)    opts is a struct; any field you leave out keeps its default
%
%   THE IDEA (a "back-to-back" test of the replica against the real robot)
%     The robot prints a telemetry line every 50 ms while a mano or a bow runs
%     (telemetryService, 2282fbf3 lines 2943-2997; read_telemetry.m reads them).
%     Each line holds what the firmware SENSED (encoder counts, the two limit
%     switches) and what it DID (motor outputs, holdI, targets, states).
%     Here the replica (fw/AlzonaFirmware.m) of the firmware version the robot
%     ran at that time is given ONLY the sensed half:
%       * the encoder counts and the switches of each line, held until the
%         next line (the firmware reads them every 10 ms; we only know them
%         every 50 ms, so a change shows up at the line that first has it)
%       * the same command at the same moment: "climb" (a bow) or "mano" at
%         START, plus every command typed during the run, recognised from
%         the robot's answers in arduino.log ("CLIMB: already stopped" = cs, ...)
%     The replica then prints its OWN telemetry lines with its own
%     telemetryService, and those are compared with the robot's, field by
%     field, line by line. Nothing is fitted: the replica's numbers all come
%     from the pinned .ino (fw_params).
%
%   TIME: WHICH MILLISECONDS THE REPLICA GETS A loop() PASS
%     The real loop() takes a little time per pass, and millis() of the
%     ATmega2560 skips one value every 42.7 ms (its timer ticks every 1.024 ms).
%     So the robot's lines come at 0, 50, 100, ... ms but now and then 1 or
%     2 ms late (351, 401, ... from then on). Two clocks:
%       "robot" (default)  a pass every ms, EXCEPT where the robot provably had
%                          none: a line at 351 instead of 350 means no pass ran
%                          at 350 (telemetryService prints at the first pass
%                          50 ms after the last line). Then the replica prints
%                          at exactly the robot's ms, and its 10 ms motor tick
%                          is late in the same places as the robot's.
%       "ideal"            a pass every ms (the replica's own 50 ms schedule);
%                          lines are paired by their number.
%     In both, the 10 ms motor tick runs in the START pass: the robot's first
%     line has climbOut -3 (one ramp step) in all 14 runs of 27 Nov.
%
%   WHAT IS NOT KNOWN AND IS MARKED "inferred"
%     * a command typed during the run: arduino.log has whole seconds only.
%       One that ends the run (cs, ch, d, estop) is put in the pass of the
%       robot's END line; one that changes nothing ("Already doing that")
%       in the middle of its log second.
%     * a bow that came DOWN ends when the BOTTOM switch closes, after the
%       last line: the switch is closed 1-19 ms after the last line, so the
%       firmware's third 10 ms switch sample ends the run before the next line.
%     The END line's time is only known to be after the last data line and
%     at most 50 ms later (pc_time jitters too much to tell more).
%
%   WHEN A LINE DIFFERS: THE EXPLANATION
%     For each field that differs, the replica's state in the passes around
%     that ms is searched for the robot's value:
%       "tick timing"   the replica had that value at most 10 ms (one motor
%                       tick) earlier / later: the robot's 10 ms tick ran at
%                       another ms than the replica's
%       "timing"        found 11-25 ms away
%       "NOT timing"    not found: a real difference (a replica bug, or the
%                       wrong firmware version) - investigate
%     opts.explain: a run that still differs is replayed again with the
%     AVR's millis() skips (3 of every 128 values; the phase phi, 0..127, is
%     unknown, and only phases under which no robot line falls on a skipped
%     value are tried). If one makes every line identical, the difference
%     is the millis() timing, nothing else.
%     opts.versionCheck: every run is also replayed with every other firmware
%     version that prints telemetry; the version the robot ran should match best.
%
%   OPTIONS (fields of opts)
%     telemetryFiles  {live telemetry.csv}   files for read_telemetry
%     logFile         live arduino.log       "" = no log (then give opts.commands)
%     runs            []      runs from read_telemetry (instead of telemetryFiles)
%     which           []      run numbers to replay ([] = every complete run whose
%                             firmware the replica models)
%     commands        {}      cell, one per replayed run: a table (rel_ms, text, how)
%                             of the commands, instead of reading them from the log
%     clock           "robot" "robot" or "ideal" (see above)
%     idealClock      true    also replay with the "ideal" clock (the summary's
%                             ideal_clock_* columns; NaN when false)
%     counts          "hold"  encoder counts between lines: "hold" or "linear"
%     explain         true    search the millis() skip phase for runs that differ
%     millisPhase     []      one millis() skip phase per replayed run (NaN = none):
%                             replay WITH the skips at that phase (no search)
%     versionCheck    true    replay each run with every telemetry version
%     fwClass   "AlzonaFirmware"  the replica class (a test gives a subclass that
%                             changes one detail on purpose, e.g. tests/helpers/
%                             AlzonaFirmwareLateTick)
%     fwSetup         []      @(fw, t0) ... run on every new replica before its
%                             first pass (t0 = the millis() of the START pass)
%     versions        []      the versions to check ([] = every one that prints telemetry)
%     write           true    write the CSV files
%     figures         true    one figure per run type
%     resultsDir      results/
%     tag             ""      added to the file names ("telemetry_replay<tag>_...")
%     quiet           false   true = print nothing
%
%   OUTPUT
%     S  table, one row per run: when, firmware, kind, how it ended, lines,
%        identical lines (robot and ideal clock), exact-match rate of every
%        field, the first divergence and its explanation, the millis() phase,
%        the END time, the arduino.log check, the best-matching version(s)
%     F  table, one row per run, clock and field: compared, exact, rate,
%        largest difference, first divergence (ms, robot, twin, shift, why)
%     R  struct array, one per run: the robot's table, the replica's lines,
%        its per-pass trace (tm, X), the commands, the comparison, the log check
%   Files (opts.write): results/telemetry_replay<tag>_summary.csv (= S),
%     _fields.csv (= F), _versions.csv (identical lines per run and version);
%     figures: results/telemetry_replay<tag>_<kind>.png

here = fileparts(mfilename('fullpath'));                  % ...\digital_twin\sim
root = fileparts(here);                                   % ...\digital_twin
docs = fileparts(fileparts(root));                        % ...\Documents
if isempty(which('AlzonaFirmware')), addpath(fullfile(root, 'fw')); end
if isempty(which('read_telemetry')), addpath(here); end
if nargin < 1, opts = struct(); end
o = struct('telemetryFiles', {{fullfile(docs, 'alzona-final', 'static', 'telemetry.csv')}}, ...
    'logFile', fullfile(docs, 'alzona-final', 'static', 'arduino.log'), 'runs', [], 'which', [], ...
    'commands', {{}}, 'clock', "robot", 'counts', "hold", 'idealClock', true, 'explain', true, ...
    'millisPhase', [], 'versionCheck', true, 'versions', [], 'fwClass', "AlzonaFirmware", 'fwSetup', [], ...
    'write', true, 'figures', true, 'resultsDir', fullfile(root, 'results'), 'tag', "", 'quiet', false);
f = fieldnames(opts);
for i = 1:numel(f)
    if ~isfield(o, f{i}), error('replay_telemetry:badOption', 'Unknown option "%s".', f{i}); end
    o.(f{i}) = opts.(f{i});
end
o.clock = string(o.clock);  o.counts = string(o.counts);  o.tag = string(o.tag);

% ---- the runs and the log
if isempty(o.runs), runs = read_telemetry(o.telemetryFiles); else, runs = o.runs; end
V = fw_versions();
telIds = V.id(V.supported & V.telemetry);                  % versions that print telemetry
checkIds = telIds;
if ~isempty(o.versions), checkIds = string(o.versions(:)); end
if isempty(o.which)
    use = find([runs.complete] & ismember([runs.firmware], telIds));
else
    use = o.which(:).';
end
if strlength(string(o.logFile)) > 0
    W = readLog(o.logFile);
else
    W = table(NaT(0, 1), strings(0, 1), 'VariableNames', {'when', 'text'});
end

Pc = struct();
R = struct([]);
for j = 1:numel(use)
    run = runs(use(j));
    id = run.firmware;
    P = getP(id);
    win = logWindow(W, run);
    if numel(o.commands) >= j && ~isempty(o.commands{j})
        cmds = o.commands{j};
    else
        cmds = inferCommands(run, win);
    end
    how = endHow(run, cmds);
    cfg = struct('clock', o.clock, 'phi', NaN, 'bottomAt', how.bottomAt, 'counts', o.counts, ...
        'fwClass', string(o.fwClass), 'fwSetup', {o.fwSetup});
    if numel(o.millisPhase) >= j && ~isnan(o.millisPhase(j))
        cfg.phi = o.millisPhase(j);                        % with the millis() skips at a given phase
    end
    rep = replayRun(run, P, cmds, cfg);
    cmp = compareRun(run, rep, how);
    if o.idealClock                                        % the same with a pass every ms
        cfgI = cfg;  cfgI.clock = "ideal";
        repI = replayRun(run, P, cmds, cfgI);
        cmpI = compareRun(run, repI, how);
    else
        repI = [];  cmpI = [];
    end
    % ---- explain what still differs with the millis() skips
    ph = struct('feasible', [], 'phi', NaN, 'nPhiIdentical', 0, 'identicalPct', NaN);
    if ~isnan(cfg.phi)                                     % the phase was given
        ph = struct('feasible', feasiblePhases(run.T.ms), 'phi', cfg.phi, ...
            'nPhiIdentical', double(cmp.nDiffer == 0), 'identicalPct', cmp.identicalPct);
    elseif o.explain && cmp.nDiffer > 0
        ph = millisPhase(run, P, cmds, cfg, how);
    end
    % ---- the log: the replica must print what the robot printed
    lc = logCheck(run, rep, win);
    % ---- the other firmware versions
    vc = table(checkIds, NaN(numel(checkIds), 1), 'VariableNames', {'version', 'identicalPct'});
    if o.versionCheck
        for v = 1:numel(checkIds)
            if checkIds(v) == id
                vc.identicalPct(v) = cmp.identicalPct;
            else
                rv = replayRun(run, getP(checkIds(v)), cmds, cfg);
                cv = compareRun(run, rv, how);
                vc.identicalPct(v) = cv.identicalPct;
            end
        end
    end
    r = struct('run', run, 'kindOf', run.kind, 'firmware', id, 'commands', cmds, 'how', how, 'rep', rep, 'cmp', cmp, ...
        'repIdeal', repI, 'cmpIdeal', cmpI, 'phase', ph, 'log', lc, 'versions', vc);
    if isempty(R), R = r; else, R(end + 1) = r; end %#ok<AGROW>
    if ~o.quiet, printRun(r); end
end

[S, F, Vt] = makeTables(R);
if o.write && ~isempty(R)
    if ~isfolder(o.resultsDir), mkdir(o.resultsDir); end
    base = fullfile(o.resultsDir, "telemetry_replay" + o.tag);
    writetable(S, base + "_summary.csv");
    writetable(F, base + "_fields.csv");
    writetable(Vt, base + "_versions.csv");
end
if o.figures && ~isempty(R)
    if ~isfolder(o.resultsDir), mkdir(o.resultsDir); end
    for kind = unique([R.kindOf])
        plotKind(R, kind, fullfile(o.resultsDir, "telemetry_replay" + o.tag + "_" + kind + ".png"));
    end
end

    function P = getP(id)
        key = "v" + id;
        if ~isfield(Pc, key), Pc.(key) = fw_params(id); end
        P = Pc.(key);
    end
end


% =====================================================================
%  THE REPLAY
% =====================================================================

function rep = replayRun(run, P, cmds, cfg)
% One run of the replica with the robot's sensor history.
%   cfg.clock     "robot" or "ideal" (see the help)
%   cfg.phi       NaN, or the millis() skip phase 0..127
%   cfg.bottomAt  NaN, or the ms (since START) from which BOTTOM is closed (inferred)
%   cfg.counts    "hold" or "linear"
% rep.lines   the replica's telemetry (AlzonaFirmware.telemetryTable), rel = ms since START
% rep.tm, rep.X   after every pass from START on: ms since START and the 13 fields
D = run.T;
ms = D.ms;
t0 = 1024;                          % the START pass (8 x 128: millis() phase phi = t0 + phi)
tStop = ms(end) + 100;              % a little past the robot's END (it came within 50 ms)
rel = 0:tStop;
pass = true(size(rel));
if cfg.clock == "robot"
    for k = 2:numel(ms)
        if ms(k) > ms(k - 1) + 50                       % no pass in [last + 50, this line)
            pass(rel >= ms(k - 1) + 50 & rel < ms(k)) = false;
        end
    end
end
if ~isnan(cfg.phi)
    pass(ismember(mod(rel + cfg.phi, 128), millisSkips())) = false;
end
pre = t0 - 10 * (floor((t0 - 10) / 10):-1:1);           % ... t0-20, t0-10: the 10 ms tick runs at t0
times = [0, pre, t0 + rel(pass)];

fw = feval(char(cfg.fwClass), struct('P', P));         % the replica (AlzonaFirmware, or a test's subclass)
if ~isempty(cfg.fwSetup), cfg.fwSetup(fw, t0); end
sgnR = 1 - 2 * double(P.motor.right.encInvert);         % the counts the plant gives: before encInvert
sgnC = 1 - 2 * double(P.motor.climb.encInvert);
sw0 = D.sw(1);
cmdT = cmds.rel_ms(:);
nextCmd = 1;
nRec = sum(pass);
rep.tm = zeros(nRec, 1);
rep.X = zeros(nRec, 13);
i = 0;
for t = times
    m = t - t0;
    if m < 0                                             % before START: counts 0 (zeroed at power-on)
        s = struct('encRight', 0, 'encClimb', 0, 'topPressed', bitand(sw0, 1) > 0, ...
                   'bottomPressed', bitand(sw0, 2) > 0);
    else
        k = find(ms <= m, 1, 'last');
        aCnt = D.armCnt(k);  cCnt = D.climbCnt(k);
        if cfg.counts == "linear" && k < numel(ms)       % between two lines: on a straight line
            a = (m - ms(k)) / (ms(k + 1) - ms(k));
            aCnt = round(aCnt + a * (D.armCnt(k + 1) - aCnt));
            cCnt = round(cCnt + a * (D.climbCnt(k + 1) - cCnt));
        end
        sw = D.sw(k);
        if ~isnan(cfg.bottomAt) && m >= cfg.bottomAt, sw = bitor(sw, 2); end
        s = struct('encRight', sgnR * aCnt, 'encClimb', sgnC * cCnt, ...
                   'topPressed', bitand(sw, 1) > 0, 'bottomPressed', bitand(sw, 2) > 0);
    end
    while nextCmd <= numel(cmdT) && cmdT(nextCmd) <= m   % typed: read in this pass (serialService)
        fw.command(t, cmds.text(nextCmd));
        nextCmd = nextCmd + 1;
    end
    fw.loopPass(t, s);
    if m >= 0
        i = i + 1;
        rep.tm(i) = m;
        rep.X(i, :) = fieldsNow(fw, m);
    end
end
L = fw.telemetryTable();
L.rel = L.t - t0;
rep.lines = L;
rep.t0 = t0;
iEnd = find(L.kind == "END", 1);
if isempty(iEnd), rep.endRel = NaN; else, rep.endRel = L.rel(iEnd); end
rep.log = fw.logTable();
rep.log.rel = rep.log.t_ms - t0;
rep.notes = fw.notes;
rep.fwId = string(P.fwId);
rep.passesLeftOut = sum(~pass);
end

function f = fieldsNow(fw, m)
% The 13 fields of a T line (2988-2995) from the replica's state now; the
% first is the ms since START of this pass.
R = AlzonaFirmware.RIGHT;  C = AlzonaFirmware.CLIMB;
f = [m, fw.readCount(R), fw.motor(R).current, ...
     double(fix(fw.motor(R).posTarget * single(10))), int16of(fw.motor(R).holdI * single(10)), ...
     fw.readCount(C), fw.motor(C).current, int16of(fw.motor(C).holdI * single(10)), ...
     double(fw.topHit()) + 2 * double(fw.bottomHit()), fw.rightSide.phase, fw.manoClimb, ...
     fw.manoServos(fw.ELBOW).pos, fw.manoServos(fw.WRIST).pos];
end

function v = int16of(x)
% (int)x on the Mega: cut the decimals, keep 16 bits
v = mod(double(fix(x)) + 32768, 65536) - 32768;
end

function s = millisSkips()
% The values millis() never shows, modulo 128 (Arduino AVR core, wiring.c):
% the timer overflows every 1.024 ms; each overflow adds 1 ms, plus 1 more
% when the fraction (3/125 per overflow) passes 1. After overflow n millis()
% is n + floor(3n/125), so 42, 85 and 127 are never seen (then every 128).
n = 0:125;
seen = n + floor(3 * n / 125);
s = setdiff(0:127, seen);
end


% =====================================================================
%  COMMANDS FROM THE LOG
% =====================================================================

function W = readLog(file)
% arduino.log: "YYYY-MM-DD HH:MM:SS  text" (robot_link.py writes each line
% the Arduino prints, the PC's clock in whole seconds; a line equal to the
% one before it is written only once).
raw = splitlines(string(fileread(file)));
tok = regexp(raw, '^(\d{4}-\d{2}-\d{2} \d{2}:\d{2}:\d{2})  (.*?)\r?$', 'tokens', 'once');
ok = ~cellfun(@isempty, tok);
tok = vertcat(tok{ok});
if isempty(tok)
    W = table(NaT(0, 1), strings(0, 1), 'VariableNames', {'when', 'text'});
    return
end
W = table(datetime(tok(:, 1), 'InputFormat', 'yyyy-MM-dd HH:mm:ss'), tok(:, 2), ...
    'VariableNames', {'when', 'text'});
end

function win = logWindow(W, run)
% The log lines of the run's seconds: from START's second to END's second.
a = dateshift(run.start, 'start', 'second');
if run.complete
    b = dateshift(run.endAt, 'start', 'second');
else
    b = dateshift(run.start + seconds(run.T.pc_s(end)), 'start', 'second');
end
win = W(W.when >= a & W.when <= b, :);
end

function tf = notInTwin(text)
% Lines of parts the twin does not have (servo test, feet, head): left out
% of the log comparison, and they change nothing in the arm or the climb.
tf = ~cellfun(@isempty, regexp(cellstr(text), ...
    '^(SERVOTEST|Speed set: |Forward$|Backward$|Stop$|Spin left$|Spin right$|HEAD|Motor [12]: |DANCE|TALK|WRIST)', 'once'));
end

function cmds = inferCommands(run, win)
% The commands of the run: the one that started it (at START) and those
% typed during it, recognised from the robot's answers in arduino.log.
%   rel_ms  when the replica reads it (ms since START)
%   text    the line typed
%   how     "START", "END" (it ended the run: put in the END line's pass,
%           inferred) or "log second" (changes nothing: middle of its second)
D = run.T;
endRel = endRelOf(run);
if run.kind == "mano", first = "mano"; else, first = "climb"; end
rel = 0;  text = first;  how = "START";  src = "";
startText = ["CLIMB: up to the TOP switch, 3 s, down to the BOTTOM switch", ...
             "MANO: arm up with the elbow - and the climb up to the TOP switch"];
lines = win.text;
keep = ~notInTwin(lines);
lines = lines(keep);  whens = win.when(keep);
iStart = find(ismember(lines, startText), 1);
if ~isempty(iStart), src = lines(iStart); else, iStart = 0; end
for j = iStart + 1:numel(lines)
    L = lines(j);
    if j < numel(lines), nextL = lines(j + 1); else, nextL = ""; end
    mid = 1000 * seconds(whens(j) + seconds(0.5) - run.start);
    mid = min(max(round(mid), 1), D.ms(end));
    c = "";  h = "";
    if L == "Already doing that"                          % "climb" during a bow, "mano" during a mano
        c = first;  h = "log second";  r = mid;
    elseif L == "Busy - the mano is running, wait for it to finish"
        c = "climb";  h = "log second";  r = mid;
    elseif L == "Busy - the climb is moving, send cstop first"
        c = "mano";  h = "log second";  r = mid;
    elseif L == "CLIMB: already stopped" || L == "CLIMB: stopped, holding where it is"
        c = "cs";  h = "END";  r = endRel;                 % takes the climb from the bow: the run ends
    elseif startsWith(L, "> Climb -> 100000.0 deg at up to ") && ~endsWith(nextL, "climb going down to the BOTTOM switch (D14)")
        c = "ch";  h = "END";  r = endRel;                 % DOWN typed (not the bow's own way down)
    elseif L == "STOP - arms going back to the start"
        c = "d";  h = "END";  r = endRel;
    elseif startsWith(L, "!!! EMERGENCY STOP")
        c = "estop";  h = "END";  r = endRel;
    end
    if strlength(c) > 0
        rel(end + 1, 1) = r;  text(end + 1, 1) = c;  how(end + 1, 1) = h;  src(end + 1, 1) = L; %#ok<AGROW>
    end
end
cmds = table(rel(:), text(:), how(:), src(:), 'VariableNames', {'rel_ms', 'text', 'how', 'logLine'});
cmds = sortrows(cmds, 'rel_ms');
end

function e = endRelOf(run)
% The robot's END line, in ms since START: after the last data line and
% before the next one was due (50 ms later). pc_time says where in between,
% roughly (it jitters 10-150 ms).
D = run.T;
if ~run.complete, e = NaN; return; end
gap = round(1000 * (run.endPc - (run.startPc + D.pc_s(end))));
e = D.ms(end) + min(max(gap, 1), 49);
end

function h = endHow(run, cmds)
% How the run ended, and the inferred BOTTOM switch of a bow that came down.
D = run.T;
h.bottomAt = NaN;
h.inferredFrom = Inf;                       % ms since START from which an input is inferred
h.endWindow = [D.ms(end) + 1, D.ms(end) + 50];
h.endRel = endRelOf(run);
typed = cmds(cmds.how == "END", :);
if ~run.complete
    h.what = "no END line (the file stops)";
elseif ~isempty(typed)
    h.what = "typed " + typed.text(1) + " (inferred: in the END pass)";
    h.inferredFrom = typed.rel_ms(1);
elseif D.mc(end) == AlzonaFirmware.MC_DOWN && ~D.bottom(end)
    h.what = "came down to the BOTTOM switch (inferred: closes after the last line)";
    h.bottomAt = min(max(h.endRel - 25, D.ms(end) + 1), D.ms(end) + 19);
    h.inferredFrom = h.bottomAt;
else
    h.what = "ended by the firmware";       % e.g. the way down refused on the BOTTOM switch
end
end


% =====================================================================
%  THE COMPARISON
% =====================================================================

function c = compareRun(run, rep, how)
% The replica's own data lines against the robot's, line k with line k.
names = AlzonaFirmware.telemetryFields();
D = run.T;
L = rep.lines;
Dw = L(L.kind == "DATA", :);
nR = height(D);  nW = height(Dw);  n = min(nR, nW);  nMax = max(nR, nW);
Y = D{1:n, names};  Z = Dw{1:n, names};
eq = Y == Z;
c.nRobot = nR;  c.nTwin = nW;
c.sameLine = all(eq, 2);
c.identical = sum(c.sameLine);
c.identicalPct = 100 * c.identical / nMax;
c.identicalNoMsPct = 100 * sum(all(eq(:, 2:end), 2)) / nMax;   % the same apart from the ms field
c.firstLines = find(~c.sameLine, 1) - 1;                 % how many lines are identical from the start
if isempty(c.firstLines), c.firstLines = n; end
c.endRel = rep.endRel;
c.endOk = ~isnan(rep.endRel) && rep.endRel >= how.endWindow(1) && rep.endRel <= how.endWindow(2);
% a line one side has and the other not: when did the replica end?
lineWhy = "";
if nR ~= nW
    endShift = NaN;
    if rep.endRel > how.endWindow(2), endShift = rep.endRel - how.endWindow(2); end
    if rep.endRel < how.endWindow(1), endShift = rep.endRel - how.endWindow(1); end
    if how.inferredFrom < Inf
        lineWhy = "inferred input";                        % the END came from an inferred input
    elseif ~isnan(endShift) && abs(endShift) <= 10
        lineWhy = "tick timing";                           % the replica ended a few ms later / earlier
    else
        lineWhy = "line count";
    end
end
c.lineWhy = lineWhy;
atMs = 0;                                                  % where the first line one side lacks is
if n > 0, atMs = max(D.ms(n), Dw.ms(n)) + 1; end
% every field: exact rate, largest difference, first divergence + why
fld = table();
whyAll = strings(0, 1);
for fi = 1:numel(names)
    d = Z(:, fi) - Y(:, fi);
    bad = find(d ~= 0);
    r = struct();
    r.field = string(names{fi});
    r.compared = nMax;
    r.exact = sum(d == 0);
    r.exactPct = 100 * r.exact / nMax;
    if isempty(d), r.maxAbsDiff = 0; else, r.maxAbsDiff = max(abs(d)); end
    r.firstMs = NaN;  r.robot = NaN;  r.twin = NaN;  r.shift_ms = NaN;  r.why = "";
    for k = bad.'
        w = whyOf(rep, Y(k, :), fi, how, names);
        whyAll(end + 1, 1) = w.why; %#ok<AGROW>
        if isnan(r.firstMs)
            r.firstMs = Y(k, 1);  r.robot = Y(k, fi);  r.twin = Z(k, fi);
            r.shift_ms = w.shift;  r.why = w.why;
        end
    end
    if nR ~= nW                                            % lines one side has and the other not
        whyAll(end + 1, 1) = lineWhy; %#ok<AGROW>
        if isnan(r.firstMs)
            r.firstMs = atMs;  r.why = lineWhy;
        end
    end
    fld = [fld; struct2table(r)]; %#ok<AGROW>
end
c.fields = fld;
c.whys = whyAll;
c.nDiffer = sum(whyAll ~= "inferred input");
% the first line that differs, and why
k = find(~c.sameLine, 1);
if isempty(k) && nR == nW
    c.first = struct('ms', NaN, 'field', "", 'robot', NaN, 'twin', NaN, 'shift', NaN, 'why', "");
elseif isempty(k)
    c.first = struct('ms', atMs, 'field', "(a whole line)", 'robot', NaN, 'twin', NaN, ...
        'shift', NaN, 'why', lineWhy);
else
    fi = find(~eq(k, :), 1);
    w = whyOf(rep, Y(k, :), fi, how, names);
    c.first = struct('ms', Y(k, 1), 'field', string(names{fi}), 'robot', Y(k, fi), 'twin', Z(k, fi), ...
        'shift', w.shift, 'why', w.why);
end
end

function w = whyOf(rep, y, fi, how, names)
% Why field fi of a robot line (values y) differs from the replica's line.
w.shift = NaN;
m = y(1);
if m >= how.inferredFrom
    w.why = "inferred input";
    return
end
if fi == 1 || fi == find(strcmp(names, 'sw'))
    w.why = "schedule";                 % the lines came at another ms (sw is an input: the same)
    return
end
near = find(abs(rep.tm - m) <= 25 & rep.X(:, fi) == y(fi));
if isempty(near)
    w.why = "NOT timing";
    return
end
[~, j] = min(abs(rep.tm(near) - m));
w.shift = rep.tm(near(j)) - m;
if abs(w.shift) <= 10
    w.why = "tick timing";
else
    w.why = "timing";
end
end

function feas = feasiblePhases(ms)
% The millis() skip phases (0..127) under which no robot line (and not
% START, ms 0) falls on a value millis() never shows.
sk = millisSkips();
feas = zeros(1, 0);
for phi = 0:127
    if ~any(ismember(mod([0; ms(:)] + phi, 128), sk)), feas(end + 1) = phi; end %#ok<AGROW>
end
end

function ph = millisPhase(run, P, cmds, cfg, how)
% Replay again with the AVR's millis() skips, phase by phase: only phases
% under which every robot line (and START) falls on a value millis() shows.
feas = feasiblePhases(run.T.ms);
ph = struct('feasible', feas, 'phi', NaN, 'nPhiIdentical', 0, 'identicalPct', NaN);
best = -1;
for phi = feas
    c2 = cfg;  c2.phi = phi;
    cmp = compareRun(run, replayRun(run, P, cmds, c2), how);
    if cmp.nDiffer == 0, ph.nPhiIdentical = ph.nPhiIdentical + 1; end
    if cmp.identicalPct > best
        best = cmp.identicalPct;  ph.phi = phi;  ph.identicalPct = cmp.identicalPct;
    end
end
end

function lc = logCheck(run, rep, win)
% The replica's printed lines during the run against arduino.log.
robot = win.text(~notInTwin(win.text));
tw = rep.log;
upto = rep.endRel;
if isnan(upto), upto = Inf; end
tw = tw(tw.rel >= 0 & tw.rel <= upto, :);
twin = tw.text;
keep = [true; twin(2:end) ~= twin(1:end - 1)];             % robot_link writes a repeated line once
twin = twin(keep);  twRel = tw.rel(keep);
lc.robot = robot;
lc.twin = twin;
lc.same = isequal(robot(:), twin(:));
lc.maxSecondDiff = NaN;
if lc.same && ~isempty(twin)
    when = dateshift(run.start + milliseconds(twRel), 'start', 'second');   % the twin's line on the PC clock
    wr = win.when(~notInTwin(win.text));
    lc.maxSecondDiff = max(abs(seconds(wr - when)));
end
end


% =====================================================================
%  REPORT: TABLES, PRINT, FIGURE
% =====================================================================

function [S, F, Vt] = makeTables(R)
S = table();  F = table();  Vt = table();
for r = R(:).'
    c = r.cmp;  ci = r.cmpIdeal;  run = r.run;
    s = table();
    s.run = run.n;
    s.start = string(run.start, 'yyyy-MM-dd HH:mm:ss.SSS');
    s.firmware = r.firmware;
    s.kind = run.kind;
    s.ended = r.how.what;
    s.commands = strjoin(r.commands.text + "@" + string(r.commands.rel_ms) + "ms(" + r.commands.how + ")", "; ");
    s.robot_lines = c.nRobot;
    s.twin_lines = c.nTwin;
    s.identical_lines = c.identical;
    s.identical_pct = round(c.identicalPct, 1);
    s.identical_from_start = c.firstLines;
    for fn = ["ms" "climbOut" "climbHoldI10" "sw" "mc" "phase"]
        s.(char(fn + "_exact_pct")) = round(c.fields.exactPct(c.fields.field == fn), 1);
    end
    armF = ["armCnt" "armOut" "armGoal10" "armHoldI10" "climbCnt" "elbow" "wrist"];
    s.arm_servo_count_exact_pct = round(mean(c.fields.exactPct(ismember(c.fields.field, armF))), 1);
    s.first_diff_ms = c.first.ms;
    s.first_diff_field = c.first.field;
    s.first_diff_robot = c.first.robot;
    s.first_diff_twin = c.first.twin;
    s.first_diff_shift_ms = c.first.shift;
    s.explanation = explainRun(r);
    if isempty(ci)
        s.ideal_clock_identical_pct = NaN;  s.ideal_clock_identical_but_ms_pct = NaN;  s.ideal_clock_first_diff_ms = NaN;
    else
        s.ideal_clock_identical_pct = round(ci.identicalPct, 1);
        s.ideal_clock_identical_but_ms_pct = round(ci.identicalNoMsPct, 1);
        s.ideal_clock_first_diff_ms = ci.first.ms;
    end
    s.millis_phase = r.phase.phi;
    s.millis_phases_identical = r.phase.nPhiIdentical;
    s.millis_phases_tried = numel(r.phase.feasible);
    s.with_millis_phase_identical_pct = round(r.phase.identicalPct, 1);
    s.twin_end_ms = c.endRel;
    s.robot_end_after_ms = r.how.endWindow(1) - 1;
    s.robot_end_by_ms = r.how.endWindow(2);
    s.end_in_window = c.endOk;
    s.log_lines_robot = numel(r.log.robot);
    s.log_lines_twin = numel(r.log.twin);
    s.log_same = r.log.same;
    s.log_max_second_diff = r.log.maxSecondDiff;
    v = r.versions;
    if all(isnan(v.identicalPct))
        s.best_versions = "";
    else
        s.best_versions = strjoin(v.version(v.identicalPct == max(v.identicalPct)), " ");
    end
    s.twin_notes = numel(r.rep.notes);
    S = [S; s]; %#ok<AGROW>
    for which = ["robot" "ideal"]
        if which == "robot", cc = c; else, cc = ci; end
        if isempty(cc), continue; end
        fr = cc.fields;
        fr = addvars(fr, repmat(run.n, height(fr), 1), repmat(s.start, height(fr), 1), ...
            repmat(r.firmware, height(fr), 1), repmat(which, height(fr), 1), ...
            'Before', 1, 'NewVariableNames', {'run', 'start', 'firmware', 'clock'});
        fr.exactPct = round(fr.exactPct, 1);
        F = [F; fr]; %#ok<AGROW>
    end
    nv = height(v);
    vr = table(repmat(run.n, nv, 1), repmat(s.start, nv, 1), ...
        repmat(r.firmware, nv, 1), v.version, round(v.identicalPct, 1), v.version == r.firmware, ...
        'VariableNames', {'run', 'start', 'ran', 'replayed_with', 'identical_pct', 'is_the_version_it_ran'});
    Vt = [Vt; vr]; %#ok<AGROW>
end
end

function e = explainRun(r)
% One sentence: what differs and why.
c = r.cmp;
if c.nDiffer == 0
    e = "every line identical";
    if any(c.whys == "inferred input"), e = e + " (except after an inferred input)"; end
    return
end
w = c.whys(c.whys ~= "inferred input");
kinds = unique(w);
parts = strings(0, 1);
for k = kinds.'
    parts(end + 1) = sprintf('%d x %s', sum(w == k), k); %#ok<AGROW>
end
if isnan(c.first.robot)
    e = string(sprintf('first at %d ms: %s (the twin ended at %d ms, the robot after %d and by %d ms)', ...
        c.first.ms, c.first.field, c.endRel, r.how.endWindow(1) - 1, r.how.endWindow(2)));
else
    e = string(sprintf('first at %d ms: %s robot %d twin %d', c.first.ms, c.first.field, c.first.robot, c.first.twin));
end
if ~isnan(c.first.shift)
    e = e + sprintf(' (the twin had it %d ms %s)', abs(c.first.shift), ternary(c.first.shift > 0, 'later', 'earlier'));
end
e = e + "; differences: " + strjoin(parts, ", ");
ph = r.phase;
if ph.nPhiIdentical > 0
    e = e + sprintf('; with the AVR millis() skips (phase %d) every line is identical (%d of %d possible phases do this)', ...
        ph.phi, ph.nPhiIdentical, numel(ph.feasible));
elseif ~isnan(ph.phi)
    e = e + sprintf('; with millis() skips at best %.1f %% identical (phase %d)', ph.identicalPct, ph.phi);
end
end

function y = ternary(c, a, b)
if c, y = a; else, y = b; end
end

function printRun(r)
c = r.cmp;
fprintf(['run %2d  %s  %s  %-4s  %3d/%3d lines identical (%5.1f %%), ideal clock %5.1f %% (but ms %5.1f %%), ', ...
    'END twin %s (robot %d..%d)  log %s  | %s\n'], ...
    r.run.n, string(r.run.start, 'HH:mm:ss'), r.firmware, r.run.kind, c.identical, max(c.nRobot, c.nTwin), ...
    c.identicalPct, idealOf(r, 'identicalPct'), idealOf(r, 'identicalNoMsPct'), num2str(c.endRel), ...
    r.how.endWindow(1), r.how.endWindow(2), ...
    string(ternary(r.log.same, "same", "DIFFERS")), explainRun(r));
end

function v = idealOf(r, name)
% a number of the ideal-clock comparison (NaN when it was not run)
if isempty(r.cmpIdeal), v = NaN; else, v = r.cmpIdeal.(name); end
end

function plotKind(R, kind, file)
% One figure for all runs of one kind ("bow" or "mano"): the robot's lines
% (dots) and the replica's state at every ms (line) for one run of each
% firmware version, and below the share of identical lines of every run.
sel = R([R.kindOf] == kind);
ids = unique([sel.firmware], 'stable');
pick = zeros(1, 0);
for id = ids                                    % per version: the longest run, one that came down if any
    j = find([sel.firmware] == id);
    score = arrayfun(@(x) 1000 * any(x.run.T.mc == AlzonaFirmware.MC_DOWN) + x.cmp.nRobot, sel(j));
    [~, b] = max(score);
    pick(end + 1) = j(b); %#ok<AGROW>
end
[worstPct, worst] = min(arrayfun(@(x) x.cmp.identicalPct, sel));
if worstPct < 100 && ~ismember(worst, pick)     % and the run that differs most, next to its version
    k = find([sel(pick).firmware] == sel(worst).firmware, 1, 'last');
    pick = [pick(1:k), worst, pick(k + 1:end)];
end
nc = numel(pick);
if kind == "mano"
    rows = {'armOut', 'arm output (%)', 1; 'armHoldI10', 'arm holdI (%)', 10; ...
            'armGoal10', 'arm target (deg)', 10; 'phase', 'mano phase', 1};
else
    rows = {'climbOut', 'climb output (%)', 1; 'climbHoldI10', 'climb holdI (%)', 10; 'mc', 'bow state', 1};
end
names = AlzonaFirmware.telemetryFields();
col.robot = hex('#2a78d6');  col.twin = hex('#eb6834');
col.ink = hex('#0b0b0b');  col.ink2 = hex('#52514e');  col.ref = hex('#8a8985');
nr = size(rows, 1) + 1;
fig = figure('Visible', 'off', 'Units', 'pixels', 'Position', [50 50 520 * nc + 120, 250 * nr], 'Color', 'w');
theme(fig, "light");
tl = tiledlayout(fig, nr, nc, 'TileSpacing', 'compact', 'Padding', 'compact');
title(tl, "ALZONA digital twin against the real robot: " + kind + " telemetry, 27 Nov 2026", ...
    'FontWeight', 'bold', 'FontSize', 13, 'Color', col.ink, 'Interpreter', 'none');
subtitle(tl, ['Dots: the robot''s own telemetry lines (every 50 ms). Line: the firmware replica, given only the ' ...
    'robot''s switch and encoder readings and the same commands. Ring: a line where they differ.'], ...
    'FontSize', 10, 'Color', col.ink2, 'Interpreter', 'none');
mcTicks = {0:3, {'idle', 'up', 'top wait', 'down'}};
axs = gobjects(0);
for rI = 1:size(rows, 1)
    fi = find(strcmp(names, rows{rI, 1}));
    for cI = 1:nc
        r = sel(pick(cI));
        D = r.run.T;
        ax = nexttile(tl, (rI - 1) * nc + cI);
        hold(ax, 'on');
        sc = rows{rI, 3};                                  % x10 fields are shown in % / deg
        hT = stairs(ax, r.rep.tm / 1000, r.rep.X(:, fi) / sc, '-', 'Color', col.twin, 'LineWidth', 1.6);
        hR = plot(ax, D.ms / 1000, D.(rows{rI, 1}) / sc, 'o', 'MarkerSize', 4, 'MarkerFaceColor', col.robot, ...
            'MarkerEdgeColor', 'none', 'LineStyle', 'none');
        Dw = r.rep.lines(r.rep.lines.kind == "DATA", :);
        n = min(height(D), height(Dw));
        bad = find(D.(rows{rI, 1})(1:n) ~= Dw.(rows{rI, 1})(1:n));
        hB = plot(ax, [NaN; D.ms(bad) / 1000], [NaN; D.(rows{rI, 1})(bad) / sc], 'o', 'MarkerSize', 9, ...
            'MarkerEdgeColor', col.ink, 'LineWidth', 1, 'LineStyle', 'none');
        if rI == 1
            tt = sprintf('%s  (firmware %s)', string(r.run.start, 'HH:mm:ss'), r.firmware);
            if pick(cI) == worst && worstPct < 100             % a second title line
                title(ax, {tt, sprintf('the run that differs most: %.0f %% of lines identical', worstPct)}, ...
                    'FontWeight', 'normal', 'Color', col.ink, 'Interpreter', 'none');
            else
                title(ax, tt, 'FontWeight', 'normal', 'Color', col.ink, 'Interpreter', 'none');
            end
        end
        if cI == 1, ylabel(ax, rows{rI, 2}); end
        if strcmp(rows{rI, 1}, 'mc')
            ax.YTick = mcTicks{1};  ax.YTickLabel = mcTicks{2};  ax.YLim = [-0.3 3.3];
        end
        if rI == size(rows, 1), xlabel(ax, 'time since START (s)'); end
        if rI == 1 && cI == nc
            legend(ax, [hR hT hB], {'robot', 'twin (replica)', 'differs'}, 'Location', 'southeast', 'Box', 'off');
        end
        ax.XLim = [0, max(D.ms) / 1000 + 0.1];
        axs(end + 1) = ax; %#ok<AGROW>
    end
end
% ---- bottom: identical lines per run
ax = nexttile(tl, (nr - 1) * nc + 1, [1 nc]);
hold(ax, 'on');
x = 1:numel(sel);
y1 = arrayfun(@(s) s.cmp.identicalPct, sel);
y2 = arrayfun(@(s) s.phase.identicalPct, sel);
y2(arrayfun(@(s) s.phase.nPhiIdentical, sel) == 0) = NaN;       % only where the skips explain it all
h1 = plot(ax, x, y1, 'o', 'MarkerSize', 7, 'MarkerFaceColor', col.ink2, 'MarkerEdgeColor', 'none', 'LineStyle', 'none');
h2 = plot(ax, [NaN x], [NaN y2], 'o', 'MarkerSize', 11, 'MarkerEdgeColor', col.ink, 'LineWidth', 1, 'LineStyle', 'none');
for i = x
    text(ax, i, y1(i) - 1.2, sprintf('%.0f%%', y1(i)), 'HorizontalAlignment', 'center', ...
        'VerticalAlignment', 'top', 'FontSize', 8, 'Color', col.ink2);
end
ax.XTick = x;
ax.TickLabelInterpreter = 'tex';
ax.XTickLabel = arrayfun(@(s) char(string(s.run.start, 'HH:mm:ss') + "\newline" + s.firmware), sel, 'UniformOutput', false);
ax.YLim = [max(0, min([y1 y2]) - 12), 102];
ax.XLim = [0.5, numel(sel) + 0.5];
ylabel(ax, {'lines identical (%)', 'all 13 fields'});
title(ax, 'Every run: share of the robot''s telemetry lines the replica printed identically', ...
    'FontWeight', 'normal', 'Color', col.ink);
legend(ax, [h1 h2], {'as replayed (robot clock)', 'replayed again with the AVR millis() skips (runs that differed)'}, ...
    'Location', 'southeast', 'Box', 'off');
axs(end + 1) = ax;
for a = axs
    a.Box = 'off';  a.TickDir = 'out';  a.FontSize = 9;
    a.XColor = col.ink2;  a.YColor = col.ink2;
    a.GridColor = col.ref;  a.GridAlpha = 0.15;
    grid(a, 'on');
end
exportgraphics(fig, file, 'Resolution', 150);
close(fig);
end

function c = hex(h)
% '#rrggbb' -> [r g b] from 0 to 1
c = sscanf(h(2:end), '%2x%2x%2x', [1 3]) / 255;
end
