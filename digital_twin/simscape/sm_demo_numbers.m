function cp = sm_demo_numbers(P)
%SM_DEMO_NUMBERS  Numbers of the DEMO mano controller used by make_alzona_sm_visuals.m.
%   cp = sm_demo_numbers(sm_params())   times in s, gains in % duty per deg.
%   This is NOT the robot's firmware: it is only a simple way to make the 3D
%   plant move through a mano for the pictures and the video.
cp.t0 = 0.5;           % arm starts up
cp.rate = 30;          % deg/s, arm target speed
cp.tElbow = 1.8;       % elbow sweep starts (arm ~40 deg, like MANO_ELBOW_FROM_DEG)
cp.tWrist = 3.8;       % wrist turns when the elbow is done
cp.tBow = 4.6;         % head bow starts when the arm is up
cp.bowHold_s = 2.0;    % at the TOP switch
cp.holdClimb = -16;    % % duty that holds the climb at the top (gravity 0.80 N*m ~ 15 %)
cp.tDown = 9.5;        % everything goes back
cp.tStill = 8.5;       % time of the "arm up" picture
cp.tEnd = 14.5;
cp.Kp = 1.5;           % % duty per deg of shoulder error
cp.Kd = 0.2;           % % duty per deg/s of shoulder speed
% gravity feed-forward: the same arm numbers as the model
R = P.right;
cp.mu = R.upperMass_kg;  cp.cu = R.upperCom_m;  cp.Lu = R.upperLength_m;
cp.mf = R.foreMass_kg;   cp.cf = R.foreCom_m;
cp.bendSign = R.elbowBendSign;
cp.straight_deg = P.smx.servo.straight_deg;
cp.g = P.gravity_mps2;
x = P.smx.right;
cp.Nm_per_pct = 0.01 * P.battery.voltage_V / x.R * x.Kt * x.N * x.eta;   % stall torque per 1 % duty at the output
end
