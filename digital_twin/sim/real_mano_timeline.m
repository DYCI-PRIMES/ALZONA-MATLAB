function [C, manos] = real_mano_timeline(twins, opts)
%REAL_MANO_TIMELINE  The robot's real manos (from arduino.log) next to the twin's, event by event.
%   [C, manos] = real_mano_timeline()
%       reads the log, runs the nominal twin (run_twin) and compares.
%   [C, manos] = real_mano_timeline(twins)
%       twins = one run_twin output, or a struct whose fields are run_twin
%       outputs, e.g. struct('nominal', out1, 'climbBlocked', out2).
%       Each one becomes a column of C. They must all run the SAME firmware
%       version (out.info.fwId).
%   [C, manos] = real_mano_timeline(twins, opts)
%       opts.logFile   the robot log (default alzona-final/static/arduino.log)
%       opts.from      only manos at or after this time (default: the first
%                      known upload, 26 Nov 15:39:11)
%       opts.to        only manos before this time (default NaT = no end)
%       opts.firmware  only manos that ran this firmware version (default: the
%                      version the twins run). "any" = do not check.
%       opts.csvFile   also write C to this CSV file ('' = do not write)
%
%   THE LOG
%     The robot's website writes every line the Arduino prints as
%       "YYYY-MM-DD HH:MM:SS  text"
%     The time is the PC's clock in WHOLE SECONDS, so a real time after the
%     mano start is only known to +/- 1 s: a real "3 s" means anything from
%     2 to 4 s. A twin time is CONSISTENT with it when it is less than 1 s
%     away. That is all a match means: it cannot tell 2.01 s from 2.9 s.
%
%   WHICH MANOS
%     1. Its FIRMWARE: the version the robot was RUNNING when the mano
%        started, fw_versions('runningAt', start) = the newest version
%        UPLOADED at or before then (fw_versions.m, column uploadedAt; the
%        upload times come from the backend's reconnects in arduino.log).
%        (Before 28 Nov this used the times the .ino was SAVED, which are a
%        few minutes earlier than the uploads: a mano in between was given
%        a version the robot did not have yet.)
%        A mano is used only when that version is the twins' version
%        (opts.firmware), so the twin is never compared with a robot that
%        ran other code.
%     2. Every line of the mano that the arm/climb/mano code prints (it
%        starts with "MANO", "> Right", "> Climb", "CLIMB", "! TOP", ...)
%        must be a text THAT firmware prints: a line of the catalogue in
%        mano_events.m whose F("...") pieces are in that version's pinned
%        .ino (mano_events('printedBy', ...)). A mano with an unknown line
%        is NOT used. (A version with no pinned copy cannot be checked: its
%        manos are only used with opts.firmware = "any", against the whole
%        catalogue.)
%     3. Its WINDOW: the lines up to the longest that firmware's mano can
%        last (mano_events('window', P): 60 s with the 35 s / 20 s climb
%        time-outs, 125 s with the 60 s / 60 s ones of 70f999cd on).
%
%   OUTPUT
%     C      table, one row per (used real mano, catalogue event):
%              mano           start time of the real mano (text)
%              firmware       the firmware version it ran (fw_versions.m)
%              event          event name (mano_events.m)
%              firmware_line  line that prints it, in the twin's default .ino
%              real_s         time after "MANO: arm up", whole s (NaN = did not happen)
%              <twin>_s       the twin's time, s (NaN = did not happen)
%              <twin>_diff_s  twin - real, s, rounded to 0.1 s (the real time
%                             is only known to +/- 1 s)
%              <twin>_agree   "match" (both happened, < 1 s apart),
%                             "both absent" (neither happened: they agree),
%                             "differs" (both happened, >= 1 s apart),
%                             "real only" / "twin only" (one happened)
%              <twin>_match   true for "match" and "both absent"
%     manos  struct array, one per mano found between opts.from and opts.to:
%              start, firmware, used, why, unknownLines, lines (table rel_s /
%              text), events

if nargin < 2, opts = struct(); end
here = fileparts(mfilename('fullpath'));
docs = fileparts(fileparts(fileparts(here)));                % ...\Documents
V = fw_versions();
if ~isfield(opts, 'logFile') || isempty(opts.logFile)
    opts.logFile = fullfile(docs, 'alzona-final', 'static', 'arduino.log');
end
if ~isfield(opts, 'from') || isempty(opts.from) || isnat(opts.from)
    opts.from = min(V.uploadedAt);                           % the first known upload (NaT ignored)
end
if ~isfield(opts, 'to') || isempty(opts.to), opts.to = NaT; end
if ~isfield(opts, 'csvFile'), opts.csvFile = ''; end
if nargin < 1 || isempty(twins)
    twins = struct('nominal', run_twin());
elseif isfield(twins, 'ts')                                  % a single run_twin output
    twins = struct(matlab.lang.makeValidName(char(twins.opts.label)), twins);
end
twinNames = fieldnames(twins);

% ---- 0. which firmware do the twins run? (they must agree)
ids = strings(numel(twinNames), 1);
for j = 1:numel(twinNames)
    ids(j) = string(twins.(twinNames{j}).info.fwId);
end
if any(ids ~= ids(1))
    error('real_mano_timeline:mixedFirmware', ...
        'The twins run different firmware (%s). Compare one version at a time.', strjoin(unique(ids), ', '));
end
if ~isfield(opts, 'firmware') || isempty(opts.firmware), opts.firmware = ids(1); end
opts.firmware = string(opts.firmware);

% ---- 1. read the log: "YYYY-MM-DD HH:MM:SS  text"
raw = splitlines(string(fileread(opts.logFile)));
tok = regexp(raw, '^(\d{4}-\d{2}-\d{2} \d{2}:\d{2}:\d{2})  (.*?)\r?$', 'tokens', 'once');
ok = ~cellfun(@isempty, tok);
tok = vertcat(tok{ok});
when = datetime(tok(:, 1), 'InputFormat', 'yyyy-MM-dd HH:mm:ss');
text = tok(:, 2);
keep = when >= opts.from;
if ~isnat(opts.to), keep = keep & when < opts.to; end
when = when(keep);
text = text(keep);
secs = seconds(when - opts.from);                            % seconds since opts.from

% ---- 2. each mano: its firmware, its lines, the text check, its events
[~, known] = mano_events();
starts = find(text == known.pattern(known.event == "mano start"));
manos = struct('start', {}, 'firmware', {}, 'used', {}, 'why', {}, 'unknownLines', {}, ...
    'lines', {}, 'events', {});
domain = "^(MANO|! MANO|> Right|> Climb|Right arm|! Right|! Climb|CLIMB|! CLIMB|! TOP|! BOTTOM|STOP -|DONE -|!!! |Busy - the mano)";
cache = struct();                                            % per version: which rows it prints, its window
for i = starts.'
    fw = fw_versions('runningAt', when(i));
    [rowsOk, window] = versionFacts(fw);                     % texts this firmware prints, its longest mano
    [E, ~, win] = mano_events(secs, text, secs(i), window);
    lines = text(win);
    mine = ~cellfun(@isempty, regexp(cellstr(lines), domain, 'once'));
    known1 = false(size(lines));
    for p = known.pattern(rowsOk).'
        known1 = known1 | ~cellfun(@isempty, regexp(cellstr(lines), ...
            "^" + regexptranslate('wildcard', char(p)) + "$", 'once'));
    end
    unknown = lines(mine & ~known1);
    m.start = when(i);
    m.firmware = fw;
    if strlength(fw) == 0
        m.why = "before every firmware version the twin knows";
    elseif opts.firmware ~= "any" && fw ~= opts.firmware
        m.why = "ran firmware " + fw + ", the twins run " + opts.firmware;
    elseif ~isempty(unknown)
        m.why = "prints lines this firmware does not have";
    else
        m.why = "";
    end
    m.used = strlength(m.why) == 0;
    m.unknownLines = unknown;
    m.lines = table(secs(win) - secs(i), lines, 'VariableNames', {'rel_s', 'text'});
    m.events = E;
    manos(end + 1) = m; %#ok<AGROW>
end

% ---- 3. the comparison table: every catalogue event of every used mano
twinEv = cell(numel(twinNames), 1);
for j = 1:numel(twinNames)
    twinEv{j} = twins.(twinNames{j}).events;
end
C = table();
for m = manos(:).'
    if ~m.used, continue; end
    E = m.events;
    n = height(E);
    rows = table();
    rows.mano = repmat(string(char(m.start, 'yyyy-MM-dd HH:mm:ss')), n, 1);
    rows.firmware = repmat(m.firmware, n, 1);
    rows.event = E.event;
    [~, where] = ismember(rows.event, known.event);
    rows.firmware_line = known.inoLine(where);
    rows.real_s = E.rel_s;
    for j = 1:numel(twinNames)
        nm = twinNames{j};
        tw = round(twinEv{j}.rel_s, 3);
        rows.([nm '_s']) = tw;
        rows.([nm '_diff_s']) = round(tw - rows.real_s, 1);
        [rows.([nm '_agree']), rows.([nm '_match'])] = agreement(rows.real_s, tw);
    end
    C = [C; rows]; %#ok<AGROW>
end

if ~isempty(opts.csvFile)
    folder = fileparts(opts.csvFile);
    if strlength(string(folder)) > 0 && ~isfolder(folder), mkdir(folder); end
    writetable(C, opts.csvFile);
end

    function [rowsOk, window] = versionFacts(id)
        % Which catalogue rows firmware id can print (from its pinned .ino)
        % and how long its mano can last. Worked out once per version.
        key = "v" + id;
        if strlength(id) == 0, key = "none"; end
        if ~isfield(cache, key)
            f.rowsOk = true(height(known), 1);               % no copy: the whole catalogue
            f.window = 60;                                   % and the old 35 + 3 + 20 + 2 s
            if strlength(id) > 0
                row = V(V.id == id, :);
                if strlength(row.file) > 0 && isfile(row.file)
                    f.rowsOk = mano_events('printedBy', fileread(row.file, 'Encoding', 'UTF-8'));
                    f.window = mano_events('window', fw_params(id));
                end
            end
            cache.(key) = f;
        end
        rowsOk = cache.(key).rowsOk;
        window = cache.(key).window;
    end
end




function [word, ok] = agreement(real, twin)
% Three ways to agree or not: both happened (close or not), neither
% happened, or only one of them did.
word = strings(size(real));
bothThere = ~isnan(real) & ~isnan(twin);
close = bothThere & abs(twin - real) < 1;
word(close) = "match";
word(bothThere & ~close) = "differs";
word(isnan(real) & isnan(twin)) = "both absent";
word(~isnan(real) & isnan(twin)) = "real only";
word(isnan(real) & ~isnan(twin)) = "twin only";
ok = word == "match" | word == "both absent";
end
