function plan = buildfile
%BUILDFILE  The build plan for alzona-matlab: check the code with Code Analyzer, then run the unit tests.
%   Run from this folder (MATLAB R2023b or later; MATLAB's build tool reads
%   this file):
%     buildtool            check, then test (the default)
%     buildtool check      Code Analyzer over every .m file; fails on ANY
%                          message - error, warning or info
%     buildtool test       the unit tests in tests/ (runs check first)
%   From Git Bash:
%     matlab -batch "cd('C:/Users/Robotics/Documents/alzona-matlab'); buildtool"
%   Results, in results/quality/:
%     code_issues.sarif     Code Analyzer's messages (none when the check passes)
%     test_results.xml      one entry per test, JUnit XML (CI tools read it)
%     coverage/index.html   which lines of the code the tests ran - open it in
%                           a browser; coverage.xml is the same in Cobertura XML
%   The study scripts that make the results (take analysis, pitch verification,
%   display study) are run, and checked by their own self-tests, by run_all.m.

import matlab.buildtool.tasks.CodeIssuesTask
import matlab.buildtool.tasks.TestTask

plan = buildplan();
out = fullfile("results", "quality");

plan("check") = CodeIssuesTask(project_files(plan.RootFolder, "all"), ...
    ErrorThreshold=0, WarningThreshold=0, InfoThreshold=0, ...
    Results=fullfile(out, "code_issues.sarif"));
plan("check").Description = "Code Analyzer over every .m file; fail on any message";

plan("test") = TestTask("tests", ...
    SourceFiles=project_files(plan.RootFolder, "code"), ...
    TestResults=fullfile(out, "test_results.xml"), ...
    CodeCoverageResults=[fullfile(out, "coverage", "index.html"), fullfile(out, "coverage.xml")]);
plan("test").Description = "Run the unit tests in tests/, with code coverage";
plan("test").Dependencies = "check";

plan.DefaultTasks = ["check" "test"];
end

function files = project_files(root, which)
% The project's .m files: "code" = the code under test, "all" = that plus the
% tests and this build file. Generated and copied folders are left out.
f = dir(fullfile(root, "**", "*.m"));
skip = filesep + ["work" "slprj" "before"];
f = f(~contains(string({f.folder}) + filesep, skip + filesep));
files = string(fullfile({f.folder}, {f.name}))';
if which == "code"
    files = files(~startsWith(files, fullfile(root, "tests") + filesep) & ...
        files ~= fullfile(root, "buildfile.m"));
end
end
