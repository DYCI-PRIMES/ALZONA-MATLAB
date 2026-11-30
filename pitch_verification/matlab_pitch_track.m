function M = matlab_pitch_track(x, cfg, methods)
%MATLAB_PITCH_TRACK  MATLAB's pitch() on the same frames the live page analyses.
%   M = matlab_pitch_track(x, cfg)            all of cfg.matlabMethods
%   M = matlab_pitch_track(x, cfg, methods)   e.g. "NCF"
%   x is mono audio at cfg.fs. M has one row per frame: t (window centre, s),
%   one column of f0 (Hz) per method, and hr (harmonicRatio of the frame).
%
%   Matched to pitch.js as far as pitch() allows: the same 2048-sample window
%   and 800-sample hop (so the very same frames - checked against the runner's
%   clock by the callers), the same 65-1200 Hz search range, and no median
%   smoothing (pitch.js judges every frame on its own). Not matched: pitch()
%   has no noise gate and always returns a pitch, so the voicing decision is
%   made separately from harmonicRatio on the same frames (cfg.hrVoiced).

if nargin < 3, methods = cfg.matlabMethods; end
overlap = cfg.win - cfg.hop;
M = table();
for m = string(methods)
    [f0, loc] = pitch(x, cfg.fs, Method=m, Range=cfg.range, WindowLength=cfg.win, ...
        OverlapLength=overlap, MedianFilterLength=1);
    M.(m) = f0;
end
M = addvars(M, (loc - cfg.win / 2) / cfg.fs, Before=1, NewVariableNames="t");  % loc = last sample of the window
M.hr = harmonicRatio(x, cfg.fs, Window=hamming(cfg.win, "periodic"), OverlapLength=overlap);
end
