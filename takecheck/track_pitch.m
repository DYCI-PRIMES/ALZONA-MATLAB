function [t, f0, sung, f0raw] = track_pitch(x, fs)
%TRACK_PITCH  One pitch every 10 ms, and which of those frames are clearly sung.
%   [t, f0, sung, f0raw] = track_pitch(x, fs)
%   t     - frame centres, seconds from the start of x
%   f0    - pitch in Hz: Audio Toolbox pitch (NCF method, 40 ms window),
%           refined between samples (see below)
%   sung  - true where the frame is a sung note, not breath, a consonant or the
%           room: strongly harmonic (harmonicRatio > 0.75) AND loud (above 15%
%           of the take's loud level, the 95th percentile)
%   f0raw - pitch() exactly as it answered, before refining
%   Used on both channels of a take (singer = left, ALZONA = right) and on the
%   part files. takecheck/pitch_resolution_check tests it on known tones.
%   Example:  [t, f0, sung] = track_pitch(x(:, 1), 48000);
%
%   WHY refine: pitch() answers a whole number of samples per period (fs/f0 is
%   always an integer). At 48 kHz that is a 9-cent step at middle C and a
%   19-cent step at C5 - too coarse to judge a 15-cent rule. So each frame gets
%   a parabola through its autocorrelation at the periods around pitch()'s
%   answer, and the top of the parabola is the period, between samples - the
%   same trick the browser's pitch.js uses.

win = round(0.040 * fs);
hop = round(0.010 * fs);
ov = win - hop;
[f0raw, loc] = pitch(x, fs, Range=[70 1100], WindowLength=win, ...
    OverlapLength=ov, Method="NCF", MedianFilterLength=3);
hr = harmonicRatio(x, fs, Window=hamming(win, "periodic"), OverlapLength=ov);
n = min(numel(f0raw), numel(hr));
f0raw = f0raw(1:n); hr = hr(1:n); loc = loc(1:n);
t = (loc - win / 2) / fs;                  % loc is each frame's last sample
level = sqrt(movmean(x .^ 2, win));
r = level(max(1, round(loc - win / 2)));
loud = r > 0.15 * prctile(r(r > 0), 95);
sung = hr > 0.75 & loud;

f0 = f0raw;
for i = 1:n
    frame = x(loc(i) - win + 1:loc(i));
    lags = round(fs / f0raw(i)) + (-2:2);
    ac = zeros(1, 5);
    for k = 1:5
        a = frame(1:end - lags(k));
        b = frame(1 + lags(k):end);
        ac(k) = (a' * b) / sqrt((a' * a) * (b' * b) + eps);
    end
    [~, m] = max(ac(2:4));                 % the peak, with a neighbour each side
    m = m + 1;
    curve = ac(m - 1) - 2 * ac(m) + ac(m + 1);
    if curve < 0                           % a real top, not a slope
        shift = 0.5 * (ac(m - 1) - ac(m + 1)) / curve;
        if abs(shift) <= 1
            f0(i) = fs / (lags(m) + shift);
        end
    end
end
end
