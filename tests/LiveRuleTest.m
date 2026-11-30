classdef LiveRuleTest < AlzonaTestCase
%LIVERULETEST  feedback_model/live_rule.m copies what the live page shows today (Sing.jsx).
%   Run (from the alzona-matlab folder):  runtests('tests/LiveRuleTest.m')
%   Today's page: green when the pitch is within 15 cents of the NEAREST A440
%   semitone (whole cents, JavaScript rounding), judged on every frame, and
%   the last pitch stays on screen when a frame has none.

    properties (Constant)
        GREY = 0      % no pitch yet
        GREEN = 2     % in tune
        CREAM = 5     % not in tune
    end

    methods (Test)
        function example_from_its_help(testCase)
            % 452 Hz is 46 cents above A4: cream, and it stays on screen.
            testCase.verifyEqual(live_rule([-1 440 452 -1]), ...
                [testCase.GREY; testCase.GREEN; testCase.CREAM; testCase.CREAM]);
        end

        function window_is_15_whole_cents_of_any_semitone(testCase)
            c4 = 440 * 2 ^ (-9 / 12);
            cents = [15.4 15.6 -15.4 -15.6];             % rounded: 15, 16, -15, -16
            shown = live_rule([440 * 2 .^ (cents / 1200), c4 * 2 .^ (cents / 1200)]);
            expected = [testCase.GREEN; testCase.CREAM; testCase.GREEN; testCase.CREAM];
            testCase.verifyEqual(shown, [expected; expected]);
        end

        function wrong_note_on_pitch_is_green(testCase)
            % The page does not know the note the singer should sing: a B4
            % sung exactly is green whatever the song wanted.
            testCase.verifyEqual(live_rule(440 * 2 ^ (2 / 12)), testCase.GREEN);
        end
    end
end
