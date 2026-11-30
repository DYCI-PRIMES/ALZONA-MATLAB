function T = pitch_resolution_check()
%PITCH_RESOLUTION_CHECK  How exactly does track_pitch measure a note we know?
%   T = pitch_resolution_check() plays 60 test notes of known pitch through
%   track_pitch at 48 kHz (the takes' rate) and writes
%   results/pitch_resolution.csv: for each note, the error in cents of
%   pitch() as it answers and after track_pitch's refinement (NaN = no frame
%   of the note passed the "clearly sung" gate). It stops with an error if any
%   measured note is more than 2 cents off, or a note above 110 Hz is missed.
%   Known limit: below about 100 Hz harmonicRatio (40 ms window) never calls a
%   frame sung, so the lowest bass notes are not measured.
%   Run:  cd C:/Users/Robotics/Documents/alzona-matlab; addpath takecheck; pitch_resolution_check
%
%   A test note: 1 s of a voice-like tone (five harmonics, falling 1/k) at a
%   random pitch between 80 and 1000 Hz (fixed seed), with noise 30 dB down.
%   The error of one note is the median over its frames, as singing_check
%   measures a note.

here = fileparts(mfilename('fullpath'));
fs = 48000;
rng(2);
hz = sort(80 * (1000 / 80) .^ rand(60, 1));
t = (0:fs - 1)' / fs;
rawErr = zeros(size(hz));
refinedErr = zeros(size(hz));
for k = 1:numel(hz)
    x = sum(sin(2 * pi * hz(k) * t * (1:5)) ./ (1:5), 2);
    x = x + randn(size(x)) * rms(x) * 10 ^ (-30 / 20);
    [~, f0, sung, f0raw] = track_pitch(x, fs);
    rawErr(k) = median(1200 * log2(f0raw(sung) / hz(k)));
    refinedErr(k) = median(1200 * log2(f0(sung) / hz(k)));
end
T = table(hz, rawErr, refinedErr, 'VariableNames', ["true_hz" "pitch_cents_error" "refined_cents_error"]);
writetable(T, fullfile(fileparts(here), 'results', 'pitch_resolution.csv'));
heard = ~isnan(refinedErr);
fprintf(['%d of %d notes measured; the lowest measured %.1f Hz, the highest missed %.1f Hz\n' ...
    'pitch() as it answers: median |error| %.2f cents, worst %.2f cents\n' ...
    'refined (track_pitch): median |error| %.2f cents, worst %.2f cents\n'], ...
    nnz(heard), numel(hz), min(hz(heard)), max([0; hz(~heard)]), ...
    median(abs(rawErr(heard))), max(abs(rawErr(heard))), ...
    median(abs(refinedErr(heard))), max(abs(refinedErr(heard))));
assert(all(heard(hz > 110)), 'pitch_resolution_check: a note above 110 Hz was not measured');
assert(max(abs(refinedErr(heard))) <= 2, 'pitch_resolution_check: a refined note is more than 2 cents off');
end
