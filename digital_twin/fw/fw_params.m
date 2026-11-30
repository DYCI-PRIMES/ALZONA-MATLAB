function P = fw_params(source, txt)
%FW_PARAMS  Read the firmware's numbers straight out of the robot's .ino file.
%
%   The digital twin must use EXACTLY the numbers the robot uses. So we do
%   not copy them by hand: this function opens the Arduino program
%   (wro_puertorico.ino) and finds every constant with a text search
%   (a "regular expression"). If the team changes a number in the .ino,
%   the twin changes with it. The .ino is the single source of truth.
%
%   P = fw_params()               reads the twin's DEFAULT firmware: the pinned
%                                 copy spec/firmware/wro_puertorico_<id>.ino of
%                                 the version the robot runs (fw_versions('default'))
%   P = fw_params('dc737298')     reads the pinned copy of that version (see fw_versions)
%   P = fw_params('live')         reads the robot's live .ino in alzona-final
%                                 (it may be newer than anything the twin models:
%                                 AlzonaFirmware then refuses it, see its options)
%   P = fw_params(inoFile)        reads another copy of it
%   P = fw_params('-text', txt)   reads firmware text that is already in memory
%                                 (the tests use this to try a broken file)
%   h = fw_params('-sha256', file)  only the SHA-256 of a file (text, 64 hex digits)
%
%   WHY A PINNED COPY: the team edits the .ino often (four times on 27 Nov).
%   The replica's logic is checked line by line against ONE text, so the
%   numbers must come from that same text, never from a newer file.
%
%   What you get back:
%     P.<NAME>        the value. Arduino "float" constants come back as
%                     single() (the Mega's float is 32 bits), whole numbers
%                     as double, true/false as logical.
%     P.line.<NAME>   the .ino line the value was read from
%     P.type.<NAME>   the C type written in the .ino (float, int, ...)
%     P.motor.left / .right / .climb   one row of the Motor table (532-537):
%                     name, letter, id, chFwd, chRev, invert, encInvert,
%                     countsPerDeg (single), minDeg, maxDeg (single)
%     P.R_COUNTS_PER_DEG, P.C_COUNTS_PER_DEG, P.L_COUNTS_PER_DEG  (single)
%     P.R_DEG_PER_COUNT,  P.C_DEG_PER_COUNT                         (double, for people)
%     P.servoObj.<name>  each Servo object: pin, minUs, maxUs (from its attach())
%     P.manoServos    the mano servo table (1592-1597): servoName, pin, rest, up
%     P.rightSide     upDeg and rest of the right ServoSide (1717)
%     P.SidePhase / P.ArmPhase   the enum values (116, 118)
%     P.helpLines     the text printHelp() prints (2580-2604)
%     P.file, P.sha256  which file was read
%     P.fwId          its id in fw_versions ("" = a version the twin does not know)
%     P.textHasBow    true when the text has the 27 Nov bow (bool bowAlone, 1571):
%                     AlzonaFirmware checks it against fw_versions
%     P.textSpeedLimit  "none" / "up" / "updown": the yuko's speed limit (850-884)
%     P.textPowerCap    "none" / "cap" / "capUp" / "capHold": the climb's power cap (901-913)
%     P.textTelemetry   true when telemetryService() is in the text (2968)
%                     (the same three are columns of fw_versions; AlzonaFirmware
%                     checks that the table and the text agree)
%     P.C_GEAR_STAGES how many cartridges C_GEAR_RATIO multiplies (line 440)
%     Only in texts with the speed limit (4fae5dc7 on), read from updatePosition:
%       P.C_RATE_MS, P.C_MAX_DEG_S, P.C_EASE (851-854), P.C_RATE_RESTART (the 4
%       of "4L * C_RATE_MS", 858), P.C_MAX_COUNTS_DIV / _ADD (the 1000.0 and 0.5
%       of line 853) and, for people, P.C_MAX_COUNTS (counts per C_RATE_MS)
%     Only in texts with telemetry (19f75294 on): P.TEL_MS (2956),
%       P.TEL_BUF_SIZE (char buf[64], 2970), P.TEL_LAYOUT (the 1 of "T,START,1")
%     P.MANO_CLIMB_UP_MSG, P.MANO_CLIMB_DOWN_MSG   the bow's time-out texts
%                     ("no TOP switch (D15) in 60 s - going down in 3 s", 1891, 1910)
%
%   If a constant cannot be found, it stops with the error identifier
%   'fw_params:missingConstant' and says which one.

% ------------------------------------------------------------------
% 1) Get the text of the firmware
% ------------------------------------------------------------------
if nargin >= 1 && (ischar(source) || isstring(source)) && strcmp(char(source), '-sha256')
    fid = fopen(char(txt), 'r');                  % fw_params('-sha256', file): the fingerprint only
    if fid < 0, error('fw_params:noFile', 'Firmware file not found: %s', char(txt)); end
    bytes = fread(fid, [1 Inf], '*uint8');
    fclose(fid);
    P = sha256Hex(bytes);
    return
