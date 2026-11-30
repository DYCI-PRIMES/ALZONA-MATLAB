classdef FeedbackReferenceTest < AlzonaTestCase
%FEEDBACKREFERENCETEST  The in-tune display's rules (feedback_model/feedback_reference.m) on hand-made frames.
%   Run (from the alzona-matlab folder):  runtests('tests/FeedbackReferenceTest.m')
%   feedback_reference.m is the specification of the display: entering and
%   leaving IN_TUNE with hysteresis, the HOLD before a change, SILENCE, and the
%   deviation from the REFERENCE tuning's nearest semitone. The hand-made
%   sequences and the states they must give are in display_cases.m;
%   FeedbackModelTest runs the same cases through the Stateflow model.

    methods (Test)
        function every_hand_made_case(testCase)
            for c = display_cases()'
                state = feedback_reference(c.hz, c.ref, c.P);
                testCase.verifyEqual(state, c.expected, c.name);
            end
        end

        function deviation_is_from_the_reference_grid(testCase)
            alzona = 9.42;                                % ALZONA's tuning in Lupang Hinirang
            onHerNote = 440 * 2 ^ (alzona / 1200);       % exactly on her A4
            [~, dev, voiced] = feedback_reference([onHerNote 440 -1], alzona, feedback_params(15, 15, 0, 300));
            testCase.verifyEqual(dev, [0; -alzona; 0], AbsTol=1e-9);
            testCase.verifyEqual(voiced, [true; true; false]);
        end

        function deviation_wraps_at_half_a_semitone(testCase)
            % -50 <= dev < 50: 50.1 cents above A4 is 49.9 cents below A#4.
            hz = 440 * 2 .^ ([49.9 50.1 -49.9] / 1200);
            [~, dev] = feedback_reference(hz, 0, feedback_params(15, 15, 0, 300));
            testCase.verifyEqual(dev, [49.9; -49.9; -49.9], AbsTol=1e-9);
        end

        function reference_can_change_every_frame(testCase)
            c = display_cases();
            c = c(1);
            P = c.P;
            one = feedback_reference(c.hz, 3, P);
            perFrame = feedback_reference(c.hz, 3 * ones(size(c.hz)), P);
            testCase.verifyEqual(perFrame, one);
        end

        function count_down_keeps_a_run_through_one_stray_frame(testCase)
            % The COUNT_DOWN experiment (try_alternatives.m): one frame with
            % another verdict counts the waiting verdict down instead of
            % restarting it. HOLD 3: in tune, in tune, in tune, a flat frame,
            % in tune, in tune.
            P = feedback_params(15, 15, 50, 300);
            hz = 440 * 2 .^ ([0 0 0 -30 0 0] / 1200);
            testCase.verifyEqual(feedback_reference(hz, 0, P), [1 1 1 1 1 1]', ...
                'as built: the flat frame restarts the count');
            P.COUNT_DOWN = true;
            testCase.verifyEqual(feedback_reference(hz, 0, P), [1 1 1 1 1 2]', ...
                'counting down: 3 - 1 + 2 = 4 > HOLD frames');
        end

        function settings_become_frames(testCase)
            P = feedback_params(20, 30, 100, 300);
            testCase.verifyEqual([P.HOLD_FRAMES P.SILENCE_FRAMES], [6 18], '60 frames per second');
            testCase.verifyError(@() feedback_params(30, 20, 0, 300), ?MException, ...
                'TOL_OUT below TOL_IN is not hysteresis');
            testCase.verifyError(@() feedback_params(15, 15, 0, 0), ?MException, ...
                'SILENCE must be at least one frame');
        end
    end
end
