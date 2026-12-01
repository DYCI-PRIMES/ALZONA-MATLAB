function R = fit_mano_reduced(spec, par, P, opts)
%FIT_MANO_REDUCED  A fast "reduced twin" of the mano RISE, for thousands of arm parameter sets at once.
%   R = fit_mano_reduced(spec, par, P)
%   R = fit_mano_reduced(spec, par, P, opts)
%
%   WHY A REDUCED MODEL: the full twin (AlzonaFirmware + AlzonaPlant,
%   sim/run_twin.m) runs only the 9 firmware versions it knows. Most manos
%   of 24-25 Nov ran OTHER versions. Their arm code is the same in all 22
%   versions (data/past_tests/arm_constants_by_version.csv: the hold law,
%   the ramp, the lead, the lag guard and the encoder guard have the same
%   constants and the same line texts); only the target (115/120 deg), the
%   start angle and WHEN the elbow bends change. So this function copies
%   just that part of the firmware, plus the right-arm physics of
%   AlzonaPlant, and runs it for many parameter sets in parallel (MATLAB
%   vectors: one element = one candidate arm). fit_validate_reduced checks
%   it against the full twin before the fit trusts it.
%
%   spec  one run condition (a row of fit_mano_specs, or a struct with):
%         target_deg, start_deg, elbowMode ("afterRamp" / "duringRise" /
%         "fromDeg"), elbowFromDeg, elbowRestUs, elbowUpUs, elbowSteps,
%         sweepMs, wristUp_s
%   par   candidate arms, column vectors of the same length N:
%         g_pct  gravity torque of the arm held HORIZONTAL with the elbow
%                straight, in % of the motor's 100 % stall torque at 12 V,
%                both at the gearbox output (since 1 Dec 2026 the arm is
%                really horizontal at a firmware angle of 90/armAngleScale:
%                P.right.armAngleScale, plant_params)
%         f_pct  break-away (static) friction, same unit
%         c_pct  sliding (Coulomb) friction, same unit (<= f_pct)
%         s      battery factor: the drivers get s * 12 V (s = 1: 12 V)
%         phi    share of the forearm+hand in the gravity torque (the
%                rest is the upper arm), 0..1
%   P     plant_params() struct: motor, gearbox, lengths, viscous friction,
%         elbow geometry and servo numbers are taken from it
%   opts  .tEnd_s (12) how long to simulate at most
%         .nSub   (2)  physics sub-steps per 1 ms
%         .traceIdx ([]) candidates whose time series are kept (R.trace)
%         .fw     firmware constants struct (fw_params); default a028a41b
%
%   R     .outcome  N x 1: 1 = rise done ("normal"), 2 = lag guard ("mano: the
%                   arm is not moving"), 3 = encoder guard ("no encoder
%                   count"), 0 = still rising at tEnd
%         .tStop_s  time of the guard (NaN if none), s after "mano"
%         .tRampEnd_s  end of the ramp (NaN if none)
%         .upS      the "wrist back" line (end of the 3 s top pause), s
%         .holdAngle_deg  firmware angle (whole counts) at that moment
%         .maxDutyRise    largest |duty| while rising, %
%         .T100_Nm  the 100 % stall torque at 12 V used for the % units
%         .trace    (if opts.traceIdx) struct with t_s and per-candidate columns
%
%   WHAT IS SIMPLIFIED (and checked by fit_validate_reduced):
%     - the motor current is taken as settled every step (L/R = 0.35 ms
%       is much shorter than the 1 ms step); the full plant integrates it;
%     - the servo follows its pulse with the plant's lag and speed limit,
%       but without the forearm-weight slow-down (the sweeps are slow);
%     - the 25 ms sweep clock and the 10 ms motor tick start at t = 0.
%   Everything else (hold law with its integer cast and "no learning at
%   the cap", the 3 %/10 ms output slew, the moving target with its 8 deg
%   lead, both guards, the ramp end rule, the arm pendulum with the elbow
%   bend, stick-slip friction, gearbox efficiency both ways, whole encoder
%   counts) is the same arithmetic as AlzonaFirmware / AlzonaPlant.
%
%   See also fit_mano_specs, fit_validate_reduced, fit_arm, AlzonaPlant.

if nargin < 4, opts = struct(); end
if ~isfield(opts, 'tEnd_s'), opts.tEnd_s = 12; end
if ~isfield(opts, 'nSub'), opts.nSub = 2; end
if ~isfield(opts, 'traceIdx'), opts.traceIdx = []; end
if ~isfield(opts, 'descent'), opts.descent = false; end
if ~isfield(opts, 'fw') || isempty(opts.fw), opts.fw = fw_params("a028a41b"); end
Fw = opts.fw;

% ---------------- firmware constants (identical in all 22 versions of 24-26 Nov)
KP = double(Fw.HOLD_KP);  KI = double(Fw.HOLD_KI);  TOL = double(Fw.POS_TOLERANCE);
CAP = double(Fw.MANO_HOLD_MAX);  STEP = double(Fw.rampStep);  TICK = double(Fw.RAMP_INTERVAL_MS);
LEAD = double(Fw.MANO_LEAD_DEG);  LAGMS = double(Fw.MANO_LAG_MS);  GAP = double(Fw.MANO_LAG_GAP_DEG);
PROG = double(Fw.MANO_PROGRESS_DEG);  ENDTOL = double(Fw.MANO_END_TOL_FACTOR) * TOL;
EXTRA = double(Fw.MANO_RAMP_EXTRA_MS);  ADVDIV = double(Fw.MANO_ADV_DIVISOR);
RMSF = double(Fw.MANO_RAMPMS_FACTOR);  BAND = double(Fw.MANO_SILENT_COUNT_BAND);
SOUT = double(Fw.ENC_SILENT_OUT);  SMS = double(Fw.ENC_SILENT_MS);
CPD = double(Fw.R_COUNTS_PER_DEG);  RATE = double(Fw.MANO_ARM_UP_DEG_S);
PAUSE = double(Fw.MANO_TOP_PAUSE_MS);

% ---------------- plant constants (AlzonaPlant.newJoint / motorConstants)
K = AlzonaPlant.motorConstants(P);
Rr = P.right;
Nr = Rr.ratio;
eta = P.gear.stageEfficiency ^ Rr.stages;
Rtot = K.R_ohm + P.driver.pathR_ohm + P.driver.wireR_ohm;
T100 = eta * Nr * K.Kt_Nm_A * P.battery.voltage_V / Rtot;   % N*m at the output, 100 % duty, held still, 12 V
g = P.gravity_mps2;
Jrot = P.motor.rotorInertia_kgm2 * Nr^2;
bv = Rr.viscous_Nms;
L1 = Rr.upperLength_m;  c1 = Rr.upperCom_m;  c2 = Rr.foreCom_m;  Lf = Rr.foreLength_m;
cr = cosd(Rr.elbowPlane_deg);
ks = 1;                                     % real arm deg per gearbox-output (firmware) deg, as AlzonaPlant.step
if isfield(Rr, 'armAngleScale'), ks = Rr.armAngleScale; end
Sv = P.servo;
straight = AlzonaPlant.servoUsToDeg(Rr.elbowStraight_us, Sv, 'd26');   % the elbow servo's own pulse scale (AlzonaPlant.servoScale)
srvRate = 60 / Sv.speed_s_per60 * (Sv.supply_V / Sv.ratedVoltage_V);   % deg/s, no load

% ---------------- candidates
gp = par.g_pct(:);  N = numel(gp);
G0 = gp / 100 * T100;                       % N*m: gravity torque, horizontal, straight elbow
Ts = par.f_pct(:) / 100 * T100;
Tc = par.c_pct(:) / 100 * T100;
Ts = max(Ts, Tc);
s  = par.s(:) .* ones(N, 1);
phi = par.phi(:) .* ones(N, 1);
Mt = G0 / (g * ks);                         % kg*m, mass x distance of the whole arm (straight); the shaft feels it x ks
A = (1 - phi) .* Mt;                        % m1*c1 + m2*L1 (does not change with the bend)
B = phi .* Mt;                              % m2*c2 (the forearm's own moment about the elbow)
m2 = B / c2;
m1 = max(0, (A - m2 * L1) / c1);
Vb = P.battery.voltage_V * s;

% ---------------- run condition
target = double(spec.target_deg);
start = double(spec.start_deg);
mode = string(spec.elbowMode);
fromDeg = double(spec.elbowFromDeg);
restUs = double(spec.elbowRestUs);  upUs = double(spec.elbowUpUs);
nStep = double(spec.elbowSteps);  sweepMs = double(spec.sweepMs);
wristMs = round(double(spec.wristUp_s) * 1000);
rampMs = fix(abs(target - start) / RATE * RMSF);
doDesc = opts.descent && isfield(spec, 'downRate_dps') && isfinite(double(spec.downRate_dps));
if doDesc
    downRate = double(spec.downRate_dps);
    backMs = double(spec.sweepBackMs);
    wristBackMs = double(spec.wristSteps) * backMs;   % the wrist going back (no load on the shoulder)
    mirrored = logical(spec.mirrored);                % 1143d126 on: the elbow straightens DURING the descent
end

% ---------------- state (one element per candidate)
th = deg2rad(start) * ones(N, 1);           % shoulder angle, rad (encoder 0 = hanging)
w = zeros(N, 1);  stuck = true(N, 1);
cnt0 = floor(deg2rad(start) * Nr / (2 * pi) * P.encoder.countsPerMotorRev + P.encoder.startPhase);
cnt = cnt0 * ones(N, 1);
holdI = zeros(N, 1);  cur = zeros(N, 1);
here0 = cnt0 / CPD;
manoT = here0 * ones(N, 1);  posT = manoT;
lastAng = manoT;  lastMove = zeros(N, 1);
silent = -ones(N, 1);
alive = true(N, 1);  rampOn = true(N, 1);
outcome = zeros(N, 1);  tStop = NaN(N, 1);  tRampEnd = NaN(N, 1);
elbPos = zeros(N, 1);                       % write-steps away from rest (0..nStep)
elbTgt = zeros(N, 1);
sweepAt = -Inf(N, 1);
srvDeg = AlzonaPlant.servoUsToDeg(restUs, Sv, 'd26') * ones(N, 1);
wristStart = NaN(N, 1);  topStart = NaN(N, 1);  upS = NaN(N, 1);  holdAng = NaN(N, 1);
done = false(N, 1);
maxDuty = zeros(N, 1);
% descent state (opts.descent): phase 3 = wrist/elbow going back, 4 = ramp down, 5 = back at the start
ph = ones(N, 1);                            % 1 rise, 2 top, 3 back-sweeps, 4 down, 5 done
backStart = NaN(N, 1);  descStart = NaN(N, 1);  descEnd = NaN(N, 1);  descAng = NaN(N, 1);
descOutcome = zeros(N, 1);                  % 1 back at the start, 2 lag guard, 3 encoder guard
backAt = -Inf(N, 1);
cntD = zeros(N, 1);  outD = zeros(N, 1);  rampMsD = zeros(N, 1);  manoD = zeros(N, 1);

nT = round(opts.tEnd_s * 1000);
h = 1e-3 / opts.nSub;
follow = 1 - exp(-1e-3 / Sv.timeConstant_s);
nTr = numel(opts.traceIdx);
if nTr > 0
    trc = struct('t_s', (0:nT - 1).' / 1000, 'angle_deg', NaN(nT, nTr), 'measured_deg', NaN(nT, nTr), ...
        'duty_pct', NaN(nT, nTr), 'target_deg', NaN(nT, nTr), 'holdI_pct', NaN(nT, nTr), 'bend_deg', NaN(nT, nTr));
end

for t = 0:nT - 1
    here = cnt / CPD;
    % ---- (1) updateArmMotors, every 10 ms: the hold law (788-800) + the output slew (590-596)
    if mod(t, TICK) == 0
        err = posT - here;
        out = holdI;
        m = alive & abs(err) > TOL;
        i = min(max(holdI + err * KI, -CAP), CAP);
        outm = i + err * KP;
        learn = m & abs(outm) < CAP;
        holdI(learn) = i(learn);
        out(learn) = outm(learn);
        nl = m & ~learn;
        out(nl) = holdI(nl) + err(nl) * KP;                  % no learning at the cap
        tgt = min(max(fix(out), -CAP), CAP);                  % (int)out, constrained
        tgt(~alive) = 0;
        cur = cur + min(max(tgt - cur, -STEP), STEP);
        cur(~alive) = 0;                                      % abortPosition: output 0 at once
    end

    % ---- (2) sideService, S_ARM_UP: elbow + manoRampService (1758-1803)
    rising = alive & rampOn;
    % elbow target before the ramp service (duringRise / fromDeg versions)
    if mode == "duringRise"
        elbTgt(rising) = nStep;
    elseif mode == "fromDeg"
        elbTgt(rising & here >= fromDeg) = nStep;
    end
    if mode ~= "afterRamp"
        [elbPos, sweepAt] = sweep(elbPos, elbTgt, sweepAt, alive & ph <= 2, t, sweepMs);
    end
    % encoder-silent guard (moveStartOut = 0 at the ramp start)
    cond = rising & abs(cnt - cnt0) <= BAND & abs(cur) >= SOUT;
    fireS = cond & silent >= 0 & (t - silent) >= SMS;
    silent(cond & silent < 0) = t;
    silent(rising & ~cond) = -1;
    if any(fireS)
        alive(fireS) = false;  rampOn(fireS) = false;  outcome(fireS) = 3;  tStop(fireS) = t / 1000;
        cur(fireS) = 0;
        rising = rising & ~fireS;
    end
    % the moving target
    if t > 0, adv = RATE / ADVDIV; else, adv = 0; end       % tick = 1 ms per pass (0 in the start pass)
    manoT(rising) = min(min(manoT(rising) + adv, target), here(rising) + LEAD);
    isEnd = manoT == target;
    posT(rising) = manoT(rising);
    prog = rising & abs(here - lastAng) >= PROG;
    lastAng(prog) = here(prog);  lastMove(prog) = t;
    lag = rising & abs(manoT - here) > GAP & (t - lastMove) > LAGMS;
    if any(lag)
        alive(lag) = false;  rampOn(lag) = false;  outcome(lag) = 2;  tStop(lag) = t / 1000;
        cur(lag) = 0;
        rising = rising & ~lag;
    end
    fin = rising & isEnd & (abs(target - here) <= ENDTOL | t > rampMs + EXTRA);
    if any(fin)
        rampOn(fin) = false;  posT(fin) = target;  tRampEnd(fin) = t / 1000;  outcome(fin) = 1;
        if mode == "afterRamp" || mode == "fromDeg"
            elbTgt(fin) = nStep;                              % the elbow bends now (or never reached 40)
        end
    end
    % after the ramp: elbow sweep (arm-first versions), then the wrist, then the 3 s pause
    top = alive & ~rampOn & ~done;
    if any(top)
        if mode == "afterRamp"
            [elbPos, sweepAt] = sweep(elbPos, elbTgt, sweepAt, top & ~fin, t, sweepMs);
        end
        arrived = top & elbPos == elbTgt & isnan(wristStart) & ~fin;
        wristStart(arrived) = t;
        wDone = top & ~isnan(wristStart) & isnan(topStart) & t >= wristStart + wristMs;
        topStart(wDone) = t;
        tEndTop = top & ~isnan(topStart) & t >= topStart + PAUSE;
        upS(tEndTop) = t / 1000;
        holdAng(tEndTop) = here(tEndTop);
        done(tEndTop) = true;
        if doDesc
            ph(tEndTop) = 3;  backStart(tEndTop) = t;
        end
    end
    maxDuty(rising) = max(maxDuty(rising), abs(cur(rising)));
    if doDesc
        % ---- S_ELBOW_DOWN: the wrist goes back, then (older versions) the elbow, then the ramp down
        bk = alive & ph == 3;
        if any(bk)
            wb = bk & t >= backStart + wristBackMs;           % the wrist is back
            if ~mirrored
                elbTgt(wb) = 0;
                [elbPos, backAt] = sweep(elbPos, elbTgt, backAt, wb, t, backMs);
                go = wb & elbPos == 0;
            else
                go = wb;
            end
            if any(go)                                        % manoRampStart(armStartDeg = 0, MANO_ARM_DOWN_DEG_S)
                ph(go) = 4;  descStart(go) = t;  descAng(go) = here(go);
                elbTgt(go) = 0;
                manoD(go) = here(go);  posT(go) = here(go);
                lastAng(go) = here(go);  lastMove(go) = t;
                cntD(go) = cnt(go);  outD(go) = cur(go);  silent(go) = -1;
                rampMsD(go) = fix(abs(here(go)) / downRate * RMSF);
            end
        end
        % ---- S_ARM_DOWN: the elbow/wrist back, manoRampService down
        dn = alive & ph == 4;
        if any(dn)
            [elbPos, backAt] = sweep(elbPos, elbTgt, backAt, dn, t, backMs);
            condD = dn & abs(cnt - cntD) <= BAND & abs(cur - outD) >= SOUT;
            fireD = condD & silent >= 0 & (t - silent) >= SMS;
            silent(condD & silent < 0) = t;
            silent(dn & ~condD) = -1;
            first = dn & descStart == t;                      % tick 0 in the start pass
            advD = downRate / ADVDIV * double(~first);
            manoD(dn) = max(max(manoD(dn) - advD(dn), 0), here(dn) - LEAD);
            posT(dn) = manoD(dn);
            prog = dn & abs(here - lastAng) >= PROG;
            lastAng(prog) = here(prog);  lastMove(prog) = t;
            lagD = dn & ~fireD & abs(manoD - here) > GAP & (t - lastMove) > LAGMS;
            finD = dn & ~fireD & ~lagD & manoD == 0 & (abs(here) <= ENDTOL | (t - descStart) > rampMsD + EXTRA);
            descOutcome(fireD) = 3;  descOutcome(lagD) = 2;  descOutcome(finD) = 1;
            descEnd(fireD | lagD | finD) = t;
            ph(fireD | lagD | finD) = 5;
            alive(fireD | lagD) = false;  cur(fireD | lagD) = 0;
        end
        if all(ph == 5 | ~alive), nT = t + 1; break; end
    elseif all(done | ~alive)
        nT = t + 1; break;
    end

    % ---- (3) the plant, 1 ms: servo (elbow) first, then the arm (AlzonaPlant.step)
    us = restUs + (upUs - restUs) * elbPos / max(nStep, 1);
    cmd = AlzonaPlant.servoUsToDeg(us, Sv, 'd26');
    srvDeg = srvDeg + min(max((cmd - srvDeg) * follow, -srvRate * 1e-3), srvRate * 1e-3);
    b = deg2rad(Rr.elbowBendSign * (srvDeg - straight));
    gA = A + B .* cos(b);
    gB = B .* sin(b) * cr;
    reach = L1 + c2 * cos(b);  side = c2 * sin(b) * cr;
    J = Jrot + ks^2 * (m1 * (L1^2 / 12 + c1^2) + m2 .* (Lf^2 / 12 + reach.^2 + side.^2));   % at the gearbox output
    d = cur / 100;
    for k = 1:opts.nSub
        Tload = -g * ks * (gA .* sin(ks * th) + gB .* cos(ks * th));   % gravity at the REAL arm angle ks*th, seen at the gearbox output
        iM = (Rr.motorWiring * d .* Vb - K.Ke_Vs_rad * Nr * w) / Rtot;
        Tm = K.Kt_Nm_A * iM - K.b_Nms * Nr * w;
        back = Tm .* w < 0;
        Tg = eta * Nr * Tm;
        Tg(back) = Nr * Tm(back) / eta;
        Td = Tg + Tload - bv * w;
        % stick-slip exactly like AlzonaPlant's advanceJoint
        st = stuck | w == 0;
        hold = st & abs(Td) <= Ts;                 % not enough to break free: stays still
        brk = st & ~hold;                          % breaks free: sliding friction from now on
        wNew = w;
        wNew(hold) = 0;
        wNew(brk) = h * (Td(brk) - Tc(brk) .* sign(Td(brk))) ./ J(brk);
        idx = find(~st);                           % already sliding
        wm = w(idx) + h * (Td(idx) - Tc(idx) .* sign(w(idx))) ./ J(idx);
        cross = wm .* w(idx) <= 0;                 % the speed crossed zero: stop, stiction decides next
        wm(cross) = 0;
        wNew(idx) = wm;
        stuck(hold) = true;  stuck(brk) = false;
        stuck(idx(cross)) = abs(Td(idx(cross))) <= Ts(idx(cross));
        stuck(idx(~cross)) = false;
        w = wNew;
        th = th + h * w;
    end
    cnt = floor(th * Nr / (2 * pi) * P.encoder.countsPerMotorRev + P.encoder.startPhase);

    if nTr > 0
        j = opts.traceIdx;
        trc.angle_deg(t + 1, :) = rad2deg(th(j)).';
        trc.measured_deg(t + 1, :) = (cnt(j) / CPD).';
        trc.duty_pct(t + 1, :) = cur(j).';
        trc.target_deg(t + 1, :) = posT(j).';
        trc.holdI_pct(t + 1, :) = holdI(j).';
        trc.bend_deg(t + 1, :) = rad2deg(b(j)).';
    end
end

R.outcome = outcome;
R.tStop_s = tStop;
R.tRampEnd_s = tRampEnd;
R.upS = upS;
R.holdAngle_deg = holdAng;
R.maxDutyRise = maxDuty;
R.descOutcome = descOutcome;                % 0 not simulated / not reached, 1 back at the start, 2 lag guard, 3 encoder guard
R.descStart_s = descStart / 1000;           % the "> Right -> X deg" line of the descent
R.descDur_s = (descEnd - descStart) / 1000; % that line -> "Right arm back at the start" (or the guard)
R.descStart_deg = descAng;                  % X of that line (firmware angle)
R.T100_Nm = T100;
R.m1_kg = m1;  R.m2_kg = m2;
if nTr > 0
    f = fieldnames(trc);
    for q = 1:numel(f), trc.(f{q}) = trc.(f{q})(1:nT, :); end
    R.trace = trc;
end
end


function [pos, at] = sweep(pos, tgt, at, active, t, sweepMs)
% manoSweep (1703-1719): one write-degree per MANO_SWEEP_MS toward the target.
tick = active & (t - at) >= sweepMs;
at(tick) = t;
mv = tick & pos ~= tgt;
pos(mv) = pos(mv) + sign(tgt(mv) - pos(mv));
end
