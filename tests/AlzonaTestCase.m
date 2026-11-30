classdef (Abstract) AlzonaTestCase < matlab.unittest.TestCase
%ALZONATESTCASE  What every test class in tests/ shares: the project's folders on the path.
%   Not a test itself. Each test class derives from it (classdef XTest <
%   AlzonaTestCase), so it can call the code it tests however the suite is
%   started: buildtool test, runtests('tests') or one file on its own. The
%   path is put back as it was when the class's tests are done.

    methods (Static)
        function root = root_folder()
            % The alzona-matlab folder: the one above tests/.
            root = fileparts(fileparts(mfilename('fullpath')));
        end
    end

    methods (TestClassSetup)
        function add_project_folders(testCase)
            root = AlzonaTestCase.root_folder();
            folders = ["" "takecheck" "feedback_model" "pitch_verification" "tools" "tests"];
            for f = folders
                testCase.applyFixture(matlab.unittest.fixtures.PathFixture(fullfile(root, f)));
            end
        end
    end
end
