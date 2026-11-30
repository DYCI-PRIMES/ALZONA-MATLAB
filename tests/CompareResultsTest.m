classdef CompareResultsTest < AlzonaTestCase
%COMPARERESULTSTEST  tools/compare_results.m tells a changed result from an unchanged one.
%   Run (from the alzona-matlab folder):  runtests('tests/CompareResultsTest.m')
%   compare_results is the check that running everything again (run_all.m)
%   gave the same results, so it must not miss a change. Two small folders
%   are made: "before" and "after", where after has one table cell changed,
%   one picture changed, one sound changed, one file missing and the rest
%   the same.

    methods (Test)
        function finds_each_kind_of_change(testCase)
            root = testCase.applyFixture(matlab.unittest.fixtures.TemporaryFolderFixture).Folder;
            before = fullfile(root, 'before');
            after = fullfile(root, 'after');
            for f = {before, after, fullfile(before, 'sub'), fullfile(after, 'sub')}
                mkdir(f{1});
            end
            picture = uint8(magic(8));
            values = [1 2; 3 4];
            % The same in both folders:
            writematrix(values, fullfile(before, 'same.csv'));
            writematrix(values, fullfile(after, 'same.csv'));
            imwrite(picture, fullfile(before, 'sub', 'same.png'));
            imwrite(picture, fullfile(after, 'sub', 'same.png'));
            save(fullfile(before, 'same.mat'), 'values');
            save(fullfile(after, 'same.mat'), 'values');
            tone = sin(2 * pi * 440 * (0:799)' / 8000) / 2;
            audiowrite(fullfile(before, 'same.wav'), tone, 8000);
            audiowrite(fullfile(after, 'same.wav'), tone, 8000);
            % Different:
            writematrix(values, fullfile(before, 'changed.csv'));
            writematrix(values + [0 0; 0 1], fullfile(after, 'changed.csv'));
            imwrite(picture, fullfile(before, 'changed.png'));
            imwrite(picture + 1, fullfile(after, 'changed.png'));
            audiowrite(fullfile(before, 'changed.wav'), tone, 8000);
            audiowrite(fullfile(after, 'changed.wav'), 0.9 * tone, 8000);
            writematrix(values, fullfile(before, 'gone.csv'));

            T = compare_results(before, after);
            same = containers.Map(cellstr(T.file), num2cell(T.same));
            testCase.verifyEqual(height(T), 8);
            testCase.verifyTrue(same('same.csv') && same('sub/same.png') && ...
                same('same.mat') && same('same.wav'));
            testCase.verifyFalse(same('changed.csv'), 'one number changed');
            testCase.verifyFalse(same('changed.png'), 'the pixels changed');
            testCase.verifyFalse(same('changed.wav'), 'the samples changed');
            testCase.verifyFalse(same('gone.csv'), 'a missing file is a change');
            testCase.verifyEqual(T.note(T.file == "changed.csv"), "line 2: 3,4 | 3,5");
        end
    end
end
