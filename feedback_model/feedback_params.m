function P = feedback_params(tolIn, tolOut, holdMs, silenceMs)
%FEEDBACK_PARAMS  The in-tune display's settings, with its times turned into frames.
%   P = feedback_params(tolIn, tolOut, holdMs, silenceMs)
%   tolIn     - enter IN_TUNE when |dev| <= tolIn (cents)
%   tolOut    - leave IN_TUNE only when |dev| > tolOut (cents, >= tolIn;
%               tolOut - tolIn is the hysteresis gap)
%   holdMs    - a new verdict must last this long before the screen changes
%   silenceMs - no pitch for this long -> the screen goes SILENT
%   P         - TOL_IN, TOL_OUT, HOLD_FRAMES, SILENCE_FRAMES (what the model
%               and feedback_reference use), plus HOLD_ms and SILENCE_ms
%   Example:  P = feedback_params(20, 30, 100, 300)   % HOLD_FRAMES 6, SILENCE_FRAMES 18
%
%   The live page analyses one frame per screen refresh, 60 per second, so the
%   model counts frames: 50 ms = 3 frames. Counting frames instead of comparing
%   seconds also keeps MATLAB, Simulink and JavaScript exactly in step (no
%   rounding of 0.05 vs 3 x 1/60).

FRAME_RATE = 60;
assert(tolOut >= tolIn, 'TOL_OUT (%g) must not be below TOL_IN (%g)', tolOut, tolIn);
P = struct('TOL_IN', tolIn, 'TOL_OUT', tolOut, ...
    'HOLD_FRAMES', round(holdMs * FRAME_RATE / 1000), ...
    'SILENCE_FRAMES', round(silenceMs * FRAME_RATE / 1000), ...
    'HOLD_ms', holdMs, 'SILENCE_ms', silenceMs);
assert(P.SILENCE_FRAMES >= 1, 'SILENCE must be at least one frame');
end