end
if nargin >= 1 && (ischar(source) || isstring(source)) && strcmp(char(source), '-text')
    raw  = char(txt);
    file = '<text>';
    bytes = unicode2native(raw, 'UTF-8');
else
    if nargin < 1 || isempty(source) || strlength(string(source)) == 0   % '' or "" or []
        source = fw_versions('default');                         % the pinned default
    end
    source = string(source);
    if source == "live"
        source = fw_versions('liveFile');                        % the robot's .ino on disk
    elseif ~isfile(source) && ~isempty(regexp(source, '^[0-9a-fA-F]{8,64}$', 'once'))
        row = fw_versions(source);                               % a version id or hash
        if strlength(row.file) == 0
            error('fw_params:noCopy', 'There is no pinned copy of firmware %s (see fw_versions.m).', row.id);
        end
        source = row.file;
    end
    file = char(source);
    if ~isfile(file)
        error('fw_params:noFile', 'Firmware file not found: %s', file);
    end
    fid = fopen(file, 'r');
    bytes = fread(fid, [1 Inf], '*uint8');     % the exact bytes: the hash needs them
    fclose(fid);
    raw = fileread(file, 'Encoding', 'UTF-8'); % the same file as text
    % (fileread with an encoding replaces native2unicode(bytes), which
    %  Code Analyzer flags (N2UNI) and the repo's "buildtool check" rejects.)
end
raw = strrep(raw, sprintf('\r\n'), newline);   % Windows line ends -> \n
raw = strrep(raw, sprintf('\r'), newline);

P = struct();
P.file   = file;
P.sha256 = sha256Hex(bytes);                   % of the file exactly as it is on disk
P.fwId   = "";                                 % which known version (fw_versions.m)
V = fw_versions();
k = find(arrayfun(@(s) startsWith(string(P.sha256), s), V.sha256), 1);   % a full hash, or the known start of one
if ~isempty(k), P.fwId = V.id(k); end

% Remove the comments (but keep every newline, so line numbers stay right).
% Otherwise a number mentioned in a comment could be picked up by mistake.
code = stripComments(raw);
lines = regexp(code, '\n', 'split');
% The 27 Nov bow: "climb" runs the mano's bow (bool bowAlone, dc737298 line 1571).
P.textHasBow = ~isempty(regexp(code, '\<bool\s+bowAlone\s*=', 'once'));
% The climb law of 27 Nov afternoon (fw_versions.m has the same three columns;
% AlzonaFirmware checks that the table and the text agree):
%   speedLimit  the yuko's speed limit in updatePosition (2282fbf3 lines 850-884):
%               "none", "up" (4fae5dc7: if (&m == &climbMotor && err < 0)) or
%               "updown" (70f999cd on: if (&m == &climbMotor))
%   powerCap    the climb's power cap (2282fbf3 lines 901-913): "none", "cap"
%               (0079d570), "capUp" (2282fbf3: int upCap) or "capHold" (7057ae73:
%               a stalled climb going UP holds instead of stopping)
%   telemetry   void telemetryService(...) is in the text (19f75294 on)
if ~isempty(regexp(code, 'if\s*\(\s*&m\s*==\s*&climbMotor\s*&&\s*err\s*<\s*0\s*\)\s*\{\s*const\s+uint16_t\s+C_RATE_MS\>', 'once'))
    P.textSpeedLimit = "up";
elseif ~isempty(regexp(code, 'if\s*\(\s*&m\s*==\s*&climbMotor\s*\)\s*\{\s*const\s+uint16_t\s+C_RATE_MS\>', 'once'))
    P.textSpeedLimit = "updown";
else
    P.textSpeedLimit = "none";
end
if isempty(regexp(code, '\<int\s+fullOut\s*=\s*HOLD_MAX_SPEED\s*;', 'once'))
    P.textPowerCap = "none";
elseif isempty(regexp(code, '\<int\s+upCap\s*=', 'once'))
    P.textPowerCap = "cap";
elseif ~contains(code, '"! CLIMB: not moving at its power cap - holding here"')
    P.textPowerCap = "capUp";
else
    P.textPowerCap = "capHold";
end
P.textTelemetry = ~isempty(regexp(code, '\<void\s+telemetryService\s*\(', 'once'));

% ------------------------------------------------------------------
% 2) Named constants and global variables (declarations at the left margin)
% ------------------------------------------------------------------
names = { ...
    'ARM_INITIAL_DEG', 'R_START_DEG', 'MANO_TARGET_DEG', 'MANO_ARM_SPEED', ...
    'MANO_ARM_UP_DEG_S', 'MANO_ARM_DOWN_DEG_S', 'MANO_ELBOW_FROM_DEG', 'MANO_LEAD_DEG', ...
    'MANO_LAG_MS', 'U_RIGHT_DEG', 'U_LEFT_DEG', ...
    'defaultSpeed', 'returnSpeed', 'rampStep', 'REPETITIONS', 'HOLD_MS', 'JOG_DEG', 'W_KEY_ANGLE', ...
    'L_TARGET_OFFSET', 'R_TARGET_OFFSET', 'L_MIN_DEG', 'L_MAX_DEG', 'R_MIN_DEG', 'R_MAX_DEG', ...
    'limitsOn', 'L_MOTOR_INVERT', 'L_ENCODER_INVERT', 'R_MOTOR_INVERT', 'R_ENCODER_INVERT', ...
    'climbSpeed', 'climbReturnSpeed', 'CLIMB_RUN_DEG', 'C_TARGET_OFFSET', 'C_MIN_DEG', 'C_MAX_DEG', ...
    'C_ENC_SILENT_MS', 'SWITCH_SURE', 'SWITCH_BACKOFF_DEG', 'C_MOTOR_INVERT', 'C_ENCODER_INVERT', ...
    'LIMIT_TOP_PIN', 'LIMIT_BOTTOM_PIN', ...
    'ENCODER_CPR', 'L_GEAR_RATIO', 'R_GEAR_RATIO', 'C_GEAR_RATIO', ...
    'PWM_STEPS', 'RAMP_INTERVAL_MS', 'POS_KP', 'POS_MIN_SPEED', 'POS_TOLERANCE', ...
    'HOLD_KP', 'HOLD_KI', 'HOLD_I_ZONE', 'HOLD_STUCK_MS', 'HOLD_MAX_SPEED', 'POS_RUNAWAY_DEG', ...
    'POS_STALL_MS', 'ENC_SILENT_OUT', 'ENC_SILENT_MS', 'C_PROGRESS_COUNTS', ...
    'MANO_HOLD_MAX', 'LIMIT_HOLD_MARGIN', ...
    'MANO_TOP_PAUSE_MS', 'MANO_CLIMB_TOP_MS', 'MANO_CLIMB_UP_MAX_MS', 'MANO_CLIMB_DOWN_MAX_MS', ...
    'MC_IDLE', 'MC_UP', 'MC_TOP_WAIT', 'MC_DOWN', ...
    'LEFT_SERVO_PIN', 'LEFT_REST_ANGLE', 'RIGHT_SERVO_PIN', 'RIGHT_ELBOW_ON', ...
    'RIGHT_SERVO_MIN_US', 'RIGHT_REST_ANGLE', 'RIGHT_ACTION_ANGLE', 'MANO_ELBOW_ANGLE', ...
    'RIGHT_ELBOW_PIN', 'RIGHT_WRIST_PIN', 'MANO_WRIST_ANGLE', ...
    'WRIST_SERVO_PIN', 'WRIST_REST_ANGLE', 'WRIST_ACTION_ANGLE', ...
    'MANO_ELBOW', 'MANO_WRIST', 'MANO_D27', 'MANO_SWEEP_MS', 'MANO_SWEEP_BACK_MS', ...
    'LINE_TIMEOUT_MS', 'speedSet'};

