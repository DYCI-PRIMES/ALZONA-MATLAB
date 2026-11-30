function runs = read_telemetry(files, opts)
%READ_TELEMETRY  The robot's telemetry file, cut into runs: one run per mano or bow.
%
%   runs = read_telemetry()            reads the live file alzona-final/static/telemetry.csv
%   runs = read_telemetry(file)        reads another copy, e.g. the snapshot
%                                      data/telemetry_2026-11-27_snapshot.csv
%   runs = read_telemetry({f1, f2})    several files together; a run that is in
%                                      two files (same START time) is kept once
%   runs = read_telemetry(files, opts)
%     opts.timeZone   the clock of the robot PC (default '+08:00', the
%                     Philippines). pc_time is POSIX seconds (UTC); arduino.log
%                     and fw_versions.m use the PC's local time.
%
%   WHERE THE FILE COMES FROM
%     From firmware 19f75294 on, the robot prints a telemetry line every
%     50 ms while a mano or a bow runs (telemetryService, 2282fbf3 lines
%     2943-2997):
%         T,START,1                 when it begins (1 = field layout 1)
%         T,ms,armCnt,armOut,armGoal10,armHoldI10,climbCnt,climbOut,
%           climbHoldI10,sw,phase,mc,elbow,wrist         every 50 ms
%         T,END,skipped             when it is over
%     robot_link.py writes each one into static/telemetry.csv as
%         pc_time,<the line without "T,">
%     (pc_time = when the PC read the line, POSIX seconds with 3 decimals).
%
%   EACH RUN (a struct array, oldest first)
%     n             1, 2, ... in this read
%     startPc       pc_time of the START line (POSIX seconds)
%     start         the same moment on the robot PC's clock (datetime, no zone)
%     endPc, endAt  pc_time / time of the END line (NaN / NaT: the file stops first)
%     complete      true = the run has its END line
%     skipped       the END line's number: data lines the firmware could not
%                   print (no room in its serial buffer); NaN without END
%     layout        the START line's field layout (1)
%     firmware      the version the robot ran then, from the upload times:
%                   fw_versions('runningAt', start) ("" = before the first upload
%                   fw_versions knows, 26 Nov 15:39:11; telemetry exists only
%                   from 70f999cd on, 27 Nov 13:59:14)
%     kind          "mano" (the right arm's phase was not idle in some line)
%                   or "bow" (only the climb ran: the "climb" command)
%     file          the file it came from
%     countsPerDeg  struct arm / climb: encoder counts per degree of THAT
%                   firmware version (fw_params; the climb gear changed on 27 Nov)
%     T             table, one row per data line:
%                     ms             the robot's millis() since START
%                     pc_s           pc_time - startPc, s (when the PC got the
%                                    line; it jitters by 10-150 ms)
%                     the 13 raw fields of AlzonaFirmware.telemetryFields()
%                     (ms is the first of them)
%                     arm_deg        armCnt / arm countsPerDeg   (0 = where the
%                                    arm was at power-on, + = up)
%                     armGoal_deg    armGoal10 / 10   (the arm's posTarget)
%                     armHoldI_pct   armHoldI10 / 10
%                     climb_deg      climbCnt / climb countsPerDeg  (0 = BOTTOM
%                                    switch, climbing = negative)
%                     climbHoldI_pct climbHoldI10 / 10
%                     top, bottom    the limit switches (true = pressed), from sw
%                                    (TOP 1 + BOTTOM 2)
%                     phaseName      rightSide.phase as words ("idle", "arm up", ...)
%                     mcName         manoClimb as words ("idle", "up", "top wait", "down")
%                   (armOut and climbOut are already in %.)
%     lines         the run's lines START..END as AlzonaFirmware.parseTelemetry
%                   gives them (t = pc_time, kind, text, fields, layout, skipped)

here = fileparts(mfilename('fullpath'));                           % ...\digital_twin\sim
if isempty(which('AlzonaFirmware')), addpath(fullfile(fileparts(here), 'fw')); end
if nargin < 1 || isempty(files)
    docs = fileparts(fileparts(fileparts(here)));                  % ...\Documents
    files = {fullfile(docs, 'alzona-final', 'static', 'telemetry.csv')};
end
if ischar(files) || isstring(files), files = cellstr(files); end
if nargin < 2, opts = struct(); end
if ~isfield(opts, 'timeZone') || isempty(opts.timeZone), opts.timeZone = '+08:00'; end

phaseWords = ["idle" "elbow up" "arm up" "top pause" "elbow down" "arm settle" ...
              "servo up" "wrist turn" "wrist back" "servo back" "arm down" "climb wait"];   % enum SidePhase (118)
mcWords = ["idle" "up" "top wait" "down"];                                                 % MC_IDLE..MC_DOWN (1648)
names = AlzonaFirmware.telemetryFields();
Pcache = struct();

runs = struct('n', {}, 'startPc', {}, 'start', {}, 'endPc', {}, 'endAt', {}, 'complete', {}, ...
    'skipped', {}, 'layout', {}, 'firmware', {}, 'kind', {}, 'file', {}, 'countsPerDeg', {}, ...
    'T', {}, 'lines', {});
for fi = 1:numel(files)
    file = char(files{fi});
    if ~isfile(file)
        error('read_telemetry:noFile', 'Telemetry file not found: %s', file);
    end
    L = strip(readlines(file, 'EmptyLineRule', 'skip'));
    if ~isempty(L) && startsWith(L(1), "pc_time"), L = L(2:end); end   % the header "pc_time,fields"
    ok = contains(L, ",");
    L = L(ok);
    pc = str2double(extractBefore(L, ","));
    L = L(~isnan(pc));  pc = pc(~isnan(pc));
    A = AlzonaFirmware.parseTelemetry(extractAfter(L, ","), pc);
    starts = find(A.kind == "START");
    for s = starts.'
        % the run: from its START to its END, or to the next START / the file's end
        nextStart = starts(find(starts > s, 1));
        if isempty(nextStart), stop = height(A); else, stop = nextStart - 1; end
        e = find(A.kind(s + 1:stop) == "END", 1) + s;
        if ~isempty(e), stop = e; end
        R = A(s:stop, :);
        if any(abs([runs.startPc] - R.t(1)) < 0.0005), continue; end   % already read from another file
        r = struct();
        r.n = 0;
        r.startPc = R.t(1);
        r.start = pcTime(r.startPc, opts.timeZone);
        r.complete = ~isempty(e);
        if r.complete
            r.endPc = R.t(end);  r.endAt = pcTime(r.endPc, opts.timeZone);  r.skipped = R.skipped(end);
        else
            r.endPc = NaN;  r.endAt = NaT;  r.skipped = NaN;
        end
        r.layout = R.layout(1);
        r.firmware = fw_versions('runningAt', r.start);
        D = R(R.kind == "DATA", :);
        D = D(all(~isnan(D{:, names}), 2), :);              % a damaged line is left out
        if any(D.phase ~= 0), r.kind = "mano"; else, r.kind = "bow"; end
        r.file = string(file);
        % counts per degree of THAT firmware (the climb gear changed on 27 Nov)
        if strlength(r.firmware) > 0
            key = "v" + r.firmware;
            if ~isfield(Pcache, key), Pcache.(key) = fw_params(r.firmware); end
            P = Pcache.(key);
            r.countsPerDeg = struct('arm', double(P.R_COUNTS_PER_DEG), 'climb', double(P.C_COUNTS_PER_DEG));
        else
            r.countsPerDeg = struct('arm', NaN, 'climb', NaN);
        end
        T = table(D.ms, D.t - r.startPc, 'VariableNames', {'ms', 'pc_s'});
        for f = 2:numel(names)
            T.(names{f}) = D.(names{f});
        end
        T.arm_deg        = T.armCnt / r.countsPerDeg.arm;
        T.armGoal_deg    = T.armGoal10 / 10;
        T.armHoldI_pct   = T.armHoldI10 / 10;
        T.climb_deg      = T.climbCnt / r.countsPerDeg.climb;
        T.climbHoldI_pct = T.climbHoldI10 / 10;
        T.top            = bitand(T.sw, 1) > 0;
        T.bottom         = bitand(T.sw, 2) > 0;
        T.phaseName      = wordOf(phaseWords, T.phase);
        T.mcName         = wordOf(mcWords, T.mc);
        r.T = T;
        r.lines = R;
        runs(end + 1) = r; %#ok<AGROW>
    end
end
[~, order] = sort([runs.startPc]);
runs = runs(order);
for i = 1:numel(runs)
    runs(i).n = i;
end
end


% =====================================================================
function t = pcTime(posix, zone)
% POSIX seconds -> the robot PC's clock, as a datetime without a time zone
t = datetime(posix, 'ConvertFrom', 'posixtime', 'TimeZone', zone);
t.TimeZone = '';
t.Format = 'yyyy-MM-dd HH:mm:ss.SSS';
end

function w = wordOf(words, v)
% an enum value as its word ("?" for a value the firmware does not have)
w = repmat("?", size(v));
ok = v >= 0 & v < numel(words) & v == fix(v);
w(ok) = words(v(ok) + 1);
end
