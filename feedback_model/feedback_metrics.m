function M = feedback_metrics(shown, hz, t, notes, outStates, extraDelay)
%FEEDBACK_METRICS  How calm and how right a display was on one take.
%   M = feedback_metrics(shown, hz, t, notes, outStates)
%   M = feedback_metrics(shown, hz, t, notes, outStates, extraDelay)
%   shown     - the display state per frame (feedback_reference or live_rule)
%   hz        - the pitch per frame (-1 = none): which frames were sung
%   t         - frame centre times (s, take time)
%   notes     - the truth per note (take_truth): t_take, d, verdict
%   outStates - the display's "not in tune" states: [3 4] for the model
%               (FLAT, SHARP), 5 for the live page (cream)
%   M - counts, so that takes can be pooled (pool_metrics):
%     singing_s     seconds of singing: frames with a pitch / 60
%     changes       frames on which the display changed
%     verdict_changes  changes between two verdicts (in tune / out of tune
%                   states), leaving out Silent and Listening coming and going
%     majority      per note: the state shown most during the middle of the
%                   note (20-85% of it, as the truth was judged); a tie goes
%                   to the lower state number
%     exact         per note: majority == the true verdict (FLAT must be FLAT)
%     binary        per note: in tune vs not - majority IN_TUNE for an in-tune
%                   note, any out-of-tune state for a flat or sharp one. The
%                   live page shows only green or not, so this is the fair
%                   comparison with it.
%     ttv, ttv_binary  per note: seconds from the note's start until the
%                   display first shows the true verdict (exact / binary),
%                   NaN if it never does before the note ends
%   The display of a frame appears on screen when its window ENDS (the
%   analyser holds the latest 2048 samples), 1024 samples after its centre.
%   extraDelay (s, default 0) puts every frame on screen that much later
%   still (negative: earlier) - for display_delay_check.m, which asks
%   whether a result holds when the screen is a frame or two late.

IN_TUNE = 2;
FRAME_RATE = 60;
SHOW_DELAY = 1024 / 48000;
if nargin < 6, extraDelay = 0; end
shown = shown(:);
tShow = t(:) + SHOW_DELAY + extraDelay;
isVerdict = ismember(shown, [IN_TUNE outStates]);
step = find(diff(shown) ~= 0);
M.singing_s = nnz(hz > 0) / FRAME_RATE;
M.changes = numel(step);
M.verdict_changes = nnz(isVerdict(step) & isVerdict(step + 1));

n = height(notes);
M.verdict = notes.verdict;
M.majority = NaN(n, 1);
M.ttv = NaN(n, 1);
M.ttv_binary = NaN(n, 1);
for j = 1:n
    a = notes.t_take(j);
    d = notes.d(j);
    mid = tShow >= a + 0.20 * d & tShow <= a + 0.85 * d;
    if any(mid)
        M.majority(j) = mode(shown(mid));
    end
    during = find(tShow >= a & tShow <= a + d);
    hit = during(shows(shown(during), notes.verdict(j), outStates, false));
    if ~isempty(hit), M.ttv(j) = max(0, tShow(hit(1)) - a); end
    hit = during(shows(shown(during), notes.verdict(j), outStates, true));
    if ~isempty(hit), M.ttv_binary(j) = max(0, tShow(hit(1)) - a); end
end
M.exact = shows(M.majority, M.verdict, outStates, false);
M.binary = shows(M.majority, M.verdict, outStates, true);
end

function ok = shows(state, verdict, outStates, binary)
% Does the display state show this verdict? Binary: only in tune vs not.
if binary
    ok = (verdict == 2 & state == 2) | (verdict ~= 2 & ismember(state, outStates));
else
    ok = state == verdict;
end
end
