function cp = sm_demo_numbers(P)
%SM_DEMO_NUMBERS  Numbers of the DEMO mano controller used by make_alzona_sm_visuals.m.
%   cp = sm_demo_numbers(sm_params())   times in s, gains in % duty per deg.
%   The arm aims at 120 deg in the firmware's (encoder) degrees, the
%   firmware's own target; with armAngleScale (plant_params, 1 Dec 2026)
%   that is 120 x 0.76 = ~91 REAL degrees, and the hand comes to the visor.
%   This is NOT the robot's firmware: it is only a simple way to make the 3D
%   plant move through a mano for the pictures and the video.
cp.top_deg = 120;      % firmware (encoder) degrees, where the arm's target stops (2282fbf3 line 336)
cp.t0 = 0.5;           % arm starts up
cp.rate = 30;          % deg/s, arm target speed (firmware degrees)
cp.tElbow = 1.8;       % elbow sweep starts (arm ~40 deg, like MANO_ELBOW_FROM_DEG)
cp.tWrist = 3.8;       % wrist turns when the elbow is done
cp.bow = false;        % head bow OFF by default since 1 Dec 2026: the team left the climb NOT CONNECTED on
                       % purpose for the 30 Nov video (no bow seen) and the 1 Dec manos (log: "no encoder
                       % count at all", nothing plugged in); with the hand at the visor a bow would push the
                       % visor into the hand (contact is not modelled). make_alzona_sm_visuals(struct('bow',
                       % true)) turns it on.
cp.tBow = 4.6;         % head bow starts when the arm is up (only if cp.bow)
cp.bowHold_s = 2.0;    % at the TOP switch
cp.holdClimb = -16;    % % duty that holds the climb at the top (gravity 0.80 N*m ~ 15 %)
cp.tDown = 9.5;        % everything goes back
cp.tStill = 8.5;       % time of the "arm up" picture
cp.tEnd = 14.5;
cp.Kp = 1.5;           % % duty per deg of shoulder error (firmware degrees)
cp.Kd = 0.2;           % % duty per deg/s of shoulder speed
% gravity feed-forward: the same arm numbers as the model
R = P.right;
cp.mu = R.upperMass_kg;  cp.cu = R.upperCom_m;  cp.Lu = R.upperLength_m;
cp.mf = R.foreMass_kg;   cp.cf = R.foreCom_m;
cp.bendSign = R.elbowBendSign;
cp.planeCos = cosd(R.elbowPlane_deg);   % the elbow's bending plane (30 Nov 2026: -20 deg, team video): the forearm's pull in the swing plane is cos(plane) of it, as in AlzonaPlant.armGeometry
cp.armScale = R.armAngleScale;          % real arm deg per firmware (gearbox-output) deg (plant_params, 1 Dec 2026, ESTIMATE 0.76): gravity acts at cp.armScale * th and reaches the shaft x cp.armScale
cp.straight_deg = P.smx.servo.straight_deg;
cp.s26 = [P.smx.servo.minUs(1), P.smx.servo.centerUs(1), P.smx.servo.maxUs(1), P.smx.servo.range_deg(1)];   % D26's pulse scale [min centre max range] (since 1 Dec 2026 its own: 544 1472 2400 180)
cp.g = P.gravity_mps2;
x = P.smx.right;
cp.Nm_per_pct = 0.01 * P.battery.voltage_V / x.R * x.Kt * x.N * x.eta;   % stall torque per 1 % duty at the gearbox output
end
