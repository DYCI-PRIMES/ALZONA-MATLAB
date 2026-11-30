function C = fit_climb(opts)
%FIT_CLIMB  Fit the head bow (climb motor) to the 14 real bows of 27 Nov 2026 (telemetry + video).
%   C = fit_climb()        writes results/fit_climb.png and results/fit_climb_runs.csv
%   C = fit_climb(opts)    opts.write (true)
%
%   THE REAL DATA (no robot needed, all on disk):
%   - telemetry: data/telemetry_2026-11-27_snapshot.csv (runs 1-13) and
%     tests/data/telemetry_2282fbf3_2026-11-27_142721.csv (run 14): a T line
%     every 50 ms with climbOut (the motor duty the firmware sent) and the
%     limit switches. The climb ENCODER WAS DEAD (climbCnt 0), so the
%     firmware never saw the shaft move; the switches worked.
%   - video: results/video_climb_track.csv (runs 12 = "A" and 13 = "B"):
%     the head turn in degrees, 30 frames/s.
%   - the climb gear of all 14 runs: 3:1 + 4:1 + 5:1 = 54.83:1 (70f999cd,
%     0079d570 and 2282fbf3 line 440), so 100 % duty held still gives
%     T100c = 5.20 N*m at the output (12 V, datasheet motor, 0.97^3).
%
%   METHOD: the plant's climb (AlzonaPlant's equations, vectorized) is
%   DRIVEN by the real climbOut of each run (the 50 ms values, linear in
%   between, a cut to 0 placed 10 ms after the last non-zero sample). The
%   plant's position is NOT fed back (the encoder was dead), exactly like
%   on the robot. A grid of candidates (G gravity, Tc sliding friction,
%   S_end travel to the end where the head stops) is checked against:
%     (1) runs 12, 13: the shaft reaches its end when the video head
%         reaches 95 % of its final turn (+-0.08 s);
%     (2) runs 8-11: BOTTOM closes again after the +5 % push inside the
%         telemetry window (run 11: between its last data line and END);
%     (3) runs 8-13: BOTTOM stays open during the 3 s at 0 % (self-locking);
%   and, without simulation (force balance at rest):
%     (4) self-locking at the end with the motor off: Ts >= G;
%     (5) the +5 % push starts the way back: Ts <= G + 5 % of T100c;
%     (6) the bottom break-away of each run that moved: the BOTTOM switch
%         opened between two telemetry lines, so G + Ts + Tstick lies
%         between the duties of those lines (x T100c). With (4): G <= half
%         of the smallest such break-away.
%   The sliding friction Tc is set to <= Ts. The plant starts each run at
%   the moment BOTTOM opened (shaft 0.5 deg above the switch, at rest).
%   The switch travel x_sw (rest -> BOTTOM opens) follows from the video:
%   head turn at the moment BOTTOM opened / the linkage ratio.
%   The linkage ratio (head deg per shaft deg) assumes the head moves
%   rigidly with the shaft: lambda = final head turn / shaft travel.
%
%   See also fit_arm, AlzonaPlant, read_telemetry, track_video_climb.

if nargin < 1, opts = struct(); end
if ~isfield(opts, 'write'), opts.write = true; end
root = fileparts(fileparts(mfilename('fullpath')));
addpath(fullfile(root, 'fw'), fullfile(root, 'plant'), fullfile(root, 'sim'));
resDir = fullfile(root, 'results');

P = plant_params("2282fbf3");                % 54.83:1, 3 stages (the gear of all 27 Nov bows)
K = AlzonaPlant.motorConstants(P);
Cc = P.climb;
Nc = Cc.ratio;  eta = P.gear.stageEfficiency ^ Cc.stages;
Rtot = K.R_ohm + P.driver.pathR_ohm + P.driver.wireR_ohm;
T100c = eta * Nc * K.Kt_Nm_A * P.battery.voltage_V / Rtot;

