function S = fit_mano_specs()
%FIT_MANO_SPECS  The 102 real manos of 24-26 Nov 2026, each with what the arm fit needs.
%   S = fit_mano_specs() returns a table with one row per run of
%   data/past_tests/mano_runs_24_26nov.csv, joined with that run's firmware
%   constants from data/past_tests/arm_constants_by_version.csv.
%
%   NOTHING HERE IS INVENTED: every number is read from those two files
%   (which come from alzona-final/static/arduino.log and the pinned .ino
%   copies, see data/past_tests/README.md).
%
%   Columns (the important ones):
%     run, fw            run number (1-102) and firmware sha8
%     group              fit group of the README (A1 A2 B C D E F1 F2 G)
%     use                how THIS fit uses the run:
%                          "primary"   elbow straight during the rise (the
%                                      clean cases: they set the fit)
%                          "secondary" the elbow moves during the rise (or the
%                                      elbow servo was off): checked with the
%                                      plant's elbow geometry, which is itself
%                                      an ESTIMATE, so they do not set the fit
%                          "excluded"  not physics of the arm (see reason)
%     reason             why
%     obs                "normal" (rise + top + descent done) or "stall"
%                        (the lag guard "mano: the arm is not moving")
%     stopAfter_s        log seconds from the start to the stop (C runs)
%     up_s               log seconds from the start to the "wrist back" line
%     start_deg          arm angle the firmware printed at the ramp start
%     target_deg         MANO_TARGET_DEG of that firmware (115 or 120)
%     descentStart_deg   angle printed at the descent start (normal runs)
%     elbowMode          "afterRamp" (arm first), "duringRise" (the elbow
%                        sweeps from the start), "fromDeg" (from
%                        MANO_ELBOW_FROM_DEG on)
%     elbowFromDeg       MANO_ELBOW_FROM_DEG (NaN when not in that version)
%     elbowRestUs, elbowUpUs   the elbow (D26) pulses at rest and at the mano
%                        angle, from RIGHT_SERVO_MIN_US / RIGHT_REST_ANGLE /
%                        MANO_ELBOW_ANGLE and Servo::write (AlzonaFirmware.servoPulseUs)
%     elbowSteps         write-degrees the elbow sweeps (one per MANO_SWEEP_MS)
%     wristUp_s          the wrist sweep time after the elbow (0 if no wrist)
%     elbowOn            RIGHT_ELBOW_ON (true when the version has no such switch)
%
%   See also fit_mano_reduced, fit_arm.

root = fileparts(fileparts(mfilename('fullpath')));
dataDir = fullfile(root, 'data', 'past_tests');
if isempty(which('AlzonaFirmware')), addpath(fullfile(root, 'fw')); end

opts = detectImportOptions(fullfile(dataDir, 'mano_runs_24_26nov.csv'), 'TextType', 'string');
opts = setvartype(opts, intersect(opts.VariableNames, {'firmware_sha8', 'fit_group', 'usable_for_fit', ...
    'start_line', 'outcome', 'stop_message', 'all_lines'}), 'string');
M = readtable(fullfile(dataDir, 'mano_runs_24_26nov.csv'), opts);
copt = detectImportOptions(fullfile(dataDir, 'arm_constants_by_version.csv'), 'TextType', 'string');
copt = setvartype(copt, copt.VariableNames, 'string');          % every column as text (values mix numbers and words)
C = readtable(fullfile(dataDir, 'arm_constants_by_version.csv'), copt);

n = height(M);
S = table();
S.run = M.run_no;
S.fw = string(M.firmware_sha8);
S.group = string(M.fit_group);
S.obs = repmat("normal", n, 1);
S.obs(string(M.outcome) == "stopped") = "stall";
S.stopAfter_s = M.stop_after_s;
S.up_s = M.up_s;
S.start_deg = cellfun(@startAngle, cellstr(string(M.start_line)));
S.target_deg = M.mano_target_deg_fw;
S.cap_pct = M.mano_power_cap_pct_fw;
S.descentStart_deg = M.descent_start_deg;
S.lastProgress = string(M.last_progress_window_s);

