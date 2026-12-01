function L = alzona_look(geo)
%ALZONA_LOOK  How ALZONA LOOKS in the 3D pictures: shapes, colours and shine.
%   L = alzona_look(geo)          geo from sm_geometry(sm_params())
%
%   This file only decides the LOOK. It has no physics and moves nothing.
%   render_alzona_sm.m puts every piece on its moving body and moves the
%   bodies with sm_fk (the same joint rule as the Simscape model), so the
%   arm still moves exactly as the physics says.
%
%   WHAT THE PICTURE SHOWS (team photos, 27-28 Nov 2026)
%     head     round glossy white helmet with a big dark glossy visor (like
%              an astronaut helmet), a white fin over the top that ends in
%              a brim above the visor, a black ring ("ear") on each side,
%              a slim white neck
%     blouse   cream Filipiniana blouse: 3D-printed bands with thin dark
%              gaps, a front opening, a stand-up Mandarin collar and gold
%              leaf vines on the chest and the collar
%     sleeves  tall "terno" butterfly sleeves, rounded-square with a point
%              on top, standing above the shoulders, with gold vines. Each
%              one turns WITH its upper arm.
%     arms     white PVC tubes, a white ball elbow in a fork, a white
%              3D-printed hand (four fingers and a thumb); at rest the
%              palm faces her body and the thumb points forward (photos
%              5/6 of 28 Nov; since 1 Dec 2026, was palm back)
%     waist    a shiny gold satin sash over a gold printed belt, a small
%              orange device on the left hip
%     skirt    a big floor-length cone of painted panels in a grid with gold
%              ribbon borders. The panels are made-up simple scenes drawn
%              by this code - NOT a copy of the team's artwork.
%
%   OUTPUT
%     L.parts(k)  one piece of the drawing:
%                   .name  what it is (see "REAL 3D-PRINT PARTS" below)
%                   .body  the moving part it rides on: 'torso', 'head',
%                          'climbShaft', 'shoulder', 'upper', 'forearm', 'hand'
%                   .mat   material name (a field of L.mat)
%                   .F .V  faces and vertices in that body's own frame (m)
%                   .X .Y .Z .C  only for the painted skirt: a grid of
%                          points and the picture painted on it
%     L.mat       colour and shine of every material
%     L.bg        background colour
%     L.floorZ    floor height (m, torso frame)
%     L.cam       camera: target, distance, view angle, default az/el
%     L.stlUsed   which real 3D-print parts were drawn (names)
%
%   SIZES. Every joint position, and the lengths the team measured (the
%   sleeve 28 cm tall and ~18.5 cm deep, sleeve top -> elbow 33 cm,
%   forearm 20 cm, hand 10 cm), are READ FROM geo, so the look always fits
%   the model. All other sizes (helmet, torso, skirt, ...) are only for
%   the picture: estimates from the photos. They do not change any mass.
%
%   REAL 3D-PRINT PARTS. A piece can be replaced by a real STL part: see
%   stlLibrary() at the end of this file. Add a row with the piece's name
%   and the part's MAT file (made by cad/split_stl_parts.m) and the
%   drawing uses the real shape instead of the simple one.

d = lookDims(geo);
P = {};      % the pieces, collected one by one

%% ================= HEAD (turned by the bow joint) =================
% Head frame: origin at the bow pivot. Helmet centre hc above it.
hC = [0 0 d.headC(3)];
hR = d.helmetR;                       % helmet radii (x y z), from the photos
m = [cosd(d.visorTilt) 0 -sind(d.visorTilt)];   % visor centre direction (forward, a bit down)
e1 = [0 1 0];
e2 = cross(m, e1);                    % "up" across the visor
g = d.visorHalfAngle;                 % visor size as an angle on the helmet
helmetPt = @(al, be) hC + ((cos(al) .* m) + (sin(al) .* cos(be)) .* e1 + (sin(al) .* sin(be)) .* e2) .* hR;
% white shell: everything except the visor hole
al = linspace(g, pi, 40)';  be = linspace(0, 2*pi, 73);  be(end) = [];
[X, Y, Z] = sphPts(helmetPt, al, be);
[F, V] = gridFV(X, Y, Z, true);
P{end+1} = pt('helmet', 'head', 'helmet', F, V);
% dark glossy visor: the same bulge, set back 6 mm
al = linspace(0, g, 16)';
[X, Y, Z] = sphPts(helmetPt, al, be);
[F, V] = gridFV(X - 0.006 * m(1), Y, Z - 0.006 * m(3), true);
P{end+1} = pt('visor', 'head', 'visor', F, V);
% white rim around the visor
rim = helmetPt(g * ones(numel(be), 1), be(:));
[F, V] = tubeFV(rim, 0.0065, 8, true);
P{end+1} = pt('helmetRim', 'head', 'helmet', F, V);
% the fin over the top that ends in a brim above the visor
[Ft, Vt, Fu, Vu] = finFV(hC, hR);
P{end+1} = pt('helmetFin', 'head', 'helmet', Ft, Vt);
P{end+1} = pt('helmetFin', 'head', 'finUnder', Fu, Vu);
% black rings ("ears") on both sides
for sgn = [-1 1]
    t = linspace(0, 2*pi, 61)';  t(end) = [];
    x = d.ringX + d.ringR * cos(t);
    z = hC(3) + d.ringZ + d.ringR * sin(t);
    y = sgn * hR(2) * sqrt(max(0, 1 - (x / hR(1)).^2 - ((z - hC(3)) / hR(3)).^2));
    nn = [x / hR(1)^2, y / hR(2)^2, (z - hC(3)) / hR(3)^2];
    nn = nn ./ vecnorm(nn, 2, 2);
    [F, V] = tubeFV([x y z] + 0.0025 * nn, 0.0055, 8, true);
    P{end+1} = pt('earRings', 'head', 'ring', F, V); %#ok<*AGROW>
end
% slim white neck
[F, V] = lathe([0 0.022 0.022 0.022 0.022 0], [0.06 0.06 0.06 hC(3) - 0.05 hC(3) - 0.05 hC(3) - 0.05], 24);
P{end+1} = pt('neck', 'head', 'pvc', F, V);

%% ================= BLOUSE (torso, does not move) =================
th = linspace(0, 2*pi, 97);  th(end) = [];
tor = @(z, t, s) torsoXYZ(z, t, d, s);
% the shell pieces with thin gaps between them (bottom, top of each)
pieces = d.bands;
for k = 1:size(pieces, 1)
    z1 = pieces(k, 1);  z2 = pieces(k, 2);
    z = linspace(z1, z2, 10)';
    if k == size(pieces, 1), z = linspace(z1, z2, 22)'; end   % the top piece (shoulders) needs more rows
    [F, V] = loftFV(@(u, v) tor(u, v, 1), z, th, true);
    P{end+1} = pt('bodice', 'torso', 'shell', F, V);
    % edge of the shell (seen in the gaps) and its inside
    for zz = [z1 z2]
        if k == size(pieces, 1) && zz == z2, continue; end
        [F, V] = loftFV(@(u, v) tor(zz + 0 * u, v, 1 - 0.07 * u), [0; 1], th, true);
        P{end+1} = pt('bodice', 'torso', 'shell', F, V);
    end
    if k < size(pieces, 1)
        [F, V] = loftFV(@(u, v) tor(u, v, 0.93), z, th, true);
        P{end+1} = pt('bodice', 'torso', 'shellIn', F, V);
    end
