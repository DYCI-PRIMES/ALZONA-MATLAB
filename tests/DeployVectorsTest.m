classdef DeployVectorsTest < AlzonaTestCase
%DEPLOYVECTORSTEST  feedback_vectors_deploy.json, the test data for the display going onto the robot page, is right.
%   Run (from the alzona-matlab folder):  runtests('tests/DeployVectorsTest.m')
%   feedback_model/deploy_check.m decides whether the new in-tune display
%   goes onto the robot page and writes its decision to
%   feedback_model/results/deploy_decision.json; export_feedback_vectors
%   then writes feedback_model/feedback_vectors_deploy.json from the
%   Simulink model with those settings. This test checks that file:
%   1. its parameters are exactly the decision's (TOL_IN 15, TOL_OUT 20,
%      HOLD_FRAMES 0, SILENCE_FRAMES 18);
%   2. feedback_reference.m - the display's rules in plain MATLAB, written
%      apart from the Stateflow chart - gives the file's state on every frame
%      of every vector, and its deviation to 1e-5 cents;
%   3. the vectors are the same three inputs as feedback_vectors.json (only
%      the settings differ), and the two takes are judged against ALZONA's
%      tuning measured on her part files (alzona_tuning_cents of
%      results/<take>_check.json).
%   If deploy_check decided NOT to deploy there is no file, and the tests
%   are skipped (marked incomplete), not failed.

    properties
        J          % feedback_model/feedback_vectors_deploy.json
        D          % feedback_model/results/deploy_decision.json
        Folder     % feedback_model
    end

    methods (TestClassSetup)
        function read_files(testCase)
            testCase.Folder = fullfile(AlzonaTestCase.root_folder(), 'feedback_model');
            testCase.D = jsondecode(fileread(fullfile(testCase.Folder, 'results', 'deploy_decision.json')));
            testCase.assumeTrue(testCase.D.deploy, 'deploy_check.m decided not to deploy: no vectors to check');
            testCase.J = jsondecode(fileread(fullfile(testCase.Folder, 'feedback_vectors_deploy.json')));
        end
    end

    methods (Test)
        function parameters_are_the_deploy_decision(testCase)
            p = testCase.J.parameters;
            d = testCase.D.parameters;
            for f = ["TOL_IN" "TOL_OUT" "HOLD_FRAMES" "SILENCE_FRAMES" "HOLD_ms" "SILENCE_ms"]
                testCase.verifyEqual(p.(f), d.(f), f);
            end
            testCase.verifyEqual([p.TOL_IN p.TOL_OUT p.HOLD_FRAMES p.SILENCE_FRAMES], [15 20 0 18], ...
                'the candidate deploy_check.m was asked to decide on');
        end

        function reference_gives_every_state(testCase)
            p = testCase.J.parameters;
            P = feedback_params(p.TOL_IN, p.TOL_OUT, p.HOLD_ms, p.SILENCE_ms);
            testCase.verifyEqual([P.HOLD_FRAMES P.SILENCE_FRAMES], [p.HOLD_FRAMES p.SILENCE_FRAMES]);
            for v = testCase.J.vectors'
                [state, dev] = feedback_reference(v.hz, v.ref_cents, P);
                testCase.verifyEqual(numel(state), v.frames, v.name);
                testCase.verifyEqual(state, v.state(:), v.name);
                voiced = v.hz(:) > 0;
                testCase.verifyEqual(dev(voiced), v.dev(voiced), 'AbsTol', 1e-5, v.name);
            end
        end

        function same_inputs_as_the_chosen_vectors(testCase)
            old = jsondecode(fileread(fullfile(testCase.Folder, 'feedback_vectors.json')));
            testCase.verifyEqual({testCase.J.vectors.name}, {old.vectors.name});
            for k = 1:numel(old.vectors)
                testCase.verifyEqual(testCase.J.vectors(k).hz, old.vectors(k).hz, old.vectors(k).name);
                testCase.verifyEqual(testCase.J.vectors(k).ref_cents, old.vectors(k).ref_cents, ...
                    old.vectors(k).name);
            end
            testCase.verifyEqual(testCase.J.rules, old.rules, 'the same rules, word for word');
        end

        function takes_use_alzonas_part_file_tuning(testCase)
            results = fullfile(AlzonaTestCase.root_folder(), 'results');
            for v = testCase.J.vectors'
                check = fullfile(results, [v.source '_check.json']);
                if ~isfile(check), continue, end                 % the made-up stress input
                S = jsondecode(fileread(check));
                testCase.verifyEqual(unique(v.ref_cents), round(S.alzona_tuning_cents, 2), v.name);
            end
        end
    end
end
