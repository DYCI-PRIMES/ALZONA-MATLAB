classdef FeedbackModelTest < AlzonaTestCase
%FEEDBACKMODELTEST  The Stateflow model (tuning_feedback.slx) gives the same screen as feedback_reference.m.
%   Run (from the alzona-matlab folder):  runtests('tests/FeedbackModelTest.m')
%   Needs Simulink and Stateflow, and the model built once with
%   feedback_model/build_feedback_model. About a minute: Simulink compiles
%   the model once, then every input runs with Fast Restart.
%   1. Every hand-made case in display_cases.m: the model must give exactly
%      the states worked out by hand.
%   2. stress_input (made-up singing that takes every one of the chart's
%      transitions, ~3800 frames, three reference tunings) at two settings:
%      the model and feedback_reference must agree on every frame's state,
%      read every frame's own pitch, and compute the same deviation.
%   The full check over the real takes and five settings is
%   feedback_model/check_model_vs_reference.m (run by run_all.m).

    properties
        Cases      % display_cases(), as the model runs them
        Results    % run_feedback_model's answer for each case
        Stress     % the stress input with its two settings
    end

    methods (TestClassSetup)
        function simulate_once(testCase)
            testCase.assumeTrue(license('test', 'Simulink') && license('test', 'Stateflow'), ...
                'needs Simulink and Stateflow');
            % Simulink writes its build files (slprj, .slxc) in the current
            % folder: a temporary one keeps them out of the project.
            testCase.applyFixture(matlab.unittest.fixtures.WorkingFolderFixture);
            testCase.Cases = display_cases();
            [hz, ref] = stress_input();
            settings = [feedback_params(15, 15, 0, 300), feedback_params(10, 20, 50, 100)];
            testCase.Stress = arrayfun(@(P) struct('hz', hz, 'ref', ref, 'P', P), settings');
            runs = [arrayfun(@(c) struct('hz', c.hz, 'ref', c.ref, 'P', c.P), testCase.Cases)
                    testCase.Stress];
            testCase.Results = run_feedback_model(runs);
        end
    end

    methods (Test)
        function model_gives_the_hand_made_states(testCase)
            for k = 1:numel(testCase.Cases)
                c = testCase.Cases(k);
                testCase.verifyEqual(testCase.Results(k).state(:), c.expected, c.name);
            end
        end

        function model_equals_reference_on_stress_input(testCase)
            first = numel(testCase.Cases);
            for k = 1:numel(testCase.Stress)
                s = testCase.Stress(k);
                R = testCase.Results(first + k);
                [state, dev] = feedback_reference(s.hz, s.ref, s.P);
                label = sprintf('TOL %g/%g c, HOLD %d, SILENCE %d frames', s.P.TOL_IN, ...
                    s.P.TOL_OUT, s.P.HOLD_FRAMES, s.P.SILENCE_FRAMES);
                testCase.verifyEqual(R.state(:), state, label);
                testCase.verifyEqual(R.hz_seen(:), s.hz(:), [label ': each frame read its own pitch']);
                testCase.verifyEqual(R.dev(:), dev, 'AbsTol', 1e-9, [label ': deviation']);
            end
        end

        function stress_input_takes_every_transition(testCase)
            % The eleven arrows of the chart, as changes of the state shown.
            k = numel(testCase.Cases) + 1;
            m = testCase.Results(k).state(:);
            pairs = [m(1:end - 1) m(2:end)];
            pairs = pairs(pairs(:, 1) ~= pairs(:, 2), :);
            arrows = [0 1; 1 2; 1 3; 1 4; 2 3; 2 4; 3 2; 3 4; 4 2; 4 3];   % ...and Voice -> Silent
            for a = arrows'
                testCase.verifyTrue(any(ismember(pairs, a', 'rows')), sprintf('%d -> %d never taken', a));
            end
            testCase.verifyTrue(any(pairs(:, 1) > 0 & pairs(:, 2) == 0), 'Voice -> Silent never taken');
        end
    end
end
