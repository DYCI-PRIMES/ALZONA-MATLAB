function V = fit_validate_reduced(cands, opts)
%FIT_VALIDATE_REDUCED  Check the reduced mano model against the FULL twin before the fit trusts it.
%   V = fit_validate_reduced()              3 firmware versions x 8 candidate arms
%                                           (incl. the fitted point 26 / 12 / 9 %)
%   V = fit_validate_reduced(cands, opts)   cands: table g_pct f_pct c_pct s phi
%
%   For each supported firmware that has the mano with the elbow
%   (a028a41b, fab7a083, 2282fbf3) and each candidate arm, it runs
%     1. the full twin: run_twin (AlzonaFirmware 1:1 + AlzonaPlant, 1 ms),
%        "mano" at 1.0 s, with fit_plant_from_par(...) as the plant, and
%     2. fit_mano_reduced with the same arm and the same version's constants,
%   and compares: the outcome (rise done / lag guard / encoder guard), the
%   guard time, the ramp end, the "wrist back" time (end of the top
%   pause), the angle at that moment, the arm angle during the rise, and
%   the descent: its start (the "> Right -> X deg" line), how it ended
%   (back at the start / lag guard) and how long it took.
%   Writes results/fit_reduced_validation.csv (one row per comparison).
%
%   opts.write (true)  write the CSV;  opts.duration_s (13)
%
%   See also fit_mano_reduced, fit_arm.