% ---------------- the 14 runs
runs = read_telemetry({fullfile(root, 'data', 'telemetry_2026-11-27_snapshot.csv'), ...
    fullfile(root, 'tests', 'data', 'telemetry_2282fbf3_2026-11-27_142721.csv')});
nR = numel(runs);
assert(nR == 14, 'fit_climb: expected the 14 bows of 27 Nov, found %d', nR);
info = table((1:nR).', strings(nR, 1), NaN(nR, 1), NaN(nR, 1), NaN(nR, 1), NaN(nR, 1), NaN(nR, 1), NaN(nR, 1), ...
    NaN(nR, 1), NaN(nR, 1), NaN(nR, 1), 'VariableNames', {'run', 'firmware', 'maxPush_pct', 'open_lo_s', 'open_hi_s', ...
    'dutyOpen_lo_pct', 'dutyOpen_hi_pct', 'push5_s', 'close_lo_s', 'close_hi_s', 'cut_s'});
for r = 1:nR
    T = runs(r).T;
    t = T.ms / 1000;
    info.firmware(r) = runs(r).firmware;
    info.maxPush_pct(r) = -min(T.climbOut);
    k = find(~T.bottom, 1);                              % first line with BOTTOM open
    if ~isempty(k) && k > 1
        info.open_lo_s(r) = t(k - 1);  info.open_hi_s(r) = t(k);
        % the shaft broke away at most one line before BOTTOM opened: the
        % duty of the line before that is the lowest it can have needed
        info.dutyOpen_lo_pct(r) = -T.climbOut(max(k - 2, 1));
        info.dutyOpen_hi_pct(r) = -T.climbOut(k);
    end
    kc = find(T.climbOut == 0 & t > 0.1, 1);
    if ~isempty(kc), info.cut_s(r) = t(kc - 1) + 0.010; end
    kp = find(T.climbOut > 0, 1);
    if ~isempty(kp), info.push5_s(r) = t(kp); end
    if ~isempty(k)
        k2 = find(T.bottom & (1:height(T)).' > k, 1);
        if ~isempty(k2)
            info.close_lo_s(r) = t(k2 - 1);  info.close_hi_s(r) = t(k2);
        end
    end
end
% Run 11 ended "came down to the BOTTOM switch (inferred: closes after the
% last line)": its END line (= the bow over, BOTTOM pressed) came on the
% robot clock after robot_end_after_ms and by robot_end_by_ms
% (results/telemetry_replay_summary.csv, made by replay_telemetry).
% Runs 12 and 13 ended by a typed command: no way back in the data.
Srep = readtable(fullfile(resDir, 'telemetry_replay_summary.csv'), 'TextType', 'string');
r11 = Srep(Srep.run == 11, :);
assert(contains(r11.ended, "BOTTOM"), 'fit_climb: run 11 is expected to end on BOTTOM');
info.close_lo_s(11) = r11.robot_end_after_ms / 1000;
info.close_hi_s(11) = r11.robot_end_by_ms / 1000;
moved = ~isnan(info.open_hi_s);

% ---------------- the video of runs 12 and 13
V = readtable(fullfile(resDir, 'video_climb_track.csv'), 'TextType', 'string');
vid = struct();
for name = ["A", "B"]
    v = V(V.run == name & isfinite(V.run_s), :);
    final = median(v.head_turn_deg(v.run_s > 2.2 & v.run_s < 4.5));          % settled turn while held
    base = median(v.head_turn_deg(v.run_s < 0.3));
    reach = find(v.head_turn_deg - base >= 0.95 * (final - base) & v.run_s > 0.5, 1);
    vid.(name) = struct('t', v.run_s, 'head', v.head_turn_deg - base, 'final', final - base, ...
        'tEnd', v.run_s(reach), 'peak', max(v.head_turn_deg(v.run_s < 2.2)) - base);
end
vidRun = [12 13];
for q = 1:2
    nm = ["A", "B"];
    assert(abs(seconds(runs(vidRun(q)).start - datetime(2026, 11, 27, 14, 13, 18.958)) - (q - 1) * 8.843) < 0.1, ...
        'fit_climb: video run %s is not telemetry run %d', nm(q), vidRun(q));