P.line = struct();
P.type = struct();
for i = 1:numel(names)
    P = getConst(names{i}, P, lines);
end

% ------------------------------------------------------------------
% 3) Numbers written straight into the code (no name). Each pattern is the
%    exact piece of C code; the number in (...) is read out.
% ------------------------------------------------------------------
lit = { ...
  % name                      kind     C code pattern
  'CLIMB_BOTTOM_WINDOW_DEG', 'float', 'climbOnBottom\s*=\s*goingDown\s*\|\|\s*!m\.posMode\s*\|\|\s*fabs\(here\)\s*<\s*([0-9.]+)'   % 684
  'CLIMB_REST_WINDOW_DEG',   'float', 'fabs\(motorAngle\(climbMotor\)\)\s*<\s*([0-9.]+)'                                          % 996
  'MANO_PROGRESS_DEG',       'float', 'fabs\(here\s*-\s*manoLastAngle\)\s*>=\s*([0-9.]+)'                                         % 1702
  'MANO_LAG_GAP_DEG',        'float', 'fabs\(target\s*-\s*here\)\s*>\s*([0-9.]+)'                                                 % 1703
  'MANO_RAMP_EXTRA_MS',      'int',   'dt\s*>\s*rampMs\s*\+\s*([0-9]+)'                                                           % 1709
  'MANO_END_TOL_FACTOR',     'int',   'fabs\(manoRampTo\s*-\s*here\)\s*<=\s*([0-9]+)\s*\*\s*POS_TOLERANCE'                        % 1709
  'MANO_ADV_DIVISOR',        'float', 'manoRampRate\s*\*\s*tick\s*/\s*([0-9.]+)'                                                  % 1693
  'MANO_RAMPMS_FACTOR',      'float', 'fabs\(dist\)\s*/\s*manoRampRate\s*\*\s*([0-9.]+)'                                          % 1708
  'SILENT_COUNT_BAND',       'int',   'labs\(count\s*-\s*m\.moveStartCount\)\s*<=\s*([0-9]+)'                                     % 838
  'MANO_SILENT_COUNT_BAND',  'int',   'labs\(readCount\(a\)\s*-\s*a\.moveStartCount\)\s*<=\s*([0-9]+)'                            % 1681
  'SWITCH_SAMPLES_MAX',      'int',   'topSamples\s*<\s*([0-9]+)\s*\?'                                                            % 671
  'LINE_BUF_SIZE',           'int',   'char\s+lineBuf\[([0-9]+)\]'                                                                % 2576
  };
