function [state, dev, voiced] = feedback_reference(hz, refCents, P)
%FEEDBACK_REFERENCE  The singer's "in tune" display, frame by frame, in plain MATLAB.
%   [state, dev, voiced] = feedback_reference(hz, refCents, P)
%   hz       - the pitch heard in each frame (Hz), -1 = no pitch; one frame
%              every 1/60 s, as the live page analyses once per screen refresh
%   refCents - the reference tuning in cents vs A440 (one number, or one per
%              frame): ALZONA's measured tuning, e.g. +9.4 for Lupang Hinirang
%   P        - the display's settings (see feedback_params):
%              TOL_IN         enter IN_TUNE when |dev| <= TOL_IN (cents)
%              TOL_OUT        leave IN_TUNE only when |dev| > TOL_OUT (cents)
%              HOLD_FRAMES    a new verdict must be seen on more than this
%                             many voiced frames in a row before it is shown
%              SILENCE_FRAMES this many unvoiced frames in a row -> SILENT
%              COUNT_DOWN     optional, default false - an experiment for
%                             try_alternatives.m, NOT in the model: a frame
%                             with another verdict counts the pending one
%                             down by one instead of restarting the count
%                             (evidence capped at HOLD_FRAMES + 1)
%   state    - what the screen shows after each frame:
%              0 SILENT, 1 LISTENING, 2 IN_TUNE, 3 FLAT, 4 SHARP
%   dev      - cents from the nearest semitone of the REFERENCE tuning,
%              -50 <= dev < 50 (0 where there is no pitch)
%   voiced   - hz > 0
%   Example:  P = feedback_params(20, 30, 100, 300);
%             s = feedback_reference([-1 440 440 441 -1], 0, P);
%
%   This is the specification of the display. The Stateflow chart in
%   tuning_feedback.slx (build_feedback_model.m) is written differently - five
%   counters, one per condition - and check_model_vs_reference.m proves the two
%   agree frame for frame. This version is fast, so the parameter sweep uses it.
%
%   The rules, frame by frame:
%   1. No pitch: count it. After SILENCE_FRAMES of them in a row the screen
%      goes SILENT and the pending verdict is forgotten. Shorter gaps (a breath,
%      a consonant, a frame the detector missed) change nothing.
%   2. A pitch: this frame's verdict is IN_TUNE if |dev| <= tolerance, else
%      FLAT (dev < 0) or SHARP. The tolerance is TOL_OUT while the screen shows
%      IN_TUNE and TOL_IN otherwise: hysteresis, so a voice hovering at the edge
%      does not blink.
%   3. The verdict waits ("pending") until it has been seen on more than
%      HOLD_FRAMES voiced frames in a row; only then does the screen change.
%      Frames with no pitch neither count nor break the run.
%   4. The first voiced frame after SILENT shows LISTENING; the screen changes
%      at most once per frame.

SILENT = 0; LISTENING = 1; IN_TUNE = 2; FLAT = 3; SHARP = 4;
hz = hz(:);
n = numel(hz);
refCents = refCents(:) .* ones(n, 1);          % one reference per frame
voiced = hz > 0;
dev = zeros(n, 1);
semis = 12 * log2(hz(voiced) / 440) - refCents(voiced) / 100;   % on the reference's grid
dev(voiced) = 100 * (semis - floor(semis + 0.5));                % from its nearest semitone

countDown = isfield(P, 'COUNT_DOWN') && P.COUNT_DOWN;
state = zeros(n, 1);
shown = SILENT;
pending = 0;          % the verdict waiting to be shown (0 = none)
seen = 0;             % voiced frames in a row it has been seen
quiet = 0;            % frames in a row with no pitch
for k = 1:n
    if voiced(k)
        quiet = 0;
        tol = P.TOL_IN;
        if shown == IN_TUNE
            tol = P.TOL_OUT;          % harder to leave in-tune than to enter it
        end
        if abs(dev(k)) <= tol
            verdict = IN_TUNE;
        elseif dev(k) < 0
            verdict = FLAT;
        else
            verdict = SHARP;
        end
        if verdict == pending
            seen = seen + 1;
            if countDown
                seen = min(seen, P.HOLD_FRAMES + 1);   % capped, so contrary frames can outweigh it
            end
        elseif countDown && seen > 1
            seen = seen - 1;
        else
            pending = verdict;
            seen = 1;
        end
        % Without COUNT_DOWN, pending is always this frame's verdict here.
        if shown == SILENT
            shown = LISTENING;        % a voice: say we hear it, verdict to follow
        elseif pending ~= shown && seen > P.HOLD_FRAMES
            shown = pending;
        end
    else
        quiet = quiet + 1;
        if shown ~= SILENT && quiet >= P.SILENCE_FRAMES
            shown = SILENT;
            pending = 0;
            seen = 0;
        end
    end
    state(k) = shown;
end
end