end

% ---------------- grid of (G, Tc, S_end) - Ts is handled by force balances (4)-(5)
Gv = 0.10:0.05:1.60;  Tcv = 0:0.05:1.20;  Sv = 10:5:400;
[GG, TT, SS] = ndgrid(Gv, Tcv, Sv);
par = struct('G', GG(:), 'Tc', TT(:), 'S', SS(:));
N = numel(GG);
res = struct();
simRuns = find(moved).';
M = false(N, nR);                                                   % candidate explains run r
for r = simRuns
    T = runs(r).T;
    o = simBow(T, info(r, :), par, P, K, T100c);
    res(r).o = o;
    c = ~o.closedInHold;                                            % (3)
    if ismember(r, vidRun)                                         % (1)
        nm = "A";  if r == 13, nm = "B"; end
        c = c & abs(o.tEnd - vid.(nm).tEnd) <= 0.08;
    end
    if isfinite(info.close_hi_s(r))                                 % (2)
        c = c & o.tClose > info.close_lo_s(r) - 0.03 & o.tClose <= info.close_hi_s(r) + 0.03;
    end
    M(:, r) = c;
end
T5 = 0.05 * T100c;                                                  % +5 % held still
TbMax = info.dutyOpen_hi_pct / 100 * T100c;                         % break-away at the bottom, upper end per run
GmaxBreak = min(TbMax(moved)) / 2;                                  % (6) with Ts >= G
% The returns took 0.55-1.0 s with the same +5 % push: one fixed friction
% cannot give both. As for the arm's battery factor, each run may have its
% own sliding friction Tc_r within +-dTc of a common Tc; the smallest dTc
% that explains every run that moved is reported.
M4 = reshape(M, [numel(Gv), numel(Tcv), numel(Sv), nR]);
okG = GG <= GmaxBreak & TT <= GG + T5;                              % (6) and Tc <= Ts <= G + T5
dTcList = 0:0.05:0.50;
% a run that NO candidate explains, even with the widest friction band, is
% reported and left out of the requirement (it does not fit this model)
exMax = bandAny(M4, round(max(dTcList) / 0.05));
canEx = false(nR, 1);
for r = simRuns, canEx(r) = any(any(any(exMax(:, :, :, r) & okG))); end
need = simRuns(canEx(simRuns));
unexplained = simRuns(~canEx(simRuns));
nF = zeros(size(dTcList));  nBest = zeros(size(dTcList));
for q = 1:numel(dTcList)
    exq = bandAny(M4, round(dTcList(q) / 0.05));
    nEx = sum(exq(:, :, :, need), 4);
    nF(q) = nnz(nEx == numel(need) & okG);
    nBest(q) = max(nEx(okG));                                       % most runs one candidate explains
end
% the smallest friction band at which the largest number of runs is explained
qStar = find(nBest == max(nBest), 1);
dTc = dTcList(qStar);
exq = bandAny(M4, round(dTc / 0.05));
nEx = sum(exq(:, :, :, need), 4);
feas3 = nEx == nBest(qStar) & okG;
jointMissed = [];
if nBest(qStar) < numel(need)
    % which runs the feasible candidates leave out (most often)
    cnt = zeros(nR, 1);
    for r = need, cnt(r) = nnz(feas3 & ~exq(:, :, :, r)); end
    jointMissed = find(cnt > 0).';
end
feasG = feas3(:);
fG = par.G(feasG);  fTc = par.Tc(feasG);  fS = par.S(feasG);
cen = [median(fG), median(fTc), median(fS)];
d = ((fG - cen(1)) / 0.05).^2 + ((fTc - cen(2)) / 0.05).^2 + ((fS - cen(3)) / 5).^2;
[~, ib] = min(d);
best = [fG(ib), fTc(ib), fS(ib)];
Tsbest = max(best(1), best(2)) + T5 / 2;                            % middle of [max(G,Tc), G + T5]

