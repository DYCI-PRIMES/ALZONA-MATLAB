classdef JoinedModelTest < matlab.unittest.TestCase
    %JOINEDMODELTEST  The joined Simulink twin (simulink/alzona_twin.slx) works and agrees with sim/run_twin.
    %   alzona_twin.slx = the Stateflow firmware controller (copied from
    %   stateflow/alzona_controller.slx, run every 1 ms) + the Simscape
    %   Multibody plant (copied from simscape/alzona_arm_sm.slx, fitted
    %   numbers) in ONE closed loop (simulink/build_alzona_twin.m).
    %   Checked here, with a bow as on 27 Nov (dead climb encoder, 12 s) and
    %   the first 20 s of a mano (the arm's whole rise and the climb going up):
    %     * the model has both halves, the 1 ms loop and the plant's 0.1 ms step
    %     * the plant reads the FITTED numbers (smP = sm_params(), from plant_params)
    %     * the copied controller = the original alzona_controller.slx, pass by pass
    %     * the same events as run_twin (replica + AlzonaPlant, same numbers),
    %       in the same order, at nearly the same times; the traces close
    %   About 3 minutes. Run:  results = runtests('JoinedModelTest')

    properties
        root
        P            % fw_params("2282fbf3")
        bowJ         % sim_alzona_twin, bow
        bowR         % run_twin, bow
        manoJ        % sim_alzona_twin, first 20 s of a mano
        manoR        % run_twin, the same
    end

    methods (TestClassSetup)
        function runBoth(tc)
            tc.root = fileparts(fileparts(mfilename('fullpath')));
            tc.applyFixture(matlab.unittest.fixtures.PathFixture(fullfile(tc.root, 'simulink')));
            twin_paths(tc.root);
            tc.applyFixture(matlab.unittest.fixtures.SuppressedWarningsFixture('run_twin:liveIno'));
            tc.P = fw_params("2282fbf3");
            pp = sm_params();
            bow = {1.0, "climb"};
            tc.bowJ = sim_alzona_twin(struct('duration_s', 12, 'commands', {bow}, 'encoderDead', true));
            tc.bowR = run_twin(struct('duration_s', 12, 'commands', {bow}, 'encoderDead', true, ...
                'plantParams', pp, 'fwParams', tc.P));
            mano = {1.0, "mano"};
            tc.manoJ = sim_alzona_twin(struct('duration_s', 20, 'commands', {mano}));
            tc.manoR = run_twin(struct('duration_s', 20, 'commands', {mano}, ...
                'plantParams', pp, 'fwParams', tc.P));
            tc.addTeardown(@() closeModels());
        end
    end

    methods (Test)
        function modelHasBothHalves(tc)
            mdl = 'alzona_twin';
            load_system(fullfile(tc.root, 'simulink', [mdl '.slx']));
            % the 0.1 ms fixed step of the Simscape plant, single-tasking
            tc.verifyEqual(get_param(mdl, 'SolverType'), 'Fixed-step');
            tc.verifyEqual(str2double(get_param(mdl, 'FixedStep')), 1e-4, 'AbsTol', 1e-12);
            % the controller: an atomic subsystem every twinTs = 1 ms, with the chart inside
            ctl = find_system(mdl, 'SearchDepth', 1, 'BlockType', 'SubSystem', 'SystemSampleTime', 'twinTs');
            tc.verifyNumElements(ctl, 1, 'one controller subsystem with sample time twinTs');
            mws = get_param(mdl, 'ModelWorkspace');
            tc.verifyEqual(mws.getVariable('twinTs'), 1e-3);
            ch = sfroot().find('-isa', 'Stateflow.Chart', 'Path', [ctl{1} '/FirmwareController']);
            tc.verifyNumElements(ch, 1, 'the Stateflow chart FirmwareController');
            % the plant: Simscape Multibody blocks
            mb = find_system(mdl, 'LookUnderMasks', 'all', 'FollowLinks', 'on', 'Regexp', 'on', ...
                'ReferenceBlock', '^sm_lib/');
            tc.verifyGreaterThan(numel(mb), 10, 'Simscape Multibody blocks in the plant');
        end

        function plantUsesTheFittedNumbers(tc)
            mdl = 'alzona_twin';
            load_system(fullfile(tc.root, 'simulink', [mdl '.slx']));
            mws = get_param(mdl, 'ModelWorkspace');
            smP = mws.getVariable('smP');
            pp = plant_params();
            % the arm and bow values fitted from the real tests (results/fit_summary.csv)
            tc.verifyEqual(smP.right.upperMass_kg, pp.right.upperMass_kg);
            tc.verifyEqual(smP.right.foreMass_kg, pp.right.foreMass_kg);
            tc.verifyEqual(smP.climb.gravityTorque_Nm, pp.climb.gravityTorque_Nm);
            tc.verifyEqual(smP.climb.coulomb_Nm, pp.climb.coulomb_Nm);
            tc.verifyEqual(smP.climb.stiction_Nm, pp.climb.stiction_Nm);
        end

        function copiedControllerIsTheOriginal(tc)
            % The inputs the copy read in every pass, fed to stateflow/alzona_controller.slx:
            % all 124 output columns identical in every pass (bow and mano).
            for J = {tc.bowJ, tc.manoJ}
                Y = J{1}.Y;
                cs.rec.IN = Y.ctlInputs;
                cs.fix = false;
                Yo = sf_run_model(cs);
                Jm = [Y.dutyRight, Y.dutyClimb, Y.usD26, Y.usD8, Y.usD27, Y.sidePhase, Y.manoClimb, ...
                      Y.armPhase, Y.eventCodes, Y.eventV1, Y.eventV2, Y.internals];
                tc.verifySize(Jm, size(Yo));
                d = (Jm ~= Yo) & ~(isnan(Jm) & isnan(Yo));
                tc.verifyEqual(nnz(any(d, 2)), 0, 'passes where the copy and the original differ');
            end
        end

        function deadEncoderStaysDead(tc)
            ts = tc.bowJ.ts;
            tc.verifyTrue(all(ts.climbEncSeen == 0), 'the firmware must read 0 climb counts');
            tc.verifyGreaterThan(max(abs(ts.climbEncPlant)), 100, 'while the climb really moves');
        end

        function bowEventsAgreeWithRunTwin(tc)
            ER = twin_events(tc.bowR.log, tc.P);
            EJ = tc.bowJ.events;
            tc.verifyEqual(EJ.code, ER.code, 'the same printed lines in the same order');
            if isequal(EJ.code, ER.code)
                % one 10 ms switch sample at most (BOTTOM is read every 10 ms)
                tc.verifyLessThanOrEqual(max(abs(EJ.t_ms - ER.t_ms)), 10);
            end
            names = EJ.name;
            tc.verifyTrue(any(names == "CLIMB_DONE_BOTTOM"), 'the bow ends at the BOTTOM switch');
        end

        function bowTracesAgreeWithRunTwin(tc)
            a = tc.bowR.ts;  b = tc.bowJ.ts;
            n = min(numel(a.t_s), numel(b.t_s));
            tc.verifyLessThan(max(abs(a.climbAngle_deg(1:n) - b.climbAngle_deg(1:n))), 2, ...
                'climb shaft angle (deg)');
        end

        function manoEventsAgreeWithRunTwin(tc)
            ER = twin_events(tc.manoR.log, tc.P);
            EJ = tc.manoJ.events;
            tc.verifyEqual(EJ.code, ER.code, 'the same printed lines in the same order');
            if isequal(EJ.code, ER.code)
                tc.verifyLessThanOrEqual(max(abs(EJ.t_ms - ER.t_ms)), 100, ...
                    'event times (ms): the two plants differ slightly (see compare_alzona_twin)');
            end
        end

        function manoArmAgreesWithRunTwin(tc)
            a = tc.manoR.ts;  b = tc.manoJ.ts;
            n = min(numel(a.t_s), numel(b.t_s));
            tc.verifyLessThan(max(abs(a.armAngle_deg(1:n) - b.armAngle_deg(1:n))), 5, 'arm angle (deg)');
            tc.verifyGreaterThan(max(b.armAngle_deg), 90, 'the arm really goes up in the joined model');
        end
    end
end

function closeModels()
for m = {'alzona_twin', 'alzona_controller'}
    if bdIsLoaded(m{1}), close_system(m{1}, 0); end
end
end
