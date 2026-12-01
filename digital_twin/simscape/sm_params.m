function P = sm_params(pp)
%SM_PARAMS  All numbers of the Simscape Multibody model of ALZONA (alzona_arm_sm.slx).
%   P = sm_params() returns ONE struct. It is plant_params() (the MATLAB
%   plant's numbers) with a few changes, plus a new part P.sm with the 3D
%   shapes and the Simscape-only settings.
%   P = sm_params(pp) the same, starting from the plant struct pp instead
%   of plant_params() (a what-if plant, e.g. another armAngleScale).
%
%   WHY START FROM plant_params?  The Simscape model and plant/AlzonaPlant.m
%   are two separate models of the same robot. To compare them fairly they
%   must use the SAME masses, frictions, motors and servos. So both read
%   this struct: check_alzona_sm.m gives it to AlzonaPlant(P) AND to the
%   Simscape model (as the model workspace variable smP).
%
%   WHAT IS CHANGED compared with plant_params (all marked below):
%     1. Gear ratios and encoder counts come from the firmware (fw_params,
%        the default firmware = the one the robot runs, 2282fbf3):
%        right 18.93:1, climb 54.83:1 (3:1 + 4:1 + 5:1, 3 cartridges).
%     2. NOTHING of the arm or the bow is changed any more (28 Nov 2026):
%        the photo lengths and the numbers fitted from the real tests
%        (frictions and gravity as % of the datasheet motor torque; the kg
%        masses follow from the datasheet T100 and the phi ESTIMATE and are
%        NOT measured masses - see results/fit_cad_crosscheck.csv; bow
%        gravity/friction/linkage: sim/fit_arm.m, sim/fit_climb.m,
%        results/fit_summary.csv) live in plant_params only. This file
%        reads them and checks them.
%     3. The forearm is TWO parts (tube + hand) for the 3D model. The MATLAB
%        plant has one part; the split below (hand = 5/13 of the forearm
%        mass, ESTIMATE) gives back plant_params' foreCom_m and
%        foreLength_m EXACTLY (same mass, centre of mass and inertia; it is
%        checked) -> both plants have the same physics.
%
%   UNITS are in the field names (_m metre, _kg, _deg, _Nm, _s ...).
%   "ESTIMATE" = a guess that must be fitted from robot data later.

%% 1) Start from the MATLAB plant's numbers (single source for the physics)
if nargin < 1 || isempty(pp)
    P = plant_params();
else
    P = pp;
end

%% 2) Gear ratios + encoder from the firmware the robot runs (fw_params)
fw = fw_params();                                   % default = newest uploaded firmware
P.right.ratio = double(fw.R_GEAR_RATIO);            % 18.93 (4:1 + 5:1). SOURCE: firmware line 439 (R_GEAR_RATIO)
P.climb.ratio = double(fw.C_GEAR_RATIO);            % 54.83 (3:1 + 4:1 + 5:1). SOURCE: firmware line 440 (C_GEAR_RATIO)
P.climb.stages = fw.C_GEAR_STAGES;                  % 3 cartridges -> efficiency 0.97^3
P.encoder.countsPerMotorRev = double(fw.ENCODER_CPR);   % 28 counts per motor turn. SOURCE: firmware line 437
P.sm.fwId = string(fw.fwId);                        % which firmware these numbers came from

