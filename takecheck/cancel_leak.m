function [clean, info] = cancel_leak(mic, her, fs)
%CANCEL_LEAK  Take ALZONA's leak out of the singer's channel.
%   [clean, info] = cancel_leak(mic, her, fs)
%   mic   - the take's left channel: the singer, plus whatever of ALZONA's
%           voice her speaker put into the microphone and the backend did not
%           take out
%   her   - the right channel: exactly what went to the speaker
%   clean - mic with the leak taken out
%   info  - leak_share_before / leak_share_after: share of the channel's power
%           (100-4000 Hz) that is a copy of the right channel (coherence);
%           drift_share_before / drift_share_after: share of the channel's
%           power (all frequencies) that is still the leak when its level is
%           fitted afresh every 2 s - this also catches a leak that changes
%           during the take (someone moving), which the whole-take coherence
%           cannot see;
%           leak_gain, leak_delay_ms: the strongest tap of the room's filter.
%           A tap is NOT the leak's loudness: a fitted filter can ring with
%           one large tap (9.3 in the 18:05 take) while the leak it takes out
%           is only 0.5-1.3 times as loud as the right channel
%           (review/leak_gain_check.m).
%   Example:  [voice, info] = cancel_leak(x(:, 1), x(:, 2), 48000);
%
%   WHY: the backend (recordings.py, remove_leak) takes the leak out with ONE
%   gain, fitted by least squares at its measured line-up. A room is more than
%   one gain - it delays and colours the sound - so after that one gain is
%   taken out (review/leak_gain_check.m: in three takes no single gain is left
%   to remove, 0.000-0.004) more than half of the left channel is still a
%   filtered copy of ALZONA, and the pitch tracker followed her instead of the
%   singer. In the 16:00 take the backend's line-up was 19 ms off, its gain
%   came out negative and was clamped to 0: nothing was removed at all.
%   HOW: the room's filter from speaker to microphone is estimated over the
%   whole take (tfestimate = cross-spectrum / power spectrum, 171 ms windows),
%   the right channel is passed through it and subtracted. The singer's voice
%   is a different sound, not a filtered copy of the recording, so over a whole
%   take it averages out of the estimate - even singing the same notes
%   (takecheck/leak_selftest checks exactly that).

nfft = 8192;
win = hann(nfft, 'periodic');
H = tfestimate(her, mic, win, nfft / 2, nfft, fs);
% The filter's taps, from nfft/2 samples early to nfft/2 late: the backend's
% own line-up of the two channels can be a little off either way.
h = fftshift(real(ifft([H; conj(flipud(H(2:end - 1)))])));
leak = fftfilt(h, [her; zeros(nfft / 2, 1)]);
leak = leak(nfft / 2 + 1:nfft / 2 + numel(her));
clean = mic - leak;
[gain, at] = max(abs(h));
info = struct('leak_share_before', leak_share(her, mic, win, fs), ...
    'leak_share_after', leak_share(her, clean, win, fs), ...
    'drift_share_before', drift_share(mic, leak, fs), ...
    'drift_share_after', drift_share(clean, leak, fs), ...
    'leak_gain', gain, 'leak_delay_ms', 1000 * (at - nfft / 2 - 1) / fs);
end

function s = drift_share(x, leak, fs)
% Share of x's power that is still the leak, its level refitted every 2 s.
n = round(2 * fs);
nb = floor(numel(x) / n);
X = reshape(x(1:nb * n), n, nb);
L = reshape(leak(1:nb * n), n, nb);
g = sum(X .* L) ./ (sum(L .^ 2) + eps);        % least-squares level per block
s = sum(g .^ 2 .* sum(L .^ 2)) / sum(X(:) .^ 2);
end

function s = leak_share(her, x, win, fs)
% Share of x's power, 100-4000 Hz, that is linearly predictable from her.
nfft = numel(win);
[c, f] = mscohere(her, x, win, nfft / 2, nfft, fs);
p = pwelch(x, win, nfft / 2, nfft, fs);
band = f >= 100 & f <= 4000;
s = sum(c(band) .* p(band)) / sum(p(band));
end
