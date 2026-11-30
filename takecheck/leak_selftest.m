function T = leak_selftest()
%LEAK_SELFTEST  Prove cancel_leak takes ALZONA out and leaves the singer alone.
%   T = leak_selftest() builds fake singer channels from Isang Mundo's part
%   files - so we know exactly what the "singer" sang - and writes
%   results/leak_selftest.csv. It stops with an error if, after cancel_leak,
%   more than 5% of the channel is still leak, the singer's notes move by more
%   than 3 cents (median), or fewer than 90% of their notes are measured.
%   Run:  cd C:/Users/Robotics/Documents/alzona-matlab; addpath takecheck; leak_selftest
%
%   The singer: a real recorded voice turned into a different performance -
%   the part file played 0.29% fast, so 5 cents sharp and drifting out of step
%   with ALZONA's copy: the same notes, never the same waveform.
%   The leak: ALZONA through a made-up room (3x louder than the digital
%   harmony, 0.2 ms late, plus an echo 15 ms later), then the backend's own
%   one-gain removal (recordings.py, remove_leak) exactly as it runs.
%   Cases, like the real takes:
%     unison  - singer on soprano, ALZONA plays soprano+alto (16:00, 18:08)
%     harmony - singer on alto, ALZONA plays soprano only
%   Each channel's pitch on every note is compared with the singer alone; the
%   channel as saved and the cleaned one get the same test ("check"), only the
%   cleaned one has to pass it.

here = fileparts(mfilename('fullpath'));
root = fileparts(here);
songDir = fullfile(fileparts(root), 'alzona-final', 'source', 'harmony', 'isang-mundo');
fs = 48000;
P = load_parts(songDir, fs);
C = jsondecode(fileread(fullfile(songDir, 'contours.json')));
rng(3);
T = [one_case("unison", P.soprano.audio, C.soprano.notes, (P.soprano.audio + P.alto.audio) / sqrt(2), fs);
     one_case("harmony", P.alto.audio, C.alto.notes, P.soprano.audio, fs)];
writetable(T, fullfile(root, 'results', 'leak_selftest.csv'));
disp(T);
assert(all(T.check(T.channel == "after cancel_leak") == "pass"), ...
    'leak_selftest: cancel_leak failed a check');
fprintf('leak_selftest: cancel_leak passed both cases\n');
end

function T = one_case(name, voicePart, notes, alzona, fs)
sharp = 2 ^ (5 / 1200);                              % 5 cents
singer = resample(voicePart, 10000, round(10000 * sharp));   % plays 0.29% fast
n = min(numel(singer), numel(alzona));
singer = singer(1:n);
her = alzona(1:n);
room = 3 * delayed(her, 10) + 1.2 * delayed(her, 720);
mic = singer + room + randn(n, 1) * rms(singer) * 10 ^ (-40 / 20);
level = min(max((mic' * her) / (her' * her), 0), 1);   % recordings.py remove_leak
mic = mic - level * her;
[clean, info] = cancel_leak(mic, her, fs);

channels = {singer, mic, clean};
labels = ["singer alone", "left as the backend saves it", "after cancel_leak"];
share = [NaN, info.leak_share_before, info.leak_share_after];
cents = zeros(numel(notes), 3);
for c = 1:3
    [t, f0, sung] = track_pitch(channels{c}, fs);
    for k = 1:numel(notes)
        a = (notes(k).t + 0.20 * notes(k).d) / sharp;  % the singer runs fast
        b = (notes(k).t + 0.85 * notes(k).d) / sharp;
        s = sung_note(t, f0, sung, a, b, 440 * 2 ^ ((notes(k).midi - 69) / 12));
        cents(k, c) = s.cents;
    end
end
rows = cell(3, 1);
for c = 1:3
    both = ~isnan(cents(:, c)) & ~isnan(cents(:, 1));
    moved = median(abs(cents(both, c) - cents(both, 1)));
    measured = nnz(~isnan(cents(:, c)));
    check = "reference";
    if c > 1                % the same test for the channel before and after
        good = share(c) <= 0.05 && moved <= 3 && measured >= 0.9 * nnz(~isnan(cents(:, 1)));
        check = "fail";
        if good, check = "pass"; end
    end
    rows{c} = struct('case', name, 'channel', labels(c), 'leak_share', share(c), ...
        'notes', numel(notes), 'notes_measured', measured, ...
        'singer_tuning_cents', median(cents(:, c), 'omitnan'), ...
        'median_note_moved_cents', moved, 'check', check);
end
T = struct2table(vertcat(rows{:}));
end

function y = delayed(x, d)
% x, d samples later, same length.
y = [zeros(d, 1); x(1:end - d)];
end