% ---------------- the switch travel and the linkage, from the video
lam = @(S, xsw) [vid.A.final, vid.B.final] ./ (S + xsw);
headOpen = [interp1(vid.A.t, vid.A.head, [info.open_lo_s(12), info.open_hi_s(12)]); ...
            interp1(vid.B.t, vid.B.head, [info.open_lo_s(13), info.open_hi_s(13)])];
headOpen = max(headOpen, 0);
hf = mean([vid.A.final, vid.B.final]);
xswOf = @(S) [min(headOpen(:)), max(headOpen(:))] * S / (hf - max(headOpen(:)));
xswBest = mean(xswOf(best(3)));
lamBest = hf / (best(3) + xswBest);
lamRange = [hf / (max(fS) + max(xswOf(max(fS)))), hf / (min(fS) + min(xswOf(min(fS))))];

% ---------------- per-run results at the chosen candidate
idx = find(par.G == best(1) & par.Tc == best(2) & par.S == best(3), 1);
rows = table(info.run, info.firmware, info.maxPush_pct, info.open_lo_s, info.open_hi_s, info.push5_s, ...
    info.close_lo_s, info.close_hi_s, NaN(nR, 1), NaN(nR, 1), false(nR, 1), strings(nR, 1), ...
    'VariableNames', {'run', 'firmware', 'max_push_pct', 'real_open_lo_s', 'real_open_hi_s', 'push5_s', ...
    'real_close_lo_s', 'real_close_hi_s', 'twin_end_s', 'twin_close_s', 'twin_ok', 'note'});
rows.twin_Tc_Nm = NaN(nR, 1);
[iG, iT, iS] = ind2sub([numel(Gv), numel(Tcv), numel(Sv)], idx);
kBand = round(dTc / 0.05);
for r = 1:nR
    if moved(r)
        % this run's own Tc: the one nearest the common Tc (within +-dTc) that explains it
        cand = max(1, iT - kBand):min(numel(Tcv), iT + kBand);
        okT = cand(squeeze(M4(iG, cand, iS, r)));
        if isempty(okT), jT = iT; else, [~, q] = min(abs(okT - iT)); jT = okT(q); end
        j = sub2ind([numel(Gv), numel(Tcv), numel(Sv)], iG, jT, iS);
        rows.twin_end_s(r) = res(r).o.tEnd(j);
        rows.twin_close_s(r) = res(r).o.tClose(j);
        rows.twin_ok(r) = M(j, r);
        rows.twin_Tc_Nm(r) = Tcv(jT);
    else
        rows.note(r) = sprintf('BOTTOM never opened: break-away above %.0f %% (%.2f N*m) in this run', ...
            info.maxPush_pct(r), info.maxPush_pct(r) / 100 * T100c);
        rows.twin_ok(r) = true;   % the twin with this run's own sticking stays on BOTTOM by construction
    end
end
% ---------------- the break-away friction Ts inside [max(G, Tc), G + T5]
% The runs that opened BOTTOM most easily (no extra sticking) bound it from
% above: with zero sticking every run that moved must open BOTTOM by the end
% of its telemetry window. The plant is run from START at rest on the stop.
TsLo = max(best(1), best(2));  TsHi = best(1) + T5;
TsGrid = (TsLo:0.01:TsHi).';
okTs = true(numel(TsGrid), 1);
for r = find(moved).'
    TcR = rows.twin_Tc_Nm(r);
    nT = numel(TsGrid);
    pr = struct('G', best(1) * ones(nT, 1), 'Tc', TcR * ones(nT, 1), 'S', best(3), 'Ts', TsGrid, ...
        'stick', 0, 'xsw', xswBest);
    o3 = simBow(runs(r).T, info(r, :), pr, P, K, T100c, "start");
    okTs = okTs & o3.tOpen <= info.open_hi_s(r) + 0.005;
end
if any(okTs)
    TsRange = [TsLo, max(TsGrid(okTs))];