if nargin < 2, opts = struct(); end
if ~isfield(opts, 'write'), opts.write = true; end
if ~isfield(opts, 'duration_s'), opts.duration_s = 38; end
root = fileparts(fileparts(mfilename('fullpath')));
addpath(fullfile(root, 'fw'), fullfile(root, 'plant'), fullfile(root, 'sim'));
if nargin < 1 || isempty(cands)
    % one that sticks in the slow descent, one near the fit, two that stall
    % in the rise; then the FITTED point of 1 Dec 2026 (g 26, f 12, c 9 %,
    % with armAngleScale 0.76: the only feasible grid point) at battery
    % factor 1.00 and at both ends of the fit's band (0.96, 1.04); and the
    % fitted point of 28 Nov (22, 12, 12; scale 1 then, here with the scale).
    % (Until 1 Dec 2026 16:08 the default list had the 28 Nov fit as "the
    % fitted point" and no row at 26 / 12 / 9.)
    cands = table([22; 26; 30; 36; 26; 26; 26; 22], [12; 14; 16; 16; 12; 12; 12; 12], ...
        [0; 7; 12; 8; 9; 9; 9; 12], [1; 1; 1; 1; 1; 0.96; 1.04; 1], 0.234 * ones(8, 1), ...
        'VariableNames', {'g_pct', 'f_pct', 'c_pct', 's', 'phi'});
end
versions = ["a028a41b", "fab7a083", "2282fbf3"];
rows = {};
warning('off', 'run_twin:liveIno');
warning('off', 'run_twin:climbGear');
for v = versions
    Fw = fw_params(v);
    spec = struct('target_deg', double(Fw.rightSide.upDeg), 'start_deg', 0, 'elbowMode', "fromDeg", ...
        'elbowFromDeg', double(Fw.MANO_ELBOW_FROM_DEG), ...
        'elbowRestUs', AlzonaFirmware.servoPulseUs(Fw.manoServos(Fw.MANO_ELBOW + 1).rest, Fw.RIGHT_SERVO_MIN_US, Fw.RIGHT_SERVO_MAX_US), ...
        'elbowUpUs', AlzonaFirmware.servoPulseUs(Fw.manoServos(Fw.MANO_ELBOW + 1).up, Fw.RIGHT_SERVO_MIN_US, Fw.RIGHT_SERVO_MAX_US), ...
        'elbowSteps', abs(Fw.manoServos(Fw.MANO_ELBOW + 1).up - Fw.manoServos(Fw.MANO_ELBOW + 1).rest), ...
        'sweepMs', double(Fw.MANO_SWEEP_MS), ...
        'wristUp_s', abs(Fw.manoServos(Fw.MANO_WRIST + 1).up - Fw.manoServos(Fw.MANO_WRIST + 1).rest) * double(Fw.MANO_SWEEP_MS) / 1000, ...
        'downRate_dps', double(Fw.MANO_ARM_DOWN_DEG_S), 'sweepBackMs', double(Fw.MANO_SWEEP_BACK_MS), ...
        'wristSteps', abs(Fw.manoServos(Fw.MANO_WRIST + 1).up - Fw.manoServos(Fw.MANO_WRIST + 1).rest), ...
        'mirrored', true);   % these three versions: "wrist back, then the arm down with the elbow"
    P0 = plant_params(Fw);
    par = struct('g_pct', cands.g_pct, 'f_pct', cands.f_pct, 'c_pct', cands.c_pct, 's', cands.s, 'phi', cands.phi);
    Rd = fit_mano_reduced(spec, par, P0, struct('tEnd_s', opts.duration_s - 1, 'fw', Fw, ...
        'traceIdx', 1:height(cands), 'descent', true));
    for k = 1:height(cands)
        pp = fit_plant_from_par(P0, cands.g_pct(k), cands.f_pct(k), cands.c_pct(k), cands.s(k), cands.phi(k));
        out = run_twin(struct('duration_s', opts.duration_s, 'fwParams', Fw, 'plantParams', pp, ...
            'commands', {{1.0, "mano"}}, 'label', "validate"));
        full = summariseFull(out);
        % angle during the rise: reduced trace vs full twin, same times
        tr = Rd.trace;
        tFull = out.ts.t_s - 1.0;
        tEndCmp = min([full.tRampEnd_s, full.tStop_s, Rd.tRampEnd_s(k), Rd.tStop_s(k), 6], [], 'omitnan');
        sel = tFull >= 0 & tFull <= tEndCmp;
        aFull = out.ts.armAngle_deg(sel);
        aRed = interp1(tr.t_s, tr.angle_deg(:, k), tFull(sel), 'previous', NaN);
        dA = max(abs(aFull - aRed), [], 'omitnan');
        rows(end + 1, :) = {v, cands.g_pct(k), cands.f_pct(k), cands.c_pct(k), cands.s(k), ...
            outName(full.outcome), outName(Rd.outcome(k)), full.tStop_s, Rd.tStop_s(k), ...
            full.tRampEnd_s, Rd.tRampEnd_s(k), full.upS, Rd.upS(k), full.hold_deg, Rd.holdAngle_deg(k), ...
            full.maxDuty, Rd.maxDutyRise(k), dA, ...
            outName(full.descOutcome), outName(Rd.descOutcome(k)), full.descStart_s, Rd.descStart_s(k), ...
            full.descDur_s, Rd.descDur_s(k), full.descStart_deg, Rd.descStart_deg(k), out.info.wall_s}; %#ok<AGROW>
        fprintf('%s g=%g f=%g c=%g: full %s/%.3f/%.3f/%.3f  reduced %s/%.3f/%.3f/%.3f  max|dAngle| %.2f deg\n', ...
            v, cands.g_pct(k), cands.f_pct(k), cands.c_pct(k), outName(full.outcome), full.tStop_s, ...
            full.tRampEnd_s, full.upS, outName(Rd.outcome(k)), Rd.tStop_s(k), Rd.tRampEnd_s(k), Rd.upS(k), dA);
    end
end
V = cell2table(rows, 'VariableNames', {'fw', 'g_pct', 'f_pct', 'c_pct', 's', 'full_outcome', ...
    'reduced_outcome', 'full_tStop_s', 'reduced_tStop_s', 'full_tRampEnd_s', 'reduced_tRampEnd_s', ...
    'full_wristBack_s', 'reduced_wristBack_s', 'full_hold_deg', 'reduced_hold_deg', ...
    'full_maxDutyRise', 'reduced_maxDutyRise', 'max_abs_angle_diff_deg', ...
    'full_descent', 'reduced_descent', 'full_descentStart_s', 'reduced_descentStart_s', ...
    'full_descentDur_s', 'reduced_descentDur_s', 'full_descentStart_deg', 'reduced_descentStart_deg', 'full_wall_s'});
V.same_outcome = V.full_outcome == V.reduced_outcome & V.full_descent == V.reduced_descent;
if opts.write
    writetable(V, fullfile(root, 'results', 'fit_reduced_validation.csv'));
end
end


function s = summariseFull(out)
% What happened in the full twin's mano rise ("mano" typed at 1.0 s).
L = out.log;  ts = out.ts;
rel = L.t_s - 1.0;
s.outcome = 0;  s.tStop_s = NaN;  s.tRampEnd_s = NaN;  s.upS = NaN;  s.hold_deg = NaN;
kW0 = find(startsWith(L.text, "MANO: wrist back"), 1);
if isempty(kW0), kW0 = height(L) + 1; end
kLag = find(contains(L.text, "mano: the arm is not moving"), 1);     % a guard in the RISE comes before "wrist back"
kEnc = find(contains(L.text, "mano: no encoder count"), 1);
if ~isempty(kLag) && kLag > kW0, kLag = []; end
if ~isempty(kEnc) && kEnc > kW0, kEnc = []; end
if ~isempty(kLag)
    s.outcome = 2;  s.tStop_s = rel(kLag);
elseif ~isempty(kEnc)
    s.outcome = 3;  s.tStop_s = rel(kEnc);
end
up = ts.sidePhase == AlzonaFirmware.S_ARM_UP & ts.t_s >= 1.0;
iEnd = find(up & ~ts.manoRamping, 1);
if ~isempty(iEnd) && s.outcome == 0
    s.outcome = 1;  s.tRampEnd_s = ts.t_s(iEnd) - 1.0;
end
kW = find(startsWith(L.text, "MANO: wrist back"), 1);
if ~isempty(kW)
    s.upS = rel(kW);
    [~, i] = min(abs(ts.t_s - L.t_s(kW)));
    s.hold_deg = ts.armMeasured_deg(i);
end
s.descOutcome = 0;  s.descStart_s = NaN;  s.descDur_s = NaN;  s.descStart_deg = NaN;
if ~isempty(kW)
    kD = find(startsWith(L.text, "> Right -> ") & L.t_s > L.t_s(kW), 1);
    if ~isempty(kD)
        s.descStart_s = rel(kD);
        s.descStart_deg = str2double(regexp(L.text(kD), '-> (-?[0-9.]+)', 'tokens', 'once'));
        kB = find(L.text == "Right arm back at the start" & L.t_s >= L.t_s(kD), 1);
        kL = find(contains(L.text, "angle move stopped") & L.t_s >= L.t_s(kD), 1);
        if ~isempty(kL) && (isempty(kB) || kL < kB)
            s.descOutcome = 2 + contains(L.text(kL), "no encoder count");  s.descDur_s = rel(kL) - s.descStart_s;
        elseif ~isempty(kB)
            s.descOutcome = 1;  s.descDur_s = rel(kB) - s.descStart_s;
        end
    end
end
s.maxDuty = max(abs(ts.armDuty_pct(up)));
if isempty(s.maxDuty), s.maxDuty = NaN; end
end


function n = outName(o)
names = ["running", "normal", "stall", "noEncoder"];
n = names(o + 1);
end