end
% the inside of the robot, seen through the gaps
[F, V] = loftFV(@(u, v) tor(u, v, 0.82), linspace(pieces(1, 1), pieces(end, 1) + 0.02, 6)', th, true);
P{end+1} = pt('insides', 'torso', 'dark', F, V);
for gz = mean([pieces(1:end-1, 2) pieces(2:end, 1)], 2)'
    for side = [-1 1]
        [F, V] = cylAlong([0.02 side * 0.10 gz], [0.05 side * 0.10 gz], 0.016);
        P{end+1} = pt('insides', 'torso', 'orange', F, V);
        [F, V] = cylAlong([-0.05 side * 0.06 gz - 0.03], [-0.05 side * 0.06 gz + 0.03], 0.006);
        P{end+1} = pt('insides', 'torso', 'metal', F, V);
    end
end
% the front opening: a thin dark line from the collar to the sash
zz = linspace(d.sashZ(2), d.collarZ(1) + 0.01, 30)';
[x, y, z] = tor(zz, zeros(size(zz)), 1.005);
[F, V] = tubeFV([x y z], 0.0016, 6, false);
P{end+1} = pt('frontOpening', 'torso', 'crease', F, V);
% shoulder top: a flat ring around the neck (under the collar)
[x1, y1] = tor(pieces(end, 2), th, 1);
[F, V] = gridFV([x1; 0.4 * x1], [y1; 0.4 * y1], pieces(end, 2) * ones(2, numel(th)), true);
P{end+1} = pt('bodice', 'torso', 'shell', F, V);

% stand-up Mandarin collar, open at the front
col = @(h, t, s) collarXYZ(h, t, d, s);
tc = linspace(d.collarGap, 2*pi - d.collarGap, 81);
hh = linspace(0, 1, 8)';
[F, V] = loftFV(@(u, v) col(u, v, 1), hh, tc, false);
P{end+1} = pt('collar', 'torso', 'shell', F, V);
[F, V] = loftFV(@(u, v) col(u, v, 0.86), hh, tc, false);
P{end+1} = pt('collar', 'torso', 'shellIn', F, V);
[F, V] = loftFV(@(u, v) col(1 + 0 * u, v, 1 - 0.14 * u), [0; 1], tc, false);   % top edge
P{end+1} = pt('collar', 'torso', 'shell', F, V);
for tEdge = [tc(1) tc(end)]                                                    % front edges
    [F, V] = loftFV(@(u, v) col(u, tEdge + 0 * u, 1 - 0.14 * v), hh, [0 1], false);
    P{end+1} = pt('collar', 'torso', 'shell', F, V);
end

% gold leaf vines on the chest (both sides) and on the collar
for sgn = [-1 1]
    s = linspace(0, 1, 46)';
    uv = [d.chestVineZ(1) + (d.chestVineZ(2) - d.chestVineZ(1)) * s, ...
          sgn * (0.17 + 0.62 * s.^1.3 + 0.10 * sin(2.2 * pi * s))];
    [F, V] = vineFV(@(u, v) tor(u, v, 1), uv, struct('nLeaves', 11, 'leafL', 0.038, 'leafW', 0.016, ...
        'curl', -sgn, 'curlR', 0.014, 'stemR', 0.0034, 'flowers', [0.22 0.5 0.78], 'pairs', true));
    P{end+1} = pt('chestGold', 'torso', 'gold', F, V);
    s = linspace(0, 1, 26)';
    uv = [0.235 + 0.11 * s, sgn * (0.34 + 0.75 * s - 0.08 * sin(pi * s))];
    [F, V] = vineFV(@(u, v) tor(u, v, 1), uv, struct('nLeaves', 6, 'leafL', 0.030, 'leafW', 0.013, ...
        'curl', sgn, 'curlR', 0.011, 'stemR', 0.0026, 'flowers', 0.9, 'pairs', true));
    P{end+1} = pt('chestGold', 'torso', 'gold', F, V);
    s = linspace(0, 1, 18)';
    uv = [0.15 + 0.70 * s, sgn * (0.62 + 0.80 * s)];
    [F, V] = vineFV(@(u, v) col(u, v, 1), uv, struct('nLeaves', 5, 'leafL', 0.020, 'leafW', 0.009, ...
        'curl', sgn, 'curlR', 0.007, 'stemR', 0.0018, 'flowers', [], 'pairs', false));
    P{end+1} = pt('collarGold', 'torso', 'gold', F, V);
end

%% ================= WAIST: sash, belt, hip device =================
% gold printed belt: a round ring, a little wider at the bottom (simple
% version; the real STL belt replaces it, see stlLibrary)
zb = linspace(d.beltZ(1), d.beltZ(2), 2)';
rb = @(z) d.beltR(2) + (d.beltR(1) - d.beltR(2)) * (z - d.beltZ(2)) / (d.beltZ(1) - d.beltZ(2));
[F, V] = lathe([rb(zb(1)) - 0.005; rb(zb(1)); rb(zb(1)); rb(zb(2)); rb(zb(2)); rb(zb(2)) - 0.005], ...
    [zb(1); zb(1); zb(1); zb(2); zb(2); zb(2)], 96);
P{end+1} = pt('belt', 'torso', 'beltGold', F, V);
% shiny satin sash wrapped over the top of the belt, with soft folds
zs = linspace(d.sashZ(1), d.sashZ(2), 14)';
ts = linspace(0, 2*pi, 145);  ts(end) = [];
[Zs, Ts] = ndgrid(zs, ts);
w = (Zs - mean(d.sashZ)) / (diff(d.sashZ) / 2);           % -1 bottom ... +1 top
rs = d.sashR + 0.006 * sqrt(max(0, 1 - w.^2)) + 0.0016 * sin(5 * Ts + 1.5 * w) .* (1 - w.^2);
[F, V] = gridFV(rs .* cos(Ts), rs .* sin(Ts), Zs, true);
P{end+1} = pt('sash', 'torso', 'satin', F, V);
% small orange device on the robot's LEFT hip (+Y), black screen outwards
[F, V] = roundBoxFV([0.032 0.020 0.045], 0.4);
Rz = rotZ(d.hipDeviceYaw);
P{end+1} = pt('hipDevice', 'torso', 'orange', F, V * Rz' + d.hipDevice);
[F, V] = roundBoxFV([0.024 0.004 0.034], 0.3);
P{end+1} = pt('hipDevice', 'torso', 'screen', F, (V + [0 0.019 0]) * Rz' + d.hipDevice);

%% ================= SKIRT: big cone of painted panels =================
[X, Y, Z, C] = skirtSurface(d);
s = pt('skirt', 'torso', 'skirt', [], []);
s.X = X;  s.Y = Y;  s.Z = Z;  s.C = C;
P{end+1} = s;
[F, V] = skirtRibbons(d);
P{end+1} = pt('skirtRibbons', 'torso', 'satin', F, V);

%% ================= CLIMB SHAFT =================
% Not drawn: on the real robot the climb gearbox is hidden inside the
% body. Its angle is still in the caption, and it shows as the head bow.

%% ================= RIGHT ARM (moves) =================
A = armPieces(d);
P = [P, A];

%% ================= LEFT ARM (not modelled: hangs still, mirror of the right arm at rest) ====
T0 = sm_fk(geo, struct());          % all joints at 0 = the rest pose
for k = 1:numel(A)
    a = A{k};
    Tb = T0.(a.body);
    V = a.V * Tb(1:3, 1:3)' + Tb(1:3, 4)';
    V(:, 2) = -V(:, 2);                         % mirror: right side -> left side
    a.V = V;
    a.F = a.F(:, [1 4 3 2]);                    % keep the faces' outside outward after the mirror
    a.body = 'torso';
    a.name = ['left_' a.name];
    P{end+1} = a;
end

%% ================= real 3D-print parts replace simple pieces =================
[P, used] = applyStl(P, geo, d);

L.parts = [P{:}];
L.stlUsed = used;
L.mat = materials();
L.bg = [0.935 0.94 0.95];
L.floorZ = d.floorZ;
% camera: whole robot, seen from the front-right (az 35 deg from the robot's right side)
L.cam = struct('target', [0.06 0 -0.08], 'dist', 6.0, 'va', 18.0, 'az', 35, 'el', 8);
end

% =====================================================================
%  SIZES
% =====================================================================
function d = lookDims(geo)
% Joint positions + measured lengths from geo; picture-only sizes from the photos.
J = geo.joints;  jn = {J.name};
jp = @(n) J(strcmp(jn, n)).p_m;
d.shoulder = jp('shoulder');            % right shoulder axle (torso frame)
v = jp('d27');      d.d27Below = -v(3); % D27 point below the axle (in the shoulder frame)
v = jp('elbow');    d.elbowZ = v(3);    % elbow centre in the 'upper' frame (negative)
v = jp('wrist');    d.foreLen = -v(3);  % forearm length (elbow -> wrist)
d.bowPivot = jp('bow');
d.climb = jp('climb');
S = geo.shapes;  sn = {S.name};
sh = @(n) S(strcmp(sn, n));
hd = sh('head');      d.headC = hd.pos_m;   % helmet centre in the head frame
cv = sh('cover');                            % the sleeve (measured): radius = half its 18.5 cm
d.sleeveDepth = cv.dims(1);                  % half of the long side (front-back), 0.0925 m
d.sleeveLen = cv.dims(2);                    % 0.28 m tall
d.sleeveTop = cv.pos_m(3) + cv.dims(2) / 2;  % top (the point) above the shoulder axle, 0.05 m
ch = sh('chest');     d.torso = ch.dims;     % depth, width, height of the old box
pm = geo.points(strcmp({geo.points.name}, 'palm'));
d.handLen = -2 * pm.pos_m(3);                % 0.10 m
% ----- picture-only sizes (photos, approx.) -----
d.sleeveWidth = 0.064;           % half of the short side (seen from the front, ~11.5-13 cm)
d.sleeveStraight = 0.45;         % side view: lower 45 % of the sleeve has straight sides
d.sleeveCorner = 0.70;           % front view: the rounded top corner starts at 70 % height
d.sleeveTipY = -0.034;           % the point leans to the outside (right arm: -Y)
d.helmetR = [0.124 0.119 0.140]; % helmet ~24 cm wide, ~28 cm tall
d.visorTilt = 30;                % deg: the visor looks forward and a little down
d.visorHalfAngle = deg2rad(52);  % visor size (it reaches the bottom of the helmet)
d.ringX = -0.010;  d.ringZ = -0.012;  d.ringR = 0.058;   % black side rings
% torso profile [z  half-depth  half-width] (m); the shoulders reach the sleeves.
% The blouse hangs from the SHOULDER LINE, 5 cm below the sleeve tops (as
% drawn since 27 Nov), not from the shoulder axle: since 1 Dec 2026 the axle
% sits 13.4 cm inside the sleeve (sm_params), and the blouse must not move with it.
zS = d.shoulder(3) + d.sleeveTop - 0.05;
yIn = abs(d.shoulder(2)) - d.sleeveWidth - 0.008;        % leave a small gap to the sleeve
% (the waist fits inside the real belt: a ring of ~24 cm, see the STL parts)
d.torsoProfile = [ ...
    -0.04  0.090  0.100
     0.06  0.090  0.100
     0.12  0.092  0.104
     0.15  0.097  0.118
     0.20  0.105  0.135
     0.25  0.112  0.150
     0.30  0.118  0.162
     zS-0.05 0.118 yIn*0.965
     zS-0.015 0.112 yIn
     zS+0.01 0.098 yIn*0.89
     zS+0.03 0.075 yIn*0.62
     zS+0.045 0.052 0.058];
d.torsoProfile(:, 2) = d.torsoProfile(:, 2) * (d.torso(1) / 2) / 0.12;
d.bands = [0.095 0.196; 0.204 0.296; 0.304 zS + 0.045];   % shell pieces [bottom top], gaps between
d.collarZ = [zS + 0.020, zS + 0.076];   % stand-up collar bottom/top
d.collarR = [0.060 0.068];
d.collarGap = 0.22;                     % rad: half of the front opening of the collar
d.chestVineZ = [0.150 zS + 0.012];
d.sashZ = [0.092 0.150];  d.sashR = 0.127;
d.beltZ = [-0.035 0.115];  d.beltR = [0.126 0.117];   % 15 cm tall ring (STL), radius bottom/top
d.hipDevice = [0.085 0.168 -0.030];  d.hipDeviceYaw = 40;   % deg
d.floorZ = -0.92;                       % the skirt reaches the floor
% the skirt cone starts just under the sash, over the lower half of the
% belt (photos: one gold band at the waist, then the skirt)
d.skirtTop = 0.030;  d.skirtTopR = [0.132 0.132];  d.skirtHemR = 0.36;
d.skirtCols = 10;  d.skirtRowT = [0 0.19 0.42 0.69 1];   % panel grid (rows from the top)
% forearm stack below the elbow centre (forearm frame, m)
d.forkTop = 0.022;                      % top of the fork's cheek plates above the elbow axle
d.tubeZ = [-0.056 -0.155];              % the forearm tube (two printed halves)
end

function M = materials()
% Colour + shine of each material. amb/diff/spec = how much ambient,
% diffuse and shiny light it reflects; exp = how small the shiny spot is;
% scr = 1 white highlights, lower = highlights in the object's own colour.
M.helmet  = mt([0.965 0.965 0.955], 0.40, 0.62, 0.60, 22, 1.0);
M.finUnder = mt([0.80 0.81 0.83], 0.45, 0.60, 0.30, 15, 1.0);
M.visor   = mt([0.10 0.11 0.14], 0.45, 0.45, 0.95, 30, 1.0);
M.ring    = mt([0.06 0.06 0.07], 0.50, 0.50, 0.25, 10, 1.0);
M.shell   = mt([0.93 0.87 0.74], 0.42, 0.64, 0.12, 8, 1.0);
M.shellIn = mt([0.62 0.56 0.45], 0.50, 0.50, 0.05, 5, 1.0);
M.crease  = mt([0.55 0.48 0.36], 0.50, 0.50, 0.05, 5, 1.0);
M.gold    = mt([0.86 0.65 0.24], 0.38, 0.68, 0.90, 12, 0.35);
M.satin   = mt([0.90 0.70 0.28], 0.42, 0.62, 0.75, 14, 0.50);
M.beltGold = mt([0.78 0.60 0.24], 0.40, 0.65, 0.50, 10, 0.40);
M.pvc     = mt([0.97 0.97 0.965], 0.42, 0.62, 0.35, 14, 1.0);
M.glue    = mt([0.80 0.83 0.84], 0.45, 0.55, 0.60, 20, 1.0);
M.print   = mt([0.955 0.95 0.925], 0.45, 0.62, 0.20, 10, 1.0);
M.dark    = mt([0.15 0.15 0.17], 0.55, 0.50, 0.30, 10, 1.0);
M.orange  = mt([0.95 0.47 0.12], 0.45, 0.62, 0.35, 12, 1.0);
M.screen  = mt([0.08 0.08 0.09], 0.45, 0.45, 0.80, 25, 1.0);
M.metal   = mt([0.72 0.74 0.77], 0.40, 0.60, 0.80, 20, 1.0);
M.red     = mt([0.86 0.16 0.12], 0.45, 0.60, 0.30, 10, 1.0);
M.skirt   = mt([1 1 1], 0.55, 0.55, 0.06, 5, 1.0);
end

function s = mt(c, a, df, sp, ex, scr)
s = struct('color', c, 'amb', a, 'diff', df, 'spec', sp, 'exp', ex, 'scr', scr);
end

% =====================================================================
%  SHAPES OF THE BODY
% =====================================================================
function [X, Y, Z] = torsoXYZ(z, t, d, s)
% A point on the blouse at height z and angle t (0 = front, pi/2 = the
% robot's left). s scales the cross-section (1 = the outside of the shell).
a = pchip(d.torsoProfile(:, 1), d.torsoProfile(:, 2), z);
b = pchip(d.torsoProfile(:, 1), d.torsoProfile(:, 3), z);
c = cos(t);  sn = sin(t);  e = 0.85;          % e < 1: a slightly squarish (rounded-box) section
X = s .* a .* sign(c) .* abs(c).^e;
Y = s .* b .* sign(sn) .* abs(sn).^e;
Z = z + 0 * t;
end

function [X, Y, Z] = collarXYZ(h, t, d, s)
% A point on the collar: h = 0 bottom ... 1 top, t = angle around the neck.
dt = min(abs(t), abs(2 * pi - t)) - d.collarGap;              % distance from the front edges
top = 0.62 + 0.38 * sin(min(max(dt / 0.55, 0), 1) * pi / 2);  % rounded front corners
Z = d.collarZ(1) + h .* top * (d.collarZ(2) - d.collarZ(1));
r = d.collarR(1) + h * (d.collarR(2) - d.collarR(1));
X = s .* r .* cos(t);
Y = s .* 1.08 .* r .* sin(t);
end

function [Ft, Vt, Fu, Vu] = finFV(hC, hR)
% The white fin: from the back of the helmet over the top, ending in a
% brim above the visor (it lifts away from the helmet toward the front).
% Ft/Vt = the top (white), Fu/Vu = the underside and the edges (light grey,
% so the fin's outline can be seen on the white helmet).
uA = [-0.60 0.32 0.74];  uA = uA / norm(uA);    % start (back, a bit to the robot's left)
uB = [0.66 -0.12 0.74];  uB = uB / norm(uB);    % above the visor
n = 36;  t = linspace(0, 1.38, n)';             % t > 1 = the overhanging brim
w = 0.095 * sin(pi * min(t / 1.38, 1)).^0.75 .* (0.30 + 0.70 * t / 1.38);   % leaf-shaped width
lift = 0.005 + 0.022 * max(t - 0.45, 0).^2;
om = acos(dot(uA, uB));
e = linspace(-1, 1, 7);
X = zeros(n, numel(e));  Y = X;  Z = X;
for i = 1:n
    ti = min(t(i), 1);
    u = (sin((1 - ti) * om) * uA + sin(ti * om) * uB) / sin(om);    % along the great circle
    du = (-om * cos((1 - ti) * om) * uA + om * cos(ti * om) * uB) / sin(om);
    p = hC + u .* hR;
    nrm = u ./ hR;  nrm = nrm / norm(nrm);
    tg = du .* hR;  tg = tg - dot(tg, nrm) * nrm;  tg = tg / norm(tg);
    if t(i) > 1      % beyond the visor edge: continue straight on, bending down a little
        p = p + (t(i) - 1) * 0.11 * tg - (t(i) - 1)^2 * 0.06 * nrm;
    end
    sd = cross(nrm, tg);
    for j = 1:numel(e)
        q = p + e(j) * w(i) / 2 * sd;
        % follow the round helmet across the fin width
        q = q - (e(j) * w(i) / 2)^2 / (2 * 0.12) * nrm;
        q = q + lift(i) * nrm;
        X(i, j) = q(1);  Y(i, j) = q(2);  Z(i, j) = q(3);
    end
end
[Ft, Vt] = gridFV(X, Y, Z, false);
% underside 6 mm lower, and the edges between them
th = 0.006;
[F2, V2] = gridFV(X, Y, Z - th, false);
[F3, V3] = gridFV([X(:, 1)'; X(:, 1)'], [Y(:, 1)'; Y(:, 1)'], [Z(:, 1)'; Z(:, 1)' - th], false);
[F4, V4] = gridFV([X(:, end)'; X(:, end)'], [Y(:, end)'; Y(:, end)'], [Z(:, end)'; Z(:, end)' - th], false);
[F5, V5] = gridFV([X(end, :); X(end, :)], [Y(end, :); Y(end, :)], [Z(end, :); Z(end, :) - th], false);
[Fu, Vu] = merge(F2, V2, F3, V3, F4, V4, F5, V5);
end

% =====================================================================
%  THE SKIRT
% =====================================================================
function [X, Y, Z, C] = skirtSurface(d)
% A cone of flat panels (d.skirtCols around), wide at the floor.
N = d.skirtCols;  sub = 10;
t = linspace(0, 1, 41)';                         % 0 = top (under the belt), 1 = floor
p = linspace(0, N, N * sub + 1);                 % around: panel k spans p = k-1 .. k
[Tt, Pp] = ndgrid(t, p);
[X, Y, Z] = skirtXYZ(Tt, Pp, d, 0);
C = skirtTexture(d, numel(t), numel(p));
end

function [X, Y, Z] = skirtXYZ(t, p, d, off)
% Point on the skirt: t 0 = top ... 1 = floor, p = place around (0..N),
% off = how far outside the panel surface (m).
N = d.skirtCols;
ra = d.skirtTopR(1) + (d.skirtHemR - d.skirtTopR(1)) * t;     % straight cone
rb = d.skirtTopR(2) + (d.skirtHemR - d.skirtTopR(2)) * t;
k = floor(p);  f = p - k;  k = mod(k, N);
a0 = (k - 0.5) * 2 * pi / N;  a1 = a0 + 2 * pi / N;            % the two corners of this panel
X = ra .* ((1 - f) .* cos(a0) + f .* cos(a1));
Y = rb .* ((1 - f) .* sin(a0) + f .* sin(a1));
r = sqrt(X.^2 + Y.^2);
X = X .* (1 + off ./ r);   Y = Y .* (1 + off ./ r);
Z = d.skirtTop + (d.floorZ - d.skirtTop) * t;
end

function [F, V] = skirtRibbons(d)
% Gold satin ribbons: along every panel edge (down) and around every row line.
N = d.skirtCols;  F = zeros(0, 4);  V = zeros(0, 3);
t = linspace(0, 1, 21)';
for k = 0:N - 1
    % ribbon half-width as a part of a panel (wider panels at the floor)
    pw = 2 * pi * (d.skirtTopR(2) + (d.skirtHemR - d.skirtTopR(2)) * t) / N;
    dp = 0.011 ./ pw;
    Pp = k + dp .* [-1 0 1];
    [X, Y, Z] = skirtXYZ(repmat(t, 1, 3), Pp, d, 0.003);
    [Fk, Vk] = gridFV(X, Y, Z, false);
    [F, V] = merge(F, V, Fk, Vk);
end
p = linspace(0, N, N * 6 + 1);
for tr = d.skirtRowT
    h = 0.012 / (d.skirtTop - d.floorZ);
    tt = min(max(tr + [-h; h], 0), 1);
    if tr == 1, tt = [1 - 2.2 * h; 1]; end
    if tr == 0, tt = [0; 2.2 * h]; end
    [Tt, Pp] = ndgrid(tt, p);
    [X, Y, Z] = skirtXYZ(Tt, Pp, d, 0.0035);
    [Fk, Vk] = gridFV(X, Y, Z, false);
    [F, V] = merge(F, V, Fk, Vk);
end
end

function C = skirtTexture(d, nT, nP)
% The picture painted on the skirt: a grid of simple made-up scenes
% (sky + houses + flowers + sea + patterns) in bright colours.
N = d.skirtCols;  pw = 80;  H = 600;
W = N * pw;
C = zeros(H, W, 3);
rowPix = round(d.skirtRowT * H);
for r = 1:numel(rowPix) - 1
    ph = rowPix(r + 1) - rowPix(r);
    % mostly warm panels (red, yellow, green) like the real skirt, a few with sky
    kinds = [2 7 1 4 2 5 7 6 4 3 2 8];
    for k = 1:N
        kind = kinds(mod(k - 1 + 5 * (r - 1), numel(kinds)) + 1);
        seed = k + 7 * r;
        big = panelPicture(kind, 2 * pw, 2 * ph, seed);      % drawn twice as big ...
        img = (big(1:2:end, 1:2:end, :) + big(2:2:end, 1:2:end, :) + ...
               big(1:2:end, 2:2:end, :) + big(2:2:end, 2:2:end, :)) / 4;   % ... then averaged: smooth edges
        tint = reshape(1 + 0.10 * [sin(1.3 * seed), sin(2.1 * seed + 1), sin(2.9 * seed + 2)], 1, 1, 3);
        C(rowPix(r) + 1:rowPix(r + 1), (k - 1) * pw + (1:pw), :) = min(img .* tint, 1);
    end
end
% resample to the surface grid (one colour per corner is not needed:
% texturemap stretches the picture over the whole surface)
if nargin > 1 && (nT < 2 || nP < 2), C = C(1, 1, :); end
end

function img = panelPicture(kind, w, h, seed)
% One panel: a simple scene drawn with circles, triangles and boxes.
[u, v] = meshgrid(((1:w) - 0.5) / w, ((1:h) - 0.5) / h);   % u across, v down (0..1)
img = zeros(h, w, 3);
hue = mod(seed * 0.37, 1);
c3 = @(rgb) reshape(rgb, 1, 1, 3);     % a colour as a 1 x 1 x 3 "pixel"
if mod(seed, 3) == 0                   % some skies are a warm sunset, most are blue
    sky = @(img) paint(img, true(size(u)), c3([0.95 0.55 0.20]) + 0.25 * v .* c3([0.2 0.6 0.4]));
else
    sky = @(img) paint(img, true(size(u)), c3([0.18 0.30 0.66]) + 0.25 * v .* c3([0.6 0.8 0.9]));
end
switch kind
    case 1   % church / house under a blue sky, green ground
        img = sky(img);
        img = paint(img, v > 0.78, [0.20 0.52 0.22]);
        img = paint(img, abs(u - 0.5) < 0.26 & v > 0.42 & v < 0.80, [0.93 0.88 0.70]);
        img = paint(img, v > 0.22 & v <= 0.42 & abs(u - 0.5) < 0.30 * (v - 0.22) / 0.20, [0.78 0.16 0.12]);
        img = paint(img, abs(u - 0.5) < 0.07 & v > 0.60 & v < 0.80, [0.35 0.18 0.10]);
        img = paint(img, (abs(u - 0.33) < 0.05 | abs(u - 0.67) < 0.05) & abs(v - 0.55) < 0.05, [1.0 0.85 0.20]);
        img = paint(img, (u - 0.82).^2 + (v - 0.15).^2 < 0.008, [1.0 0.86 0.25]);
    case 2   % big flowers on deep red
        img = paint(img, true(size(u)), [0.62 0.10 0.10]);
        img = flower(img, u, v, 0.30, 0.30, 0.17, [0.98 0.55 0.12]);
        img = flower(img, u, v, 0.72, 0.55, 0.15, [1.0 0.80 0.20]);
        img = flower(img, u, v, 0.35, 0.80, 0.14, [0.95 0.40 0.45]);
        img = paint(img, (u - 0.75).^2 / 0.02 + (v - 0.20).^2 / 0.004 < 1, [0.20 0.55 0.25]);
    case 3   % sea, sun and a little boat
        img = sky(img);
        img = paint(img, (u - 0.25).^2 + (v - 0.22).^2 < 0.012, [1.0 0.80 0.20]);
        img = paint(img, v > 0.55, [0.10 0.35 0.62]);
        img = paint(img, v > 0.55 & mod(v * 14 + 0.3 * sin(u * 12), 1) < 0.18, [0.85 0.92 0.98]);
        img = paint(img, v > 0.46 & v < 0.56 & abs(u - 0.62) < 0.20 - 0.8 * (v - 0.46), [0.55 0.30 0.12]);
        img = paint(img, v > 0.25 & v <= 0.46 & u > 0.60 & u < 0.60 + 0.25 * (v - 0.25) / 0.21, [0.96 0.94 0.88]);
    case 4   % bold pattern: red triangle on green with white zigzags
        img = paint(img, true(size(u)), [0.18 0.48 0.24]);
        img = paint(img, abs(u - 0.5) < 0.45 * v & v > 0.08, [0.80 0.15 0.12]);
        img = paint(img, abs(u - 0.5) < 0.22 * v & v > 0.30, [0.95 0.93 0.85]);
        img = paint(img, abs(mod(u * 6 + v * 3, 1) - 0.5) < 0.08 & v > 0.86, [1.0 0.85 0.2]);
    case 5   % cream building with dark arches on blue
        img = sky(img);
        img = paint(img, v > 0.30, [0.94 0.85 0.55]);
        for cx = [0.2 0.5 0.8]
            img = paint(img, (abs(u - cx) < 0.09 & v > 0.55 & v < 0.85) | ...
                ((u - cx).^2 + (v - 0.55).^2 < 0.09^2), [0.30 0.20 0.12]);
        end
        img = paint(img, v > 0.30 & v < 0.36, [0.80 0.30 0.15]);
    case 6   % garden: flowers on dark blue with green leaves
        img = paint(img, true(size(u)), [0.10 0.16 0.42]);
        img = paint(img, v > 0.70, [0.18 0.45 0.20]);
        img = flower(img, u, v, 0.25, 0.62, 0.12, hsv2rgb([hue 0.8 1]));
        img = flower(img, u, v, 0.70, 0.40, 0.13, [0.98 0.50 0.15]);
        img = flower(img, u, v, 0.55, 0.82, 0.10, [1.0 0.85 0.25]);
    case 7   % fiesta: coloured flags on a string and a big star lantern
        img = paint(img, true(size(u)), [0.95 0.72 0.20]);
        cols = [0.85 0.15 0.12; 0.15 0.35 0.75; 0.20 0.55 0.25; 0.95 0.95 0.90];
        for f = 0:4
            cx = 0.1 + 0.2 * f;
            img = paint(img, v > 0.08 & v < 0.08 + 0.16 * (1 - abs(u - cx) / 0.09) & abs(u - cx) < 0.09, cols(mod(f, 4) + 1, :));
        end
        a = atan2(v - 0.58, u - 0.5);  rr = sqrt((u - 0.5).^2 + (v - 0.58).^2);
        img = paint(img, rr < 0.30 * (0.45 + 0.55 * (0.5 + 0.5 * cos(5 * (a + pi / 2))).^2), [0.80 0.12 0.15]);
        img = paint(img, rr < 0.07, [1.0 0.92 0.40]);
    otherwise   % rice terraces under a mountain and a sun
        img = sky(img);
        img = paint(img, v > 0.25 + 0.6 * abs(u - 0.45) & v < 0.60, [0.25 0.40 0.30]);
        img = paint(img, (u - 0.80).^2 + (v - 0.16).^2 < 0.006, [1.0 0.75 0.20]);
        for b = 0:3
            img = paint(img, v >= 0.55 + 0.11 * b + 0.03 * sin(7 * u + b), [0.30 + 0.1 * b, 0.62 - 0.05 * b, 0.20]);
        end
end
% soft "brush" shading so it looks painted, not flat
img = img .* (0.92 + 0.08 * sin(9 * u + 5 * v + seed));
img = min(max(img, 0), 1);
end

function img = paint(img, mask, rgb)
% Colour the pixels where mask is true. rgb is a colour or an h x w x 3 picture.
for c = 1:3
    ch = img(:, :, c);
    if numel(rgb) == 3
        ch(mask) = rgb(c);
    else
        src = rgb(:, :, c);
        ch(mask) = src(mask);
    end
    img(:, :, c) = ch;
end
end

function img = flower(img, u, v, cx, cy, r, rgb)
% A five-petal flower with a yellow centre.
a = atan2(v - cy, (u - cx));
rr = sqrt((u - cx).^2 + (v - cy).^2);
img = paint(img, rr < r * (0.55 + 0.45 * abs(cos(2.5 * a))), rgb);
img = paint(img, rr < 0.32 * r, [1.0 0.90 0.30]);
end

% =====================================================================
%  THE ARM (right arm; the left arm is its mirror)
% =====================================================================
function A = armPieces(d)
A = {};
% ---- 'shoulder' body: the butterfly sleeve turns with the arm ----
sl = @(s, ph, sc) sleeveXYZ(s, ph, d, sc);
s = linspace(0, 1, 34)'.^0.85;
ph = linspace(0, 2*pi, 73);  ph(end) = [];
[F, V] = loftFV(@(u, v) sl(u, v, 1), s, ph, true);
A{end+1} = pt('sleeve', 'shoulder', 'shell', F, V);
[F, V] = loftFV(@(u, v) sl(u, v, 0.93), s(s < 0.97), ph, true);
A{end+1} = pt('sleeve', 'shoulder', 'shellIn', F, V);
[F, V] = loftFV(@(u, v) sl(0 * u, v, 1 - 0.07 * u), [0; 1], ph, true);    % bottom edge
A{end+1} = pt('sleeve', 'shoulder', 'shell', F, V);
% gold vines: one up the front face, two on the outer face (pointed side)
s = linspace(0, 1, 34)';
uv = [0.05 + 0.80 * s, 0.10 * sin(2 * pi * s) - 0.05 * s];
[F, V] = vineFV(@(u, v) sl(u, v, 1), uv, struct('nLeaves', 8, 'leafL', 0.032, 'leafW', 0.014, ...
    'curl', 1, 'curlR', 0.010, 'stemR', 0.0030, 'flowers', [0.3 0.65], 'pairs', true));
A{end+1} = pt('sleeveGold', 'shoulder', 'gold', F, V);
for side = [-1 1]
    uv = [0.06 + 0.66 * s, -pi / 2 + side * (0.50 - 0.30 * s + 0.08 * sin(2.4 * pi * s))];
    [F, V] = vineFV(@(u, v) sl(u, v, 1), uv, struct('nLeaves', 7, 'leafL', 0.030, 'leafW', 0.013, ...
        'curl', side, 'curlR', 0.010, 'stemR', 0.0028, 'flowers', 0.75, 'pairs', false));
    A{end+1} = pt('sleeveGold', 'shoulder', 'gold', F, V);
end
% short cream shoulder joint between the body and the sleeve (inside = +Y for the right arm)
[F, V] = cylAlong([0 0.03 0], [0 max(abs(d.shoulder(2)) - 0.175, 0.045) 0], 0.030);   % hidden inside the sleeve
A{end+1} = pt('shoulderAxle', 'shoulder', 'shellIn', F, V);

% ---- 'upper' body (below servo D27): white tube + ball elbow ----
zE = d.elbowZ;                                  % elbow centre (negative)
zSleeve = d.sleeveTop - d.sleeveLen + d.d27Below;   % sleeve bottom in this frame
[F, V] = lathe([0 0.040 0.040 0.044 0.044 0.044 0.044 0], ...
    [-0.08 -0.08 zSleeve + 0.004 zSleeve + 0.004 zSleeve + 0.004 zSleeve - 0.016 zSleeve - 0.016 zSleeve - 0.016], 32);
A{end+1} = pt('upperTube', 'upper', 'pvc', F, V);
for sgn = [-1 1]   % two small dark slots on the ring (like the photos)
    [F, V] = roundBoxFV([0.003 0.0025 0.006], 0.5);
    A{end+1} = pt('upperTube', 'upper', 'dark', F, V + [0.0435 sgn * 0.008 zSleeve - 0.007]);
end
[F, V] = ellipsoidFV([0 0 zE], 0.041 * [1 1 1], 28);
A{end+1} = pt('elbowBall', 'upper', 'pvc', F, V);

% ---- 'forearm' body: fork around the ball, tube, wrist ----
% two cheek plates (the fork), one each side of the ball, with pin heads
ang = linspace(0, pi, 15)';
out = [0.030 * cos(ang), 0.030 * sin(ang); -0.030 -0.068; 0.030 -0.068];   % (x, z) outline
for sgn = [-1 1]
    [F, V] = prismY(out, sgn * 0.0465, 0.007);
    A{end+1} = pt('elbowFork', 'forearm', 'pvc', F, V);
    [F, V] = cylAlong([0 sgn * 0.049 0], [0 sgn * 0.0565 0], 0.011);
    A{end+1} = pt('elbowFork', 'forearm', 'pvc', F, V);
end
[F, V] = lathe([0 0.047 0.047 0.044 0], [-0.052 -0.052 -0.068 -0.080 -0.080], 32);
A{end+1} = pt('elbowFork', 'forearm', 'pvc', F, V);
L = d.foreLen;
zt = d.tubeZ(2);                                % bottom of the forearm tube
[F, V] = lathe([0.044 0.043 0.039 0.039], [-0.078 -0.090 zt zt], 32);
A{end+1} = pt('forearmTube', 'forearm', 'pvc', F, V);
% wrist end: a short ring, a clear glue line, then the narrower step that holds the hand
[F, V] = lathe([0.0385 0.0395 0.0395 0.0395 0.033 0.033 0.033 0], ...
    [zt + 0.003 zt zt - 0.021 zt - 0.021 zt - 0.021 -L -L -L], 32);
A{end+1} = pt('wristRing', 'forearm', 'pvc', F, V);
[F, V] = lathe([0.0397 0.0397], [zt - 0.013 zt - 0.018], 32);   % clear glue ring
A{end+1} = pt('wristRing', 'forearm', 'glue', F, V);

% ---- 'hand' body: white printed hand, palm toward her body (+Y) at rest ----
A{end+1} = handPiece(d);
end

function [X, Y, Z] = sleeveXYZ(s, ph, d, sc)
% A point on the butterfly sleeve (shoulder frame).
%   s = 0 bottom edge ... 1 the point on top; ph = angle around (0 = front,
%   -pi/2 = the outer side of the right arm). Side view = pointed arch
%   (d.sleeveDepth = half of the measured 18.5 cm), front view = a tall
%   rounded rectangle whose top slopes up to the point on the outside.
H = d.sleeveLen;  hs = d.sleeveStraight;  d0 = d.sleeveDepth;  w0 = d.sleeveWidth;
u = max(s - hs, 0) / (1 - hs);                   % 0 ... 1 in the pointed part
Ha = (1 - hs) * H;
Ra = (Ha^2 + d0^2) / (2 * d0);                   % radius of the two arcs of a pointed arch
dx = sqrt(max(Ra^2 - (u * Ha).^2, 0)) - (Ra - d0);
dx = max(dx, 0);
% front view: straight sides; near the top the body-side corner is rounded
% off toward the point, which sits near the OUTER side
uF = max(s - d.sleeveCorner, 0) / (1 - d.sleeveCorner);
inner = w0 + (d.sleeveTipY - w0) * (1 - sqrt(max(0, 1 - uF.^2)));
outer = -w0 + (d.sleeveTipY + w0) * uF.^4;
yc = (inner + outer) / 2;  wy = (inner - outer) / 2;
c = cos(ph);  sn = sin(ph);  e = 0.80;
X = sc .* dx .* sign(c) .* abs(c).^e;
Y = yc + sc .* wy .* sign(sn) .* abs(sn).^e;
Z = d.sleeveTop - H + s * H + 0 * ph;
end

function a = handPiece(d)
% Wrist cuff, palm, four bent fingers and a thumb (right hand).
hl = d.handLen;
t = linspace(0, 2*pi, 33);  t(end) = [];
zc = linspace(0, -0.016, 4)';
r = 0.023 + 0.0012 * cos(12 * t);                % knurled cuff
[F, V] = gridFV(r .* cos(t) + 0 * zc, r .* sin(t) + 0 * zc, zc + 0 * t, true);
[Fp, Vp] = superEllFV([0.0155 0.039 0.029], [0.45 0.45], 20);
[F, V] = merge(F, V, Fp, Vp + [0 0 -0.044]);
ys = [-0.0285 -0.0095 0.0095 0.0285];  len = [0.016 0.020 0.021 0.019];
for k = 1:4
    p0 = [-0.002 ys(k) -0.066];
    d1 = [-sind(14) 0 -cosd(14)];  d2 = [-sind(42) 0 -cosd(42)];
    p1 = p0 + len(k) * d1;  p2 = p1 + 0.85 * len(k) * d2;
    rf = 0.0078 - 0.0008 * (k == 1);
    [Fk, Vk] = capsuleFV(p0, p1, rf);   [F, V] = merge(F, V, Fk, Vk);
    [Fk, Vk] = capsuleFV(p1, p2, rf * 0.92);   [F, V] = merge(F, V, Fk, Vk);
end
p0 = [-0.006 0.034 -0.030];
p1 = p0 + 0.020 * [-0.40 0.30 -0.87] / norm([-0.40 0.30 -0.87]);
p2 = p1 + 0.017 * [-0.62 0.05 -0.78] / norm([-0.62 0.05 -0.78]);
[Fk, Vk] = capsuleFV(p0, p1, 0.0088);  [F, V] = merge(F, V, Fk, Vk);
[Fk, Vk] = capsuleFV(p1, p2, 0.0080);  [F, V] = merge(F, V, Fk, Vk);
V(:, 3) = V(:, 3) * hl / 0.10;                   % fit the measured hand length
V = V * [0 1 0; -1 0 0; 0 0 1]';                 % turned -90 deg about the arm: palm toward her body, thumb forward (as the STL hand below)
a = pt('hand', 'hand', 'print', F, V);
end

% =====================================================================
%  ORNAMENTS: gold vines with leaves, flowers and a curl
% =====================================================================
function [F, V] = vineFV(fun, uv, o)
% fun(u, v) -> X, Y, Z: the surface; uv: the vine's path in (u, v).
[x, y, z] = fun(uv(:, 1), uv(:, 2));
P = [x y z];
N = surfNormal(fun, uv(:, 1), uv(:, 2));
Tg = tangents(P);
n = size(P, 1);
lift = 0.0022;                      % the relief stands 2 mm off the surface
Pst = P;  Nst = N;
if o.curl ~= 0                      % curl at the end, in the surface's plane
    Te = Tg(end, :);  Ne = N(end, :);  Se = cross(Ne, Te);
    phi = linspace(0, 1.7 * pi, 16)';
    rr = o.curlR * (1 - 0.6 * phi / (1.7 * pi));
    c = P(end, :) + o.curl * o.curlR * Se;
    Pc = c - o.curl * (rr .* cos(phi)) * Se + (rr .* sin(phi)) * Te;
    Pst = [P; Pc(2:end, :)];
    Nst = [N; repmat(Ne, numel(phi) - 1, 1)];
end
r = o.stemR * linspace(1, 0.45, size(Pst, 1))';
[F, V] = tubeFV(Pst + Nst * lift, r, 6, false);
idx = round(linspace(3, n - 2, o.nLeaves));
for k = 1:numel(idx)
    i = idx(k);  t = (i - 1) / (n - 1);
    S = cross(N(i, :), Tg(i, :));
    if o.pairs, sides = [-1 1]; else, sides = (-1)^k; end    % pairs = a leaf on both sides
    for sgn = sides
        dir = cosd(48) * Tg(i, :) + sgn * sind(48) * S;
        [Fl, Vl] = leafFV(P(i, :) + N(i, :) * lift, dir, N(i, :), o.leafL * (1 - 0.40 * t), o.leafW * (1 - 0.3 * t));
        [F, V] = merge(F, V, Fl, Vl);
    end
end
pl = 0.33 * o.leafL;                % petal length
for tf = o.flowers                  % five-petal flowers beside the stem
    i = max(2, min(n - 1, round(1 + tf * (n - 1))));
    S = cross(N(i, :), Tg(i, :));
    c = P(i, :) + 1.1 * pl * S * (2 * (mod(i, 2)) - 1);
    for kp = 0:4
        a = 2 * pi * kp / 5;
        dir = cos(a) * Tg(i, :) + sin(a) * S;
        [Fl, Vl] = leafFV(c + N(i, :) * lift, dir, N(i, :), pl, 0.8 * pl);
        [F, V] = merge(F, V, Fl, Vl);
    end
    [Fl, Vl] = ellipsoidFV(c + N(i, :) * (lift + 0.0015), 0.3 * pl * [1 1 1], 8);
    [F, V] = merge(F, V, Fl, Vl);
end
end

function [F, V] = leafFV(base, dir, nrm, Lf, Wf)
% One leaf: pointed oval, domed in the middle, tip lifted a little.
dir = dir - dot(dir, nrm) * nrm;  dir = dir / norm(dir);
side = cross(nrm, dir);
t = linspace(0, 1, 7)';  e = linspace(-1, 1, 5);
[TT, EE] = ndgrid(t, e);
HW = Wf / 2 * sin(pi * TT).^0.7 .* (1 - 0.35 * TT);
bul = 0.0012 * (1 - EE.^2) .* sin(pi * TT) + 0.0018 * TT.^2;
X = base(1) + Lf * TT * dir(1) + EE .* HW * side(1) + bul * nrm(1);
Y = base(2) + Lf * TT * dir(2) + EE .* HW * side(2) + bul * nrm(2);
Z = base(3) + Lf * TT * dir(3) + EE .* HW * side(3) + bul * nrm(3);
[F, V] = gridFV(X, Y, Z, false);
end

function N = surfNormal(fun, u, v)
% Outward unit normal of the surface fun at (u, v) (outward = away from the Z axis).
h = 1e-4;
[x1, y1, z1] = fun(u + h, v);  [x0, y0, z0] = fun(u - h, v);
Pu = [x1 - x0, y1 - y0, z1 - z0];
[x1, y1, z1] = fun(u, v + h);  [x0, y0, z0] = fun(u, v - h);
Pv = [x1 - x0, y1 - y0, z1 - z0];
N = cross(Pu, Pv, 2);
N = N ./ max(vecnorm(N, 2, 2), 1e-12);
[x, y] = fun(u, v);
sg = sign(N(:, 1) .* x + N(:, 2) .* y);  sg(sg == 0) = 1;
N = N .* sg;
end

function Tg = tangents(P)
Tg = [P(2, :) - P(1, :); P(3:end, :) - P(1:end-2, :); P(end, :) - P(end-1, :)];
Tg = Tg ./ max(vecnorm(Tg, 2, 2), 1e-12);
end

% =====================================================================
%  REAL 3D-PRINT PARTS (STL) - drop-in by piece name
% =====================================================================
function lib = stlLibrary(d)
% ONE row per real 3D-print part used in the picture (team STL files,
% split into parts by cad/split_stl_parts.m; table: cad/parts/parts.csv).
%   name  the simple piece it REPLACES (the names given to pt(...) above).
%         All rows with the same name are drawn together (e.g. the 3 belt
%         pieces). If one of their files is missing, the simple piece stays.
%   file  the part's MAT file in cad/parts (mm, box centre at 0 0 0)
%   body  the moving part it rides on
%   R0    first turn of the part (3x3), e.g. to lay it the right way
%   ring  NaN for a normal part. For a piece of a RING (half tube, belt
%         segment): the ring's centre is put on the body's Z axis and the
%         middle of the piece is turned to this angle (deg, 0 = front)
%         BEFORE R0 is applied. So two halves at 0 and 180 make a tube.
%   t     where it goes (m, body frame)
%   mat   material
%   wide  'bottom' or 'top': turn the part over if needed so this end is
%         the wider one ('' = leave it)
%   So:  V_body = R0 * Rz(ring - middle) * (V_mm - ring centre) * 1e-3 + t
% To use a NEW STL (head, hands, upper body later): put it in
% cad/original, run cad/split_stl_parts, look at cad/parts/overview_*.png,
% then add rows here with the name of the simple piece it replaces.
lib = struct('name', {}, 'file', {}, 'body', {}, 'R0', {}, 'ring', {}, 't', {}, 'mat', {}, 'wide', {});
I = eye(3);
% WAIST BELT: 3 identical 133-degree arcs of a 24 cm ring, 15 cm tall (they overlap a little)
for k = 1:3
    lib(end+1) = row('belt', sprintf('belt_ALL_3_pieces_p%02d.mat', k), 'torso', I, 120 * (k - 1), ...
        [0 0 mean(d.beltZ)], 'beltGold', 'bottom'); %#ok<AGROW>
end
% ELBOW FORK: two halves of a 76 mm ring with cheek tabs; ring halves at
% front/back, so the cheeks are at the sides (the elbow axle is Y)
zf = d.forkTop - 0.0392;                         % the part is 78.4 mm tall
lib(end+1) = row('elbowFork', 'arm_wrist_hand_ALL_p05.mat', 'forearm', I, 0, [0 0 zf], 'print', '');
lib(end+1) = row('elbowFork', 'arm_wrist_hand_ALL_p06.mat', 'forearm', I, 180, [0 0 zf], 'print', '');
% FOREARM TUBE: two halves of a 75 mm tube, 99 mm long
zt = mean(d.tubeZ);
lib(end+1) = row('forearmTube', 'arm_wrist_hand_ALL_p01.mat', 'forearm', I, 0, [0 0 zt], 'print', '');
lib(end+1) = row('forearmTube', 'arm_wrist_hand_ALL_p04.mat', 'forearm', I, 180, [0 0 zt], 'print', '');
% ELBOW BALL = the elbow cover: two halves of a ~55 mm band around the elbow
% axle (band axis turned from the STL's z to the body's Y) + two round caps
% outside the fork cheeks
Rx = @(a) [1 0 0; 0 cosd(a) -sind(a); 0 sind(a) cosd(a)];
lib(end+1) = row('elbowBall', 'elbow_cover_v3_ALL_p01.mat', 'upper', Rx(-90), 270, [0 0 d.elbowZ], 'print', '');
lib(end+1) = row('elbowBall', 'elbow_cover_v3_ALL_p02.mat', 'upper', Rx(-90), 90, [0 0 d.elbowZ], 'print', '');
lib(end+1) = row('elbowBall', 'elbow_cover_v3_ALL_p03.mat', 'upper', Rx(-90), NaN, [0 0.048 d.elbowZ], 'print', '');
lib(end+1) = row('elbowBall', 'elbow_cover_v3_ALL_p04.mat', 'upper', Rx(90), NaN, [0 -0.048 d.elbowZ], 'print', '');
% RIGHT HAND (STL part 10: fingers +z, palm +y, thumb -x). On the robot at
% rest the fingers point down (-Z), the palm faces her body (+Y) and the
% thumb points forward (+X): team photos 5/6 of 28 Nov (medium confidence).
% CHANGED 1 Dec 2026: until 30 Nov the palm faced back (-X), thumb +Y
% (R0 [0 -1 0; -1 0 0; 0 0 -1], t [-0.0105 0.0055 -0.0357]); that left the
% palm facing AWAY from her at the top of the mano, against the team video
% of 30 Nov 2026 (palm toward her face). The new R0 is the old one turned
% -90 deg about the arm (Rz(-90)). Pictures only. The wrist cylinder
% (4-5 cm) hides inside the forearm end; the fingertips are ~11.5 cm below
% the wrist joint. The left hand is the mirror image (= STL part 9).
lib(end+1) = row('hand', 'arm_wrist_hand_ALL_p10.mat', 'hand', [-1 0 0; 0 1 0; 0 0 -1], NaN, ...
    [0.0055 0.0105 -0.0357], 'print', '');
end

function r = row(name, file, body, R0, ring, t, mat, wide)
r = struct('name', name, 'file', file, 'body', body, 'R0', R0, 'ring', ring, 't', t, 'mat', mat, 'wide', wide);
end

function [P, used] = applyStl(P, geo, d)
% Replace simple pieces by real STL parts where stlLibrary has rows.
lib = stlLibrary(d);
used = {};
if isempty(lib), return; end
cadDir = fullfile(fileparts(mfilename('fullpath')), '..', 'cad', 'parts');
names = unique({lib.name}, 'stable');
T0 = sm_fk(geo, struct());
for i = 1:numel(names)
    rows = lib(strcmp({lib.name}, names{i}));
    new = {};
    ok = true;
    for r = rows
        f = fullfile(cadDir, r.file);
        if ~exist(f, 'file'), ok = false; break; end
        S = load(f, 'F', 'V');
        V = S.V;
        if ~isempty(r.wide)                % turn it over if the wrong end is wider
            [c0, ~] = ringFit(V);
            rr = hypot(V(:, 1) - c0(1), V(:, 2) - c0(2));
            lo = V(:, 3) < min(V(:, 3)) + 10;  hi = V(:, 3) > max(V(:, 3)) - 10;
            if xor(strcmp(r.wide, 'bottom'), mean(rr(lo)) > mean(rr(hi)))
                V = V .* [1 -1 -1];        % 180 deg about X
            end
        end
        if ~isnan(r.ring)
            [c, mid] = ringFit(V);
            V = (V - [c 0]) * rotZ(r.ring - mid)';
        end
        V = (V * 1e-3) * r.R0' + r.t;
        new{end+1} = pt(r.name, r.body, r.mat, S.F, V); %#ok<AGROW>
    end
    if ~ok, continue; end      % file missing: keep the simple piece
    isArm = any(strcmp(rows(1).body, {'shoulder', 'upper', 'forearm', 'hand'}));
    keep = cellfun(@(p) ~strcmp(p.name, names{i}) && ~(isArm && strcmp(p.name, ['left_' names{i}])), P);
    P = P(keep);
    for k = 1:numel(new)
        P{end+1} = new{k}; %#ok<AGROW>
        if isArm      % the left arm (still, at rest) gets the mirror image
            a = new{k};
            Tb = T0.(a.body);
            V = a.V * Tb(1:3, 1:3)' + Tb(1:3, 4)';
            V(:, 2) = -V(:, 2);
            a.V = V;  a.F = a.F(:, [1 3 2]);  a.body = 'torso';  a.name = ['left_' a.name];
            P{end+1} = a; %#ok<AGROW>
        end
    end
    used{end+1} = names{i}; %#ok<AGROW>
end
end

function [c, mid] = ringFit(V)
% Centre (x, y) of the circle that the part's points lie around (least
% squares "Kasa" fit), and the middle angle (deg) of the arc it covers.
x = V(:, 1);  y = V(:, 2);
s = [x y ones(size(x))] \ (-(x.^2 + y.^2));
c = [-s(1) / 2, -s(2) / 2];
a = sort(mod(atan2d(y - c(2), x - c(1)), 360));
[g, ig] = max(diff([a; a(1) + 360]));          % the biggest empty gap = where the arc is open
first = a(mod(ig, numel(a)) + 1);
mid = mod(first + (360 - g) / 2, 360);
end

% =====================================================================
%  SMALL MESH HELPERS (faces F with 4 corners each, vertices V)
% =====================================================================
function s = pt(name, body, mat, F, V)
if ~isempty(F) && size(F, 2) == 3, F = F(:, [1 2 3 3]); end
s = struct('name', name, 'body', body, 'mat', mat, 'F', F, 'V', V, 'X', [], 'Y', [], 'Z', [], 'C', []);
end

function [F, V] = gridFV(X, Y, Z, wrap)
% Four-corner faces of a grid of points; wrap = join the last column to the first.
[m, n] = size(X);
V = [X(:), Y(:), Z(:)];
idx = reshape(1:m * n, m, n);
if wrap, idx = [idx, idx(:, 1)]; end
a = idx(1:end-1, 1:end-1);  b = idx(2:end, 1:end-1);
c = idx(2:end, 2:end);      e = idx(1:end-1, 2:end);
F = [a(:), b(:), c(:), e(:)];
end

function [F, V] = loftFV(fun, u, v, wrap)
% Surface through fun(u, v) for every u (rows) and v (columns).
[U, W] = ndgrid(u(:), v(:));
[X, Y, Z] = fun(U, W);
[F, V] = gridFV(X, Y, Z, wrap);
end

function [X, Y, Z] = sphPts(fun, al, be)
% Grid of points p = fun(alpha, beta) (fun returns n x 3).
[A, B] = ndgrid(al(:), be(:));
p = fun(A(:), B(:));
X = reshape(p(:, 1), size(A));  Y = reshape(p(:, 2), size(A));  Z = reshape(p(:, 3), size(A));
end

function [F, V] = merge(varargin)
% Join meshes: merge(F1, V1, F2, V2, ...)
F = zeros(0, 4);  V = zeros(0, 3);
for k = 1:2:numel(varargin)
    Fk = varargin{k};  Vk = varargin{k + 1};
    if isempty(Fk), continue; end
    if size(Fk, 2) == 3, Fk = Fk(:, [1 2 3 3]); end
    F = [F; Fk + size(V, 1)]; %#ok<AGROW>
    V = [V; Vk]; %#ok<AGROW>
end
end

function [F, V] = lathe(r, z, n)
% Surface of revolution about Z through the profile (r, z). Repeat a point
% in the profile to get a sharp edge there.
th = linspace(0, 2*pi, n + 1);  th(end) = [];
[F, V] = gridFV(r(:) * cos(th), r(:) * sin(th), repmat(z(:), 1, n), true);
end

function [F, V] = ellipsoidFV(c, r, n)
[x, y, z] = ellipsoid(c(1), c(2), c(3), r(1), r(2), r(3), n);
fv = surf2patch(x, y, z);
F = fv.faces;  V = fv.vertices;
end

function [F, V] = superEllFV(r, e, n)
% Rounded box: superellipsoid with radii r and roundness e (1 = ellipsoid, small = boxy).
[u, v] = ndgrid(linspace(-pi / 2, pi / 2, n), linspace(-pi, pi, 2 * n));
sp = @(w, p) sign(w) .* abs(w).^p;
X = r(1) * sp(cos(u), e(1)) .* sp(cos(v), e(2));
Y = r(2) * sp(cos(u), e(1)) .* sp(sin(v), e(2));
Z = r(3) * sp(sin(u), e(1));
[F, V] = gridFV(X, Y, Z, false);
end

function [F, V] = roundBoxFV(h, e)
% Rounded box with half-sizes h.
[F, V] = superEllFV(h, [e e], 14);
end

function [F, V] = cylAlong(p1, p2, r)
% Closed cylinder from p1 to p2.
L = norm(p2 - p1);
[F, V] = lathe([0 r r r r 0], [0 0 0 L L L], 24);
R = sm_frame_from_z(p2 - p1);
V = V * R' + p1;
end

function [F, V] = capsuleFV(p1, p2, r)
% Rounded rod (cylinder with half-ball ends) from p1 to p2.
L = norm(p2 - p1);
a = linspace(-pi / 2, 0, 6)';  b = linspace(0, pi / 2, 6)';
rr = [r * cos(a); r * cos(b)];
zz = [r * sin(a); L + r * sin(b)];
[F, V] = lathe(rr, zz, 14);
R = sm_frame_from_z(p2 - p1);
V = V * R' + p1;
end

function [F, V] = prismY(out, yc, th)
% Flat plate: the (x, z) outline "out" made th thick, centred at y = yc.
n = size(out, 1);
c = mean(out, 1);
y1 = yc - th / 2;  y2 = yc + th / 2;
V = [out(:, 1) y1 * ones(n, 1) out(:, 2); out(:, 1) y2 * ones(n, 1) out(:, 2); c(1) y1 c(2); c(1) y2 c(2)];
i = (1:n)';  j = mod(i, n) + 1;
side = [i j j + n i + n];
cap1 = [i j (2 * n + 1) * ones(n, 1) (2 * n + 1) * ones(n, 1)];
cap2 = [i + n j + n (2 * n + 2) * ones(n, 1) (2 * n + 2) * ones(n, 1)];
F = [side; cap1; cap2];
end

function [F, V] = tubeFV(P, r, nSides, closed)
% A round tube along the path P (n x 3). r = radius (one value or one per point).
n = size(P, 1);
if isscalar(r), r = repmat(r, n, 1); end
r = r(:);
if closed
    Tg = P([2:n, 1], :) - P([n, 1:n-1], :);
else
    Tg = [P(2, :) - P(1, :); P(3:n, :) - P(1:n-2, :); P(n, :) - P(n-1, :)];
end
Tg = Tg ./ max(vecnorm(Tg, 2, 2), 1e-12);
a = cross(Tg(1, :), [0 0 1]);
if norm(a) < 1e-3, a = cross(Tg(1, :), [1 0 0]); end
Nf = zeros(n, 3);  Nf(1, :) = a / norm(a);
for i = 2:n      % carry the side direction along the path without twisting
    w = Nf(i-1, :) - dot(Nf(i-1, :), Tg(i, :)) * Tg(i, :);
    if norm(w) < 1e-9, w = Nf(i-1, :); end
    Nf(i, :) = w / norm(w);
end
B = cross(Tg, Nf, 2);
ang = (0:nSides - 1) * 2 * pi / nSides;
X = P(:, 1) + r .* (Nf(:, 1) * cos(ang) + B(:, 1) * sin(ang));
Y = P(:, 2) + r .* (Nf(:, 2) * cos(ang) + B(:, 2) * sin(ang));
Z = P(:, 3) + r .* (Nf(:, 3) * cos(ang) + B(:, 3) * sin(ang));
if closed
    X = [X; X(1, :)];  Y = [Y; Y(1, :)];  Z = [Z; Z(1, :)];
else            % close the two ends with a point
    X = [P(1, 1) + 0 * ang; X; P(n, 1) + 0 * ang];
    Y = [P(1, 2) + 0 * ang; Y; P(n, 2) + 0 * ang];
    Z = [P(1, 3) + 0 * ang; Z; P(n, 3) + 0 * ang];
end
[F, V] = gridFV(X, Y, Z, true);
end

function R = rotZ(deg)
R = [cosd(deg) -sind(deg) 0; sind(deg) cosd(deg) 0; 0 0 1];
end