% ---- per-version constants
S.elbowMode = strings(n, 1);
S.elbowFromDeg = NaN(n, 1);
S.elbowRestUs = NaN(n, 1);
S.elbowUpUs = NaN(n, 1);
S.elbowSteps = NaN(n, 1);
S.wristUp_s = zeros(n, 1);
S.elbowOn = true(n, 1);
S.sweepMs = NaN(n, 1);
for k = 1:n
    v = S.fw(k);
    get = @(item) oneValue(C, v, item);
    restA = str2double(get("RIGHT_REST_ANGLE"));
    upA = str2double(get("MANO_ELBOW_ANGLE"));
    minUs = str2double(get("RIGHT_SERVO_MIN_US"));
    S.elbowRestUs(k) = AlzonaFirmware.servoPulseUs(restA, minUs, 2400);   % attach(26, RIGHT_SERVO_MIN_US, 2400)
    S.elbowUpUs(k) = AlzonaFirmware.servoPulseUs(upA, minUs, 2400);
    S.elbowSteps(k) = abs(upA - restA);
    S.sweepMs(k) = str2double(get("MANO_SWEEP_MS"));
    on = get("RIGHT_ELBOW_ON");
    S.elbowOn(k) = ~(on == "false");
    fromDeg = str2double(get("MANO_ELBOW_FROM_DEG"));   % NaN = "NOT IN THIS VERSION"
    S.elbowFromDeg(k) = fromDeg;
    rise = get("rise_order");
    lineText = C.line_text(C.firmware_sha8 == v & C.item == "rise_order");   % must exist (checked below)
    if ~isnan(fromDeg)
        S.elbowMode(k) = "fromDeg";
    elseif startsWith(rise, "elbow bends")
        S.elbowMode(k) = "duringRise";
    else
        S.elbowMode(k) = "afterRamp";
    end
    w = str2double(get("derived_wrist_sweep_up_s"));
    if isnan(w), w = 0; end
    S.wristUp_s(k) = w;
    assert(~isempty(rise) && ~isempty(lineText), 'fit_mano_specs: no rise_order for %s', v);
end
S.elbowUp_s = S.elbowSteps .* S.sweepMs / 1000;
% ---- the descent (S_ELBOW_DOWN + S_ARM_DOWN)
S.downRate_dps = NaN(n, 1);  S.sweepBackMs = NaN(n, 1);  S.wristSteps = zeros(n, 1);  S.mirrored = false(n, 1);
for k = 1:n
    v = S.fw(k);
    S.downRate_dps(k) = str2double(oneValue(C, v, "MANO_ARM_DOWN_DEG_S"));
    S.sweepBackMs(k) = str2double(oneValue(C, v, "MANO_SWEEP_BACK_MS"));
    wa = str2double(oneValue(C, v, "MANO_WRIST_ANGLE"));
    if isfinite(wa), S.wristSteps(k) = abs(wa - 90); end          % the wrist's rest is write(90) in every version
    S.mirrored(k) = startsWith(oneValue(C, v, "descent_order"), "MIRRORED");
end
S.descentRamp_s = M.descent_ramp_s;              % log: descent start line -> "Right arm back at the start" (1 s steps)
S.descentDone = ismember(S.group, ["A1", "A2"]); % B: an operator STOP came in the descent

% ---- how this fit uses each run
S.use = repmat("excluded", n, 1);
S.reason = strings(n, 1);
straightRest = abs(S.elbowRestUs - 956) <= 8;          % ~956 us = the plant's "straight" (plant_params elbowStraight_us)
isNormal = ismember(S.group, ["A1", "A2", "B"]);
isC = S.group == "C";
clean = S.elbowMode == "afterRamp" & straightRest & S.elbowOn;
S.use(isNormal & clean) = "primary";
S.reason(isNormal & clean) = "normal rise, elbow straight (arm first)";
S.use(isC & clean) = "primary";
S.reason(isC & clean) = "stall near the top at the 35 % cap, elbow straight (lower bound on the load)";
sec = (isNormal | isC) & ~clean;
S.use(sec) = "secondary";
S.reason(sec & S.elbowMode ~= "afterRamp") = "elbow moves during the rise (" + S.elbowMode(sec & S.elbowMode ~= "afterRamp") + "): plant elbow geometry is an ESTIMATE";
S.reason(sec & S.elbowMode == "afterRamp" & ~S.elbowOn) = "RIGHT_ELBOW_ON false: forearm pose unknown";
S.reason(sec & S.elbowMode == "afterRamp" & S.elbowOn & ~straightRest) = "elbow rest at write(0) = 544 us: not straight";
S.reason(S.group == "G") = "no encoder count after 0-1 s: the arm did not move (hardware, fixed later)";
S.reason(S.group == "D") = "forearm hit the body at ~25 deg (collision)";
S.reason(S.group == "E") = "stall at 3 s, cause not established (doubtful)";
S.reason(S.group == "F1") = "stall in the 6 deg/s descent, cause not established (doubtful)";
S.reason(S.group == "F2") = "encoder read 104-119 deg at the start: angles not trustworthy";
end


function a = startAngle(line)
% "> Right -> X deg at up to 8%"  ->  X (the start angle, NOT a target)
tok = regexp(line, '> Right -> (-?[0-9.]+) deg', 'tokens', 'once');
if isempty(tok), a = NaN; else, a = str2double(tok{1}); end
end


function x = oneValue(C, v, item)
% The value of one constant of one version, as text ("" when the version has no such row).
x = C.value(C.firmware_sha8 == v & C.item == item);
if isempty(x), x = ""; else, x = x(1); end
end