%% 3) Arm geometry from the team's photos (27 Nov 2026)
% Photo values: top of the shoulder cover -> elbow ball ~33 cm, the cover
% itself ~28 cm long, forearm tube ~19-20 cm, hand ~10 cm, cover width
% ~18-19 cm, forearm width at the elbow ~10 cm, hand width ~9 cm.
% The shoulder AXLE sits 13.4 cm below the top of the cover (1 Dec 2026;
% FITTED to the team video of 30 Nov 2026 so the fingertips reach the visor
% at the helmet centre's height, as filmed; was a 5 cm ASSUMPTION), so
% shoulder axle -> elbow axle = 33 - 13.4 = 19.6 cm (plant_params upperLength_m).
G.coverTopToElbow_m   = 0.33;    % 33 cm: top of the shoulder cover -> elbow ball centre. SOURCE: team photo
G.coverTopAboveAxle_m = 0.134;   % 13.4 cm: top of the cover above the shoulder axle. FITTED (rough) to the team video of 30 Nov 2026 (Video_20261130_151010_675.mp4), not measured; was 0.05 (ASSUMPTION) until 30 Nov
G.coverLength_m       = 0.28;    % 28 cm: the beige shoulder cover. SOURCE: team photo
G.coverRadius_m       = 0.0925;  % 18.5 cm wide cover. SOURCE: team photo (18-19 cm)
G.d27Below_m          = 0.03;    % 3 cm: servo D27 ("below the shoulder") turns the arm below this point. ASSUMPTION
G.forearmLength_m     = 0.20;    % 20 cm white forearm tube. SOURCE: team photo (19-20 cm)
G.forearmRadius_m     = 0.047;   % ~9.5 cm wide tube (10 cm at the elbow). SOURCE: team photo
G.elbowBallRadius_m   = 0.05;    % the round elbow ball joint. ESTIMATE (photo)
G.handLength_m        = 0.10;    % 10 cm hand. SOURCE: team photo
G.handWidth_m         = 0.09;    % 9 cm hand width. SOURCE: team photo
G.handThick_m         = 0.03;    % 3 cm hand thickness. ESTIMATE
% Where things are on the robot (world frame: X = forward, Y = the robot's
% LEFT, Z = up; origin = middle of the waist). Not measured - only for the
% pictures and the bow pivot. ESTIMATES. Changed 1 Dec 2026 so the clone's
% mano looks like the team video of 30 Nov 2026 (the shoulder's swing does
% not depend on where the axle is; only the pictures and the head's place do).
G.shoulder_m          = [0, -0.19, 0.316];  % right shoulder axle (the right arm is on the -Y side). y -0.19: team photo 5 of 28 Nov, the printed belt ring (24-25 cm) as the scale puts the arm axes at +-0.175-0.195 m (was -0.26, ESTIMATE). z 0.316 = sleeve top 0.45 (unchanged) - 0.134 (was 0.40)
G.torso_m             = [0.24, 0.33, 0.40]; % chest box: depth, width, height (waist to the shoulder line; the sleeve tops stay at 0.45)
G.bowPivot_m          = [0.085, 0, 0.33];   % the bow turns the head/neck about this point (video 27 Nov: "near chest height"). x +0.085: the head sits 8.5 cm in front of the shoulder axles, FITTED so the fingertips touch the visor glass in the 30 Nov video (its rest frame suggests 6-9 cm); was 0, ESTIMATE
G.headCentreAbovePivot_m = 0.27;            % video: the pivot is about one head height below the head centre
G.headRadii_m         = [0.105, 0.095, 0.125];
G.climbShaft_m        = [-0.145, 0.12, 0.25];  % climb gearbox output shaft (back of the torso), axis = world Y
P.sm.geom = G;

R = P.right;                     % lengths, masses and frictions: plant_params (photo + fitted; kg T100-DEPENDENT), no overrides
assert(abs(R.upperLength_m - (G.coverTopToElbow_m - G.coverTopAboveAxle_m)) < 1e-9, ...
    'sm_params: plant_params upperLength_m (%.4f m) is not coverTopToElbow_m - coverTopAboveAxle_m = %.2f - %.3f m', ...
    R.upperLength_m, G.coverTopToElbow_m, G.coverTopAboveAxle_m);
% Forearm group = tube (+ wrist servo D8 inside its end) + hand. Its total
% mass is plant_params' foreMass_kg (T100-DEPENDENT: fitted g x datasheet T100, split by phi ESTIMATE). Split (ESTIMATE, the same split
% plant_params' foreCom_m / foreLength_m were computed with):
M.handShare        = 5 / 13;                   % hand = 5/13 of the forearm mass (was 0.05 of 0.13 kg). ESTIMATE
M.handMass_kg      = M.handShare * R.foreMass_kg;
M.tubeMass_kg      = R.foreMass_kg - M.handMass_kg;   % tube + wrist servo D8
M.tubeCom_m        = G.forearmLength_m / 2;    % tube centre of mass from the elbow axle. ESTIMATE
M.handCom_m        = G.handLength_m / 2;       % hand centre of mass from the wrist. ESTIMATE
% Each part as a solid: inertia about its OWN centre of mass, kg*m^2.
% "t" = across the arm (the swing axis), "l" = along the arm.
M.tubeIt_kgm2  = M.tubeMass_kg * G.forearmLength_m^2 / 12;            % thin rod
M.tubeIl_kgm2  = M.tubeMass_kg * G.forearmRadius_m^2 / 2;
M.handIt_kgm2  = M.handMass_kg * (G.handLength_m^2 + (G.handWidth_m^2 + G.handThick_m^2) / 2) / 12;  % box, made round about the arm axis
M.handIl_kgm2  = M.handMass_kg * (G.handWidth_m^2 + G.handThick_m^2) / 12;
M.upperIl_kgm2 = R.upperMass_kg * (G.coverRadius_m / 2)^2 / 2;       % along the upper arm (does not matter: no roll motion of this mass)
% CHECK: the two parts must be exactly plant_params' one-part forearm.
mF = M.tubeMass_kg + M.handMass_kg;
cHandFromElbow = G.forearmLength_m + M.handCom_m;
foreCom = (M.tubeMass_kg * M.tubeCom_m + M.handMass_kg * cHandFromElbow) / mF;
Icm = M.tubeIt_kgm2 + M.tubeMass_kg * (M.tubeCom_m - foreCom)^2 + ...
      M.handIt_kgm2 + M.handMass_kg * (cHandFromElbow - foreCom)^2;
foreLength = sqrt(12 * Icm / mF);
assert(abs(foreCom - R.foreCom_m) < 1e-3 && abs(foreLength - R.foreLength_m) < 1e-3, ...
    'sm_params: the tube + hand split (%.4f m, %.4f m) is not plant_params'' forearm (%.4f m, %.4f m)', ...
    foreCom, foreLength, R.foreCom_m, R.foreLength_m);
P.right = R;
P.sm.mass = M;

%% 4) The bow (head/neck turn) driven by the climb motor
% The video (27 Nov) shows only the head + neck turning forward, about 4.8-5.3
% deg, about a pivot near chest height. The mechanism between the climb
% gearbox and the neck is not known, so the model uses a straight
% "linkage ratio": bow angle = linkRatio * (climb angle at rest - climb angle).
B.linkRatio     = P.climb.bowLinkRatio;   % deg of head per deg of climb shaft: FITTED in plant_params (video 27 Nov / shaft travel, rigid-linkage ASSUMPTION). Old ESTIMATE 5/352 = 0.014.
B.bowAtTop_deg  = B.linkRatio * (P.climb.bottomStop_deg - P.climb.topSwitch_deg);   % head turn the 3D model shows at the TOP switch. NOTE: the TOP position (-350 deg) is an ESTIMATE the 27 Nov data contradict (TOP never closed; the head stopped at ~4.8 deg at the shaft's end, plant_params climb.bowEnd_deg), so this is larger than the filmed 4.8 deg.
B.headMass_kg   = 1.2;           % head + neck that turn. ESTIMATE (only used for the neck torque output, not for the climb load)
B.headIt_kgm2   = B.headMass_kg * (2 * 0.11^2) / 5;   % solid ball of ~11 cm radius. ESTIMATE
P.sm.bow = B;

%% 5) Simscape-only numerical settings
% The MATLAB plant has EXACT stick-slip friction (the joint stops dead).
% A continuous solver needs a smooth version: friction rises from 0 to the
% break-away value within a tiny speed wStick_rad_s. Below the break-away
% torque the joint "creeps" at most a few times wStick_rad_s.
N.wStick_rad_s       = 5e-3;     % 0.005 rad/s = 0.3 deg/s: speed band of the smoothed stiction
N.wStribeck_rad_s    = 2e-2;     % 0.02 rad/s: break-away -> sliding friction within this speed
N.gearBlend_W        = 1e-3;     % 1 mW: power band to switch the gearbox efficiency (motor drives / load drives)
N.limitStiffness     = 100;      % N*m/deg: climb end stops (the MATLAB plant: infinitely stiff)
N.limitDamping       = 1;        % N*m/(deg/s): climb end stops
N.motionFilter_s     = 0.001;    % 1 ms: 2nd-order filter that gives the servo-driven joints smooth speed + acceleration
% SOLVER: fixed steps of 0.1 ms, like AlzonaPlant (P.sim.maxSubstep_s), so
% the same inputs always give exactly the same outputs and a run always
% takes about the same time. The Simscape network uses its own implicit
% (Backward Euler) "local solver"; the Simulink blocks use Euler steps.
% (A variable-step solver was tried first: it slowed to a crawl when the
% arm crept at its stiction limit.)
N.fixedStep_s        = 1e-4;     % 0.1 ms
N.outputDecimation   = 10;       % outputs every 10 steps = every 1 ms (like the firmware's loop)
N.timeOut_s          = 900;      % a simulation is stopped after this many seconds of wall-clock time
N.relTol             = 1e-5;     % (only used if someone switches back to a variable-step solver)
N.maxStep_s          = 1e-3;
P.sm.num = N;

%% 6) Which way the extra servo joints turn (ASSUMPTIONS - team to confirm)
P.sm.d27Sign   = +1;   % D27 ("below the shoulder") turns the arm about its own long axis; + = this sign. ASSUMPTION
P.sm.wristSign = +1;   % D8 turns the hand about the forearm's long axis. ASSUMPTION

%% 7) Numbers-only copies for the MATLAB Function blocks (see build_alzona_sm)
% (code inside Simulink MATLAB Function blocks can only take plain numbers)
K = AlzonaPlant.motorConstants(P);
P.smx.right   = jointNumbers(P, P.right, K, N);
P.smx.climb   = jointNumbers(P, P.climb, K, N);
S = P.servo;
% each servo's own pulse scale, in the order D26, D8, D27 (AlzonaPlant.servoScale)
sc = cellfun(@(n) AlzonaPlant.servoScale(S, n), {'d26', 'd8', 'd27'});
fz = cellfun(@(n) double(AlzonaPlant.servoFrozen(S, n)), {'d26', 'd8', 'd27'});
P.smx.servo = struct('minUs', [sc.minUs], 'centerUs', [sc.centerUs], 'maxUs', [sc.maxUs], ...
    'range_deg', [sc.range_deg], 'frozen', fz, ...
    'rate_dps', 60 / S.speed_s_per60 * (S.supply_V / S.ratedVoltage_V), ...   % no-load speed at the real supply
    'stall_Nm', S.stallTorque_Nm * (S.supply_V / S.ratedVoltage_V), ...
    'tau_s', S.timeConstant_s, 'elbowLoad', double(S.elbowLoad), ...
    'foreMass_kg', P.right.foreMass_kg, 'foreCom_m', P.right.foreCom_m, ...
    'elbowPlane_deg', P.right.elbowPlane_deg, 'bendSign', P.right.elbowBendSign, ...
    'straight_deg', AlzonaPlant.servoUsToDeg(P.right.elbowStraight_us, S, 'd26'), 'g', P.gravity_mps2, ...
    'armScale', P.right.armAngleScale);   % real arm deg per gearbox-output deg (the elbow load uses the REAL arm angle)
