function F = fit_arm(opts)
%FIT_ARM  Fit the right arm's weight and friction to the REAL manos of 24-26 Nov 2026 (set membership on a grid).
%   F = fit_arm()          the full fit (~20-30 min), writes results/fit_arm_*
%   F = fit_arm(opts)      opts.quick (false): a coarse grid for a fast look
%                          opts.write (true):  write the results files
%                          opts.cache / opts.fromCache: a .mat file for stage 1
%
%   WHAT IS FITTED (all in % of the motor's 100 % stall torque at 12 V,
%   T100 = 1.85 N*m at the shoulder; only RATIOS to the motor torque can be
%   identified from these data, see below):
%     g  gravity torque of the arm held horizontal with the elbow straight
%     f  break-away (static) friction at the shoulder
%     c  sliding (Coulomb) friction at the shoulder (c <= f)
%   plus, for EACH run, a battery factor s (0.90-1.10 = 10.8-13.2 V): the
%   same start gave "normal" and "stall": primary runs 45 (stall, a4007c9e)
%   and 48 (normal, 0dfe4a3d), both start 0 deg, target 115 deg, need
%   s <= 0.965 and s >= 0.990 (also secondary runs 98/99, 1143d126, a few
%   seconds apart - but a body contact cannot be excluded for 98). So a
%   fixed deterministic arm cannot explain all runs; a run-to-run spread is
%   needed and is reported (the smallest +-band that explains every primary run).
%   s stands for everything that scales the motor torque from run to run
%   (battery voltage under load, motor temperature, gearbox efficiency);
%   the data cannot tell these apart.
%
%   THE REAL DATA USED (data/past_tests, made from alzona-final/static/arduino.log):
%   - primary runs (fit_mano_specs: elbow straight during the rise):
%       normal 1,2,3,5,6,7,8,44,47-54,62,66: rise done, the "wrist back" line
%       at up_s, and (A1/A2) the descent done in descent_ramp_s (both from
%       whole-second log stamps: +-1 s);
%       stall (group C) 43,45,46,64,65: the lag guard fired at stopAfter_s +-1 s;
%   - direct serial trace 25 Nov 14:25 (evidence/direct_traces, 1143d126,
%     elbow at rest = straight), static force balances; each angle may be
%     off by one encoder count (0.68 deg):
%     (a = the REAL arm angle = armAngleScale x the printed firmware angle,
%     plant_params, since 1 Dec 2026; the printed angles are below)
%       H1  held at 49.6 deg with exactly 9 % for 4.3 s:        |g sin a - 9 s| <= f
%       H5  from that hold, at 4 % the arm fell:                g sin a - 4 s >= f
%       H3a stopped at 24.5 deg with -2 % (gravity + push down): g sin a + 2 s <= f
%       H3b moved again with -6 %:                              g sin a + 6 s >= f
%       H2  stood at 0.0 deg with -4 % (hold, error 0):        4 s - g sin(0.7) <= f
%   - secondary runs (elbow moving in the rise, or not straight at rest:
%     the plant's elbow geometry is an ESTIMATE): counted afterwards, they
%     do not set the fit, and since 1 Dec 2026 they do not choose phi either
%     (stage 3 below: the primary runs choose, ties go to the ESTIMATE 0.234).
%   EXCLUDED: G (37 runs, the arm did not move: hardware), D 80-86 (forearm
%   collision), F2 75-79 (encoder angles off by ~100 deg), F1 74 and E 101
%   (cause not established; 101 is shown on the full twin).
%
%   METHOD (two stages):
%   1. fit_mano_reduced (validated against the full twin by
%      fit_validate_reduced) runs the RISE of every candidate (g, f, c) at
%      11 battery factors for each distinct primary run condition. A
%      candidate stays in when, for every primary run, some s in the band
%      gives the run's outcome and timing - or the outcome flips between
%      two neighbouring s with the right side of the timing window (the
%      stall time grows without bound as s nears the critical value, so a
%      matching s lies in between; stage 2 checks this explicitly).
%   2. The survivors are run again for the WHOLE mano (rise, top, back
%      sweeps and the descent ramp) on a fine battery grid (steps of
%      0.005). A (g, f, c) is FEASIBLE when every primary run is explained
%      by some s in 1 +- d and the static holds hold for some s in that band.
%   The smallest band d with a feasible set is reported, with the median
%   and the range of g, f, c over that set.
%
%   See also fit_mano_specs, fit_mano_reduced, fit_validate_reduced, fit_climb.

if nargin < 1, opts = struct(); end
if ~isfield(opts, 'quick'), opts.quick = false; end
if ~isfield(opts, 'write'), opts.write = true; end
root = fileparts(fileparts(mfilename('fullpath')));
addpath(fullfile(root, 'fw'), fullfile(root, 'plant'), fullfile(root, 'sim'));
resDir = fullfile(root, 'results');

S = fit_mano_specs();
P = plant_params();
Fw = fw_params("a028a41b");                 % arm constants: identical in all 22 versions (arm_constants_by_version.csv)
PHI = 0.234;                                % forearm share of the gravity torque: ESTIMATE (ratio of the old placeholders)
TOLT = 0.1;                                 % s: the log's +-1 s (whole-second stamps) + 0.1 s for the reduced model's tick/sweep phases

% ---------------- the grids
if opts.quick
    gv = 18:2:36;  fv = 4:4:24;  crv = [0 0.5 1];  sv = 0.90:0.04:1.10;  sv2 = 0.90:0.01:1.10;
else
    gv = 16:1:38;  fv = 2:2:26;  crv = [0 0.25 0.5 0.75 1];  sv = 0.90:0.02:1.10;  sv2 = 0.90:0.005:1.10;
end
[Gg, Ff, Cr, Ss] = ndgrid(gv, fv, crv, sv);
par = struct('g_pct', Gg(:), 'f_pct', Ff(:), 'c_pct', Ff(:) .* Cr(:), 's', Ss(:), 'phi', PHI);
dims = size(Gg);
if numel(dims) < 4, dims(end + 1:4) = 1; end
n3 = prod(dims(1:3));

used = S(S.use ~= "excluded", :);
prim = used.use == "primary";
sec = used.use == "secondary";
nRun = height(used);
key = compose('%g|%g|%s|%g|%g|%g|%g|%g|%g|%g|%g', used.target_deg, used.start_deg, used.elbowMode, ...
    used.elbowFromDeg, used.elbowRestUs, used.elbowUpUs, used.elbowSteps, used.sweepMs, used.wristUp_s, ...
    used.downRate_dps, used.sweepBackMs);
[~, ~, condOf] = unique(key, 'stable');
primConds = unique(condOf(prim)).';

% ================= STAGE 1: the rise, coarse battery grid, primary conditions only
if isfield(opts, 'fromCache') && isfile(opts.fromCache)
    Cc = load(opts.fromCache, 'sim1', 'T100', 'gv', 'fv', 'crv', 'sv');
    assert(isequal(Cc.gv, gv) && isequal(Cc.fv, fv) && isequal(Cc.crv, crv) && isequal(Cc.sv, sv), ...
        'fit_arm: the cache was made with another grid');
    sim1 = Cc.sim1;  T100 = Cc.T100;
else
    sim1 = struct('outcome', cell(max(condOf), 1), 'tStop', [], 'upS', []);
    tic;
    for k = primConds
        spec = table2struct(used(find(condOf == k, 1), :));
        R = fit_mano_reduced(spec, par, P, struct('tEnd_s', 11.5, 'fw', Fw));
        sim1(k).outcome = int8(R.outcome);  sim1(k).tStop = single(R.tStop_s);  sim1(k).upS = single(R.upS);
        fprintf('stage 1: condition %d: %.0f s so far\n', k, toc);
    end
    T100 = R.T100_Nm;
    if isfield(opts, 'cache'), save(opts.cache, 'sim1', 'T100', 'gv', 'fv', 'crv', 'sv', '-v7.3'); end
end
ns = numel(sv);
ex1 = false(n3, ns, nRun);                   % explains run r at s (directly or by a bracket ending at s)
for r = find(prim).'
    q = sim1(condOf(r));
    o = reshape(q.outcome, n3, ns);  tS = reshape(double(q.tStop), n3, ns);  uS = reshape(double(q.upS), n3, ns);
    if used.obs(r) == "normal"
        direct = o == 1 & abs(uS - used.up_s(r)) < 1 + TOLT;
        brk = [false(n3, 1), o(:, 1:end - 1) == 2 & o(:, 2:end) == 1 & uS(:, 2:end) < used.up_s(r) + 1 + TOLT];
    else
        direct = o == 2 & abs(tS - used.stopAfter_s(r)) < 1 + TOLT;
        brk = [o(:, 1:end - 1) == 2 & tS(:, 1:end - 1) < used.stopAfter_s(r) + 1 + TOLT & o(:, 2:end) == 1, false(n3, 1)];
    end
    ex1(:, :, r) = direct | brk;
end
KS = 1;  if isfield(P.right, 'armAngleScale'), KS = P.right.armAngleScale; end   % real arm deg per firmware deg (1 Dec 2026)
[H1, Hnames] = staticHolds(par.g_pct, par.f_pct, par.s, KS);
H1 = reshape(all(H1, 2), n3, ns);
bands = 0:0.02:0.10;
inB1 = abs(sv - 1) <= max(bands) + 1e-9;
nPrim1 = sum(squeeze(any(ex1(:, inB1, prim), 2)), 2);
hOk1 = any(H1(:, inB1), 2);
stage1 = nPrim1 == nnz(prim) & hOk1;
if nnz(stage1) == 0                          % nothing explains all: keep the best ones for stage 2
    stage1 = nPrim1 == max(nPrim1(hOk1)) & hOk1;
end
cand = find(stage1);
fprintf('stage 1: %d of %d (g,f,c) pass (all primary runs with s in 0.90-1.10 + holds)\n', numel(cand), n3);
[G3, F3, CR3] = ndgrid(gv, fv, crv);
C3 = F3 .* CR3;

% ================= STAGE 2: the whole mano, fine battery grid, for the survivors
ns2 = numel(sv2);
[ci, si] = ndgrid(cand, 1:ns2);
par2 = struct('g_pct', G3(ci(:)), 'f_pct', F3(ci(:)), 'c_pct', C3(ci(:)), 's', sv2(si(:)).', 'phi', PHI);
ex2 = false(numel(cand), ns2, nRun);
tic;
for k = primConds
    spec = table2struct(used(find(condOf == k, 1), :));
    R = fit_mano_reduced(spec, par2, P, struct('tEnd_s', 40, 'fw', Fw, 'descent', true));
    for r = find(prim & condOf == k).'
        ex2(:, :, r) = reshape(explains(R, used(r, :), TOLT), numel(cand), ns2);
    end
    fprintf('stage 2: condition %d: %.0f s so far\n', k, toc);
end
H2 = staticHolds(par2.g_pct, par2.f_pct, par2.s, KS);
H2 = reshape(all(H2, 2), numel(cand), ns2);
nFeas = zeros(size(bands));
for b = 1:numel(bands)
    inB = abs(sv2 - 1) <= bands(b) + 1e-9;
    nFeas(b) = nnz(all(squeeze(any(ex2(:, inB, prim), 2)), 2) & any(H2(:, inB), 2));
end
bStar = find(nFeas > 0, 1);
allExplained = ~isempty(bStar);
if ~allExplained, bStar = numel(bands); end
band = bands(bStar);
inB = abs(sv2 - 1) <= band + 1e-9;
exB = squeeze(any(ex2(:, inB, :), 2));                 % candidate x run
if nRun == 1, exB = exB(:); end
nPrimEx = sum(exB(:, prim), 2);
hOk = any(H2(:, inB), 2);
feas = nPrimEx == nnz(prim) & hOk;
if ~any(feas), feas = nPrimEx == max(nPrimEx(hOk)) & hOk; end
fg = G3(cand(feas));  ff = F3(cand(feas));  fc = C3(cand(feas));
cen = [median(fg), median(ff), median(fc)];
dg = gv(2) - gv(1);  df = fv(2) - fv(1);
dist = ((fg - cen(1)) / dg).^2 + ((ff - cen(2)) / df).^2 + ((fc - cen(3)) / df).^2;
% the chosen value: among the feasible ones, the twin at s = 1 (12 V) should
% reproduce as many primary runs as possible (the battery state of a
% typical run); ties go to the one nearest the medians
iS1f = find(abs(sv2 - 1) < 1e-9, 1);
at12 = sum(squeeze(ex2(:, iS1f, prim)), 2);
at12f = at12(feas);
cands12 = find(at12f == max(at12f));
[~, j] = min(dist(cands12));
iBest = cands12(j);
best = [fg(iBest), ff(iBest), fc(iBest)];
nAt12 = at12f(iBest);
inW = abs(sv2 - 1) <= 0.06 + 1e-9;                     % a wider, still plausible band (+-0.7 V)
exW = squeeze(any(ex2(:, inW, :), 2));
feasW = sum(exW(:, prim), 2) == nnz(prim) & any(H2(:, inW), 2);
if ~any(feasW), feasW = feas; end
fgW = G3(cand(feasW));  ffW = F3(cand(feasW));  fcW = C3(cand(feasW));

% which runs / holds bound the feasible set: candidates that miss exactly one
nearMiss = nPrimEx == nnz(prim) - 1 & hOk;
bound = zeros(nRun, 1);
for r = find(prim).', bound(r) = nnz(nearMiss & ~exB(:, r)); end
Hb = reshape(staticHolds(par2.g_pct, par2.f_pct, par2.s, KS), numel(cand), ns2, []);
hNear = zeros(numel(Hnames), 1);
allPrim = nPrimEx == nnz(prim);
for h = 1:numel(Hnames)
    others = true(numel(cand), 1);
    for h2 = setdiff(1:numel(Hnames), h), others = others & any(Hb(:, inB, h2), 2); end
    hNear(h) = nnz(allPrim & others & ~any(Hb(:, inB, h), 2));
end

% ================= STAGE 3: every used run (primary + secondary) at the best candidate,
% the fine battery grid, three forearm shares phi (the split is not identifiable)
phiList = [0.05 0.10 0.15 PHI 0.30 0.40];
[PH, SV] = ndgrid(phiList, sv2);
par3 = struct('g_pct', best(1) * ones(numel(PH), 1), 'f_pct', best(2) * ones(numel(PH), 1), ...
    'c_pct', best(3) * ones(numel(PH), 1), 's', SV(:), 'phi', PH(:));
okPhi = false(nRun, numel(phiList));
allRuns = repmat(struct('outcome', [], 'upS', [], 'tStop', [], 'desc', [], 'descDur', [], 'descDeg', [], 'hold', []), nRun, numel(phiList));
for k = unique(condOf).'
    spec = table2struct(used(find(condOf == k, 1), :));
    R = fit_mano_reduced(spec, par3, P, struct('tEnd_s', 40, 'fw', Fw, 'descent', true));
    for r = find(condOf == k).'
        m = reshape(explains(R, used(r, :), TOLT), numel(phiList), ns2);
        okPhi(r, :) = any(m(:, inB), 2).';
        for j = 1:numel(phiList)
            sel = sub2ind(size(PH), j * ones(1, ns2), 1:ns2);
            allRuns(r, j) = struct('outcome', R.outcome(sel), 'upS', R.upS(sel), 'tStop', R.tStop_s(sel), ...
                'desc', R.descOutcome(sel), 'descDur', R.descDur_s(sel), 'descDeg', R.descStart_deg(sel), ...
                'hold', R.holdAngle_deg(sel)); %#ok<AGROW>
        end
    end
end
% the forearm share phi: the one that explains the most PRIMARY runs, ties
% to the ESTIMATE 0.234. It rests on the plant's elbow geometry (bend sign,
% straight pulse, bend plane), which is an ESTIMATE. CHANGED 1 Dec 2026:
% until then the secondary runs were counted too (primary + secondary). On
% 28 Nov both rules gave 0.234 (primary 21 21 21 23 21 20). With
% armAngleScale 0.76 every phi up to 0.30 explains all 23 primary runs and
% the old rule would pick 0.05 only because it explains more SECONDARY runs
% (25 against 21 at 0.234), i.e. ~20 g for the forearm + D8 + hand. The
% secondary runs are the fit's independent check, so they must not choose a
% value; they are still counted for every phi in F.secondaryPhi.
tot = sum(okPhi(prim, :), 1);
cPhi = find(tot == max(tot));
[~, j] = min(abs(phiList(cPhi) - PHI));
jPhi = cPhi(j);
PHIfit = phiList(jPhi);
bestRuns = allRuns(:, jPhi);
explainedBest = okPhi(:, jPhi);
iS1 = find(abs(sv2 - 1) < 1e-9, 1);
names = ["running", "normal", "stall", "noEncoder"];
sLo = NaN(nRun, 1);  sHi = NaN(nRun, 1);  sTxt = strings(nRun, 1);
for r = 1:nRun
    m = explains(struct('outcome', bestRuns(r).outcome, 'upS', bestRuns(r).upS, 'tStop_s', bestRuns(r).tStop, ...
        'descOutcome', bestRuns(r).desc, 'descDur_s', bestRuns(r).descDur), used(r, :), TOLT);
    if any(m), sLo(r) = min(sv2(m)); sHi(r) = max(sv2(m)); end
    sTxt(r) = sRanges(sv2(m));
end
T = table(used.run, used.fw, used.group, used.use, used.obs, used.up_s, used.stopAfter_s, used.descentRamp_s, ...
    used.start_deg, used.target_deg, used.descentStart_deg, ...
    reshape(names(arrayfun(@(b) b.outcome(iS1), bestRuns) + 1), [], 1), arrayfun(@(b) b.upS(iS1), bestRuns), ...
    arrayfun(@(b) b.tStop(iS1), bestRuns), arrayfun(@(b) b.descDur(iS1), bestRuns), ...
    arrayfun(@(b) b.descDeg(iS1), bestRuns), explainedBest, sLo, sHi, sTxt, used.reason, ...
    'VariableNames', {'run', 'fw', 'group', 'use', 'real_outcome', 'real_up_s', 'real_stop_s', 'real_descent_s', ...
    'start_deg', 'target_deg', 'real_descent_start_deg', 'twin_outcome_s1', 'twin_wristBack_s_s1', ...
    'twin_stop_s_s1', 'twin_descent_s_s1', 'twin_descent_start_deg_s1', 'explained_in_band', ...
    's_min_explaining', 's_max_explaining', 's_explaining', 'note'});

% ================= the 26 Nov runs on the FULL twin (a028a41b): runs 101 (E) and 102
full26 = fullTwin26(best, PHIfit, [1 - band, 1, 1 + band]);

% ================= plausibility: what mass does the fitted gravity torque mean?
Vlist = [12, 13];
plaus = struct();
for v = 1:numel(Vlist)
    G0 = [min(fg), best(1), max(fg)] / 100 * T100 * Vlist(v) / 12;    % N*m
    ks = 1;  if isfield(P.right, 'armAngleScale'), ks = P.right.armAngleScale; end
    Mt = G0 / (P.gravity_mps2 * ks);                                   % kg*m (the shaft feels the arm's weight x armAngleScale)
    m2 = PHIfit * Mt / P.right.foreCom_m;
    m1 = ((1 - PHIfit) * Mt - m2 * P.right.upperLength_m) / P.right.upperCom_m;
    plaus(v).V = Vlist(v);  plaus(v).G0_Nm = G0;  plaus(v).M_kgm = Mt;
    plaus(v).m1_kg = m1;  plaus(v).m2_kg = m2;  plaus(v).total_kg = m1 + m2;
end

% ================= pack
F = struct();
F.T100_Nm = T100;
F.grid = struct('g', gv, 'f', fv, 'cRatio', crv, 's1', sv, 's2', sv2);
F.phiStage12 = PHI;
F.phi = PHIfit;
F.nStage1 = numel(cand);
F.primaryExplainedAt12V = nAt12;
F.bands = bands;  F.nFeasible = nFeas;  F.band = band;
F.allPrimaryExplained = allExplained;
F.best = struct('g_pct', best(1), 'f_pct', best(2), 'c_pct', best(3));
F.median = struct('g_pct', cen(1), 'f_pct', cen(2), 'c_pct', cen(3));
F.range = struct('g_pct', [min(fg) max(fg)], 'f_pct', [min(ff) max(ff)], 'c_pct', [min(fc) max(fc)]);
F.rangeWide = struct('g_pct', [min(fgW) max(fgW)], 'f_pct', [min(ffW) max(ffW)], 'c_pct', [min(fcW) max(fcW)]);
F.feasible = table(fg, ff, fc, 'VariableNames', {'g_pct', 'f_pct', 'c_pct'});
F.nPrimary = nnz(prim);  F.nSecondary = nnz(sec);
F.primaryExplainedBest = nnz(explainedBest(prim));
F.secondaryExplainedBest = nnz(explainedBest(sec));
F.secondaryMissed = used.run(sec & ~explainedBest).';
F.secondaryPhi = table(phiList(:), sum(okPhi(prim, :), 1).', sum(okPhi(sec, :), 1).', ...
    'VariableNames', {'phi', 'primary_explained', 'secondary_explained'});
F.boundingRuns = sortrows(table(used.run(prim), bound(prim), 'VariableNames', {'run', 'near_miss_candidates'}), ...
    'near_miss_candidates', 'descend');
F.boundingHolds = table(Hnames(:), hNear, 'VariableNames', {'hold', 'near_miss_candidates'});
F.runs = T;
F.full26 = full26;
F.plausibility = plaus;
F.excluded = S(S.use == "excluded", {'run', 'fw', 'group', 'reason'});
F.created = string(datetime('now', 'Format', 'yyyy-MM-dd HH:mm:ss'));
fprintf('band +-%.1f %%: %d feasible (g,f,c); best g=%g f=%g c=%g; ranges g %g-%g f %g-%g c %g-%g\n', ...
    100 * band, nnz(feas), best, min(fg), max(fg), min(ff), max(ff), min(fc), max(fc));

if opts.write
    writetable(T, fullfile(resDir, 'fit_arm_runs.csv'));
    save(fullfile(resDir, 'fit_arm_result.mat'), 'F');
    plotFeasible(F, nPrim1, hOk1, G3, F3, C3, gv, fv, prim, fullfile(resDir, 'fit_arm.png'));
    plotRuns(F, bestRuns, sv2, inB, fullfile(resDir, 'fit_arm_runs.png'));
end
end


% =====================================================================
function m = explains(R, row, tolT)
% Does each simulated candidate explain the real run in `row`?
if row.obs == "stall"
    m = R.outcome == 2 & abs(R.tStop_s - row.stopAfter_s) < 1 + tolT;
    return
end
m = R.outcome == 1 & abs(R.upS - row.up_s) < 1 + tolT;
if row.descentDone && isfinite(row.descentRamp_s)
    m = m & R.descOutcome == 1 & abs(R.descDur_s - row.descentRamp_s) < 1 + tolT;
end
end


function txt = sRanges(s)
% "0.935-0.960, 1.000-1.100" from a sorted list of grid values
if isempty(s), txt = ""; return; end
s = s(:).';
d = diff(s);
step = min(d(d > 0));
if isempty(step), txt = sprintf('%.3f', s); return; end
cut = [0, find(d > step * 1.5), numel(s)];
parts = strings(1, numel(cut) - 1);
for i = 1:numel(cut) - 1
    a = s(cut(i) + 1);  b = s(cut(i + 1));
    if a == b, parts(i) = sprintf('%.3f', a); else, parts(i) = sprintf('%.3f-%.3f', a, b); end
end
txt = strjoin(parts, ', ');
end


function [H, names] = staticHolds(g, f, s, ks)
% The direct serial trace of 25 Nov 14:25 (shoulder_only, 1143d126, elbow
% at rest = straight), as static force balances in % of T100. Each angle
% may be off by one encoder count (0.68 deg); the inequality is taken at
% the end of that interval that is easiest to meet (so no real case is
% thrown out by the rounding). The angles are the PRINTED (encoder) ones;
% gravity acts at the real arm angle ks x that (ks = armAngleScale,
% plant_params, 1 Dec 2026; the gravity torque g is at the gearbox output).
if nargin < 4, ks = 1; end
a1 = [48.9 50.3];              % "R 49.6 deg 9 %" for 4.3 s (hold, error 0.4 deg < 1 deg: output constant)
H1 = abs(g * sind(ks * a1(1)) - 9 * s) <= f | abs(g * sind(ks * a1(2)) - 9 * s) <= f | ...
     (g * sind(ks * a1(1)) - 9 * s) .* (g * sind(ks * a1(2)) - 9 * s) <= 0;
H5 = g * sind(ks * 50.3) - 4 * s >= f;      % at 6.9 s: output 4 %, the arm FELL from that hold
H3a = g * sind(ks * 23.8) + 2 * s <= f;     % 8.4-8.7 s: stopped at 24.5 deg while pushed down at -2 %
H3b = g * sind(ks * 25.2) + 6 * s >= f;     % 9.0-9.3 s: at -6 % it moved again (24.5 -> 16.3 deg)
H2 = 4 * s - g * sind(ks * 0.7) <= f;       % 10.4-11.5 s: at 0.0 deg with -4 % (error 0), it did not move
H = [H1, H5, H3a, H3b, H2];
names = ["H1 hold 49.6 deg at 9 %", "H5 falls at 4 %", "H3a stops at 24.5 deg with -2 %", ...
    "H3b moves at -6 %", "H2 stands at 0 deg with -4 %"];
end


function out = fullTwin26(best, phi, sList)
% Runs 101 (E, stopped at 3 s) and 102 (normal, start 2.0 deg) of 26 Nov ran
% a028a41b, which the full replica supports: run the full twin.
warning('off', 'run_twin:liveIno');  warning('off', 'run_twin:climbGear');
Fw = fw_params("a028a41b");
rows = {};
for s = sList
    pp = fit_plant_from_par(plant_params(Fw), best(1), best(2), best(3), s, phi);
    o = run_twin(struct('duration_s', 40, 'fwParams', Fw, 'plantParams', pp, 'commands', {{1.0, "mano"}}));
    L = o.log;  rel = L.t_s - 1;
    kw = find(startsWith(L.text, "MANO: wrist back"), 1);
    k = find(contains(L.text, "angle move stopped"), 1);
    kb = find(L.text == "Right arm back at the start", 1);
    stopT = NaN;  stopWhy = "";  upS = NaN;  backT = NaN;  dStart = NaN;  dDur = NaN;
    if ~isempty(k), stopT = rel(k); stopWhy = extractAfter(L.text(k), "stopped: "); end
    if ~isempty(kw)
        upS = rel(kw);
        kd = find(startsWith(L.text, "> Right -> ") & L.t_s > L.t_s(kw), 1);
        if ~isempty(kd)
            dStart = str2double(regexp(L.text(kd), '-> (-?[0-9.]+)', 'tokens', 'once'));
            if ~isempty(kb), dDur = rel(kb) - rel(kd); end
        end
    end
    if ~isempty(kb), backT = rel(kb); end
    rows(end + 1, :) = {s, stopT, stopWhy, upS, dStart, dDur, backT}; %#ok<AGROW>
end
out = cell2table(rows, 'VariableNames', {'s', 'stop_s', 'stop_message', 'wristBack_s', 'descentStart_deg', ...
    'descent_s', 'armBack_s'});
out.real = repmat("run 102: normal, wrist back 9 s, descent start 120.9 deg, descent 21 s; run 101: stall at 3 s", ...
    height(out), 1);
end


function plotFeasible(F, nPrim1, hOk1, G3, F3, C3, gv, fv, prim, file)
% Stage 1 coverage in (g, f) and (g, c), with the stage-2 feasible set on top.
fig = figure('Visible', 'off', 'Position', [100 100 1300 560]);
theme(fig, "light");
tl = tiledlayout(fig, 1, 2, 'TileSpacing', 'compact');
nP = nnz(prim);
score = reshape(nPrim1, size(G3));
score(~reshape(hOk1, size(G3))) = -1;
gg = linspace(gv(1), gv(end), 100);
% panel 1: g-f
ax = nexttile(tl);
Z = squeeze(max(score, [], 3)).';
imagesc(ax, gv, fv, Z);  axis(ax, 'xy');  colormap(ax, parula(nP + 2));  clim(ax, [-1 nP]);
cb = colorbar(ax);  cb.Label.String = sprintf('stage 1: primary runs explained (of %d); -1 = breaks a direct-trace hold', nP);
hold(ax, 'on');
Pp = plant_params();  ksP = 1;  if isfield(Pp.right, 'armAngleScale'), ksP = Pp.right.armAngleScale; end   % the real arm angle = ksP x the printed one
plot(ax, gg, gg * sind(ksP * 23.8) + 2, 'w--', 'LineWidth', 1.3);
plot(ax, gg, gg * sind(ksP * 50.3) - 4, 'w:', 'LineWidth', 1.8);
plot(ax, gg, abs(gg * sind(ksP * 49.6) - 9), 'w-.', 'LineWidth', 1.3);
plot(ax, F.feasible.g_pct, F.feasible.f_pct, 'ro', 'MarkerSize', 7, 'LineWidth', 1.5);
plot(ax, F.best.g_pct, F.best.f_pct, 'rp', 'MarkerSize', 18, 'MarkerFaceColor', 'r');
xlabel(ax, 'g: arm gravity torque, horizontal, elbow straight (% of T100)');
ylabel(ax, 'f: break-away friction (% of T100)');
title(ax, 'g-f: the direct-trace holds make f ~ 0.4-0.75 g');
legend(ax, {'H3a: stops at 24.5 deg with -2 % (f above)', 'H5: falls from 49.6 deg at 4 % (f below)', ...
    'H1: holds 49.6 deg at 9 % (f above)', sprintf('feasible after stage 2 (band \\pm%.1f%%)', 100 * F.band), ...
    'chosen value'}, 'Location', 'northwest', 'TextColor', 'w', 'Color', [0.25 0.25 0.25]);
ylim(ax, [fv(1) fv(end)]);
% panel 2: g-c
ax = nexttile(tl);
cv = unique(round(C3(:), 6)).';
Zc = -ones(numel(cv), numel(gv));
for i = 1:numel(gv)
    for j = 1:numel(cv)
        m = G3 == gv(i) & abs(C3 - cv(j)) < 1e-6;
        if any(m(:)), Zc(j, i) = max(score(m)); end
    end
end
imagesc(ax, gv, cv, Zc);  axis(ax, 'xy');  colormap(ax, parula(nP + 2));  clim(ax, [-1 nP]);
hold(ax, 'on');
plot(ax, gg, 35 - gg, 'w--', 'LineWidth', 1.3);
plot(ax, F.feasible.g_pct, F.feasible.c_pct, 'ro', 'MarkerSize', 7, 'LineWidth', 1.5);
plot(ax, F.best.g_pct, F.best.c_pct, 'rp', 'MarkerSize', 18, 'MarkerFaceColor', 'r');
xlabel(ax, 'g (% of T100)');  ylabel(ax, 'c: sliding friction (% of T100)');
title(ax, 'g-c: the 35 % mano cap binds near g + c = 35 (stall vs pass)');
legend(ax, {'g + c = 35 % (the cap, static)', 'feasible after stage 2', 'chosen value'}, 'Location', 'northeast', ...
    'TextColor', 'w', 'Color', [0.25 0.25 0.25]);
br = F.boundingRuns(F.boundingRuns.near_miss_candidates > 0, :);
if isempty(br)
    txt = "no single run bounds the stage-2 set";
else
    txt = "runs that bound the set (stage-2 candidates missing only that run): " + ...
        strjoin(compose('%d (%d)', br.run(1:min(8, end)), br.near_miss_candidates(1:min(8, end))), ', ');
end
title(tl, {sprintf('Right arm fit from the real manos of 24-26 Nov (T100 = %.2f N*m at 12 V; %d primary runs + 5 direct-trace holds)', ...
    F.T100_Nm, nP), txt});
exportgraphics(fig, file, 'Resolution', 130);
close(fig);
end


function plotRuns(F, bestRuns, sv2, inB, file)
% Real vs twin, run by run, at the chosen candidate (s = 1, and the band).
T = F.runs;
fig = figure('Visible', 'off', 'Position', [100 100 1400 900]);
theme(fig, "light");
tl = tiledlayout(fig, 4, 1, 'TileSpacing', 'compact');
x = 1:height(T);
isN = T.real_outcome == "normal";
iS1 = find(abs(sv2 - 1) < 1e-9, 1);
rng = @(v) [min(v(inB(:) & isfinite(v(:)))), max(v(inB(:) & isfinite(v(:))))];
panels = {'upS', 'tStop', 'descDur'};
ttl = {'Normal runs: "wrist back" line (rise + top), s', 'Stalled runs (group C): "mano: the arm is not moving", s', ...
    'Normal runs: descent ramp (start line -> "back at the start"), s'};
realCol = {'real_up_s', 'real_stop_s', 'real_descent_s'};
rows = {isN, ~isN, isN};
for p = 1:3
    ax = nexttile(tl);  hold(ax, 'on');
    sel = rows{p} & isfinite(T.(realCol{p}));
    errorbar(ax, x(sel), T.(realCol{p})(sel), ones(nnz(sel), 1), 'ko', 'MarkerFaceColor', 'k', ...
        'DisplayName', 'real (log, \pm1 s)');
    v1 = arrayfun(@(b) b.(panels{p})(iS1), bestRuns);
    plot(ax, x(sel), v1(sel), 'bs', 'MarkerFaceColor', 'b', 'DisplayName', 'twin, s = 1');
    for r = find(sel).'
        rr = rng(bestRuns(r).(panels{p}));
        if numel(rr) == 2 && all(isfinite(rr))
            plot(ax, [r r], rr, '-', 'Color', [0.3 0.5 1], 'LineWidth', 3, 'HandleVisibility', 'off');
        end
    end
    ylabel(ax, 's');  title(ax, ttl{p} + " (blue bar: twin over s in 1\pm" + sprintf('%.3f', F.band) + ")");
    set(ax, 'XTick', x, 'XTickLabel', string(T.run), 'FontSize', 7);  xlim(ax, [0 numel(x) + 1]);
    legend(ax, 'Location', 'northwest');
end
ax = nexttile(tl);  hold(ax, 'on');
for r = 1:height(T)
    sl = sv2(T.s_min_explaining(r) <= sv2 & sv2 <= T.s_max_explaining(r));
    if T.use(r) == "primary", col = [0 0.45 0.74]; else, col = [0.55 0.55 0.55]; end
    if ~isN(r), mk = 'v'; else, mk = 'o'; end
    if T.explained_in_band(r), face = col; else, face = 'w'; end
    if ~isempty(sl)
        plot(ax, [r r], [min(sl) max(sl)], '-', 'Color', col, 'LineWidth', 2, 'HandleVisibility', 'off');
        plot(ax, r, mean([min(sl) max(sl)]), mk, 'Color', col, 'MarkerFaceColor', face, 'HandleVisibility', 'off');
    else
        plot(ax, r, 0.89, 'x', 'Color', [0.8 0 0], 'HandleVisibility', 'off');
    end
end
yline(ax, 1 + [-1 1] * F.band, 'k--', 'HandleVisibility', 'off');
ylabel(ax, 'battery factor s');  ylim(ax, [0.88 1.11]);
title(ax, 'Battery factors (x 12 V) at which the twin explains each run: blue = primary, grey = secondary (elbow geometry ESTIMATE), v = stall, x = none, open = outside the band');
set(ax, 'XTick', x, 'XTickLabel', string(T.run), 'FontSize', 7);  xlim(ax, [0 numel(x) + 1]);  xlabel(ax, 'run');
title(tl, sprintf('Real manos vs the fitted twin (g = %g %%, f = %g %%, c = %g %% of T100 = %.2f N*m); %d/%d primary, %d/%d secondary explained', ...
    F.best.g_pct, F.best.f_pct, F.best.c_pct, F.T100_Nm, F.primaryExplainedBest, F.nPrimary, ...
    F.secondaryExplainedBest, F.nSecondary));
exportgraphics(fig, file, 'Resolution', 130);
close(fig);
end