for i = 1:size(lit, 1)
    [tok, ln] = findPattern(code, lit{i, 3});
    if isempty(tok)
        error('fw_params:missingConstant', ...
            'Cannot find the code literal %s (pattern %s) in the firmware.', lit{i, 1}, lit{i, 3});
    end
    v = str2double(tok);
    if strcmp(lit{i, 2}, 'float'), v = single(v); end
    P.(lit{i, 1}) = v;
    P.line.(lit{i, 1}) = ln;
    P.type.(lit{i, 1}) = ['literal ' lit{i, 2}];
end

% ------------------------------------------------------------------
% 4) The three Motor structs (532-537). Field 8 is countsPerDeg.
% ------------------------------------------------------------------
motorVars = {'left', 'leftMotor'; 'right', 'rightMotor'; 'climb', 'climbMotor'};
for i = 1:size(motorVars, 1)
    [tok, ln] = findPattern(code, ['Motor\s+' motorVars{i, 2} '\s*=\s*\{([^}]*)\}']);
    if isempty(tok)
        error('fw_params:missingConstant', 'Cannot find "Motor %s = { ... }" in the firmware.', motorVars{i, 2});
    end
    f = strtrim(strsplit(tok, ','));
    m = struct();
    m.name      = regexprep(f{1}, '^"|"$', '');
    m.letter    = regexprep(f{2}, '^''|''$', '');
    m.id        = evalExpr(f{3}, 'int', P);
    m.chFwd     = evalExpr(f{4}, 'int', P);
    m.chRev     = evalExpr(f{5}, 'int', P);
    m.invert    = logical(evalExpr(f{6}, 'bool', P));
    m.encInvert = logical(evalExpr(f{7}, 'bool', P));
    m.countsPerDeg = evalExpr(f{8}, 'float', P);    % ENCODER_CPR * X_GEAR_RATIO / 360.0, in float
    m.minDeg    = evalExpr(f{9}, 'float', P);
    m.maxDeg    = evalExpr(f{10}, 'float', P);
    m.line      = ln;
    P.motor.(motorVars{i, 1}) = m;
end
P.L_COUNTS_PER_DEG = P.motor.left.countsPerDeg;
P.R_COUNTS_PER_DEG = P.motor.right.countsPerDeg;
P.C_COUNTS_PER_DEG = P.motor.climb.countsPerDeg;
P.R_DEG_PER_COUNT  = 1 / double(P.R_COUNTS_PER_DEG);
P.C_DEG_PER_COUNT  = 1 / double(P.C_COUNTS_PER_DEG);
% How many gearbox cartridges the climb has: one "(teeth / teeth)" factor
% each in C_GEAR_RATIO (line 440). 5:1 + 5:1 -> 2, 3:1 + 4:1 + 5:1 -> 3.
% (run_twin gives the plant the same gearbox as the firmware.)
gearText = regexp(lines{P.line.C_GEAR_RATIO}, 'C_GEAR_RATIO\s*=\s*([^;]*);', 'tokens', 'once');
P.C_GEAR_STAGES = numel(regexp(gearText{1}, '/', 'match'));