P.smx.servoInit_deg = [AlzonaPlant.servoUsToDeg(S.initialUs.d26, S, 'd26'), ...
    AlzonaPlant.servoUsToDeg(S.initialUs.d8, S, 'd8'), AlzonaPlant.servoUsToDeg(S.initialUs.d27, S, 'd27')];
% CLIMB NOT CONNECTED (plant_params climb.connected = false, 1 Dec 2026: the
% team left the climb unplugged on purpose for the 30 Nov video and the 1 Dec
% manos): its motor gets no current (enabled 0, as AlzonaPlant) and draws
% nothing from the battery (an open circuit: Rc = Inf in the battery share).
% Its ENCODER is cut at the Arduino's pins by simulink/sim_alzona_twin.m
% (option climbConnected), because the Simscape Sensors block always counts.
climbConnected = ~isfield(P.climb, 'connected') || logical(P.climb.connected);
P.smx.climb.enabled = double(P.driver.enabled && climbConnected);
RcBattery = P.smx.climb.R;  if ~climbConnected, RcBattery = Inf; end
P.smx.battery = struct('Vbatt', P.battery.voltage_V, 'Rint', P.battery.internalR_ohm, ...
    'Rr', P.smx.right.R, 'Rc', RcBattery, 'Ke', K.Ke_Vs_rad, ...
    'Nr', P.right.ratio, 'Nc', P.climb.ratio, 'wr', P.right.motorWiring, 'wc', P.climb.motorWiring);
