function shown = live_rule(hz)
%LIVE_RULE  What the live page shows the singer today, frame by frame.
%   shown = live_rule(hz)
%   hz    - the pitch heard in each frame (Hz), -1 = no pitch
%   shown - 0 = no pitch yet (grey note name), 2 = in tune (green),
%           5 = not in tune (cream). The page has no flat/sharp and no
%           "listening": the note name is simply green or not.
%   Example:  live_rule([-1 440 452 -1])   % -> 0 2 5 5
%
%   Copied from dycinovus/src/Sing.jsx (~line 688) and pitch.js noteLabel():
%   - a frame with no pitch keeps the LAST pitch on screen: Sing.jsx then only
%     sets clarity to 0 (setPitch(p => ({...p, clarity: 0}))), hz stays;
%   - cents = Math.round((midi - Math.round(midi)) * 100), midi from A440
%     equal temperament: whole cents, JavaScript rounding (halves go up);
%   - in tune when |cents| <= 15, judged afresh every frame, no smoothing.

NONE = 0; GREEN = 2; CREAM = 5;
last = hz(:);
last(last <= 0) = NaN;
last = fillmissing(last, 'previous');          % the pitch still on screen
midi = 69 + 12 * log2(last / 440);
cents = js_round((midi - js_round(midi)) * 100);
shown = repmat(CREAM, numel(last), 1);
shown(abs(cents) <= 15) = GREEN;
shown(isnan(last)) = NONE;
end

function y = js_round(x)
% JavaScript's Math.round: halves go up (MATLAB's round takes them away from 0).
y = floor(x + 0.5);
end
