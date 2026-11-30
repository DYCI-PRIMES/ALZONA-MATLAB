classdef StateflowEquivalenceTest < matlab.unittest.TestCase
    %STATEFLOWEQUIVALENCETEST  The Stateflow controller (stateflow/alzona_controller.slx) equals the firmware replica.
    %   Two separate implementations of the firmware 2282fbf3:
    %     replica     fw/AlzonaFirmware.m (a MATLAB class, the .ino line by line)
    %     controller  stateflow/alzona_controller.slx (Stateflow state machines +
    %                 MATLAB functions, made by stateflow/build_alzona_controller.m)
    %   The replica runs closed loop with the plant (run_twin) and with the
    %   robot's real sensor history (replay_telemetry: 13 of the 14 runs were
    %   recorded while the robot ran 70f999cd (runs 1-9) or 0079d570 (runs
    %   10-13), only run 14 on 2282fbf3; both sides here run 2282fbf3, so
    %   these runs test chart = replica on real input sequences, not chart =
    %   robot); every pass's inputs are
    %   recorded and fed to the controller; every output, printed line (event
    %   code + its numbers) and 67 inside values must be the same in every pass.
    %   The full set of cases is in stateflow/compare_with_replica.m
    %   (results/stateflow_equivalence.csv); here a shorter set, about 3 minutes.
    %   Run:  results = runtests('StateflowEquivalenceTest')

    properties
        root     % ...\digital_twin
        P        % fw_params("2282fbf3")
        cases    % sf_record_cases("short")
        Y        % the controller's outputs, one cell per case
        R        % sf_compare_case results, one per case
    end

    methods (TestClassSetup)
        function recordAndRun(tc)
            tc.root = fileparts(fileparts(mfilename('fullpath')));
            for d = {'fw', 'plant', 'sim', 'stateflow'}
                tc.applyFixture(matlab.unittest.fixtures.PathFixture(fullfile(tc.root, d{1})));
            end
            tc.applyFixture(matlab.unittest.fixtures.SuppressedWarningsFixture('run_twin:liveIno'));
            mdlFile = fullfile(tc.root, 'stateflow', 'alzona_controller.slx');
            % a model older than its sources would test the OLD chart: build it again
            s = fullfile(tc.root, 'stateflow');
            src = [dir(fullfile(s, 'chart_src', '*.m')); dir(fullfile(s, 'build_alzona_controller.m')); ...
                   dir(fullfile(s, 'sf_event_codes.m')); dir(fullfile(s, 'sf_command_code.m')); ...
                   dir(fullfile(s, 'sf_io_layout.m')); dir(fullfile(tc.root, 'fw', 'fw_params.m'))];
            m = dir(mdlFile);
            if isempty(m) || any([src.datenum] > m.datenum)
                build_alzona_controller(struct('pictures', false));
            end
            m = dir(mdlFile);
            tc.assertFalse(any([src.datenum] > m.datenum), ...
                'alzona_controller.slx is older than its sources: run build_alzona_controller');
            tc.P = fw_params("2282fbf3");
            tc.cases = sf_record_cases("short", struct('quiet', true));
            for i = 1:numel(tc.cases)
                tc.Y{i} = sf_run_model(tc.cases(i));
                R = sf_compare_case(tc.cases(i), tc.Y{i}, tc.P);
                if i == 1, tc.R = R; else, tc.R(i) = R; end
            end
            tc.addTeardown(@() close_system('alzona_controller', 0));
        end
    end

    methods (Test)
        function everyPassIsIdentical(tc)
            % 0 mismatches in every case, floats bit for bit
            tc.assertNotEmpty(tc.R);
            for i = 1:numel(tc.R)
                r = tc.R(i);
                tc.verifyEqual(r.mismatchesExact, 0, sprintf('%s: %s', r.name, r.first));
                tc.verifyEqual(r.mismatches, 0, sprintf('%s: %s', r.name, r.first));
                tc.verifyEqual(r.unknownLines, 0, sprintf('%s: a printed line no event code knows', r.name));
                tc.verifyGreaterThan(r.passes, 4000, r.name);
            end
        end

        function casesCoverTheMachines(tc)
            % the short set really goes through the states and guards it claims
            got = @(name) tc.Y{[tc.cases.name] == name};
            L = sf_io_layout();
            E = sf_event_codes(tc.P);
            code = @(n) E.code(E.name == n);
            heavy = got("armHeavyAbort");
            tc.verifyTrue(any(heavy(:, L.col.ev) == code("ABORT_MANO_LAG") + 2, 'all'), ...
                'armHeavyAbort: the lag guard must stop the shoulder (Right)');
            tc.verifyTrue(any(heavy(:, L.col.ev) == code("SIDE_FAIL_BACK"), 'all'), 'armHeavyAbort: sideFailed()');
            stp = got("stopMidMano");
            tc.verifyTrue(any(stp(:, L.col.ev) == code("STOP"), 'all'), 'stopMidMano: "stop"');
            tc.verifyTrue(any(stp(:, L.col.out(8)) == tc.P.ArmPhase.A_RETURNING), 'stopMidMano: A_RETURNING');
            bow = got("bowAlone");
            tc.verifyTrue(any(bow(:, L.col.ev) == code("CLIMB_BOW_START"), 'all'), 'bowAlone: the Climb button''s bow');
            tc.verifyEqual(unique(bow(:, L.col.out(7)))', [0 1 2 3], 'bowAlone: IDLE, UP, TOP_WAIT, DOWN');
            tc.verifyTrue(any(bow(:, L.col.ev) == code("CLIMB_DONE_BOTTOM"), 'all'), 'bowAlone: the bow comes back to BOTTOM');
            tc.verifyEqual(bow(end, L.col.out(7)), 0, 'bowAlone: the bow ends IDLE (it came back, not just started there)');
            % the cases added on 28 Nov for paths the others never reach
            has = @(name, ev) any(tc.Y{[tc.cases.name] == name}(:, L.col.ev) == code(ev), 'all');
            tc.verifyTrue(has("commandsBusy", "BUSY_MANO") && has("commandsBusy", "ALREADY"), 'commandsBusy: Busy + Already');
            tc.verifyTrue(has("busyWhileReturning", "BUSY_D"), 'busyWhileReturning: "mano" while the arms go back');
            ret = got("busyWhileReturning");
            tc.verifyTrue(has("busyWhileReturning", "ESTOP") && any(ret(:, L.col.out(8)) == tc.P.ArmPhase.A_RETURNING) ...
                && ret(end, L.col.out(8)) == tc.P.ArmPhase.A_IDLE && ~has("busyWhileReturning", "ARMS_DONE"), ...
                'busyWhileReturning: "estop" ends the return (RETURNING -> IDLE without ARMS_DONE)');
            tc.verifyTrue(has("busyClimb", "BUSY_CLIMB"), 'busyClimb: "mano" while the climb moves');
            sb = got("stopDuringBow");
            tc.verifyTrue(has("stopDuringBow", "STOP") && any(sb(:, L.col.out(7)) == 1) && sb(end, L.col.out(7)) == 0, ...
                'stopDuringBow: "stop" ends the Climb button''s bow');
            tc.verifyTrue(has("chOnBottom", "BOTTOM_REFUSE"), 'chOnBottom: "ch" on BOTTOM is refused');
            lk = got("armLockedNoBow");
            tc.verifyTrue(has("armLockedNoBow", "SIDE_FAIL_STOP") && has("armLockedNoBow", "CLIMB_STOPPED_HOLD") ...
                && any(lk(:, L.col.out(6)) == tc.P.SidePhase.S_ARM_UP) && lk(end, L.col.out(6)) == tc.P.SidePhase.S_IDLE, ...
                'armLockedNoBow: sideFailed -> S_IDLE, the bow taken by "cs"');
            nom = got("encoderDead");
            tc.verifyTrue(any(nom(:, L.col.out(6)) == tc.P.SidePhase.S_ARM_UP), 'a mano starts');
            tc.verifyTrue(any(nom(:, L.col.out(6)) == tc.P.SidePhase.S_TOP_PAUSE), 'the mano reaches the top');
        end

        function comparisonIsNotTautological(tc)
            % A changed controller MUST be caught: the bow run again with the
            % proposed line-827 fix differs from the replica as it is
            k = find([tc.cases.name] == "bowAlone", 1);
            c = tc.cases(k);
            c.fix = true;
            Yfix = sf_run_model(c);
            Rfix = sf_compare_case(tc.cases(k), Yfix, tc.P);
            tc.verifyGreaterThan(Rfix.mismatches, 100, 'the fix changes the climb duty from 5 % to 35 %');
            % ... and one output changed by hand in one pass is one mismatch
            Y2 = tc.Y{k};
            L = sf_io_layout();
            Y2(end, L.col.out(2)) = Y2(end, L.col.out(2)) + 1;
            R2 = sf_compare_case(tc.cases(k), Y2, tc.P);
            tc.verifyEqual(R2.mismatches, 1);
            tc.verifyEqual(R2.outputMismatches, 1);
        end

        function controllerDoesNotCallTheReplica(tc)
            % It must be its own implementation: no call into fw/, no MATLAB
            % code run outside the chart (extrinsic) in any chart function or label
            load_system(fullfile(tc.root, 'stateflow', 'alzona_controller.slx'));
            ch = sfroot().find('-isa', 'Stateflow.Chart', 'Path', 'alzona_controller/FirmwareController');
            tc.assertNotEmpty(ch);
            funcs = ch.find('-isa', 'Stateflow.EMFunction');
            tc.verifyGreaterThan(numel(funcs), 50);
            txt = [{funcs.Script}, get(ch.find('-isa', 'Stateflow.State'), 'LabelString')', ...
                   get(ch.find('-isa', 'Stateflow.Transition'), 'LabelString')'];
            txt = strjoin(string(txt), newline);
            for bad = ["AlzonaFirmware", "fw_params", "coder.extrinsic", "feval", "evalin", "loopPass"]
                tc.verifyFalse(contains(txt, bad), "the chart mentions " + bad);
            end
            % allowlist: every name called with ( ) is a chart function, chart
            % data, a state, send, or one of 8 built-ins. Any other function
            % (a project .m file would be compiled into the chart) fails here.
            code = regexprep(txt, '%[^\n]*', '');
            tok = regexp(code, '(?<![\w.])([A-Za-z]\w*)\s*\(', 'tokens');
            called = unique(string(cellfun(@(c) c{1}, tok, 'UniformOutput', false)));
            known = [string(get(funcs, 'Name'))', string(get(ch.find('-isa', 'Stateflow.Data'), 'Name'))', ...
                     string(get(ch.find('-isa', 'Stateflow.State'), 'Name'))', "send", "abs", "double", "fix", "max", "min", ...
                     "mod", "single", "zeros", "if", "elseif", "while", "for", "switch"];
            tc.verifyGreaterThan(numel(called), 50);
            tc.verifyEmpty(setdiff(called, known), 'the chart calls something that is not a chart function or a built-in');
        end

        function constantsAreTheFirmwares(tc)
            % every constant in the model workspace is the pinned .ino's (fw_params)
            load_system(fullfile(tc.root, 'stateflow', 'alzona_controller.slx'));
            ws = get_param('alzona_controller', 'ModelWorkspace');
            for nm = ["POS_KP", "HOLD_KP", "HOLD_KI", "HOLD_MAX_SPEED", "MANO_HOLD_MAX", "CLIMB_RUN_DEG", ...
                      "SWITCH_SURE", "rampStep", "C_MAX_DEG_S", "MANO_ARM_UP_DEG_S", "MANO_LAG_MS", "climbSpeed"]
                v = ws.getVariable(char(nm));
                tc.verifyEqual(v, tc.P.(nm), nm);
                tc.verifyClass(v, class(tc.P.(nm)), nm);
            end
            tc.verifyEqual(ws.getVariable('M_COUNTS_PER_DEG'), ...
                [tc.P.L_COUNTS_PER_DEG, tc.P.R_COUNTS_PER_DEG, tc.P.C_COUNTS_PER_DEG]);
            tc.verifyEqual(ws.getVariable('MANO_UP_DEG'), tc.P.rightSide.upDeg);
            tc.verifyFalse(ws.getVariable('FIX_CLIMB_OVERFLOW'), 'the robot as it is: line 827 overflows');
            % and EVERY workspace constant that has the same name in fw_params
            % (67 on 28 Nov), same value and same class
            v = whos(ws);  nm = string({v.name});
            nm = nm(isfield(tc.P, cellstr(nm)) & ~ismember(nm, ["LEFT" "RIGHT" "CLIMB" "ELBOW" "WRIST" "EV_MAX"]));
            tc.verifyGreaterThan(numel(nm), 60);
            for n = nm
                tc.verifyEqual(ws.getVariable(char(n)), tc.P.(n), n);
            end
        end

        function savedResultsSayZero(tc)
            % results/stateflow_equivalence.csv (compare_with_replica, every case).
            % A CSV older than the model says nothing about it: then this test
            % is Incomplete (not passed) until compare_with_replica is run again.
            % (File times, not a hash: after a copy or a clone, run it again.)
            f = fullfile(tc.root, 'results', 'stateflow_equivalence.csv');
            tc.assumeTrue(isfile(f), 'run stateflow/compare_with_replica.m to make it');
            csvInfo = dir(f);
            mdlInfo = dir(fullfile(tc.root, 'stateflow', 'alzona_controller.slx'));
            tc.assumeGreaterThanOrEqual(csvInfo.datenum, mdlInfo.datenum, ...
                'the CSV is older than alzona_controller.slx: run compare_with_replica again');
            T = readtable(f, 'TextType', 'string');
            z = zeros(1, height(T));
            tc.verifyGreaterThanOrEqual(height(T), 25);
            tc.verifyEqual(T.mismatches', z, strjoin(T.scenario(T.mismatches > 0), ', '));
            tc.verifyEqual(T.mismatches_exact', z, strjoin(T.scenario(T.mismatches_exact > 0), ', '));
            tc.verifyEqual(T.unknown_lines', z, strjoin(T.scenario(T.unknown_lines > 0), ', '));
        end
    end
end