% Gravity on the climb at its output shaft (+ pulls DOWN), as a table over
% the climb angle: constant unless plant_params gives gravityTorqueFcn.
if isempty(P.climb.gravityTorqueFcn)
    gAng = [-1000 1000];
    gTq  = P.climb.gravityTorque_Nm * [1 1];
else
    gAng = -400:1:20;
    gTq  = arrayfun(P.climb.gravityTorqueFcn, gAng);
end
P.smx.climbGravity = struct('angle_deg', gAng, 'torque_Nm', gTq);
P.smx.sensor = struct('cpr', P.encoder.countsPerMotorRev, 'phase', P.encoder.startPhase, ...
    'Nr', P.right.ratio, 'Nc', P.climb.ratio, 'encR', P.right.encoderWiring, 'encC', P.climb.encoderWiring, ...
    'theta0R_deg', P.right.initialAngle_deg, 'theta0C_deg', P.climb.initialAngle_deg);
end

function s = jointNumbers(P, J, K, N)
% Plain numbers of one motor + gearbox + friction (the same formulas as
% AlzonaPlant.newJoint, so both plants use identical values).
s.N      = J.ratio;                                  % gear ratio
s.eta    = P.gear.stageEfficiency ^ J.stages;        % whole gearbox efficiency
s.wiring = J.motorWiring;
s.Kt     = K.Kt_Nm_A;
s.Ke     = K.Ke_Vs_rad;
s.bm     = K.b_Nms;
s.R      = K.R_ohm + P.driver.pathR_ohm + P.driver.wireR_ohm;
s.L      = P.motor.inductance_H;
s.Tc     = J.coulomb_Nm;
s.Ts     = max(J.stiction_Nm, J.coulomb_Nm);
s.b      = J.viscous_Nms;
s.Jrotor = P.motor.rotorInertia_kgm2 * J.ratio^2;    % rotor inertia seen at the output
s.wStick = N.wStick_rad_s;
s.wStribeck = N.wStribeck_rad_s;
s.blendW = N.gearBlend_W;
s.enabled = double(P.driver.enabled);
end

