function R = sm_frame_from_z(a)
%SM_FRAME_FROM_Z  A rotation matrix whose 3rd column (Z axis) points along the vector a.
%   R = sm_frame_from_z([0 -1 0])
%   Simscape joints always turn about their own Z axis, and cylinders are
%   built along their own Z axis. This gives a frame with Z = a; its X and Y
%   are any two directions at right angles to a (picked so the result is
%   always the same for the same a). The columns of R are the new X, Y, Z
%   axes written in the old frame (this is how Rigid Transform reads it).
a = a(:) / norm(a);
if abs(a(3)) < 0.9
    helper = [0; 0; 1];          % use world Z to build X when a is not vertical
else
    helper = [1; 0; 0];          % a is (nearly) vertical: use world X instead
end
x = cross(helper, a);  x = x / norm(x);
y = cross(a, x);
R = [x, y, a];
% Keep exact zeros/ones (nicer to read in the Simulink dialogs).
R(abs(R) < 1e-12) = 0;
end