else
    TsRange = [TsLo, TsLo];      % even the smallest self-locking Ts opens some run too late (reported)
end
Tsbest = mean(TsRange);

% ---------------- per-run bottom sticking, from START (at rest on the bottom stop)
% The extra break-away each run needed on its bottom stop: the plant is run
% from START with the run's real duty and a grid of sticking values; the
% ones that open BOTTOM inside the run's telemetry window are kept.
stickGrid = (0:0.01:3.5).';
rows.stick_Nm = NaN(nR, 1);  rows.stick_lo_Nm = NaN(nR, 1);  rows.stick_hi_Nm = NaN(nR, 1);
rows.twin_open_s = NaN(nR, 1);  rows.twin_close_from_start_s = NaN(nR, 1);
for r = 1:nR
    TcR = rows.twin_Tc_Nm(r);
    if isnan(TcR), TcR = best(2); end
    nG = numel(stickGrid);
    pr = struct('G', best(1) * ones(nG, 1), 'Tc', TcR * ones(nG, 1), 'S', best(3), 'Ts', Tsbest, ...
        'stick', stickGrid, 'xsw', xswBest);
    o2 = simBow(runs(r).T, info(r, :), pr, P, K, T100c, "start");
    if moved(r)
        okS = o2.tOpen > info.open_lo_s(r) - 0.005 & o2.tOpen <= info.open_hi_s(r) + 0.005;   % +-5 ms: the grid of 10 mN*m
        if any(okS)
            rows.stick_lo_Nm(r) = min(stickGrid(okS));  rows.stick_hi_Nm(r) = max(stickGrid(okS));
            j = find(okS);  j = j(ceil(end / 2));
        else
            [~, j] = min(abs(o2.tOpen - (info.open_lo_s(r) + info.open_hi_s(r)) / 2));
        end
        rows.stick_Nm(r) = stickGrid(j);
        rows.twin_open_s(r) = o2.tOpen(j);
        rows.twin_close_from_start_s(r) = o2.tClose(j);
    else
        never = isnan(o2.tOpen);
        if any(never), rows.stick_lo_Nm(r) = min(stickGrid(never)); end   % it needs at least this
        rows.stick_Nm(r) = rows.stick_lo_Nm(r);  rows.stick_hi_Nm(r) = Inf;
    end
end
for nm = ["A", "B"]
    r = vidRun(1 + (nm == "B"));
    rows.note(r) = sprintf('video %s: head reaches 95 %% of %.2f deg at %.3f s (peak %.2f deg)', nm, ...
        vid.(nm).final, vid.(nm).tEnd, vid.(nm).peak);
end

C = struct();
C.T100c_Nm = T100c;  C.T5_Nm = T5;
C.info = info;  C.runs = rows;  C.video = vid;
C.grid = struct('G', Gv, 'Tc', Tcv, 'S', Sv);
C.nFeasible = nnz(feasG);
C.unexplainedRuns = unexplained;  C.requiredRuns = need;  C.jointMissed = jointMissed;  C.nBestByDTc = nBest;
C.dTc_Nm = dTc;  C.dTcList = dTcList;  C.nFeasibleByDTc = nF;
C.best = struct('G_Nm', best(1), 'Tc_Nm', best(2), 'Ts_Nm', Tsbest, 'S_end_deg', best(3), ...
    'xsw_deg', xswBest, 'linkRatio', lamBest);
C.range = struct('G_Nm', [min(fG) max(fG)], 'Tc_Nm', [min(fTc) max(fTc)], ...
    'Ts_Nm', TsRange, 'S_end_deg', [min(fS) max(fS)], ...
    'xsw_deg', [min(xswOf(min(fS))), max(xswOf(max(fS)))], 'linkRatio', lamRange);
