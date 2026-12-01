function P = fit_plant_from_par(P, g_pct, f_pct, c_pct, s, phi)
%FIT_PLANT_FROM_PAR  A plant_params struct for one candidate arm of the fit (same units as fit_mano_reduced).
%   P = fit_plant_from_par(P, g_pct, f_pct, c_pct, s, phi)
%     P      a plant_params() struct (its lengths, motor and gearbox are kept)
%     g_pct  gravity torque of the arm held horizontal, elbow straight, in %
%            of the 100 % stall torque at 12 V (T100, see fit_mano_reduced)
%     f_pct  break-away friction, %;  c_pct  sliding friction, %
%     s      battery factor (voltage = s * 12 V)
%     phi    share of the forearm+hand in that gravity torque (0..1)
%   The masses follow from g_pct and phi with the plant's lengths:
%     g*ks*(m1*c1 + m2*(L1 + c2)) = G0,   g*ks*m2*c2 = phi*G0,
%   ks = P.right.armAngleScale (real arm deg per firmware deg, 1 Dec 2026;
%   G0 is felt at the gearbox output, the arm's weight reaches it x ks).
%   Used to run the FULL twin (run_twin) with a candidate of the fit.
%
%   See also fit_mano_reduced, fit_validate_reduced.

K = AlzonaPlant.motorConstants(P);
R = P.right;
eta = P.gear.stageEfficiency ^ R.stages;
Rtot = K.R_ohm + P.driver.pathR_ohm + P.driver.wireR_ohm;
T100 = eta * R.ratio * K.Kt_Nm_A * P.battery.voltage_V / Rtot;   % at the struct's own voltage (12 V)
G0 = g_pct / 100 * T100;
ks = 1;
if isfield(R, 'armAngleScale'), ks = R.armAngleScale; end
M = G0 / (P.gravity_mps2 * ks);
m2 = phi * M / R.foreCom_m;
m1 = max(0, ((1 - phi) * M - m2 * R.upperLength_m) / R.upperCom_m);
R.upperMass_kg = m1;
R.foreMass_kg = m2;
R.coulomb_Nm = c_pct / 100 * T100;
R.stiction_Nm = max(f_pct, c_pct) / 100 * T100;
P.right = R;
P.battery.voltage_V = s * P.battery.voltage_V;
end