% ------------------------------------------------------------------
% 4b) The climb law of 27 Nov afternoon (only in the texts that have it)
% ------------------------------------------------------------------
if P.textSpeedLimit ~= "none"
    % the speed limit's constants, declared inside updatePosition (851-854)
    for nm = {'C_RATE_MS', 'C_MAX_DEG_S', 'C_EASE'}
        P = getConst(nm{1}, P, lines);
    end
    % const long C_MAX_COUNTS = (long)(C_MAX_DEG_S * m.countsPerDeg * C_RATE_MS / 1000.0 + 0.5);  (853)
    pat = ['C_MAX_COUNTS\s*=\s*\(long\)\(\s*C_MAX_DEG_S\s*\*\s*m\.countsPerDeg\s*\*\s*C_RATE_MS' ...
           '\s*/\s*([0-9.]+)\s*\+\s*([0-9.]+)\s*\)\s*;'];
    [t, s] = regexp(code, pat, 'tokens', 'start', 'once');
    if isempty(t)
        error('fw_params:missingConstant', 'Cannot find the C_MAX_COUNTS formula (line 853) in the firmware.');
    end
    P.C_MAX_COUNTS_DIV = single(str2double(t{1}));          % 1000.0 (a float on the Mega)
    P.C_MAX_COUNTS_ADD = single(str2double(t{2}));          % 0.5
    P.line.C_MAX_COUNTS = 1 + sum(code(1:s) == newline);
    P.type.C_MAX_COUNTS = 'const long (in updatePosition)';
    % if (rateRun != m.moveStartCount || (long)(now - rateAt) > 4L * C_RATE_MS)  (858)
    [tok, ln] = findPattern(code, '\(long\)\(\s*now\s*-\s*rateAt\s*\)\s*>\s*([0-9]+)L\s*\*\s*C_RATE_MS');
    if isempty(tok)
        error('fw_params:missingConstant', 'Cannot find "(long)(now - rateAt) > 4L * C_RATE_MS" (line 858).');
    end
    P.C_RATE_RESTART = str2double(tok);                      % a gap of more than 4 windows starts again
    P.line.C_RATE_RESTART = ln;
    P.type.C_RATE_RESTART = 'literal long';
    % For people (the replica works it out the same way each time, 853):
    % the limit in encoder counts per C_RATE_MS, in 32-bit float, cut to a long.
    x = P.C_MAX_DEG_S * P.C_COUNTS_PER_DEG * single(P.C_RATE_MS) / P.C_MAX_COUNTS_DIV + P.C_MAX_COUNTS_ADD;
    P.C_MAX_COUNTS = double(fix(x));
end
if P.textTelemetry
    P = getConst('TEL_MS', P, lines);                        % (2956) one line every 50 ms
    [tok, ln] = findPattern(code, 'manoClimb\s*!=\s*MC_IDLE\s*;\s*char\s+buf\[([0-9]+)\]');
    if isempty(tok)
        error('fw_params:missingConstant', 'Cannot find "char buf[..]" in telemetryService (line 2970).');
    end
    P.TEL_BUF_SIZE = str2double(tok);                        % char buf[64]
    P.line.TEL_BUF_SIZE = ln;
    P.type.TEL_BUF_SIZE = 'literal int';
    [tok, ln] = findPattern(code, '"T,START,([0-9]+)"');
    if isempty(tok)
        error('fw_params:missingConstant', 'Cannot find "T,START,<layout>" in telemetryService (line 2979).');
    end
    P.TEL_LAYOUT = str2double(tok);                          % 1 = the field layout of 2946
    P.line.TEL_LAYOUT = ln;
    P.type.TEL_LAYOUT = 'literal int';
end

% ------------------------------------------------------------------
% 5) Servos: every "<name>.attach(pin[, min, max])" (2536-2552).
%    Servo library defaults (Servo.h, not in the .ino): 544 / 2400 us.
% ------------------------------------------------------------------
P.SERVO_LIB_MIN_PULSE_WIDTH = 544;     % MIN_PULSE_WIDTH in Servo.h
P.SERVO_LIB_MAX_PULSE_WIDTH = 2400;    % MAX_PULSE_WIDTH in Servo.h
P.SERVO_LIB_DEFAULT_PULSE   = 1500;    % DEFAULT_PULSE_WIDTH in Servo.h
servoNames = {'leftServo', 'rightServo', 'rightElbowServo', 'rightWristServo', 'wristServo'};
for i = 1:numel(servoNames)
    nm = servoNames{i};
    [tok, ln] = findPattern(code, ['\<' nm '\.attach\(([^)]*)\)']);
    if isempty(tok)
        error('fw_params:missingConstant', 'Cannot find "%s.attach(...)" in the firmware.', nm);
    end
    a = strtrim(strsplit(tok, ','));
    s = struct('pin', evalExpr(a{1}, 'int', P), ...
               'minUs', P.SERVO_LIB_MIN_PULSE_WIDTH, 'maxUs', P.SERVO_LIB_MAX_PULSE_WIDTH, 'line', ln);
    if numel(a) >= 3
        s.minUs = evalExpr(a{2}, 'int', P);
        s.maxUs = evalExpr(a{3}, 'int', P);
    end
    P.servoObj.(nm) = s;
end
P.RIGHT_SERVO_MAX_US = P.servoObj.rightServo.maxUs;       % the 2400 literal at 2523

% The mano servo table (1592-1597): { &servo, rest, up, holdMs }
[tok, ln] = findPattern(code, 'ArmServo\s+manoServos\[\]\s*=\s*\{(.*?)\};');
if isempty(tok)
    error('fw_params:missingConstant', 'Cannot find the manoServos[] table in the firmware.');
end
rows = regexp(tok, '\{\s*&(\w+)\s*,\s*([^,]+?)\s*,\s*([^,]+?)\s*,\s*([^,}]+?)\s*\}', 'tokens');
if numel(rows) ~= 3
    error('fw_params:missingConstant', 'The manoServos[] table should have 3 rows, found %d.', numel(rows));
