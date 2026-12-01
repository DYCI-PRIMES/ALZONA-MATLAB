function geo = sm_geometry(P)
%SM_GEOMETRY  The 3D layout of ALZONA's upper body: bodies, joints, masses, shapes.
%   geo = sm_geometry(sm_params())
%
%   ONE description, used by TWO programs, so they can never disagree:
%     build_alzona_sm.m  turns it into Simscape Multibody blocks
%     render_alzona_sm.m draws the same shapes with MATLAB graphics
%
%   HOW THE 3D WORLD IS SET UP
%     World frame: X = the robot's forward, Y = the robot's LEFT, Z = up.
%     Origin = middle of the waist. Gravity = -Z.
%     Every BODY has its own frame. When all joints are at 0, every body
%     frame is parallel to the world frame and sits on its joint. So a
%     shape "0.2 m below the elbow" is simply at [0 0 -0.2] in the forearm
%     frame. A joint turns its child body about the joint's AXIS (a unit
%     vector in the parent's frame), by the right-hand rule.
%
%   geo.joints(k)  name, parent, child, p_m (joint point in the parent
%                  frame), axis, drive ("torque" = moved by a motor torque,
%                  "motion" = moved to an angle by a servo / linkage),
%                  pExpr (the same point as a text that reads smP, so the
%                  Simulink model stays linked to sm_params)
%   geo.masses(k)  body, name, and texts massExpr, comExpr, momentsExpr
%                  (kg, m, kg*m^2 about the centre of mass, body axes),
%                  plus the same values as numbers
%   geo.shapes(k)  body, name, type ("box"/"cyl"/"sphere"/"ellipsoid"),
%                  dims (box: x y z sizes; cyl: [radius length] along the
%                  shape's own Z; sphere: radius; ellipsoid: 3 radii),
%                  pos_m, R (shape axes in the body frame), color (RGB 0..1).
%                  Shapes are only for looking at: they have NO mass (the
%                  masses are separate, so they can be fitted on their own).
%   geo.points(k)  named points that the model reports in world coordinates

G = P.sm.geom;
M = P.sm.mass;
B = P.sm.bow;
R = P.right;

%% Joints (order = build order: a parent before its children)
J = struct('name', {}, 'parent', {}, 'child', {}, 'p_m', {}, 'axis', {}, 'drive', {}, 'pExpr', {});
J(end+1) = jnt('bow',      'torso',    'head',       G.bowPivot_m,   [0 1 0], "motion", 'smP.sm.geom.bowPivot_m');
J(end+1) = jnt('climb',    'torso',    'climbShaft', G.climbShaft_m, [0 1 0], "torque", 'smP.sm.geom.climbShaft_m');
J(end+1) = jnt('shoulder', 'torso',    'shoulder',   G.shoulder_m,   [0 -1 0], "torque", 'smP.sm.geom.shoulder_m');
J(end+1) = jnt('d27',      'shoulder', 'upper',      [0 0 -G.d27Below_m], [0 0 -1], "motion", '[0 0 -smP.sm.geom.d27Below_m]');
J(end+1) = jnt('elbow',    'upper',    'forearm',    [0 0 -(R.upperLength_m - G.d27Below_m)], [0 -1 0], "motion", ...
               '[0 0 -(smP.right.upperLength_m - smP.sm.geom.d27Below_m)]');
J(end+1) = jnt('wrist',    'forearm',  'hand',       [0 0 -G.forearmLength_m], [0 0 -1], "motion", '[0 0 -smP.sm.geom.forearmLength_m]');
geo.joints = J;
% Sign check (right-hand rule): shoulder axis -Y turns "hanging down" (-Z)
% toward +X = forward/up (the firmware's + direction). The elbow uses the
% same axis, so + bend = toward forward/up too (AlzonaPlant's convention).
% The bow axis +Y turns the head's up (+Z) toward +X = a forward bow.

%% Masses (to be fitted from robot data - see sm_params)
Ms = struct('body', {}, 'name', {}, 'massExpr', {}, 'comExpr', {}, 'momentsExpr', {}, ...
            'mass', {}, 'com', {}, 'moments', {});
% Upper arm incl. the D27 and D26 servos: a rod hanging from the shoulder axle.
Ms(end+1) = mss('shoulder', 'upper arm mass', 'smP.right.upperMass_kg', '[0 0 -smP.right.upperCom_m]', ...
    'smP.right.upperMass_kg*smP.right.upperLength_m^2/12*[1 1 0] + [0 0 smP.sm.mass.upperIl_kgm2]', ...
    R.upperMass_kg, [0 0 -R.upperCom_m], R.upperMass_kg * R.upperLength_m^2 / 12 * [1 1 0] + [0 0 M.upperIl_kgm2]);
% The shoulder motor's rotor, as the ARM "sees" it: J_rotor * N^2 at the
% gearbox output, / armAngleScale^2 at the arm (the arm turns armAngleScale
% deg per gearbox-output deg, plant_params 1 Dec 2026), about the shoulder
% axis (world Y). No mass, just spin inertia.
Ms(end+1) = mss('shoulder', 'shoulder rotor', '0', '[0 0 0]', 'smP.smx.right.Jrotor/smP.right.armAngleScale^2*[0.5 1 0.5]', ...
    0, [0 0 0], P.smx.right.Jrotor / P.right.armAngleScale^2 * [0.5 1 0.5]);
Ms(end+1) = mss('forearm', 'forearm tube + wrist servo', 'smP.sm.mass.tubeMass_kg', '[0 0 -smP.sm.mass.tubeCom_m]', ...
    '[smP.sm.mass.tubeIt_kgm2 smP.sm.mass.tubeIt_kgm2 smP.sm.mass.tubeIl_kgm2]', ...
    M.tubeMass_kg, [0 0 -M.tubeCom_m], [M.tubeIt_kgm2 M.tubeIt_kgm2 M.tubeIl_kgm2]);
Ms(end+1) = mss('hand', 'hand', 'smP.sm.mass.handMass_kg', '[0 0 -smP.sm.mass.handCom_m]', ...
    '[smP.sm.mass.handIt_kgm2 smP.sm.mass.handIt_kgm2 smP.sm.mass.handIl_kgm2]', ...
    M.handMass_kg, [0 0 -M.handCom_m], [M.handIt_kgm2 M.handIt_kgm2 M.handIl_kgm2]);
% Climb: gearbox output + mechanism (lumped, like AlzonaPlant) + rotor.
Ms(end+1) = mss('climbShaft', 'climb load + rotor', '0', '[0 0 0]', ...
    '(smP.climb.loadInertia_kgm2 + smP.smx.climb.Jrotor)*[0.5 1 0.5]', ...
    0, [0 0 0], (P.climb.loadInertia_kgm2 + P.smx.climb.Jrotor) * [0.5 1 0.5]);
Ms(end+1) = mss('head', 'head + neck', 'smP.sm.bow.headMass_kg', '[0 0 smP.sm.geom.headCentreAbovePivot_m]', ...
    'smP.sm.bow.headIt_kgm2*[1 1 1]', B.headMass_kg, [0 0 G.headCentreAbovePivot_m], B.headIt_kgm2 * [1 1 1]);
geo.masses = Ms;

%% Shapes (colours like the robot: beige/gold shell, white arm tubes)
gold  = [0.85 0.69 0.38];
beige = [0.93 0.84 0.66];
white = [0.95 0.95 0.93];
grey  = [0.60 0.61 0.64];
dark  = [0.18 0.19 0.22];
red   = [0.86 0.16 0.12];
I3 = eye(3);
alongY = rotZto([0 1 0]);     % a cylinder lying along Y
S = struct('body', {}, 'name', {}, 'type', {}, 'dims', {}, 'pos_m', {}, 'R', {}, 'color', {});
tz = G.torso_m;
% --- torso (does not move)
S(end+1) = shp('torso', 'chest',       "box",       tz,                       [0 0 tz(3)/2], I3, gold);
S(end+1) = shp('torso', 'shoulder yoke', "ellipsoid", [tz(1)/2 tz(2)/2+0.02 0.045], [0 0 tz(3)], I3, beige);
S(end+1) = shp('torso', 'waist',       "cyl",       [0.13 0.30],              [0 0 -0.15], I3, dark);
S(end+1) = shp('torso', 'chest badge', "cyl",       [0.035 0.01],             [tz(1)/2 0 0.27], rotZto([1 0 0]), beige);
% the LEFT arm (not modelled, hangs still - only so the picture looks like ALZONA)
yL = -G.shoulder_m(2);  zS = G.shoulder_m(3);
S(end+1) = shp('torso', 'left cover',   "cyl",  [G.coverRadius_m G.coverLength_m], [0 yL zS+G.coverTopAboveAxle_m-G.coverLength_m/2], I3, beige);
S(end+1) = shp('torso', 'left cap',     "ellipsoid", [G.coverRadius_m G.coverRadius_m 0.045], [0 yL zS+G.coverTopAboveAxle_m], I3, beige);
S(end+1) = shp('torso', 'left elbow',   "sphere", G.elbowBallRadius_m, [0 yL zS-R.upperLength_m], I3, grey);
S(end+1) = shp('torso', 'left forearm', "cyl",  [G.forearmRadius_m G.forearmLength_m], [0 yL zS-R.upperLength_m-G.forearmLength_m/2], I3, white);
S(end+1) = shp('torso', 'left hand',    "box",  [G.handWidth_m G.handThick_m G.handLength_m], [0 yL zS-R.upperLength_m-G.forearmLength_m-G.handLength_m/2], I3, beige);
% climb motor + gearbox housing on the back (the shaft turns, the housing does not)
cs = G.climbShaft_m;
S(end+1) = shp('torso', 'climb motor',  "cyl",  [0.022 0.12], cs - [0 0.07 0], alongY, dark);
% --- head + neck (turned by the bow joint)
hc = G.headCentreAbovePivot_m;  hr = G.headRadii_m;
S(end+1) = shp('head', 'neck',     "cyl",       [0.045 hc-hr(3)+0.03], [0 0 (hc-hr(3)+0.03)/2], I3, grey);
S(end+1) = shp('head', 'head',     "ellipsoid", hr,                    [0 0 hc], I3, gold);
S(end+1) = shp('head', 'visor',    "box",       [0.03 0.13 0.06],      [hr(1)-0.012 0 hc+0.015], I3, dark);
S(end+1) = shp('head', 'ear R',    "cyl",       [0.035 0.02],          [0 -hr(2) hc], alongY, beige);
S(end+1) = shp('head', 'ear L',    "cyl",       [0.035 0.02],          [0 hr(2) hc], alongY, beige);
% --- climb shaft with a red tape flag (so the turning can be seen)
S(end+1) = shp('climbShaft', 'hub',  "cyl", [0.015 0.02],  [0 0 0], alongY, grey);
S(end+1) = shp('climbShaft', 'flag', "box", [0.008 0.006 0.05], [0 0 0.03], I3, red);
% --- right upper arm: the beige cover turns with the shoulder
top = G.coverTopAboveAxle_m;  cl = G.coverLength_m;
S(end+1) = shp('shoulder', 'cover', "cyl",       [G.coverRadius_m cl], [0 0 top-cl/2], I3, beige);
S(end+1) = shp('shoulder', 'cap',   "ellipsoid", [G.coverRadius_m G.coverRadius_m 0.045], [0 0 top], I3, beige);
S(end+1) = shp('shoulder', 'axle',  "cyl",       [0.02 0.03], [0 G.coverRadius_m+0.01 0], alongY, grey);
% below D27: the short tube that shows under the cover, and the elbow ball
dE = R.upperLength_m - G.d27Below_m;            % elbow below the D27 point
visTop = top - cl + G.d27Below_m;               % cover end, in the "upper" frame (negative)
S(end+1) = shp('upper', 'arm tube',   "cyl",    [0.04 abs(-dE - visTop)], [0 0 (visTop - dE)/2], I3, white);
S(end+1) = shp('upper', 'elbow ball', "sphere", G.elbowBallRadius_m, [0 0 -dE], I3, grey);
% --- forearm (white tube) and hand
fl = G.forearmLength_m;
S(end+1) = shp('forearm', 'tube',       "cyl", [G.forearmRadius_m fl], [0 0 -fl/2], I3, white);
S(end+1) = shp('forearm', 'wrist ring', "cyl", [0.04 0.015], [0 0 -fl], I3, grey);
hl = G.handLength_m;
S(end+1) = shp('hand', 'palm',    "box", [G.handWidth_m G.handThick_m 0.65*hl], [0 0 -0.325*hl], I3, beige);
S(end+1) = shp('hand', 'fingers', "box", [0.92*G.handWidth_m 0.75*G.handThick_m 0.35*hl], [0 0 -0.825*hl], I3, beige);
geo.shapes = S;

%% Points the model reports (world coordinates)
geo.points = struct('name', {'palm', 'head'}, 'body', {'hand', 'head'}, ...
    'pos_m', {[0 0 -hl/2], [0 0 hc]});
end

% ---------- small helpers ----------
function j = jnt(name, parent, child, p, ax, drive, pExpr)
j = struct('name', name, 'parent', parent, 'child', child, 'p_m', p, 'axis', ax, 'drive', drive, 'pExpr', pExpr);
end

function m = mss(body, name, mE, cE, iE, mV, cV, iV)
m = struct('body', body, 'name', name, 'massExpr', mE, 'comExpr', cE, 'momentsExpr', iE, ...
           'mass', mV, 'com', cV, 'moments', iV);
end

function s = shp(body, name, type, dims, pos, R, color)
s = struct('body', body, 'name', name, 'type', type, 'dims', dims, 'pos_m', pos, 'R', R, 'color', color);
end

function R = rotZto(a)
% A rotation whose 3rd column (the shape's own Z axis) points along a.
R = sm_frame_from_z(a);
end
