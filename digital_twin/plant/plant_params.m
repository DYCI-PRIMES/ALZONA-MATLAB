function P = plant_params(fw)
%PLANT_PARAMS  The physical numbers of ALZONA's right arm, climb motor and servos, for the digital twin.
%   P = plant_params() returns one struct. AlzonaPlant(P) builds the physics
%   model from it. Change a number here (or in a copy of P) and the twin uses
%   it; nothing else in the plant has a hidden physical number.
%   P = plant_params(fw) the same, with the CLIMB's gearbox of firmware fw:
%   a struct from fw_params(...), or a version id such as "dc737298"
%   (fw_versions.m). Without fw: the twin's default firmware (fw_params()).
%   The climb gearbox is the one number the plant does NOT keep itself: the
%   firmware's C_GEAR_RATIO must be the real gearbox, so both use it (see
%   the CLIMB section). run_twin builds the plant with its own firmware.
%
%   Every number has a comment:  value  unit  SOURCE.
%     SOURCE = a datasheet page we checked (27 Nov 2026), or the firmware line
%     it comes from (wro_puertorico.ino), or
%     "ESTIMATE - to be fitted from robot data" = a placeholder. The team
%     must measure or fit those (see the list at the end of this file).
%
%   Units are in the field names: _V volt, _A ampere, _ohm, _H henry,
%   _Nm newton-metre, _kgm2 kilogram-metre^2, _kg, _m, _deg degree,
%   _dps degrees per second, _rpm, _us microsecond, _s second.
%
%   SIGN CONVENTIONS (the shared interface, firmware lines 332 and 375):
%     right arm : 0 deg = hanging straight down, + = forward / up.
%     climb     : 0 deg = where the BOTTOM switch closes, + = DOWN,
%                 climbing = negative angles.
%   All angles of the arm and the climb are OUTPUT-SHAFT angles (after the
%   gearbox), the same "degrees" the firmware's motorAngle() prints.

%% Battery (feeds both BTS7960 drivers, firmware header line 30: "B+/B- -> 12 V")
P.battery.voltage_V        = 12.0;   % 12.0 V nominal. SOURCE: firmware line 30 (B+/B- -> 12 V). Measure the real pack (a full 12 V NiMH reads ~13+ V).
P.battery.internalR_ohm    = 0.0;    % 0 ohm (ideal). ESTIMATE - to be fitted from robot data (battery voltage at rest vs. during a climb). Try 0.05.

%% BTS7960 (IBT-2) H-bridge driver, one per motor
% The firmware drives RPWM or LPWM with a 200 Hz software PWM (1 % steps,
% firmware lines 499-527) and keeps EN high. During the PWM off-time both
% low-side switches are on: the motor leads are shorted ("brake", slow decay).
% For a linear motor circuit switched like that, the AVERAGE current is exactly
% (duty*Vbatt - backEMF)/R, so the plant uses the average voltage duty*Vbatt.
P.driver.pathR_ohm         = 0.016;  % 0.016 ohm (7 mohm high side + 9 mohm low side, typ. at 25 C). SOURCE: Infineon BTS7960 data sheet Rev 1.1, "Path resistance of typ. 16 mOhm @ 25 C", https://www.infineon.com/dgdl/Infineon-BTS7960-DS-v01_01-en.pdf
P.driver.wireR_ohm         = 0.0;    % 0 ohm, wires + connectors to each motor. ESTIMATE - to be fitted from robot data (measure lead resistance).
P.driver.enabled           = true;   % true = EN pins high (firmware line 1101, never cleared again). false = bridge open: motor coasts.