end
for i = 1:3
    r = rows{i};
    P.manoServos(i).servoName = r{1};
    P.manoServos(i).pin  = P.servoObj.(r{1}).pin;
    P.manoServos(i).rest = evalExpr(r{2}, 'int', P);
    P.manoServos(i).up   = evalExpr(r{3}, 'int', P);
end
P.line.manoServos = ln;

% The right ServoSide (1717): { servo, arm, upDeg, rest, action, phase, mark, isRight, wrist }
[tok, ln] = findPattern(code, 'ServoSide\s+rightSide\s*=\s*\{([^}]*)\}');
if isempty(tok)
    error('fw_params:missingConstant', 'Cannot find "ServoSide rightSide = { ... }" in the firmware.');
end
f = strtrim(strsplit(tok, ','));
P.rightSide.upDeg = evalExpr(f{3}, 'float', P);
P.rightSide.rest  = evalExpr(f{4}, 'int', P);
P.line.rightSide  = ln;

% ------------------------------------------------------------------
% 6) The enums (116, 118): the value of each name is its position, from 0
% ------------------------------------------------------------------
P.SidePhase = readEnum(code, 'SidePhase');
P.ArmPhase  = readEnum(code, 'ArmPhase');

% ------------------------------------------------------------------
% 7) The help text (printHelp, 2580-2604) - setup() prints it at boot
% ------------------------------------------------------------------
tok = findPattern(code, 'void\s+printHelp\(\)\s*\{(.*?)\n\}');
if isempty(tok)
    error('fw_params:missingConstant', 'Cannot find printHelp() in the firmware.');
end
h = regexp(tok, 'F\("((?:[^"\\]|\\.)*)"\)', 'tokens');
P.helpLines = cellfun(@(c) unescapeC(c{1}), h, 'UniformOutput', false);

% ------------------------------------------------------------------
% 8) The bow's two time-out messages (manoClimbService, 2282fbf3 lines 1891
%    and 1910). Their text says the time ("in 35 s" / "in 20 s" up to
%    19f75294, "in 60 s" from 70f999cd on), so it is read from the .ino
%    like the help text. The 26 Nov firmware printed them as one whole
%    "! MANO: ..." text; since dc737298 it is "! " + bowWho() + this text.
% ------------------------------------------------------------------
msgs = {'MANO_CLIMB_UP_MSG',   'no TOP switch \(D15\) in [^"]*'
        'MANO_CLIMB_DOWN_MSG', 'no BOTTOM switch \(D14\) in [^"]*'};
for i = 1:size(msgs, 1)
    [tok, ln] = findPattern(code, ['F\("(?:! MANO: )?(' msgs{i, 2} ')"\)']);
    if isempty(tok)
        error('fw_params:missingConstant', 'Cannot find the message "%s" in the firmware.', msgs{i, 2});
    end
    P.(msgs{i, 1}) = tok;
    P.line.(msgs{i, 1}) = ln;
    P.type.(msgs{i, 1}) = 'F("...") text';
end
end


% =====================================================================
% Local helper functions
% =====================================================================

function P = getConst(name, P, lines)
% Find "<type> NAME = <expr>" at the start of a line and evaluate <expr>.
if isfield(P, name) && isfield(P.line, name), return; end
typeRe = '^\s*(?:const\s+)?(?<type>unsigned\s+long|unsigned\s+int|long|int|float|double|bool|u?int(?:8|16|32)_t)\s+(?<rest>.*)$';
found = {};
for ln = 1:numel(lines)
    L = lines{ln};
    if isempty(strfind(L, name)), continue; end %#ok<STREMP> fast pre-filter
    d = regexp(L, typeRe, 'names', 'once');
    if isempty(d), continue; end
    e = regexp(d.rest, ['(?<![\w])' name '\s*=\s*([^,;]+?)\s*[,;]'], 'tokens', 'once');
    if isempty(e), continue; end
    found(end+1, :) = {ln, d.type, e{1}}; %#ok<AGROW>
end
if isempty(found)
    error('fw_params:missingConstant', ...
        'Constant "%s" was not found in the firmware. Was it renamed or deleted?', name);
end
if size(found, 1) > 1
    error('fw_params:duplicateConstant', ...
        'Constant "%s" is declared %d times in the firmware (lines %s).', ...
        name, size(found, 1), mat2str([found{:, 1}]));
end
cType = regexprep(found{1, 2}, '\s+', ' ');
switch cType
    case {'float', 'double'}, kind = 'float';
    case 'bool',              kind = 'bool';
    otherwise,                kind = 'int';