C.GmaxFromBreakaway = GmaxBreak;
C.runsExplained = nnz(rows.twin_ok(moved));  C.runsMoved = nnz(moved);
C.created = string(datetime('now', 'Format', 'yyyy-MM-dd HH:mm:ss'));
fprintf('climb: %d feasible; G %.2f (%.2f-%.2f) Tc %.2f (%.2f-%.2f) S_end %.0f (%.0f-%.0f) deg; x_sw %.1f deg; lambda %.4f\n', ...
    nnz(feasG), best(1), min(fG), max(fG), best(2), min(fTc), max(fTc), best(3), min(fS), max(fS), xswBest, lamBest);

if opts.write
    writetable(rows, fullfile(resDir, 'fit_climb_runs.csv'));
    save(fullfile(resDir, 'fit_climb_result.mat'), 'C');
    plotClimb(C, runs, res, feasG, par, fullfile(resDir, 'fit_climb.png'));
end
end


% =====================================================================
function o = simBow(T, inf, par, P, K, T100c, mode)
% The plant's climb, driven by the run's real climbOut (no feedback).
%   mode "open"  (default): from the moment BOTTOM opened (shaft 0.5 deg above
%                the switch, at rest) - for the grid of (G, Tc, S_end);
%   mode "start": from START, at rest on the bottom stop (x_sw - 0.5 deg
%                below the switch... i.e. +x_sw-0.5 in the plant frame), with
%                the run's extra bottom sticking par.stick.
% Same equations as AlzonaPlant (advanceJoint, gearTorque, end stops,
% switch hysteresis 0.5 deg).
if nargin < 7, mode = "open"; end
Cc = P.climb;
Nc = Cc.ratio;  eta = P.gear.stageEfficiency ^ Cc.stages;
Rtot = K.R_ohm + P.driver.pathR_ohm + P.driver.wireR_ohm;
J = P.motor.rotorInertia_kgm2 * Nc^2 + Cc.loadInertia_kgm2;
bv = Cc.viscous_Nms;
Vb = P.battery.voltage_V;
G = par.G(:);  Tc = par.Tc(:);  N = numel(G);
if isfield(par, 'Ts'), Ts = max(par.Ts(:), Tc); else, Ts = max(G, Tc); end   % default: the smallest that self-locks (4)
if isfield(par, 'stick'), stick = par.stick(:) .* ones(N, 1); else, stick = zeros(N, 1); end
lo = -deg2rad(par.S(:)) .* ones(N, 1);                     % the end where the head stops
hys = deg2rad(Cc.switchHysteresis_deg);
if mode == "start"
    xsw = par.xsw(:) .* ones(N, 1);
    hi = deg2rad(xsw) - hys;                               % the bottom stop (rest)
    [ts, duty] = fit_climb_duty(T);
    th = hi;  pressed = true(N, 1);
else
    hi = deg2rad(2) * ones(N, 1);
    [ts, duty] = fit_climb_duty(T, (inf.open_lo_s + inf.open_hi_s) / 2);
    th = -hys * ones(N, 1);  pressed = false(N, 1);
