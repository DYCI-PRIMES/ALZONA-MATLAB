function cases = display_cases()
%DISPLAY_CASES  Hand-made frame sequences, and the screen states the display's rules demand for them.
%   cases = display_cases()
%   cases(k).name     - what the case shows
%   cases(k).hz       - one pitch per frame (1/60 s), -1 = no pitch (column)
%   cases(k).ref      - the reference tuning, cents vs A440
%   cases(k).P        - the display's settings (feedback_params)
%   cases(k).expected - the state after each frame: 0 SILENT, 1 LISTENING,
%                       2 IN_TUNE, 3 FLAT, 4 SHARP (column)
%   Used by FeedbackReferenceTest (feedback_reference.m, the plain-MATLAB
%   display) and FeedbackModelTest (the Stateflow chart in tuning_feedback.slx):
%   both must give exactly these states. The expected states were worked out
%   by hand from the rules in feedback_reference.m's help, frame by frame.
%   Each pitch is written as its deviation in cents from a semitone of the
%   reference (from_dev), so each frame's verdict can be read straight off;
%   no deviation sits on a tolerance, so rounding cannot tip a frame.

N = NaN;      % a frame with no pitch
cases = [
    one_case("the first voice shows LISTENING, then the verdict", ...
        feedback_params(15, 15, 0, 300), [N N 0 0 0], [0 0 1 2 2])
    one_case("a new verdict must last MORE than HOLD frames (3 here)", ...
        feedback_params(15, 15, 50, 300), [0 0 0 0, -30 -30 -30, 0, -30 -30 -30 -30], ...
        [1 1 1 2, 2 2 2, 2, 2 2 2 3])
    one_case("hysteresis, sharp side: in within 10 c, out only past 20 c", ...
        feedback_params(10, 20, 0, 300), [0 0 15 15 25 15 15 5], [1 2 2 2 4 4 4 2])
    one_case("hysteresis, flat side: -15 c is flat on the way in, in tune on the way out", ...
        feedback_params(10, 20, 0, 300), [-15 -15 0 -15 -15 -25], [1 3 2 2 2 3])
    one_case("flat, sharp, and straight from one to the other (on C4)", ...
        feedback_params(15, 15, 0, 300), [-30 -30 30 30 -30], [1 3 4 4 3], 0, 60)
    one_case("17 quiet frames change nothing; the 18th (300 ms) clears the screen", ...
        feedback_params(15, 15, 0, 300), [0 0, NaN(1, 17), 0, NaN(1, 18), 0 0], ...
        [1 2, 2 * ones(1, 17), 2, 2 * ones(1, 17), 0, 1 2])
    one_case("frames with no pitch neither count nor break the run toward a verdict", ...
        feedback_params(15, 15, 50, 300), [0 N 0 N 0 N 0], [1 1 1 1 1 1 2])
    one_case("silence forgets a verdict that was still waiting", ...
        feedback_params(15, 15, 50, 100), [0 0 0 0, -30 -30, NaN(1, 6), -30 -30 -30 -30], ...
        [1 1 1 2, 2 2, 2 2 2 2 2 0, 1 1 1 3])
    one_case("the reference moves the grid: A440 itself is 20.9 c sharp of a -20.9 c reference", ...
        feedback_params(15, 15, 0, 300), [20.9 20.9 20.9 0 0], [1 4 4 2 2], -20.9)
    one_case("a quarter tone off reads as the NEARER note: +49 c sharp, +51 c = -49 c flat", ...
        feedback_params(15, 15, 0, 300), [49 49 51 51], [1 4 3 3])
    ];
end

function c = one_case(name, P, devCents, expected, ref, midi)
% A case from deviations (cents from the reference's semitone; NaN = no pitch).
if nargin < 5, ref = 0; end
if nargin < 6, midi = 69; end      % A4; any note gives the same deviations
c = struct('name', name, 'hz', from_dev(devCents, ref, midi), 'ref', ref, 'P', P, ...
    'expected', expected(:));
assert(numel(c.hz) == numel(c.expected), 'case "%s": one expected state per frame', name);
end

function hz = from_dev(devCents, ref, midi)
% The pitch that is devCents from the note midi on the grid of the reference.
hz = 440 * 2 .^ ((midi - 69) / 12 + (ref + devCents(:)) / 1200);
hz(isnan(devCents)) = -1;
end