end
% Make sure every constant used inside the expression is read first.
ids = regexp(found{1, 3}, '[A-Za-z_]\w*', 'match');
for i = 1:numel(ids)
    if ~any(strcmp(ids{i}, {'true', 'false'})) && ~(isfield(P, ids{i}) && isfield(P.line, ids{i}))
        P = getConst(ids{i}, P, lines);
    end
end
P.(name) = evalExpr(found{1, 3}, kind, P);
P.line.(name) = found{1, 1};
P.type.(name) = cType;
end

function v = evalExpr(expr, kind, P)
% Evaluate a small C expression (numbers, names, + - * / and brackets) the
% way avr-gcc does: float maths in 32-bit single precision (on the Mega
% "double" is also 32 bits), integer maths in whole numbers.
expr = strtrim(expr);
if any(strcmp(expr, {'true', 'false'}))
    v = strcmp(expr, 'true');
    return
end
if ~isempty(regexp(expr, '^"', 'once')) || ~isempty(regexp(expr, '^''', 'once'))
    error('fw_params:badExpression', 'Cannot evaluate a text value: %s', expr);
end
if ~isempty(regexp(expr, '(?<![\w.])\d+\s*/\s*\d+(?![\w.])', 'once'))
    % 5 / 2 is 2 in C, 2.5 in MATLAB: refuse rather than guess.
    error('fw_params:badExpression', 'Integer division in "%s" is not supported.', expr);
end
toks = regexp(expr, '\d+\.\d*(?:[eE][+-]?\d+)?[fF]?|\.\d+(?:[eE][+-]?\d+)?[fF]?|\d+(?:[eE][+-]?\d+)?[uUlL]*|[A-Za-z_]\w*|[-+*/()]|\S', 'match');
m = '';
for i = 1:numel(toks)
    t = toks{i};
    if ~isempty(regexp(t, '^[\d.]', 'once'))                       % a number
        t = regexprep(t, '[fFuUlL]+$', '');
        if strcmp(kind, 'float'), m = [m 'single(' t ')']; else, m = [m t]; end %#ok<AGROW>
    elseif ~isempty(regexp(t, '^[A-Za-z_]', 'once'))               % a name
        if any(strcmp(t, {'true', 'false'}))
            m = [m t]; %#ok<AGROW>
        elseif isfield(P, t)
            val = P.(t);
            if isa(val, 'single')
                m = [m 'single(' sprintf('%.17g', double(val)) ')']; %#ok<AGROW>
            elseif islogical(val)
                m = [m mat2str(val)]; %#ok<AGROW>
            elseif strcmp(kind, 'float')
                m = [m 'single(' sprintf('%.17g', val) ')']; %#ok<AGROW>
            else
                m = [m sprintf('%.17g', val)]; %#ok<AGROW>
            end
        else
            error('fw_params:missingConstant', 'Unknown name "%s" in expression "%s".', t, expr);
        end
    elseif any(strcmp(t, {'+', '-', '*', '/', '(', ')'}))
        m = [m t]; %#ok<AGROW>
    else
        error('fw_params:badExpression', 'Cannot evaluate "%s" (token "%s").', expr, t);
    end
end
v = eval(m);
switch kind
    case 'float', v = single(v);
    case 'bool',  v = logical(v);
    otherwise,    v = double(v);
end
end

function [tok, ln] = findPattern(code, pattern)
% First match of pattern; tok = its first (...) group, ln = its line number.
[t, s] = regexp(code, pattern, 'tokens', 'start', 'once');
if isempty(t)
    tok = ''; ln = NaN;
    return
end
tok = t{1};
ln  = 1 + sum(code(1:s) == newline);
end

function E = readEnum(code, enumName)
tok = findPattern(code, ['enum\s+' enumName '\s*\{([^}]*)\}']);
if isempty(tok)
    error('fw_params:missingConstant', 'Cannot find "enum %s" in the firmware.', enumName);
end
items = strtrim(strsplit(tok, ','));
items = items(~cellfun(@isempty, items));
E = struct();
for i = 1:numel(items)
    if contains(items{i}, '=')
        error('fw_params:badExpression', 'enum %s uses explicit values; not supported.', enumName);
    end
    E.(items{i}) = i - 1;
end
end

function out = stripComments(s)
% Replace // and /* */ comments with spaces. Newlines are kept, so line
% numbers stay the same. Text inside "..." and '...' is left alone.
out = s;
n = numel(s);
i = 1;
inStr = false; inChr = false;
while i <= n
    c = s(i);
    if inStr
        if c == '\', i = i + 2; continue; end
        if c == '"', inStr = false; end
        i = i + 1;
    elseif inChr
        if c == '\', i = i + 2; continue; end
        if c == '''', inChr = false; end
        i = i + 1;
    elseif c == '"'
        inStr = true; i = i + 1;
    elseif c == ''''
        inChr = true; i = i + 1;
    elseif c == '/' && i < n && s(i + 1) == '/'
        j = i;
        while j <= n && s(j) ~= newline, j = j + 1; end
        out(i:j - 1) = ' ';
        i = j;
    elseif c == '/' && i < n && s(i + 1) == '*'
        j = strfind(s(i + 2:end), '*/');
        if isempty(j), e = n; else, e = i + 1 + j(1) + 1; end
        seg = out(i:e);
        seg(seg ~= newline) = ' ';
        out(i:e) = seg;
        i = e + 1;
    else
        i = i + 1;
    end
