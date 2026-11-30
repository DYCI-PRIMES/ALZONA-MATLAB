classdef FeedbackMetricsTest < AlzonaTestCase
%FEEDBACKMETRICSTEST  How the display study scores a display, on two notes worked out by hand.
%   Run (from the alzona-matlab folder):  runtests('tests/FeedbackMetricsTest.m')
%   Tested: feedback_model/take_truth.m (the verdict per note), feedback_metrics.m
%   (flicker, majority state, time to verdict) and pool_metrics.m (agreement and
%   discrimination, which must be 0 for a light that is always green).
%   The two notes: an in-tune note from 0 to 1 s, then a flat note from 1 to 2 s.
%   One frame every 1/60 s; frame k is on screen at k/60 s.

    properties (Constant)
        SILENT = 0
        LISTENING = 1
        IN_TUNE = 2
        FLAT = 3
    end

    properties
        Notes      % the truth: two notes, in tune then flat
        T          % frame centre times (s)
        Hz         % the pitch per frame (-1 = none)
    end

    methods (TestMethodSetup)
        function two_notes(testCase)
            testCase.Notes = table([0; 1], [1; 1], [testCase.IN_TUNE; testCase.FLAT], ...
                'VariableNames', ["t_take" "d" "verdict"]);
            k = (0:119)';
            % A frame is on screen when its 2048-sample window ends, 1024
            % samples after its centre (feedback_metrics).
            testCase.T = k / 60 - 1024 / 48000;
            testCase.Hz = [-1; -1; 440 * ones(118, 1)];   % the first two frames hear nothing
        end
    end

    methods (Test)
        function scores_a_display_that_follows_the_notes(testCase)
            shown = [testCase.SILENT; testCase.SILENT; testCase.LISTENING; ...
                testCase.IN_TUNE * ones(67, 1); testCase.FLAT * ones(50, 1)];   % FLAT from frame 70
            M = feedback_metrics(shown, testCase.Hz, testCase.T, testCase.Notes, [3 4]);
            testCase.verifyEqual(M.singing_s, 118 / 60, 'AbsTol', 1e-12, 'frames with a pitch / 60');
            testCase.verifyEqual(M.changes, 3, 'SILENT->LISTENING->IN_TUNE->FLAT');
            testCase.verifyEqual(M.verdict_changes, 1, 'only IN_TUNE->FLAT is between two verdicts');
            testCase.verifyEqual(M.majority, [testCase.IN_TUNE; testCase.FLAT]);
            testCase.verifyEqual(M.exact, [true; true]);
            testCase.verifyEqual(M.ttv, [3 / 60; 70 / 60 - 1], 'AbsTol', 1e-9, ...
                'in tune shown from frame 3, flat from frame 70');
        end

        function always_green_tells_the_singer_nothing(testCase)
            right = [testCase.IN_TUNE * ones(70, 1); testCase.FLAT * ones(50, 1)];
            green = testCase.IN_TUNE * ones(120, 1);
            Ms = [feedback_metrics(right, testCase.Hz, testCase.T, testCase.Notes, [3 4])
                  feedback_metrics(green, testCase.Hz, testCase.T, testCase.Notes, [3 4])];
            good = pool_metrics(Ms(1));
            always = pool_metrics(Ms(2));
            testCase.verifyEqual([good.agreement good.discrimination], [1 1]);
            testCase.verifyEqual(always.agreement, 0.5, 'it gets the in-tune note right...');
            testCase.verifyEqual(always.discrimination, 0, '...but its answer never depends on the singing');
            testCase.verifyEqual(good.flicker, 1 / (118 / 60), 'AbsTol', 1e-12, 'one change in 118/60 s');
            both = pool_metrics(Ms, 1);
            testCase.verifyEqual(both.notes, 2, 'the notes come only from the judged take...');
            testCase.verifyEqual(both.flicker, 1 / (2 * 118 / 60), 'AbsTol', 1e-12, '...flicker from every take');
        end

        function a_late_screen_is_the_display_shifted_by_whole_frames(testCase)
            % display_delay_check: showing every frame s/60 s later must score
            % exactly like the same display moved s frames later in the array.
            shown = [testCase.SILENT; testCase.SILENT; testCase.LISTENING; ...
                testCase.IN_TUNE * ones(67, 1); testCase.FLAT * ones(50, 1)];
            for s = [-2 1 3]
                late = feedback_metrics(shown, testCase.Hz, testCase.T, testCase.Notes, [3 4], s / 60);
                moved = shown(min(numel(shown), max(1, (1:numel(shown))' - s)));
                same = feedback_metrics(moved, testCase.Hz, testCase.T, testCase.Notes, [3 4]);
                testCase.verifyEqual(late.majority, same.majority, sprintf('shift %d', s));
                testCase.verifyEqual(late.ttv, same.ttv, 'AbsTol', 1e-9, sprintf('shift %d', s));
            end
            late = feedback_metrics(shown, testCase.Hz, testCase.T, testCase.Notes, [3 4], 25 / 60);
            testCase.verifyEqual(late.majority, [testCase.IN_TUNE; testCase.IN_TUNE], ...
                'FLAT from frame 70 shown 25 frames late misses most of the flat note''s middle');
            testCase.verifyEqual(late.changes, 3, 'a delay does not change how often the display changes');
        end

        function take_truth_judges_each_note_against_alzona(testCase)
            folder = testCase.applyFixture(matlab.unittest.fixtures.TemporaryFolderFixture).Folder;
            file = fullfile(folder, 'take_check.json');
            % Alto notes 3, -30, -70, +60 cents from ALZONA and one not heard
            % (NaN, written as null); a soprano note that does not count.
            notes = struct('part', {'alto', 'alto', 'alto', 'alto', 'alto', 'soprano'}, ...
                't_take', {1, 2, 3, 4, 5, 1}, 'd', {0.5, 0.5, 0.5, 0.5, 0.5, 0.5}, ...
                'name', {'C4', 'D4', 'E4', 'F4', 'G4', 'C5'}, ...
                'cents_vs_alzona', {3, -30, -70, 60, NaN, 0});
            write_json(file, struct('sang_part', 'alto', 'notes', notes));
            N = take_truth(file);
            testCase.verifyEqual(N.t_take, [1; 3; 4], '-30 is borderline and the unheard note is left out');
            testCase.verifyEqual(N.verdict, [2; 3; 4], 'in tune, flat, sharp');

            write_json(file, struct('sang_part', '', 'notes', notes));
            testCase.verifyEqual(height(take_truth(file)), 0, 'no part sung: no truth');
        end
    end
end

function write_json(file, value)
fid = fopen(file, 'w');
fwrite(fid, jsonencode(value), 'char');
fclose(fid);
end