end
w = zeros(N, 1);  stuck = true(N, 1);
tEndReached = NaN(N, 1);  tClose = NaN(N, 1);  tOpen = NaN(N, 1);  closedInHold = false(N, 1);
h = 1e-3;
cut = inf.cut_s;  push = inf.push5_s;
for k = 1:numel(ts)
    d = duty(k) / 100;
    iM = (Cc.motorWiring * d * Vb - K.Ke_Vs_rad * Nc * w) / Rtot;
    Tm = K.Kt_Nm_A * iM - K.b_Nms * Nc * w;
    back = Tm .* w < 0;
    Tg = eta * Nc * Tm;  Tg(back) = Nc * Tm(back) / eta;
    Td = Tg + G - bv * w;
    st = stuck | w == 0;
    TsE = Ts + stick .* (th >= hi - 1e-9);                  % sticks more on the bottom stop
    hold = st & abs(Td) <= TsE;
    brk = st & ~hold;
    wn = w;  wn(hold) = 0;
    wn(brk) = h * (Td(brk) - Tc(brk) .* sign(Td(brk))) / J;
    ix = find(~st);
    wm = w(ix) + h * (Td(ix) - Tc(ix) .* sign(w(ix))) / J;
    cr = wm .* w(ix) <= 0;  wm(cr) = 0;  wn(ix) = wm;
    stuck(hold) = true;  stuck(brk) = false;
    stuck(ix(cr)) = abs(Td(ix(cr))) <= Ts(ix(cr));  stuck(ix(~cr)) = false;
    w = wn;
    th = th + h * w;
    atLo = th < lo;  th(atLo) = lo(atLo);  w(atLo) = max(w(atLo), 0);
    atHi = th > hi;  th(atHi) = hi(atHi);  w(atHi) = min(w(atHi), 0);
    newEnd = isnan(tEndReached) & th <= lo + 1e-9;
    tEndReached(newEnd) = ts(k);
    was = pressed;
    pressed(was) = th(was) >= -hys;                         % opens only 0.5 deg above the switch
    pressed(~was) = th(~was) >= 0;                          % closes at the switch
    tOpen(was & ~pressed & isnan(tOpen)) = ts(k);
    if isfinite(cut) && isfinite(push) && ts(k) > cut && ts(k) < push
        closedInHold = closedInHold | (pressed & ~isnan(tOpen) | (pressed & mode == "open"));
    end
    newC = isnan(tClose) & pressed & ~was & ts(k) > push;
    tClose(newC) = ts(k);
end
o = struct('tEnd', tEndReached, 'tClose', tClose, 'tOpen', tOpen, 'closedInHold', closedInHold, ...
    'duty', duty, 'ts', ts);
end


function plotClimb(C, runs, res, feasG, par, file)
fig = figure('Visible', 'off', 'Position', [100 100 1350 900]);
theme(fig, "light");
tl = tiledlayout(fig, 2, 2, 'TileSpacing', 'compact');
info = C.info;
% (a) duty + switches of the runs that moved, with the twin's end/close times
ax = nexttile(tl);  hold(ax, 'on');
cols = lines(14);
for r = find(~isnan(info.open_hi_s)).'
    T = runs(r).T;
    plot(ax, T.ms / 1000, T.climbOut, '-', 'Color', cols(r, :), 'DisplayName', sprintf('run %d duty', r));
    yb = -70 - 3 * r;
    op = ~T.bottom;
    plot(ax, T.ms(op) / 1000, yb * ones(nnz(op), 1), '.', 'Color', cols(r, :), 'HandleVisibility', 'off');
    if isfinite(C.runs.twin_end_s(r)), plot(ax, C.runs.twin_end_s(r), yb, 'k^', 'MarkerFaceColor', cols(r, :), 'HandleVisibility', 'off'); end
    if isfinite(C.runs.twin_close_s(r)), plot(ax, C.runs.twin_close_s(r), yb, 'ks', 'MarkerFaceColor', cols(r, :), 'HandleVisibility', 'off'); end
end
xlabel(ax, 'time since START, s');  ylabel(ax, 'climbOut, %  (dots: BOTTOM open, real)');
title(ax, {'Runs 8-13: real duty, dots = BOTTOM open (real)', 'twin: triangle = shaft at its end, square = BOTTOM again'}, 'Interpreter', 'none');
legend(ax, 'Location', 'eastoutside');  ylim(ax, [-115 10]);
% (b) video head turn vs the twin's shaft x linkage
ax = nexttile(tl);  hold(ax, 'on');
nm = ["A", "B"];  rr = [12 13];
for q = 1:2
    v = C.video.(nm(q));
    plot(ax, v.t, v.head, '-', 'Color', cols(rr(q), :), 'DisplayName', sprintf('video %s (run %d), head turn', nm(q), rr(q)));
    xline(ax, v.tEnd, ':', 'Color', cols(rr(q), :), 'HandleVisibility', 'off');
    plot(ax, C.runs.twin_end_s(rr(q)), v.final, 'kp', 'MarkerFaceColor', cols(rr(q), :), 'MarkerSize', 12, ...
        'DisplayName', sprintf('twin: shaft at its end (run %d)', rr(q)));
    plot(ax, [info.open_lo_s(rr(q)), info.open_hi_s(rr(q))], [-0.3 -0.3], '-', 'Color', cols(rr(q), :), 'LineWidth', 4, ...
        'DisplayName', sprintf('BOTTOM opened (run %d)', rr(q)));