end
end

function s = unescapeC(s)
s = strrep(s, '\"', '"');
s = strrep(s, '\\', '\');
end

function h = sha256Hex(bytes)
% SHA-256 of the file's bytes, to record WHICH firmware was read
% (the same number "sha256sum wro_puertorico.ino" prints).
try                                            % Windows: .NET does it fast
    alg = System.Security.Cryptography.SHA256.Create();
    d = uint8(alg.ComputeHash(bytes));
catch
    d = sha256Plain(bytes);                    % anywhere else: plain MATLAB
end
h = lower(reshape(dec2hex(d, 2).', 1, []));
end

function d = sha256Plain(msg)
% SHA-256 (FIPS 180-4) in plain MATLAB, 32-bit words held in doubles.
K = hex2dec({'428a2f98','71374491','b5c0fbcf','e9b5dba5','3956c25b','59f111f1','923f82a4','ab1c5ed5', ...
    'd807aa98','12835b01','243185be','550c7dc3','72be5d74','80deb1fe','9bdc06a7','c19bf174', ...
    'e49b69c1','efbe4786','0fc19dc6','240ca1cc','2de92c6f','4a7484aa','5cb0a9dc','76f988da', ...
    '983e5152','a831c66d','b00327c8','bf597fc7','c6e00bf3','d5a79147','06ca6351','14292967', ...
    '27b70a85','2e1b2138','4d2c6dfc','53380d13','650a7354','766a0abb','81c2c92e','92722c85', ...
    'a2bfe8a1','a81a664b','c24b8b70','c76c51a3','d192e819','d6990624','f40e3585','106aa070', ...
    '19a4c116','1e376c08','2748774c','34b0bcb5','391c0cb3','4ed8aa4a','5b9cca4f','682e6ff3', ...
    '748f82ee','78a5636f','84c87814','8cc70208','90befffa','a4506ceb','bef9a3f7','c67178f2'});
H = hex2dec({'6a09e667','bb67ae85','3c6ef372','a54ff53a','510e527f','9b05688c','1f83d9ab','5be0cd19'});
msg = uint8(msg(:)).';
L = numel(msg) * 8;
msg = [msg uint8(128) zeros(1, mod(55 - numel(msg), 64), 'uint8')];
lenBytes = zeros(1, 8);
for i = 8:-1:1
    lenBytes(i) = mod(L, 256);
    L = floor(L / 256);
end
msg = double([msg uint8(lenBytes)]);
M = 2^32;
rotr = @(x, n) bitor(bitshift(x, -n), mod(bitshift(x, 32 - n), M));
for b = 1:64:numel(msg)
    blk = msg(b:b + 63);
    W = zeros(1, 64);
    W(1:16) = blk(1:4:end) * 2^24 + blk(2:4:end) * 2^16 + blk(3:4:end) * 2^8 + blk(4:4:end);
    for t = 17:64
        s0 = bitxor(bitxor(rotr(W(t - 15), 7), rotr(W(t - 15), 18)), bitshift(W(t - 15), -3));
        s1 = bitxor(bitxor(rotr(W(t - 2), 17), rotr(W(t - 2), 19)), bitshift(W(t - 2), -10));
        W(t) = mod(W(t - 16) + s0 + W(t - 7) + s1, M);
    end
    a = H(1); bb = H(2); c = H(3); dd = H(4); e = H(5); f = H(6); g = H(7); hh = H(8);
    for t = 1:64
        S1 = bitxor(bitxor(rotr(e, 6), rotr(e, 11)), rotr(e, 25));
        ch = bitxor(bitand(e, f), bitand(M - 1 - e, g));
        t1 = mod(hh + S1 + ch + K(t) + W(t), M);
        S0 = bitxor(bitxor(rotr(a, 2), rotr(a, 13)), rotr(a, 22));
        mj = bitxor(bitxor(bitand(a, bb), bitand(a, c)), bitand(bb, c));
        t2 = mod(S0 + mj, M);
        hh = g; g = f; f = e; e = mod(dd + t1, M);
        dd = c; c = bb; bb = a; a = mod(t1 + t2, M);
    end
    H = mod(H + [a; bb; c; dd; e; f; g; hh], M);
end
d = zeros(1, 32, 'uint8');
for i = 1:8
    d(4 * i - 3:4 * i) = uint8([floor(H(i) / 2^24), mod(floor(H(i) / 2^16), 256), ...
                                mod(floor(H(i) / 2^8), 256), mod(H(i), 256)]);
end
end