%% REV HD Hex Motor REV-41-1291 (bare motor, same motor on the right shoulder and on the climb)
% SOURCE for the 6 datasheet numbers below: https://www.revrobotics.com/rev-41-1291/
% and https://docs.revrobotics.com/duo-build/motion/motors/hd-hex-motor (both read 27 Nov 2026).
P.motor.ratedVoltage_V     = 12.0;   % 12 V, the voltage the datasheet numbers are for. SOURCE: REV-41-1291 page ("Voltage: 12V DC").
P.motor.freeSpeed_rpm      = 6000;   % 6000 rpm at 12 V, no load. SOURCE: REV-41-1291 page ("Free Speed: 6000 rpm").
P.motor.stallTorque_Nm     = 0.105;  % 0.105 N*m at 12 V. SOURCE: REV-41-1291 page ("Stall Torque: 0.105 Nm").
P.motor.stallCurrent_A     = 8.5;    % 8.5 A at 12 V. SOURCE: REV-41-1291 page ("Stall Current: 8.5A").
P.motor.freeCurrent_A      = 0.4;    % 0.4 A at 12 V, no load. SOURCE: REV-41-1291 page ("No-Load Current: 400mA").
P.motor.maxPower_W         = 15;     % 15 W (information only, not used by the model). SOURCE: REV-41-1291 page ("Max Output Power: 15W").
P.motor.inductance_H       = 0.5e-3; % 0.5 mH. ESTIMATE - to be fitted from robot data (measure with an LCR meter across the motor leads). Barely matters at 1 ms.
P.motor.rotorInertia_kgm2  = 3.0e-6; % 3e-6 kg*m^2, rotor + first sun gear, at the motor shaft. ESTIMATE - to be fitted from robot data (spin-up time of a bare motor).
% How the model uses them (computed in AlzonaPlant.motorConstants):
%   R  = V/I_stall = 1.412 ohm          Kt = T_stall/I_stall = 0.01235 N*m/A
%   Ke = (V - I_free*R)/w_free = 0.01820 V*s/rad   (back-EMF per motor rad/s)
%   b  = Kt*I_free/w_free = 7.9e-6 N*m*s/rad      (the motor's own friction)
% This is the usual FRC/FTC way to turn the 4 datasheet numbers into a model
% (the same formulas as WPILib's DCMotor class). It hits the datasheet free
% speed AND stall torque exactly, so the free speed scales exactly with duty.

%% Encoder (on the back of each HD Hex motor)
P.encoder.countsPerMotorRev = 28;    % 28 counts per motor-shaft revolution (x4 decode). SOURCE: firmware line 437 (ENCODER_CPR) and REV-41-1291 page ("At the motor - 28 counts/revolution").
P.encoder.startPhase        = 0.5;   % 0.5 count: where between two encoder edges the shaft sits at power-on (0..1). ESTIMATE - unknowable; 0.5 = half-way, so a +-0.5 count wobble does not move the count.

%% REV UltraPlanetary gearbox (REV-41-1600) cartridges
% SOURCE for the ratios: https://docs.revrobotics.com/rev-crossover-products/ultraplanetary/cartridge-details
% ("4:1" = 76:21 = 3.61:1, "5:1" = 68:13 = 5.23:1), and firmware lines 433-440.
P.gear.cartridge4to1       = 76/21;  % 3.619 (actual ratio of the "4:1" cartridge). SOURCE: REV cartridge-details page; firmware line 435.
P.gear.cartridge5to1       = 68/13;  % 5.231 (actual ratio of the "5:1" cartridge). SOURCE: REV cartridge-details page; firmware line 435.
P.gear.stageEfficiency     = 0.97;   % 0.97 per cartridge (torque out / torque in; used as 1/efficiency when the load back-drives the motor). ESTIMATE - to be fitted from robot data. REV publishes none; game-manual-0 says "most two stage planetary gearboxes are 94% efficient" (0.97^2 = 0.94): https://game-manual-0.readthedocs.io/en/latest/docs/hardware-basics/motor-guide/gearbox-anatomy.html

%% RIGHT SHOULDER (rightMotor): HD Hex + 4:1 + 5:1, swings the right arm
R.ratio                    = P.gear.cartridge4to1 * P.gear.cartridge5to1;   % 18.93 (= 5168/273). SOURCE: firmware line 439 (R_GEAR_RATIO).
R.stages                   = 2;      % 2 cartridges. SOURCE: firmware line 439.
R.motorWiring              = +1;     % +1: + duty turns the arm + (forward/up). SOURCE: shared interface + firmware line 373 (R_MOTOR_INVERT false). -1 models a swapped motor cable.
R.encoderWiring            = +1;     % +1: + angle gives + counts. SOURCE: shared interface + firmware line 373 (R_ENCODER_INVERT false). -1 models swapped A/B wires.
R.initialAngle_deg         = 0.0;    % 0 deg: power-on pose = hanging down. SOURCE: firmware lines 57 and 335 ("POWER ON WITH BOTH ARMS DOWN"). The encoder count is 0 at this pose.
% ENCODER ANGLE -> REAL ARM ANGLE (NEW 1 Dec 2026). The firmware's arm angle
% is the encoder count turned into degrees with R_GEAR_RATIO = 18.93 (line
% 439): the angle of the gearbox OUTPUT shaft, if the gearbox is what the
% firmware says. Two sources disagree with "arm angle = that angle":
%   - the robot's own log of 1 Dec 2026 (alzona-final/static/arduino.log,
%     read only; which firmware ran is not pinned by the log or an upload
%     record: the team says 7057ae73, then 6e83347e from 10:47, then later
%     versions) prints "> Right -> X deg" when the arm starts down, with the
%     angle the arm is at. Of the 11 manos that day 5 reached the top: 4
%     printed 120.9 (10:18:33, 10:32:07, 10:49:14, 14:21:41) and one 119.5
%     (14:45:39); the other 6 stopped early. By its ENCODER the arm reached
%     the 120 deg target;
%   - the team's video of 30 Nov 2026 (Video_20261130_151010_675.mp4) shows
%     the REAL upper arm at about 92 deg (75-110, rough: one camera, seen at
%     an angle) with the hand resting at the visor.
% So the arm turns less than the firmware's degrees:
%   real arm angle = armAngleScale x firmware (encoder) angle.
% The plant models it as one more RIGID reduction of 1/armAngleScale between
% the gearbox output (where the encoder angle, the fitted friction and T100
% are) and the arm: the arm's gravity torque reaches the shaft multiplied by
% armAngleScale and its inertia by armAngleScale^2 (AlzonaPlant.step). That
% is exactly the physics of a real gearbox of 18.93 / 0.76 = 24.9:1 that the
% firmware calls 18.93:1. (The climb's gearbox, too, turned out to be
% another one than the firmware's constant on 26-27 Nov.) The cause is NOT
% known: another cartridge (5:1 + 5:1 = 27.4:1 would give 0.69), a gear or
% belt stage after the gearbox, ... The team should measure it (list at the
% end). The firmware, its replica and the Stateflow chart keep their own
% numbers (target 120, encoder degrees); only the plant converts.
% ASSUMPTION: the same scale on 24-26 Nov, when the arm data of the fit
% below were taken. 1 = the twin until 30 Nov (arm angle = encoder angle).
R.armAngleScale            = 0.76;   % 0.76 = 92 / 120.9: real arm angle per firmware (encoder) degree. ESTIMATE from the team video of 30 Nov 2026 (upper arm ~92 deg, range 75-110 -> 0.62-0.91) and the robot log of 1 Dec 2026 (encoder at 120.9 deg at the top of the mano). Was 1 (implicit) until 30 Nov.
% The arm as two parts (a pendulum): the UPPER ARM (shoulder to elbow, with
% the D27 and D26 servos on it) and the FOREARM + WRIST SERVO (D8) + HAND.
% LENGTHS: from the team's photos (27 Nov 2026, final, approximate): top of
% the shoulder cover -> elbow ball ~33 cm, forearm tube ~19-20 cm, hand ~10 cm
% (the same numbers simscape/sm_params.m used; it now reads them from here).
% CHANGED 1 Dec 2026: the shoulder axle sits 13.4 cm below the top of the
% sleeve, not 5 cm. FITTED (rough) to the team video of 30 Nov 2026
% (Video_20261130_151010_675.mp4): with the axle 5 cm down no shoulder
% angle, elbow bend or bending plane puts the hand at the visor with the
% forearm about vertical, as filmed; 13.4 cm puts the fingertips at the
% helmet centre's height with the upper arm forward at ~93 deg. Team photo 5
% of 28 Nov agrees roughly (helmet centre ~14 cm above the sleeve tips, so the
% elbow must sit 12-15 cm below the sleeve top). The 33 cm sleeve top -> elbow
% stays the photo value. NOT measured: the team should measure where the
% motor's hub is inside the sleeve. Only the arm's INERTIA changes with it:
% the gravity torque depends on g and phi alone (upperMass below follows).
R.upperLength_m            = 0.196;  % 0.196 m shoulder axle -> elbow axle = 33 cm (photo) - 13.4 cm (FITTED to the team video of 30 Nov 2026, see above; ESTIMATE). Was 0.28 (33 - 5 cm ASSUMPTION) until 30 Nov; old ESTIMATE 0.18.
R.upperCom_m               = 0.098;  % 0.098 m: centre of mass half way down the upper arm (0.196 / 2). ESTIMATE. Was 0.14 (= 0.28 / 2) until 30 Nov; old ESTIMATE 0.09.
R.foreCom_m                = 0.1577; % 0.158 m elbow -> centre of mass of tube (20 cm, photo) + hand (10 cm, photo), with the ESTIMATE split hand 5/13 of the forearm mass (sm_params). Old ESTIMATE 0.08.
R.foreLength_m             = 0.3068; % 0.307 m: the uniform rod with the same inertia as that tube + hand (only for the forearm's own inertia). Old ESTIMATE 0.16.
% MASSES AND FRICTION: FITTED from the real manos of 24-26 Nov 2026
% (with armAngleScale above since 1 Dec 2026: every torque and friction
% below is at the gearbox OUTPUT, where T100 is; g is the arm's gravity
% torque seen there with the arm REALLY horizontal, i.e. at a firmware angle
% of 90 / armAngleScale = 118 deg; the masses follow with the scale)
% (sim/fit_arm.m; results/fit_summary.csv, fit_arm.png, fit_arm_runs.csv).
% The data can only fix torques RELATIVE to the motor's 100 % stall torque
% T100 (1.849 N*m at the shoulder = datasheet motor at 12 V x 18.93 x 0.97^2;
% T100 itself is NOT fitted: battery voltage and gearbox efficiency cannot
% be told apart from the arm's weight with these data). So the fit gives
% three percentages, and the N*m / kg below follow from them:
%   g = gravity torque of the arm held horizontal, elbow straight
%   f = break-away friction,  c = sliding friction   (all % of T100)
% Data: the 23 "primary" manos (elbow straight in the rise: runs 1,2,3,5-8,
% 43-54,62,64-66 of data/past_tests/mano_runs_24_26nov.csv; 18 normal, 5
% stalled at the 35 % cap) + the direct serial trace of 25 Nov 14:25
% (holds 49.6 deg at 9 %, falls at 4 %, stops at 24.5 deg with -2 %, moves
% at -6 %, stands at 0 deg with -4 %). Every primary run is explained when
% each run may have its own battery factor within 1 +- 0.04 (primary runs
% 45 and 48: same start, same target, opposite outcome; they need factors
% <= 0.98 and >= 1.005 with the fit of 1 Dec (<= 0.965 and >= 0.990 on 28
% Nov), fit_arm_runs.csv). The feasible set on the grid is
% small: with armAngleScale 0.76 (fit of 1 Dec 2026) ONE grid point, g 26 %,
% f 12 %, c 9 % (grid steps 1 %, 2 %, 1/4 of f), at phi = 0.234 and the
% datasheet T100. (28 Nov, with the arm angle = the encoder angle: g 22-25 %,
% f 12-14 %, c 10.5-12 %, best 22 / 12 / 12.)
% CROSS-CHECK WITH THE 3D-PRINT PARTS (sim/fit_cad_crosscheck.m,
% results/fit_cad_crosscheck.csv): IF the printed parts drawn on the arm
% (incl. the p10 hand - the team said the hands' STLs come later, so it is
% not known this hand was on the arm on 24-26 Nov) and 3 servos of 40-60 g
% (D8, D27 models unknown) were all on the arm, they give a mass x CoM of
% 0.061 kg*m (walls only, no shoulder sleeve), about 0.16 typical, up to
% 0.33 solid (with the 0.196 m upper arm of 1 Dec 2026) = 0.95-5.0 times the
% 0.0645 kg*m below (28 Nov, scale 1 and 0.28 m: 0.082 / 0.20 / 0.39 = 1.7-9.5
% times 0.042-0.047). The extra reduction that armAngleScale stands for
% already explains part of that gap (the same gravity torque at the shaft
% means 1/0.76 more kg*m at the arm). For the rest the data cannot tell: a
% motor of another strength than the datasheet T100 (effective T100 about
% 1.76-9.3 N*m against the datasheet's 1.85: slightly weaker at the low end,
% stronger above), a lighter arm on 24-26 Nov, or weight carried by something else. The RATIOS g, f, c are
% the robust result; the kg and N*m below depend on T100 and are NOT
% measured masses. (Left as fitted on purpose.)
FIT_G_PCT = 26;     % g: fitted (past tests 24-26 Nov, primary runs + direct trace; armAngleScale 0.76, 1 Dec 2026), range [26, 26] % of T100 (the only feasible grid point). Was 22, range [22, 25] (28 Nov, scale 1).
FIT_F_PCT = 12;      % f: fitted (same), range [12, 12] % of T100. Was 12, range [12, 14] (28 Nov).
FIT_C_PCT = 9;       % c: fitted (same), range [9, 9] % of T100. Was 12, range [10.5, 12] (28 Nov).
FIT_PHI   = 0.234;   % forearm+hand share of g. ESTIMATE (old 0.22/0.13 kg placeholders with the photo lengths). NOT identifiable: g, f, c are fitted AT this phi (it sets the inertia). Fit of 1 Dec 2026 (armAngleScale 0.76): 23/23 primary + 21/28 secondary here; phi 0.05 / 0.10 / 0.15 / 0.30 give 23 + 25 / 23 + 22 / 23 + 21 / 23 + 20, phi 0.40 gives 22 + 20 (fit_arm stage 3, F.secondaryPhi in results/fit_arm_result.mat). The primary runs choose (ties to 0.234); the secondary runs are the independent check and do not. 0.05 would mean ~20 g for forearm + D8 servo + hand. Phi above 0.446 is not physical with the 0.196 m upper arm (upper-arm mass < 0). (28 Nov: 23 + 20 here, 0.05-0.30 gave 21 + 21.)
T100_12V  = P.gear.stageEfficiency^2 * R.ratio * (P.motor.stallTorque_Nm / P.motor.stallCurrent_A) * 12.0 / ...
            (P.motor.ratedVoltage_V / P.motor.stallCurrent_A + P.driver.pathR_ohm + P.driver.wireR_ohm);   % 1.849 N*m: the fit's reference (12 V, as in the fit)
Mt = FIT_G_PCT / 100 * T100_12V / (9.80665 * R.armAngleScale);    % the arm's mass x centre-of-mass distance (straight), kg*m (g = 9.80665, as P.gravity_mps2 below): the shaft feels it x armAngleScale. (0.0415 kg*m until 30 Nov, scale 1.)
R.foreMass_kg              = FIT_PHI * Mt / R.foreCom_m;          % 0.0957 kg forearm + D8 wrist servo + hand (g 26 %, armAngleScale 0.76; 0.0616 kg on 28 Nov). fitted: past tests 24-26 Nov (g) + phi ESTIMATE. T100-DEPENDENT (the printed parts say heavier: fit_cad_crosscheck.csv). Old ESTIMATE 0.13 kg.
R.upperMass_kg             = ((1 - FIT_PHI) * Mt - R.foreMass_kg * R.upperLength_m) / R.upperCom_m;   % 0.313 kg upper arm incl. the D26 servo (g 26 %, armAngleScale 0.76, upper arm 0.196 m; 0.1039 kg on 28 Nov with g 22 %, scale 1 and 0.28 m). fitted: past tests 24-26 Nov (g) + phi ESTIMATE + the lengths above. T100-DEPENDENT (see above). Old ESTIMATE 0.22 kg.
R.coulomb_Nm               = FIT_C_PCT / 100 * T100_12V;          % 0.166 N*m sliding friction at the shoulder, gearbox output side (c 9 %; 0.222 on 28 Nov). fitted: past tests 24-26 Nov, primary runs + direct trace. Old ESTIMATE 0.03.
R.stiction_Nm              = FIT_F_PCT / 100 * T100_12V;          % 0.222 N*m break-away friction (>= coulomb) (f 12 %, as on 28 Nov). fitted: same. Old ESTIMATE 0.05.
R.viscous_Nms              = 0.01;   % 0.01 N*m per rad/s, output side. ESTIMATE (not identifiable from the 1 s log steps or the 4 Hz direct traces).
R.hardStop_deg             = [-Inf, Inf];   % no mechanical end stop modelled. ESTIMATE - to be fitted from robot data (where the arm hits the body/head).
% The elbow (servo D26) bends the forearm. CHANGED 30 Nov 2026 from the team's
% phone video of a real mano (Video_20261130_151010_675.mp4, kept in
% data/video/; numbers in results/video_mano_2026-11-30.csv). At the top of
% the mano (held 3.3-11.3 s in the video) the upper arm reaches forward, the
% elbow is bent the HUMAN way (flexion) so the forearm stands about vertical
% and POINTS UP, its top leans toward her face, and the curled fingers rest on
% the visor at brow height with the palm toward her. So the mano's servo move
% 40 -> 120 bends the forearm FORWARD/UP (+ side), not back.
% Before 30 Nov the twin had bendSign -1 and plane 0, read from firmware
% comments: 2282fbf3 line 1420 (= dc737298 line 1332) "Lower angles bend it
% to the front", and 2282fbf3 lines 1987-1989 (= dc737298 1899-1900) "the
% bending forearm hit the body at ~25 deg of shoulder". That gave a forearm
% hanging DOWN from a raised elbow, which the team said "is not mano". The
% comments and the video disagree, and why is not known (the old D26 broke on
% 24 Nov, so a new servo or a moved horn could explain it; the firmware on
% the robot on 30 Nov is NOT known). The video is the only direct look at
% the pose, so the twin follows it.
% BEND SIZE (1 Dec 2026): D26 is now modelled as a standard 180-deg hobby
% servo (the servo section below), so 40 -> 120 bends the elbow 80.0 deg,
% inside the video's 75-105 deg (rough). With the REV 270-deg model (30 Nov)
% it was 111.4 deg, outside that range.
% STILL ESTIMATE: the straight pulse; which servo D26 is now; and the real
% shoulder angle at the top. The video's upper arm is ~92 deg (75-110) while
% the robot's encoder says 120.9 (log of 1 Dec 2026): the plant links the two
% with R.armAngleScale (above), so the firmware's own mano (target 120) puts
% the hand at the visor. (On 1 Dec, 09:30-10:50, a first try instead lowered
% the mano target to 92 in a "30-Nov video" setting; the log showed the
% encoder does reach 120.9, so that setting was removed the same day.)
R.elbowStraight_us         = 956;    % 956 us = write(40) = the rest pose = forearm in line with the upper arm. ESTIMATE - to be fitted from robot data (open question 20 of the spec). The video's last frames (23-24 s) show the elbow nearly straight as the arm comes back to rest, which agrees roughly.
R.elbowBendSign            = +1;     % +1: a bigger servo angle bends the forearm toward + (forward/up, toward her face when the arm is raised). SOURCE: team video 30 Nov 2026 (Video_20261130_151010_675.mp4): at the top of the mano the forearm points UP from the forward upper arm (direction: high confidence; size not measured, see above). Was -1 (firmware comments, see above).
R.elbowPlane_deg           = -20;    % -20 deg: the elbow's bending plane is turned 20 deg about the upper arm's long axis, so the bent forearm leans toward her midline (with bendSign +1, minus = inward; it is added to the D27 joint in the 3D models). SOURCE: team video 30 Nov 2026 (Video_20261130_151010_675.mp4): the forearm's top leans ~20 deg (13-29) toward her face centre, which brings the hand in front of the visor's right half; rough (the camera's angle to her, 40-65 deg, is uncertain). Was 0 (ESTIMATE). The physics only see cos(plane) = 0.94.
P.right = R;

%% CLIMB (climbMotor): HD Hex + the gearbox the FIRMWARE says (single source)
% The team changed the climb's gearbox on 26-27 Nov (5:1+5:1 = 27.36:1, then
% 3:1+4:1+5:1 = 54.83:1). The firmware turns encoder counts into degrees with
% its C_GEAR_RATIO (line 440), so that number must be the real gearbox; the
% plant takes the SAME number, read from the .ino by fw_params, never a copy
% typed here. (A plant with another gearbox on purpose: change C.ratio /
% C.stages in a copy of P; run_twin then warns run_twin:climbGear.)
if nargin < 1, fw = ""; end
G = climbGear(fw);
C.ratio                    = G.ratio;   % 54.83 for 2282fbf3 (3:1+4:1+5:1 = 84/29 x 76/21 x 68/13); 27.36 for fab7a083 / dc737298 (5:1+5:1). SOURCE: firmware line 440 (C_GEAR_RATIO, a 32-bit float), read by fw_params.
C.stages                   = G.stages;  % 3 (or 2) cartridges, each with stageEfficiency. SOURCE: firmware line 440 (fw_params C_GEAR_STAGES = the number of "(a/b)" factors).
C.gearFrom                 = G.fwId;    % the firmware version the gearbox was read from (run_twin compares it with the run's firmware).
C.motorWiring              = +1;     % +1: + duty drives the climb + (DOWN). SOURCE: shared interface + firmware line 406 (C_MOTOR_INVERT false).
C.encoderWiring            = +1;     % +1: + angle gives + counts. SOURCE: shared interface + firmware line 406 (C_ENCODER_INVERT false).
C.loadInertia_kgm2         = 0.010;  % 0.010 kg*m^2, the climb mechanism + load seen at the gearbox output. ESTIMATE (not identifiable from the 50 ms telemetry).
% CLIMB CONNECTED OR NOT (NEW 1 Dec 2026). The team says the climb (the head
% bow) was NOT CONNECTED, on purpose, for the mano video of 30 Nov 2026 and
% the manos of 1 Dec 2026 ("the climb is ok now, it's not put purposely");
% they plugged it in only briefly around 10:50-10:52 on 1 Dec (the three
% bows whose climb counted -223, -286 and -351 deg in arduino.log). The
% firmware still runs its climb logic, so the log prints "! Climb angle
% move stopped: no encoder count at all" 2 s after each mano starts and
% "! BOTTOM limit switch (D14) is pressed" when the mano sends it down.
% That is NOT a robot fault. connected = false models it: the climb motor
% gets no current (no torque; it coasts, its gearbox friction stays, so
% gravity keeps it resting on the bottom stop) and its encoder sends no
% counts (the plant reports 0). run_twin / sim_alzona_twin option
% climbConnected = false (scenario "climbUnplugged"; compare_alzona_twin
% run "manoClimbUnplugged"). The joined Simscape model gets the motor part
% through sm_params (smx.climb.enabled = 0) and the encoder part at the
% Arduino's pins (sim_alzona_twin holds the count at 0).
C.connected                = true;   % true = the climb motor and its encoder are plugged in (the robot as designed; the default). false = not connected (30 Nov video, 1 Dec manos). SOURCE: the team, 1 Dec 2026.
% THE BOW: FITTED from the 14 real bows of 27 Nov 2026 (sim/fit_climb.m;
% results/fit_summary.csv, fit_climb.png, fit_climb_runs.csv). Data:
% telemetry data/telemetry_2026-11-27_snapshot.csv (runs 1-13) and
% tests/data/telemetry_2282fbf3_2026-11-27_142721.csv (run 14): the real
% climbOut every 50 ms and the limit switches (the climb ENCODER WAS DEAD,
% so the plant is driven by the real duty, no feedback); the video track
% results/video_climb_track.csv (runs 12 = "A", 13 = "B": head turn).
% Runs 8-13 opened BOTTOM; 9-13 are the fit (run 8's return is not
% reproduced); runs 1-7 and 14 never did.
% Grid set membership: one (G, Tc, end) for all runs, each run's sliding
% friction within +-0.20 N*m of the common Tc (the returns took 0.55-1.0 s
% with the same +5 % push). 5 of the 6 runs that moved are explained
% together (run 8 is not: see results/fit_summary.csv); 54 grid points fit.
% All for the 54.83:1 gearbox of 27 Nov (70f999cd, 0079d570, 2282fbf3);
% with the older 27.36:1 gearbox the same N*m are only an ESTIMATE.
C.gravityTorque_Nm         = 0.35;   % 0.35 N*m gravity on the bow at the output shaft; + pulls DOWN (back to BOTTOM). fitted: 27 Nov bows runs 9-13 + video runs 12, 13 (fit_climb), range [0.25, 0.50]; = 6.7 % of the datasheet T100c (T100c-DEPENDENT). Old ESTIMATE 0.80.
C.gravityTorqueFcn         = [];     % optional @(angle_deg) -> N*m that replaces the constant above when the load changes along the travel. Empty = constant.
C.coulomb_Nm               = 0.45;   % 0.45 N*m sliding friction, output side. fitted: same runs, range [0.20, 0.70]; each run's own value within +-0.20 (fit_climb_runs.csv twin_Tc_Nm); = 8.7 % of the datasheet T100c (T100c-DEPENDENT). Old ESTIMATE 0.15.
C.stiction_Nm              = 0.45;   % 0.45 N*m break-away friction (>= coulomb). fitted: force balance of the video (holds at 0 % -> Ts >= G; +5 % brings it back -> Ts <= G + 0.26), force-balance band [0.45, 0.61] at G = 0.35 (0.45 = model rule Ts >= Tc; data alone: Ts >= G); the opening times accept none of it (runs 9, 11, 12 open 13-36 ms late even at 0.45), so fit_climb's own range is 0.45-0.45 and the low end is taken; = 8.7 % of the datasheet T100c (T100c-DEPENDENT). Old ESTIMATE 0.25.
C.bottomStick_Nm           = 0;      % 0 N*m extra break-away while resting on the bottom stop. Default 0. Per run (fit_climb_runs.csv stick_Nm): only runs 8 (1.63-1.85) and 13 (0.70-0.96) open BOTTOM inside their telemetry window; runs 9, 11, 12 open 13-36 ms late even at 0; run 10 needs ~1.01 (its 35 % plateau); runs 1-7, 14 never left BOTTOM: at least 1.02-2.32 N*m. Not one value: ESTIMATE.
C.bowLinkRatio             = 0.0486; % 0.0486 deg of head turn per deg of climb shaft. fitted: video runs 12, 13 (final head turn 4.85 / 4.66 deg) / shaft travel (fit_climb), range [0.0407, 0.0594]. ASSUMPTION: the head moves rigidly with the shaft.
C.bowEnd_deg               = -95;    % -95 deg: the shaft angle (plant frame) where the head stopped on 27 Nov (the TOP switch never closed). fitted: same, range [-110, -80]. INFORMATION only: the plant's end stop stays topStop_deg below (the mechanism's real top is not known).
C.viscous_Nms              = 0.02;   % 0.02 N*m per rad/s, output side. ESTIMATE (not identifiable from the 50 ms telemetry).
% Limit switches (normally open to GND, firmware lines 41-42 and 410-411).
% They are modelled as angle thresholds with a small hysteresis.
C.bottomSwitch_deg         = 0.0;    % 0 deg: the BOTTOM switch (D14) closes here going down. SOURCE: shared interface (the firmware zeroes the angle there, lines 633-645).
C.topSwitch_deg            = -350;   % -350 deg: the TOP switch (D15) closes here going up. ESTIMATE - to be fitted from robot data (changed with the new climb motor).
% FITTING topSwitch_deg: this is the PLANT's angle, and the plant's 0 is where
% BOTTOM closes, while the firmware's 0 is where the climb RESTS at power-on
% (on the bottom stop, bottomStop_deg = +2 deg below the switch; the firmware
% zeroes it there on its 3rd 10 ms sample). The firmware also prints the TOP
% angle 3 samples (20-30 ms) AFTER the switch closed. So:
%   topSwitch_deg = (angle the firmware prints at the TOP event)
%                 + (bottomStop_deg - bottomSwitch_deg)
%                 + (climb speed, deg/s) * (0.02 to 0.03 s)
% e.g. a printed "CLIMB DONE - at the TOP switch (D15) at -430.0 deg" at
% 150 deg/s gives about -430 + 2 + 4 = -424 deg (not -430). Better still:
% change it until the twin PRINTS the same "CLIMB DONE ... at X deg" value.
C.switchHysteresis_deg     = 0.5;    % 0.5 deg: a pressed switch opens again only this far back. ESTIMATE - to be fitted from robot data.
C.bottomStop_deg           = 2.44;   % +2.44 deg: the mechanism rests on its bottom end stop here, past the switch; it must turn x_sw = 2.94 deg to open BOTTOM (switchHysteresis 0.5 deg). ESTIMATE bounded by video runs 12, 13: the head had turned only ~0.003-0.27 deg when BOTTOM opened, so x_sw lies in [0.05, 6.74] deg; 2.94 = the middle of that bound at S_end 95 deg (fit_climb). Old ESTIMATE 2.0.
C.topStop_deg              = -360;   % -360 deg: the mechanical end stop above the TOP switch. ESTIMATE - to be fitted from robot data (27 Nov: the head stopped at bowEnd_deg, -95 deg, and TOP never closed).
C.initialAngle_deg         = C.bottomStop_deg;   % power-on pose = resting on the bottom stop, BOTTOM switch pressed. SOURCE: firmware line 57 ("THE CLIMB ARM AT ITS START (0 deg)"), on BOTTOM.
% WHICH GEARBOX THE BOW FIT IS VALID FOR: all 14 bows of 27 Nov ran with the
% 54.83:1 gearbox (3 cartridges). There are NO bow data with the older
% 27.36:1 gearbox (2 cartridges: fab7a083, dc737298 and earlier), and the
% output-side friction includes the gearbox's own losses, which change with
% the gearbox. So for those versions the plant keeps the placeholders of
% 27 Nov (ESTIMATE), the numbers their scenarios were built with
% (tests/TwinScenarioTest, firmware dc737298). The bow linkage
% (bowLinkRatio, bowEnd_deg) is geometry and is kept for every gearbox.
if C.stages ~= 3
    C.gravityTorque_Nm     = 0.80;   % 0.80 N*m. ESTIMATE (placeholder of 27 Nov; no bow data with this gearbox).
    C.coulomb_Nm           = 0.15;   % 0.15 N*m. ESTIMATE (same).
    C.stiction_Nm          = 0.25;   % 0.25 N*m. ESTIMATE (same).
    C.bottomStop_deg       = 2.0;    % +2 deg. ESTIMATE (same).
    C.initialAngle_deg     = C.bottomStop_deg;
end
P.climb = C;

%% Servos D26 (right elbow), D8 (right wrist), D27 (below the right shoulder)
% Speed, torque and settling: REV Smart Robot Servo REV-41-1097 numbers for
% all three. SOURCE: https://docs.revrobotics.com/rev-crossover-products/servo/srs (read 27 Nov 2026).
% PULSE -> ANGLE SCALE, one per servo since 1 Dec 2026:
%   D8, D27: the shared scale below, REV SRS in its default 270 deg mode
%            (ESTIMATE: their models are not known, spec open question 21).
%   D26:     its own scale S.scale.d26, a standard 180-deg hobby servo,
%            544-2400 us = 0-180 deg. The PULSE range is the firmware's
%            attach(26, 544, 2400) (2282fbf3 line 2629; RIGHT_SERVO_MIN_US
%            line 1426). The 180-deg SPAN over it is CHOSEN from the team
%            video of 30 Nov 2026 (Video_20261130_151010_675.mp4), which shows
%            an elbow bend of about 75-105 deg (rough): 40 -> 120 is 80.0 deg
%            on this scale and was 111.4 deg on the REV 270-deg scale (30 Nov).
%            The attach call alone does not decide it: D8 is attached with
%            the library's default range too (544-2400 us, rightWristServo.
%            attach(pin), line 2636) and stays on the REV 270-deg scale
%            (its 90 -> 150 turn is 83.4 deg there, 60 deg on a 180-deg
%            scale). Both are ESTIMATES: the old D26 broke on 24 Nov and which
%            servo replaced it is not known; the D8 model is not known either.
%   AlzonaPlant.servoUsToDeg(us, S, name) picks the right scale; every
%   caller that turns a D26 pulse into an angle must pass 'd26'.
% Team video of 30 Nov 2026: no wrist turn is seen during the hold. The twin's
% D8 still turns 90 -> 150 as the firmware writes it (why the real wrist did
% not turn is not known; spec open question 21). S.frozen below can hold a
% servo still for a what-if; no scenario of the twin uses it.
S.minUs                    = 500;    % 500 us = one end of the travel (shared scale: D8, D27). SOURCE: REV SRS page (input pulse min 500 us). ESTIMATE that D8/D27 are SRS.
S.centerUs                 = 1500;   % 1500 us = the middle. SOURCE: REV SRS page (input pulse typ 1500 us).
S.maxUs                    = 2500;   % 2500 us = the other end. SOURCE: REV SRS page (input pulse max 2500 us).
S.range_deg                = 270;    % 270 deg from 500 to 2500 us (0.135 deg per us). SOURCE: REV SRS page ("270 deg maximum").
S.scale.d26                = struct('minUs', 544, 'centerUs', 1472, 'maxUs', 2400, 'range_deg', 180);   % D26 only: 544-2400 us = 180 deg (0.0970 deg per us), centre 1472 us = write(90). SOURCE: the pulse range is firmware 2282fbf3 line 2629 (attach(26, 544, 2400); RIGHT_SERVO_MIN_US line 1426), the Arduino Servo library's 0-180 deg convention; the 180-deg span is CHOSEN from the 30 Nov video's 75-105 deg bend, not from the attach call (D8 has the same library range and stays on the REV scale): an ESTIMATE (see above). Was the REV 270-deg scale (500-2500 us) until 30 Nov.
S.frozen                   = struct('d26', false, 'd8', false, 'd27', false);   % true = that servo ignores its pulses and stays where it is (a what-if, e.g. the D8 that did not turn in the 30 Nov video). All false = the robot as designed; no scenario sets it.
S.ratedVoltage_V           = 6.0;    % 6 V, the voltage the speed and torque are given at. SOURCE: REV SRS page.
S.supply_V                 = 6.0;    % 6 V, the robot's servo supply (firmware line 51: "5-6 V supply"). ESTIMATE - to be fitted from robot data (measure it).
S.speed_s_per60            = 0.13;   % 0.13 s per 60 deg, no load, at 6 V (= 461.5 deg/s). SOURCE: REV SRS page ("No-load speed (at 6V) 0.13 s/60").
S.stallTorque_Nm           = 13.5 * 9.80665 / 100;   % 1.324 N*m = 13.5 kg*cm at 6 V. SOURCE: REV SRS page ("13.5 kg-cm / 187.8 oz-in").
S.timeConstant_s           = 0.02;   % 0.02 s, how fast the servo settles in its last few degrees (its own position loop). ESTIMATE - to be fitted from robot data (video).
S.elbowLoad                = true;   % true: the forearm's weight slows the elbow (D26) when it lifts it. false: every servo moves at its no-load speed.
S.initialUs.d26            = 956;    % 956 us = write(40): the elbow's rest. SOURCE: firmware 2282fbf3 lines 1427 (RIGHT_REST_ANGLE 40) and 2629-2630 (attach(26, 544, 2400), write(40)).
S.initialUs.d8             = 1472;   % 1472 us = write(90): the wrist's rest. SOURCE: firmware 2282fbf3 lines 1684 (manoServos: wrist rest 90), 2636-2637 (attach, manoServosToRest).
S.initialUs.d27            = 1472;   % 1472 us = write(90): rest of the servo below the shoulder. SOURCE: firmware 2282fbf3 lines 1683 (manoServos: rest 90), 2635-2637 (attach, manoServosToRest).
P.servo = S;

%% Physics constants and the integrator
P.gravity_mps2             = 9.80665;   % 9.80665 m/s^2, standard gravity. SOURCE: SI definition.
P.sim.maxSubstep_s         = 1e-4;      % 0.1 ms: each 1 ms step is cut into 10 small steps (fixed step, so every run is identical).

% WHAT THE TEAM MUST MEASURE (all the ESTIMATE lines above), most important first:
%   1. the climb's gravity torque (hold duty at the top) and the TOP switch angle;
%   2. the arm's masses and centre-of-mass distances (weigh + balance point);
%   3. friction: the smallest duty that starts each joint, both directions;
%   4. the elbow: which pulse is "straight", how far 120 bends (the WAY it
%      bends, forward/up, came from the team video of 30 Nov 2026), which
%      servo model D26 and D8 are now, and where the shoulder axle sits
%      inside the sleeve (13.4 cm below its top is fitted to that video, not
%      measured);
%   4b. the arm's REAL angle at the top of a mano (protractor or a side
%      photo) while the serial monitor prints "> Right -> 120.9 deg", and the
%      shoulder's real gearbox: armAngleScale (0.76 is an ESTIMATE);
%   5. the battery voltage under load; the servo supply voltage;
%   6. motor inductance and rotor inertia (least important at a 1 ms step).
end


function G = climbGear(fw)
%CLIMBGEAR  The climb's gear ratio and number of cartridges, from the firmware text.
%   fw = a fw_params struct, a version id ("dc737298"), or "" (the default).
%   fw_params lives in ../fw; it is put on the path only for this call.
%   A version's numbers are read once and kept (the pinned copies never change).
persistent cache
if isempty(cache), cache = struct(); end
if isstruct(fw)
    Pfw = fw;
else
    fwDir = fullfile(fileparts(fileparts(mfilename('fullpath'))), 'fw');
    if isempty(which('fw_params'))
        addpath(fwDir);
        undo = onCleanup(@() rmpath(fwDir));   % leave the path as it was (runs when undo is cleared)
    end
    id = string(fw);
    if strlength(id) == 0, id = fw_versions('default'); end
    key = "v" + id;
    if ~isvarname(key) || ~isfield(cache, key)
        Pfw = fw_params(id);
        if isvarname(key), cache.(key) = Pfw; end
    else
        Pfw = cache.(key);
    end
end
G.ratio  = double(Pfw.C_GEAR_RATIO);
G.stages = double(Pfw.C_GEAR_STAGES);
G.fwId   = string(Pfw.fwId);
end
