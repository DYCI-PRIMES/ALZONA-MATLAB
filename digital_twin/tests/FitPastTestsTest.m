classdef FitPastTestsTest < matlab.unittest.TestCase
    %FITPASTTESTSTEST  The FITTED twin (plant_params) against the real tests of 24-27 Nov 2026.
    %   The arm numbers of plant_params come from sim/fit_arm.m (the manos of
    %   24-26 Nov in data/past_tests), the bow numbers from sim/fit_climb.m
    %   (the 14 bows of 27 Nov: telemetry + video). results/fit_summary.csv
    %   lists every value with its range and source. These tests check that
    %   the twin, with exactly the numbers in plant_params, does what the
    %   robot did:
    %     - every usable mano gets its outcome (normal / stall) and timing
    %       (whole-second log stamps: +-1 s, +0.1 s for the reduced model),
    %       with each run's battery factor inside the fitted band; the
    %       secondary runs (elbow moving in the rise, elbow geometry an
    %       ESTIMATE) up to the misses listed below;
    %     - the static holds of the direct serial trace of 25 Nov 14:25;
    %     - the full twin (AlzonaFirmware 1:1 + AlzonaPlant) on run 102 of
    %       26 Nov (a028a41b, a supported version);
    %     - the bow: BOTTOM opens / closes inside the telemetry windows of
    %       runs 8-13 (+-0.05 s), self-locks at 0 %, and stays on BOTTOM in
    %       runs 1-7 and 14.
    %   Run:  results = runtests('FitPastTestsTest')      (about 5 minutes)

    properties (Constant)
        BAND = 0.04                  % +- battery factor band of the arm fit (fit_summary.csv)
        % secondary runs the fitted twin does not explain (fit_arm_runs.csv,
        % explained_in_band = 0): all 7 have the elbow moving in the rise; 6
        % are real stalls (group C) the twin finishes, 92 is a normal run it
        % times wrong. The elbow's size and the arm-angle scale are
        % ESTIMATES. (Fit of 1 Dec 2026 with armAngleScale 0.76: 21 of 28;
        % on 28 Nov, scale 1 and the elbow bent back, run 60 was missed too.)
        SECONDARY_MISSES = [70 71 92 95 96 97 98]
        CLIMB_TOL_S = 0.05           % s, on top of the 50 ms telemetry window
        % bows whose RETURN (BOTTOM closes after the +5 % push) the fit does
        % not explain: run 8 came back in 0.55-0.60 s, the fastest of 8-11
        % (fit_climb.m: jointMissed; fit_climb_runs.csv twin_ok = 0)
        CLIMB_RETURN_MISSES = 8
    end

    properties
        root
        P            % plant_params() (the fitted plant)
        Fw           % fw_params("a028a41b"): the arm constants (same in all 22 versions)
        S            % fit_mano_specs()
        arm          % g_pct, f_pct, c_pct, phi computed back from plant_params
        climbFit     % results/fit_climb_runs.csv
        bows         % read_telemetry of the 14 bows
    end

    methods (TestClassSetup)
        function setupOnce(tc)
            tc.root = fileparts(fileparts(mfilename('fullpath')));
            for d = ["fw", "plant", "sim"]
                tc.applyFixture(matlab.unittest.fixtures.PathFixture(fullfile(tc.root, d)));
            end
            tc.applyFixture(matlab.unittest.fixtures.SuppressedWarningsFixture( ...
                {'run_twin:liveIno', 'run_twin:climbGear'}));
            tc.P = plant_params();
            tc.Fw = fw_params("a028a41b");
            tc.S = fit_mano_specs();
            tc.arm = armPercent(tc.P);
            tc.climbFit = readtable(fullfile(tc.root, 'results', 'fit_climb_runs.csv'), 'TextType', 'string');
            tc.bows = read_telemetry({fullfile(tc.root, 'data', 'telemetry_2026-11-27_snapshot.csv'), ...
                fullfile(tc.root, 'tests', 'data', 'telemetry_2282fbf3_2026-11-27_142721.csv')});
        end
    end

    methods (Test)
        function plantParamsCarryTheFittedValues(tc)
            % Single source: every row of fit_summary.csv that names a
            % plant_params field has the same value there (3 digits).
            T = readtable(fullfile(tc.root, 'results', 'fit_summary.csv'), 'TextType', 'string');
            P = tc.P;
            pairs = {"right.stiction_Nm", P.right.stiction_Nm; "right.coulomb_Nm", P.right.coulomb_Nm; ...
                "right.upperMass_kg", P.right.upperMass_kg; "right.foreMass_kg", P.right.foreMass_kg; ...
                "climb.gravityTorque_Nm", P.climb.gravityTorque_Nm; "climb.stiction_Nm", P.climb.stiction_Nm; ...
                "climb.coulomb_Nm", P.climb.coulomb_Nm; "climb.bowLinkRatio", P.climb.bowLinkRatio};
            for k = 1:size(pairs, 1)
                row = T(T.plant_params == pairs{k, 1}, :);
                tc.assertNumElements(row.value, 1, pairs{k, 1});
                tc.verifyEqual(pairs{k, 2}, row.value, 'RelTol', 2e-3, pairs{k, 1});
            end
            % the arm's gravity torque at horizontal, in % of T100
            g = T.value(startsWith(T.parameter, "arm gravity torque, horizontal, elbow straight (g)"));
            tc.verifyEqual(tc.arm.g_pct, g, 'AbsTol', 0.05);
            tc.verifyEqual(P.climb.bowEnd_deg, -T.value(T.plant_params == "climb.bowEnd_deg (info)"), 'AbsTol', 1e-9);
            tc.verifyEqual(P.climb.bottomStop_deg, ...
                T.value(T.plant_params == "climb.bottomStop_deg = x_sw - 0.5") - P.climb.switchHysteresis_deg, 'AbsTol', 1e-3);
        end

        function fitResultFilesHoldTheReportedCounts(tc)
            % The numbers the report quotes, read back from the result files:
            % arm 23/23 primary + 21/28 secondary runs (20/28 until the refit
            % of 1 Dec 2026); bow 13/14 runs.
            A = readtable(fullfile(tc.root, 'results', 'fit_arm_runs.csv'), 'TextType', 'string');
            prim = A.use == "primary";  sec = A.use == "secondary";
            tc.verifyEqual([nnz(prim), nnz(A.explained_in_band(prim) == 1)], [23 23], 'primary runs');
            tc.verifyEqual([nnz(sec), nnz(A.explained_in_band(sec) == 1)], [28 21], 'secondary runs');
            tc.verifyEqual(sort(A.run(sec & A.explained_in_band ~= 1)).', tc.SECONDARY_MISSES);
            F = tc.climbFit;
            tc.verifyEqual(height(F), 14);
            tc.verifyEqual(nnz(F.twin_ok), 13, 'bows explained');
            tc.verifyEqual(F.run(~F.twin_ok).', tc.CLIMB_RETURN_MISSES);
            tc.verifyEqual(F.run(isnan(F.real_open_hi_s)).', [1:7, 14], 'bows that never left BOTTOM');
        end

        function everyUsableManoGetsItsOutcome(tc)
            % The reduced mano model (validated against the full twin, see
            % results/fit_reduced_validation.csv) with the arm of
            % plant_params, at battery factors 1 +- BAND (steps of 0.005).
            used = tc.S(tc.S.use ~= "excluded", :);
            sv = 1 - tc.BAND:0.005:1 + tc.BAND;
            one = ones(numel(sv), 1);                % one candidate per battery factor
            par = struct('g_pct', tc.arm.g_pct * one, 'f_pct', tc.arm.f_pct * one, ...
                'c_pct', tc.arm.c_pct * one, 's', sv(:), 'phi', tc.arm.phi * one);
            ok = false(height(used), 1);
            for r = 1:height(used)
                R = fit_mano_reduced(table2struct(used(r, :)), par, tc.P, ...
                    struct('tEnd_s', 40, 'fw', tc.Fw, 'descent', true));
                ok(r) = any(fit_mano_explains(R, used(r, :)));
            end
            prim = used.use == "primary";
            tc.verifyTrue(all(ok(prim)), "primary runs not explained: " + strjoin(string(used.run(prim & ~ok)), ', '));
            tc.verifyEqual(sort(used.run(~prim & ~ok)).', sort(tc.SECONDARY_MISSES), ...
                'The secondary runs the twin misses changed.');
        end

        function directTraceHoldsAt25Nov1425(tc)
            % shoulder_only trace (1143d126, elbow at rest = straight): the
            % plant, held still at the measured angle (+- one encoder count,
            % 0.68 deg) with the measured duty, must do what the arm did.
            %   H1 49.6 deg,  9 %: stays 4.3 s      H5 49.6 deg, 4 %: falls
            %   H3a 24.5 deg, -2 %: stays 0.3 s     H3b 24.5 deg, -6 %: moves
            %   H2  0.0 deg, -4 %: stays 1.1 s
            cases = {49.6, 9, 4.3, "stays"; 49.6, 4, 0.5, "moves"; 24.5, -2, 0.3, "stays"; ...
                24.5, -6, 0.3, "moves"; 0.0, -4, 1.1, "stays"};
            okS = false(3, 1);  sList = [1 - tc.BAND, 1, 1 + tc.BAND];
            detail = strings(3, 1);
            for q = 1:3
                okAll = true;
                for k = 1:size(cases, 1)
                    good = false;
                    for da = [-0.68 0 0.68]
                        mv = armMove(tc.P, cases{k, 1} + da, cases{k, 2}, cases{k, 3}, sList(q));
                        good = good || (cases{k, 4} == "stays" && mv < 0.68) || (cases{k, 4} == "moves" && mv > 1.0);
                    end
                    if ~good, detail(q) = detail(q) + sprintf(' case %d', k); end
                    okAll = okAll && good;
                end
                okS(q) = okAll;
            end
            tc.verifyTrue(any(okS), "no battery factor in the band explains all five holds:" + strjoin(detail, ' |'));
        end

        function fullTwinReproducesRun102(tc)
            % Run 102 (26 Nov 15:40:57, a028a41b): normal; "wrist back" 9 s
            % after the start, the descent 21 s (log seconds, +-1 s), from
            % 120.9 deg. The full replica + the fitted plant.
            pp = plant_params(tc.Fw);
            out = run_twin(struct('duration_s', 40, 'fwParams', tc.Fw, 'plantParams', pp, ...
                'commands', {{1.0, "mano"}}));
            L = out.log;  rel = L.t_s - 1;
            tc.verifyFalse(any(contains(L.text, "angle move stopped")), 'A guard fired.');
            kw = find(startsWith(L.text, "MANO: wrist back"), 1);
            tc.assertNotEmpty(kw);
            tc.verifyLessThan(abs(rel(kw) - 9), 1.1);
            kd = find(startsWith(L.text, "> Right -> ") & L.t_s > L.t_s(kw), 1);
            kb = find(L.text == "Right arm back at the start", 1);
            tc.assertNotEmpty(kb, 'The arm did not come back.');
            tc.verifyLessThan(abs(rel(kb) - rel(kd) - 21), 1.1);
            a = str2double(regexp(L.text(kd), '-> (-?[0-9.]+)', 'tokens', 'once'));
            tc.verifyLessThan(abs(a - 120.9), 1.4, 'descent start angle (2 encoder counts)');
        end

        function bowSwitchTimingRuns8to13(tc)
            % The plant's climb driven by the REAL climbOut (no feedback: the
            % encoder was dead), from START at rest on its bottom stop, with
            % the run's own bottom sticking and sliding friction
            % (fit_climb_runs.csv) and the end where the head stopped:
            % BOTTOM opens in the telemetry window (+-0.05 s), stays open
            % during the 3 s at 0 % (self-locking), and closes again after
            % the +5 % push in the window (runs 9-11; run 8 is the known
            % miss CLIMB_RETURN_MISSES).
            F = tc.climbFit;
            for r = 8:13
                T = tc.bows(r).T;
                [tOpen, tClose, closedInHold] = bowReplay(tc.P, T, F(F.run == r, :));
                tc.verifyGreaterThan(tOpen, F.real_open_lo_s(F.run == r) - tc.CLIMB_TOL_S, "run " + r);
                tc.verifyLessThanOrEqual(tOpen, F.real_open_hi_s(F.run == r) + tc.CLIMB_TOL_S, "run " + r);
                tc.verifyFalse(closedInHold, "run " + r + ": fell back onto BOTTOM at 0 %");
                if r <= 11 && ismember(r, tc.CLIMB_RETURN_MISSES)
                    % the known miss: the twin does NOT bring it back in the window
                    tc.verifyFalse(tClose > F.real_close_lo_s(F.run == r) - tc.CLIMB_TOL_S && ...
                        tClose <= F.real_close_hi_s(F.run == r) + tc.CLIMB_TOL_S, ...
                        "run " + r + ": its return is now explained - update CLIMB_RETURN_MISSES");
                elseif r <= 11
                    tc.verifyGreaterThan(tClose, F.real_close_lo_s(F.run == r) - tc.CLIMB_TOL_S, "run " + r);
                    tc.verifyLessThanOrEqual(tClose, F.real_close_hi_s(F.run == r) + tc.CLIMB_TOL_S, "run " + r);
                end
            end
        end

        function bowRunsThatNeverLeftBottom(tc)
            % Runs 1-7 (-60 % for ~1 s) and 14 (-35 %): BOTTOM never opened.
            % With their fitted bottom sticking (a lower bound) it stays
            % pressed; with none it would open (so the sticking is needed).
            F = tc.climbFit;
            for r = [1:7, 14]
                T = tc.bows(r).T;
                row = F(F.run == r, :);
                tOpen = bowReplay(tc.P, T, row);
                tc.verifyTrue(isnan(tOpen), "run " + r + " left BOTTOM in the twin");
                row.stick_Nm = 0;
                tOpen0 = bowReplay(tc.P, T, row);
                tc.verifyFalse(isnan(tOpen0), "run " + r + ": even without sticking it stays (then sticking is not the explanation)");
            end
        end

        function bowSelfLocksAndPlusFiveReturnsIt(tc)
            % The video: the head holds its turn with the motor off (0 %);
            % the firmware's +5 % brings it back. Force balance of plant_params.
            C = tc.P.climb;
            K = AlzonaPlant.motorConstants(tc.P);
            eta = tc.P.gear.stageEfficiency ^ C.stages;
            T5 = 0.05 * eta * C.ratio * K.Kt_Nm_A * tc.P.battery.voltage_V / ...
                (K.R_ohm + tc.P.driver.pathR_ohm + tc.P.driver.wireR_ohm);
            tc.verifyGreaterThanOrEqual(C.stiction_Nm, C.gravityTorque_Nm, 'self-locking: Ts >= G');
            tc.verifyLessThan(C.stiction_Nm, C.gravityTorque_Nm + T5, '+5 % must start the way back');
        end
    end
end


% =====================================================================
function a = armPercent(P)
% g, f, c in % of T100 and the forearm share phi, from plant_params.
% g is the arm's gravity torque at the gearbox output with the arm REALLY
% horizontal: the arm's weight reaches the shaft x armAngleScale (plant_params,
% 1 Dec 2026; with the scale 1 of 28-30 Nov this is the old formula).
K = AlzonaPlant.motorConstants(P);
R = P.right;
eta = P.gear.stageEfficiency ^ R.stages;
T100 = eta * R.ratio * K.Kt_Nm_A * P.battery.voltage_V / (K.R_ohm + P.driver.pathR_ohm + P.driver.wireR_ohm);
M = R.upperMass_kg * R.upperCom_m + R.foreMass_kg * (R.upperLength_m + R.foreCom_m);
ks = 1;
if isfield(R, 'armAngleScale'), ks = R.armAngleScale; end
G0 = P.gravity_mps2 * ks * M;
a.g_pct = 100 * G0 / T100;
a.f_pct = 100 * R.stiction_Nm / T100;
a.c_pct = 100 * R.coulomb_Nm / T100;
a.phi = R.foreMass_kg * R.foreCom_m / M;
end


function mv = armMove(P, angle, duty, T_s, s)
% How far (deg) the plant's arm moves in T_s, starting still at `angle`
% with the right motor at `duty` % and the battery at s x 12 V.
P.right.initialAngle_deg = angle;
P.battery.voltage_V = s * P.battery.voltage_V;
plant = AlzonaPlant(P);
act = AlzonaPlant.idleAct();
act.dutyRight = duty;
for k = 1:round(T_s * 1000)
    plant.step(0.001, act);
end
mv = abs(plant.truth().right.angle_deg - angle);
end


function [tOpen, tClose, closedInHold] = bowReplay(P, T, row)
% AlzonaPlant's climb driven by the bow's real duty (fit_climb_duty), with
% the run's own bottom sticking and sliding friction from fit_climb_runs.csv,
% the end stop where the head stopped and the TOP switch out of reach (on
% 27 Nov it never closed).
P.climb.bottomStick_Nm = row.stick_Nm;
if isfinite(row.twin_Tc_Nm), P.climb.coulomb_Nm = row.twin_Tc_Nm; end
P.climb.stiction_Nm = max(P.climb.stiction_Nm, P.climb.coulomb_Nm);
P.climb.topStop_deg = P.climb.bowEnd_deg;
P.climb.topSwitch_deg = P.climb.bowEnd_deg - 1;
P.climb.initialAngle_deg = P.climb.bottomStop_deg;
plant = AlzonaPlant(P);
[ts, duty] = fit_climb_duty(T);
cut = ts(find(duty == 0 & ts > 0.1, 1));
push = ts(find(duty > 0, 1));
if isempty(push), push = Inf; end
act = AlzonaPlant.idleAct();
tOpen = NaN;  tClose = NaN;  closedInHold = false;
pressed = plant.sensors().bottomPressed;
for k = 1:numel(ts)
    act.dutyClimb = duty(k);
    sens = plant.step(0.001, act);
    t = ts(k) + 0.001;
    if pressed && ~sens.bottomPressed && isnan(tOpen), tOpen = t; end
    if ~pressed && sens.bottomPressed && t > push && isnan(tClose), tClose = t; end
    if sens.bottomPressed && ~isnan(tOpen) && ~isempty(cut) && t > cut && t < push, closedInHold = true; end
    pressed = sens.bottomPressed;
end
end
