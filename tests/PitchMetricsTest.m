classdef PitchMetricsTest < AlzonaTestCase
%PITCHMETRICSTEST  pitch_verification/pitch_metrics.m scores a tiny made-up detector run worked out by hand.
%   Run (from the alzona-matlab folder):  runtests('tests/PitchMetricsTest.m')
%   Eight frames. The truth: frames 1-5 are a 100 Hz note (voiced), 6-7 are
%   silence (unvoiced), frame 8 is left out (voicing -1). The detector:
%     frame 1  says 100 Hz + 10 cents           right
%     frame 2  says 100 Hz - 20 cents           right, but outside a 15-cent window
%     frame 3  says 200 Hz                      an octave up (+1200 cents)
%     frame 4  says 100 Hz + 60 cents           wrong note (more than 50 cents)
%     frame 5  says nothing (its best guess was 100 Hz + 5 cents)
%     frame 6  says 150 Hz in silence           a false alarm
%     frame 7  says nothing                     right
%     frame 8  says 150 Hz                      left out, counts nowhere

    methods (Test)
        function hand_worked_example(testCase)
            cents = @(c) 100 * 2 .^ (c / 1200);
            f0True = [100 100 100 100 100 NaN NaN NaN]';
            voicing = [1 1 1 1 1 0 0 -1]';
            says = logical([1 1 1 1 0 1 0 1]');
            hz = [cents(10) cents(-20) 200 cents(60) NaN 150 NaN 150]';
            candidate = [cents(10) cents(-20) 200 cents(60) cents(5) 150 NaN 150]';
            m = pitch_metrics(f0True, voicing, says, hz, candidate);

            testCase.verifyEqual([m.voiced_frames m.unvoiced_frames], [5 2]);
            tol = {'AbsTol', 1e-9};
            testCase.verifyEqual(m.recall_pct, 80, tol{:}, '4 of 5 voiced frames reported');
            testCase.verifyEqual(m.false_alarm_pct, 50, tol{:}, '1 of 2 silent frames');
            % Over the 4 frames shown: errors 10, -20, 1200, 60 cents.
            testCase.verifyEqual(m.gross_pct, 50, tol{:}, '1200 and 60 are more than 50 cents out');
            testCase.verifyEqual(m.gpe_pct, 25, tol{:}, 'only the octave is more than 20% away');
            testCase.verifyEqual(m.octave_pct, 25, tol{:});
            testCase.verifyEqual(m.over15_pct, 75, tol{:}, '-20, 1200 and 60');
            testCase.verifyEqual(m.fine_median_c, 15, tol{:}, 'median of |10| and |-20|');
            testCase.verifyEqual(m.fine_p95_c, 20, tol{:}, 'prctile of two values: above 75% it is the larger');
            % Over all 5 voiced frames.
            testCase.verifyEqual(m.correct_pct, 40, tol{:}, 'frames 1 and 2 are shown and right');
            testCase.verifyEqual(m.cand_gross_pct, 40, tol{:}, ...
                'best guesses: 10, -20, 1200, 60, 5 cents -> 2 of 5 wrong');
        end

        function nothing_to_count_gives_nan(testCase)
            % Only silence: no voiced frame, so the voiced-frame rates are NaN, not 0.
            m = pitch_metrics(NaN(3, 1), zeros(3, 1), false(3, 1), NaN(3, 1), NaN(3, 1));
            testCase.verifyEqual(m.false_alarm_pct, 0);
            testCase.verifyTrue(all(isnan([m.recall_pct m.gross_pct m.fine_median_c m.correct_pct])));
        end
    end
end
