function T = sm_fk(geo, q)
%SM_FK  Forward kinematics: where every body of ALZONA is, for given joint angles.
%   T = sm_fk(geo, q)
%     geo  from sm_geometry(sm_params())
%     q    struct of joint angles in DEGREES, one field per joint name:
%          bow, climb, shoulder, d27, elbow, wrist (a missing field = 0)
%     T    struct, one 4x4 matrix per body: T.(body) = [R p; 0 0 0 1] turns
%          body-frame coordinates into world coordinates (metres).
%   The SAME rule the Simscape joints use: child = parent * move(p) * turn(axis, q).
%   check_alzona_sm.m compares this with the Simscape Transform Sensors.
T.torso = eye(4);
for k = 1:numel(geo.joints)
    j = geo.joints(k);
    ang = 0;
    if isfield(q, j.name), ang = q.(j.name); end
    A = eye(4);
    A(1:3, 4) = j.p_m(:);
    A(1:3, 1:3) = axisAngle(j.axis, deg2rad(ang));
    T.(j.child) = T.(j.parent) * A;
end
end

function R = axisAngle(a, t)
% Rotation by angle t (rad) about the unit axis a (Rodrigues' formula).
a = a(:) / norm(a);
K = [0 -a(3) a(2); a(3) 0 -a(1); -a(2) a(1) 0];
R = eye(3) + sin(t) * K + (1 - cos(t)) * (K * K);
end
