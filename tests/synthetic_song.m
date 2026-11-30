function [audio, notes] = synthetic_song(fs, seconds, tuningCents, harmonics)
%SYNTHETIC_SONG  A made-up two-part song whose every note is known exactly (for the tests).
%   [audio, notes] = synthetic_song(fs, seconds, tuningCents, harmonics)
%   fs          - sample rate (Hz)
%   seconds     - length of the song
%   tuningCents - how far the whole song sits from A440 equal temperament
%   harmonics   - how many harmonics each tone has (5 sounds like ALZONA's
%                 parts here; a different number makes a different "voice")
%   audio.soprano, audio.alto - each part as mono audio (column)
%   notes.soprano, notes.alto - the notes as contours.json writes them:
%                 t (start, s), d (length, s), midi, name
%   Example:  [audio, notes] = synthetic_song(48000, 16, 5, 5);
%
%   The notes are random but the same on every call (their own random stream,
%   seed 11), so a test can render the same song twice with a different tuning
%   or voice. Each note rises from silence in 15 ms and dies away in its last
%   5 ms: every note start shows in the loudness, which is what align_take
%   lines up, and no stretch of the song looks like another.

stream = RandStream('twister', Seed=11);
lowest = struct('soprano', 64, 'alto', 55);    % E4..E5 and G3..G4
for part = ["soprano" "alto"]
    t = 0;
    list = struct('t', {}, 'd', {}, 'midi', {}, 'name', {});
    while seconds - t >= 0.25
        d = min(0.25 + 0.45 * rand(stream), seconds - t);
        midi = lowest.(part) + randi(stream, 12);
        list(end + 1) = struct('t', t, 'd', d, 'midi', midi, 'name', note_name(midi)); %#ok<AGROW> how many notes fit is not known in advance
        t = t + d;
    end
    notes.(part) = list;
    audio.(part) = render(list, fs, seconds, tuningCents, harmonics);
end
end

function y = render(list, fs, seconds, tuningCents, harmonics)
% Every note of one part, each a tone starting exactly at its sample.
y = zeros(round(seconds * fs), 1);
for k = 1:numel(list)
    first = round(list(k).t * fs) + 1;
    n = round((list(k).t + list(k).d) * fs) - first + 1;   % the next note starts right after
    t = (0:n - 1)' / fs;
    hz = 440 * 2 ^ ((list(k).midi - 69) / 12 + tuningCents / 1200);
    tone = sum(sin(2 * pi * hz * t * (1:harmonics)) ./ (1:harmonics), 2);
    envelope = min(1, t / 0.015) .* min(1, (t(end) - t) / 0.005) .* (1 - 0.3 * t / t(end));
    y(first:first + n - 1) = 0.2 * envelope .* tone;
end
end

function s = note_name(midi)
% E.g. 60 -> 'C4', as contours.json names its notes.
names = ["C" "C#" "D" "D#" "E" "F" "F#" "G" "G#" "A" "A#" "B"];
s = char(names(mod(midi, 12) + 1) + string(floor(midi / 12) - 1));
end