end
xlim(ax, [0 3]);  xlabel(ax, 'time since START, s');  ylabel(ax, 'head turn, deg');
title(ax, {sprintf('Video: head turn %.2f / %.2f deg', C.video.A.final, C.video.B.final), ...
    sprintf('linkage %.4f deg head per deg shaft (rigid-linkage assumption)', C.best.linkRatio)});
legend(ax, 'Location', 'southeast');
% (c) feasible (G, Tc) coloured by S_end
ax = nexttile(tl);  hold(ax, 'on');
scatter(ax, par.G(feasG), par.Tc(feasG), 30, par.S(feasG), 'filled');
cb = colorbar(ax);  cb.Label.String = 'S_{end}: shaft travel from BOTTOM to the end, deg';
plot(ax, C.best.G_Nm, C.best.Tc_Nm, 'rp', 'MarkerSize', 18, 'MarkerFaceColor', 'r');
xline(ax, C.GmaxFromBreakaway, 'k--', 'G \leq half the smallest bottom break-away', 'LabelVerticalAlignment', 'bottom');
xlabel(ax, 'G: gravity on the bow at the shaft (+ = back down), N*m');  ylabel(ax, 'T_c: sliding friction, N*m');
title(ax, {sprintf('%d feasible (G, T_c, S_{end})', C.nFeasible), 'return 0.6-1.0 s at +5 %, self-lock, video end time'});
% (d) break-away at the bottom per run
ax = nexttile(tl);  hold(ax, 'on');
for r = 1:height(info)
    if ~isnan(info.open_hi_s(r))
        plot(ax, [r r], [info.dutyOpen_lo_pct(r), info.dutyOpen_hi_pct(r)], '-', 'Color', [0 0.45 0.74], 'LineWidth', 6);
    else
        plot(ax, r, info.maxPush_pct(r), '^', 'Color', [0.85 0.33 0.1], 'MarkerFaceColor', [0.85 0.33 0.1], 'MarkerSize', 9);
    end
end
yline(ax, 100 * (C.best.G_Nm + C.best.Ts_Nm) / C.T100c_Nm, 'r--', 'G + T_s (no sticking)');
xlabel(ax, 'run (27 Nov, 13:59-14:27)');  ylabel(ax, 'duty, % (x 5.20 N*m)');
title(ax, {'Bottom break-away: bar = duty while BOTTOM opened', 'triangle = never opened (needs more than this)'}, 'Interpreter', 'none');
xlim(ax, [0 15]);  ylim(ax, [0 70]);  set(ax, 'XTick', 1:14);
title(tl, {'Head bow fit, 27 Nov (dead encoder: the plant driven by the real duty)', ...
    sprintf('G %.2f N*m, T_s %.2f, T_c %.2f, end %g deg, x_{sw} %.1f deg (ESTIMATE, bounded by the video)', ...
    C.best.G_Nm, C.best.Ts_Nm, C.best.Tc_Nm, C.best.S_end_deg, C.best.xsw_deg)});
exportgraphics(fig, file, 'Resolution', 130);
close(fig);
end


function ex = bandAny(M4, k)
% ex(G,Tc,S,r): some Tc within +-k grid steps of Tc explains run r
ex = M4;
for j = 1:k
    ex(:, 1:end - j, :, :) = ex(:, 1:end - j, :, :) | M4(:, 1 + j:end, :, :);
    ex(:, 1 + j:end, :, :) = ex(:, 1 + j:end, :, :) | M4(:, 1:end - j, :, :);
end
end
