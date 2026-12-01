function X = fit_cad_crosscheck()
%FIT_CAD_CROSSCHECK  Does the fitted arm weight agree with the team's 3D-print parts?  (a CROSS-CHECK only)
%   X = fit_cad_crosscheck() writes results/fit_cad_crosscheck.csv.
%
%   WHAT IT COMPARES
%   The arm fit (sim/fit_arm.m) can only measure the arm's gravity torque
%   RELATIVE to the motor: g, in % of T100, the shoulder torque at 100 %
%   duty (read from results/fit_arm_result.mat: 26 %, one grid point, since
%   the fit of 1 Dec 2026 with armAngleScale 0.76; 22 %, range 22-25 %, on
%   28 Nov). With the DATASHEET motor model (T100 = 1.85 N*m at 12 V) that
%   is a "mass x centre-of-mass distance" of only 0.0645 kg*m (0.042-0.047
%   on 28 Nov, without the scale).
%   Here the same quantity is estimated from the real parts instead:
%     - the printed parts of ONE right arm, from cad/parts/parts.csv (the
%       team's STL files; volume of each closed mesh) and their surface area
%       (read again from cad/original/*.stl, same splitting as
%       cad/split_stl_parts.m);
%     - PLA 1.24 g/cm3; the infill is NOT known, so each part gets a bound:
%         LOW  = "walls only": a 0.8 mm skin (2 perimeters of a 0.4 mm
%                nozzle) and no infill: 1.24 x min(volume, area x 0.8 mm)
%         TYP  = 1.2 mm skin + 20 % infill (a common slicer default)
%         HIGH = solid: 1.24 x volume
%     - the servos on the arm: the elbow D26 broke on 24 Nov and its
%       replacement's model is NOT known (the twin models it as a standard
%       180-deg hobby servo since 1 Dec 2026): 55-58 g, from a typical
%       MG996R-class hobby servo (55 g) to the REV Smart Robot Servo
%       REV-41-1097 (2.05 oz = 58 g, REV datasheet, read 28 Nov 2026), which
%       D26 was until 24 Nov; D8 and D27 are of UNKNOWN model (spec open
%       question 21): a TYPICAL standard-size servo, 40-60 g;
%     - each item's distance from the shoulder axle along the straight arm:
%       ESTIMATES from the lengths in plant_params (upper arm 0.196 m since
%       1 Dec 2026 = 33 cm photo - 13.4 cm fitted to the 30 Nov video, was
%       0.28 m; forearm tube 0.20 m, hand 0.10 m) and the part sizes.
%   NOT counted (no STL yet, or not on the arm): the beige shoulder cover /
%   sleeve of the upper arm (comes with the upper-body STL), screws, servo
%   horns, wires, bearings, any metal hub; the LEFT hand (p09: other arm);
%   the belt (waist). So, IF every counted part was on the arm on 24-26 Nov,
%   the CAD numbers undercount the real arm; the LOW column also assumes
%   >= 0.8 mm walls and D8/D27 >= 40 g (a micro servo is not excluded).
%
%   THE FITTED VALUES ARE NOT CHANGED BY THIS. It only says how far the
%   datasheet motor model (T100) is from the real arm: what the fit measures
%   robustly is the RATIO (gravity torque / motor torque per %).
%
%   See also fit_arm, fit_write_summary, plant_params.

root = fileparts(fileparts(mfilename('fullpath')));
addpath(fullfile(root, 'plant'));
resDir = fullfile(root, 'results');
P = plant_params();
rho = 1.24;                 % g/cm3, PLA. TYPICAL value (1.24-1.25 for most PLA filaments)
tLow = 0.08;  tTyp = 0.12;  infTyp = 0.20;   % cm skin thickness (0.8 / 1.2 mm), typical infill 20 %
gN = P.gravity_mps2;

% ---------------- 1) the parts: volume (parts.csv) + surface area (STL)
parts = readtable(fullfile(root, 'cad', 'parts', 'parts.csv'), 'TextType', 'string');
area = containers.Map();
for f = ["arm_wrist_hand_ALL.stl", "elbow_cover_v3_ALL.stl"]
    [vols, areas] = stlPieces(fullfile(root, 'cad', 'original', f));
    rowsF = parts(parts.file == f, :);
    for k = 1:height(rowsF)
        n = rowsF.part_no(k);
        assert(abs(vols(n) - rowsF.volume_cm3(k)) < 1e-6 * max(1, vols(n)), ...
            'fit_cad_crosscheck: part %s %d volume %.4f is not parts.csv %.4f', f, n, vols(n), rowsF.volume_cm3(k));
        area(sprintf('%s#%d', f, n)) = areas(n);
    end
end

% ---------------- 2) which parts belong to ONE right arm, and where
% distance from the shoulder axle, straight arm, metres: [low nominal high]
L1 = P.right.upperLength_m;                  % 0.196 m shoulder -> elbow axle (photo 33 cm - 13.4 cm, fitted to the 30 Nov video; was 0.28)
A = "arm_wrist_hand_ALL.stl";  E = "elbow_cover_v3_ALL.stl";
% file, part numbers, name, tier, why, distance [lo nom hi]
items = {
    A, 10,     "right hand (solid model, 159 mm)", "placed", ...
        "the right hand (p09 is the mirror LEFT hand: other arm, not counted). ASSUMPTION: the team said the hands' STLs come later - not known this solid-model hand was on the arm on 24-26 Nov; the VARIANT rows below leave it out", L1 + [0.20 0.25 0.29]
    A, [1 4],  "forearm tube, 2 halves (204 + 170 deg of a 75 mm tube)", "placed", ...
        "drawn on the arm in alzona_look (the white forearm)", L1 + [0.06 0.10 0.13]
    A, [5 6],  "elbow fork (clevis), 2 halves", "placed", ...
        "drawn on the arm: joins the elbow axle to the forearm", L1 + [0.00 0.03 0.05]
    E, [1 2],  "elbow cover, 2 halves", "placed", ...
        "drawn on the arm as the elbow ball, around the elbow axle", L1 + [-0.02 0 0.02]
    E, [3 4],  "elbow axle caps, 2", "placed", ...
        "drawn on the arm, both ends of the elbow axle", L1 + [-0.01 0 0.01]
    A, [2 3],  "upper-arm half shells around servo D27, 2", "probable", ...
        "same print bed, identical halves of 88 mm (fits the upper arm); not drawn: place inside the sleeve unclear", [0.05 0.12 min(0.23, L1)]
    A, [7 8],  "wrist housing halves (one with a servo block), 2", "probable", ...
        "same print bed; the servo block fits the wrist servo D8; not drawn: place unclear", L1 + [0.14 0.17 0.20]
    A, [11 12], "wrist discs (servo-horn clamp + end plate), 2", "probable", ...
        "same print bed, 64 mm discs at the wrist turn; not drawn: hidden", L1 + [0.17 0.19 0.21]
    };
servos = {
    "servo D26 (elbow): replaced after 24 Nov, model unknown (until 24 Nov a REV Smart Robot Servo REV-41-1097)", [55 55 58.1], "TYPICAL MG996R-class hobby servo 55 g .. REV SRS DATASHEET 58.1 g (2.05 oz)", ...
        "on the upper arm near the elbow (plant_params: upper arm incl. D26)", L1 + [-0.06 -0.03 0]
    "servo D8 (wrist): model unknown", [40 50 60], "TYPICAL standard-size servo (REV SRS = 58 g)", ...
        "inside the end of the forearm (plant_params: forearm + D8 + hand)", L1 + [0.15 0.18 0.20]
    "servo D27 (below the shoulder): model unknown", [40 50 60], "TYPICAL standard-size servo (REV SRS = 58 g)", ...
        "3 cm below the shoulder axle (sm_params ASSUMPTION), up to the upper-arm shells", [0.03 0.05 0.12]
    };

nI = size(items, 1);  nS = size(servos, 1);
item = strings(0, 1);  tier = item;  why = item;  src = item;
vol = [];  ar = [];  mLo = [];  mTy = [];  mHi = [];  dLo = [];  dNo = [];  dHi = [];
for k = 1:nI
    [f, nums, name, tr, wy, d] = items{k, :};
    v = 0;  a = 0;  lo = 0;  ty = 0;
    for n = nums
        vk = parts.volume_cm3(parts.file == f & parts.part_no == n);
        ak = area(sprintf('%s#%d', f, n));
        sk = min(vk, ak * tLow);  sT = min(vk, ak * tTyp);
        v = v + vk;  a = a + ak;
        lo = lo + rho * sk;  ty = ty + rho * (sT + infTyp * (vk - sT));
    end
    item(end + 1, 1) = name + " (" + f + " p" + strjoin(compose('%02d', nums), '+p') + ")"; %#ok<AGROW>
    tier(end + 1, 1) = tr;  why(end + 1, 1) = wy;  %#ok<AGROW>
    src(end + 1, 1) = "cad/parts/parts.csv volume_cm3 + STL surface area; PLA 1.24 g/cm3 TYPICAL; print ASSUMPTIONS lo 0.8 mm walls no infill, typ 1.2 mm walls + 20 % infill, hi solid; distances from the shoulder = ESTIMATES from the photo lengths";  %#ok<AGROW>
    vol(end + 1, 1) = v;  ar(end + 1, 1) = a;  %#ok<AGROW>
    mLo(end + 1, 1) = lo;  mTy(end + 1, 1) = ty;  mHi(end + 1, 1) = rho * v;  %#ok<AGROW>
    dLo(end + 1, 1) = d(1);  dNo(end + 1, 1) = d(2);  dHi(end + 1, 1) = d(3);  %#ok<AGROW>
end
for k = 1:nS
    [name, m, sr, wy, d] = servos{k, :};
    item(end + 1, 1) = name;  tier(end + 1, 1) = "servo";  why(end + 1, 1) = wy;  src(end + 1, 1) = sr;  %#ok<AGROW>
    vol(end + 1, 1) = NaN;  ar(end + 1, 1) = NaN;  %#ok<AGROW>
    mLo(end + 1, 1) = m(1);  mTy(end + 1, 1) = m(2);  mHi(end + 1, 1) = m(3);  %#ok<AGROW>
    dLo(end + 1, 1) = d(1);  dNo(end + 1, 1) = d(2);  dHi(end + 1, 1) = d(3);  %#ok<AGROW>
end
% moments (kg*m): low = low mass at the low distance, etc.
MLo = mLo / 1000 .* dLo;  MTy = mTy / 1000 .* dNo;  MHi = mHi / 1000 .* dHi;
T = table(item, tier, vol, ar, mLo, mTy, mHi, dLo, dNo, dHi, MLo, MTy, MHi, why, src, ...
    'VariableNames', {'item', 'tier', 'volume_cm3', 'area_cm2', 'mass_lo_g', 'mass_typ_g', 'mass_hi_g', ...
    'dist_lo_m', 'dist_nom_m', 'dist_hi_m', 'moment_lo_kgm', 'moment_typ_kgm', 'moment_hi_kgm', 'why_counted', 'source'});

% ---------------- 3) totals and the comparison with the fit
F = load(fullfile(resDir, 'fit_arm_result.mat'), 'F');  F = F.F;
T100 = F.T100_Nm;                                   % 1.849 N*m: datasheet motor, 12 V, 18.93:1, 0.97^2
gFit = [F.range.g_pct(1), F.best.g_pct, F.range.g_pct(2)] / 100;   % [lowest best highest] fitted g (1 Dec 2026: 0.26 0.26 0.26; 28 Nov: 0.22 0.22 0.25)
gTxt = sprintf('g = %g %%, range %g-%g %%', 100 * gFit(2), 100 * gFit(1), 100 * gFit(3));
ks = 1;  if isfield(P.right, 'armAngleScale'), ks = P.right.armAngleScale; end   % real arm deg per firmware deg (plant_params, 1 Dec 2026)
MtFit = gFit * T100 / (gN * ks);                    % kg*m with the datasheet T100 (the shaft feels the arm's weight x armAngleScale)
isPlaced = T.tier == "placed";  isProb = T.tier == "probable";  isServo = T.tier == "servo";
fore = T.dist_nom_m > L1 + 0.005;                   % forearm + wrist + hand (past the elbow axle)
sumRow = @(sel) [sum(T.mass_lo_g(sel)), sum(T.mass_typ_g(sel)), sum(T.mass_hi_g(sel)), ...
    sum(T.moment_lo_kgm(sel)), sum(T.moment_typ_kgm(sel)), sum(T.moment_hi_kgm(sel))];
tot = {
    "TOTAL placed printed parts + 3 servos", isPlaced | isServo
    "TOTAL all printed parts of one arm (placed + probable) + 3 servos", isPlaced | isProb | isServo
    "TOTAL beyond the elbow (elbow fork + forearm + wrist + D8 + hand; placed + probable)", (isPlaced | isProb | isServo) & fore
    };
add = table();
for k = 1:size(tot, 1)
    s = sumRow(tot{k, 2});
    add = [add; mkRow(tot{k, 1}, "total", s(1:3), [NaN NaN NaN], s(4:6), ...
        "sum of the rows above (no shoulder sleeve, screws, wires, horns; IF all counted parts were on the arm on 24-26 Nov)", ...
        "this file")]; %#ok<AGROW>
end
add = [add; mkRow("FIT: arm mass x CoM with the DATASHEET T100 (" + gTxt + ")", "fit", [NaN NaN NaN], ...
    [NaN NaN NaN], MtFit([1 2 3]), ...
    sprintf('g x T100 / (9.81 x armAngleScale %.2f), T100 = %.3f N*m (REV-41-1291 at 12 V x 18.93 x 0.97^2); results/fit_summary.csv', ks, T100), ...
    "fit_arm: primary runs 1,2,3,5-8,43-54,62,64-66 + direct trace 25 Nov 14:25")];
add = [add; mkRow(sprintf("FIT: forearm + D8 + hand mass x its distance from the shoulder (upperLength + foreCom = %.3f m; plant_params, phi = %.3g ESTIMATE)", L1 + P.right.foreCom_m, P.right.foreMass_kg * P.right.foreCom_m / (P.right.upperMass_kg * P.right.upperCom_m + P.right.foreMass_kg * (L1 + P.right.foreCom_m))), "fit", ...
    1000 * P.right.foreMass_kg * [1 1 1], [NaN NaN NaN], ...
    P.right.foreMass_kg * (L1 + P.right.foreCom_m) * [1 1 1], "plant_params right.foreMass_kg (T100- and phi-dependent)", ...
    "fit_arm + phi ESTIMATE")];
sAll = sumRow(isPlaced | isProb | isServo);  sPl = sumRow(isPlaced | isServo);
% ratio CAD / fit: lowest = smallest CAD (placed, walls only) over the largest fitted g
ratio = [sPl(4) / MtFit(3), sAll(5) / MtFit(2), sAll(6) / MtFit(1)];
add = [add; mkRow("RATIO: CAD mass x CoM / fitted mass x CoM", "implication", [NaN NaN NaN], [NaN NaN NaN], ratio, ...
    sprintf('lo = placed parts walls-only vs the highest fitted g (%g %%); typ = all parts typical print vs the best g (%g %%); hi = all parts solid vs the lowest g (%g %%)', ...
    100 * gFit(3), 100 * gFit(2), 100 * gFit(1)), "this file")];
% LOW-case variants (assumptions the data cannot exclude): the solid-model
% right hand not on the arm; and, besides, D8 and D27 10-g micro servos
% (D26 stays at its low value). Moments at the LOW distances, as above.
isHand = startsWith(T.item, "right hand");
isD8 = startsWith(T.item, "servo D8");  isD27 = startsWith(T.item, "servo D27");
mMicro = 10;                                        % g, a typical 9-10 g micro servo (ASSUMPTION for this variant)
loNoHand = sum(T.moment_lo_kgm((isPlaced | isServo) & ~isHand));
loMicro = loNoHand - sum((T.mass_lo_g(isD8 | isD27) - mMicro) / 1000 .* T.dist_lo_m(isD8 | isD27));
d26lo = T.mass_lo_g(startsWith(T.item, "servo D26"));
vNames = ["placed printed parts + 3 servos WITHOUT the right hand (p10)", ...
    sprintf("placed printed parts + 3 servos without the right hand, D8 and D27 %g-g micro servos (D26 at its low %g g)", mMicro, d26lo)];
vVal = [loNoHand, loMicro];
for k = 1:2
    add = [add; mkRow("VARIANT LOW: " + vNames(k), "variant", [NaN NaN NaN], [NaN NaN NaN], [vVal(k) NaN NaN], ...
        "kg*m in moment_lo_kgm only (walls only, low distances); ASSUMPTIONS the data cannot exclude", "this file")]; %#ok<AGROW>
end
for k = 1:2
    add = [add; mkRow("RATIO VARIANT LOW: " + vNames(k) + " / fitted mass x CoM", "implication", [NaN NaN NaN], [NaN NaN NaN], ...
        [vVal(k) / MtFit(3) NaN NaN], sprintf('ratio in moment_lo_kgm only, vs the highest fitted g (%g %%)', 100 * gFit(3)), "this file")]; %#ok<AGROW>
end
% what T100 the arm would need so that g is the fitted % of it
T100need = [sPl(4) * gN * ks / gFit(3), sAll(5) * gN * ks / gFit(2), sAll(6) * gN * ks / gFit(1)];
add = [add; mkRow("IMPLIED effective T100 (shoulder torque at 100 %, held still) for the CAD arm", "implication", ...
    [NaN NaN NaN], [NaN NaN NaN], T100need, ...
    sprintf('N*m (column moment_* holds N*m here) = CAD mass x CoM x 9.81 x armAngleScale %.2f / g; datasheet model %.3f N*m', ks, T100), "this file")];
add = [add; mkRow("IMPLIED factor on the datasheet torque per % duty", "implication", [NaN NaN NaN], [NaN NaN NaN], ...
    T100need / T100, "IF all counted parts were on the arm and nothing else carried its weight, the twin's kg values are smaller than the real ones by about this factor; g, f, c in % of T100 stay valid either way", ...
    "this file")];
X = [T; add];
writetable(X, fullfile(resDir, 'fit_cad_crosscheck.csv'));
fprintf('CAD arm (placed+probable+servos): %.0f-%.0f-%.0f g, mass x CoM %.3f-%.3f-%.3f kg*m\n', sAll(1:6));
fprintf('CAD placed+servos: %.0f-%.0f-%.0f g, %.3f-%.3f-%.3f kg*m\n', sPl(1:6));
fprintf('fit mass x CoM (datasheet T100): %.4f-%.4f kg*m; ratio %.1f / %.1f / %.1f; T100 needed %.2f / %.2f / %.2f N*m\n', ...
    MtFit(1), MtFit(3), ratio, T100need);
fprintf('LOW variants: without the hand %.4f kg*m (%.2f x the fit); also D8/D27 %g g: %.4f kg*m (%.2f x)\n', ...
    loNoHand, loNoHand / MtFit(3), mMicro, loMicro, loMicro / MtFit(3));
end


% =====================================================================
function R = mkRow(name, tier, m, d, M, why, src)
R = table(string(name), string(tier), NaN, NaN, m(1), m(2), m(3), d(1), d(2), d(3), M(1), M(2), M(3), ...
    string(why), string(src), 'VariableNames', {'item', 'tier', 'volume_cm3', 'area_cm2', 'mass_lo_g', ...
    'mass_typ_g', 'mass_hi_g', 'dist_lo_m', 'dist_nom_m', 'dist_hi_m', 'moment_lo_kgm', 'moment_typ_kgm', ...
    'moment_hi_kgm', 'why_counted', 'source'});
end


function [vols, areas] = stlPieces(file)
% Volume (cm3) and surface area (cm2) of each connected piece of an STL,
% numbered like cad/split_stl_parts.m (pieces of >= 200 triangles, the
% biggest first). The file is only read as numbers (stlread).
TR = stlread(file);
P = double(TR.Points);  F = double(TR.ConnectivityList);
[P, ~, ic] = unique(round(P * 1000) / 1000, 'rows');
F = ic(F);
if size(F, 2) ~= 3, F = reshape(F, [], 3); end
F(F(:, 1) == F(:, 2) | F(:, 2) == F(:, 3) | F(:, 1) == F(:, 3), :) = [];
G = graph([F(:, 1); F(:, 2); F(:, 3)], [F(:, 2); F(:, 3); F(:, 1)], [], size(P, 1));
bin = conncomp(G);
fb = bin(F(:, 1))';
counts = accumarray(fb, 1);
[counts, order] = sort(counts, 'descend');
big = order(counts >= 200);
vols = zeros(numel(big), 1);  areas = vols;
for k = 1:numel(big)
    Fp = F(fb == big(k), :);
    p1 = P(Fp(:, 1), :);  p2 = P(Fp(:, 2), :);  p3 = P(Fp(:, 3), :);
    vols(k) = abs(sum(dot(p1, cross(p2, p3, 2), 2)) / 6) / 1000;          % mm3 -> cm3
    areas(k) = sum(vecnorm(cross(p2 - p1, p3 - p1, 2), 2, 2)) / 2 / 100;  % mm2 -> cm2
end
end
