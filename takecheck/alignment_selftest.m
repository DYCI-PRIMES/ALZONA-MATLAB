function T = alignment_selftest()
%ALIGNMENT_SELFTEST  Prove align_take finds a known delay, and a hold, in a fake take.
%   T = alignment_selftest() builds fake takes from Isang Mundo's part files -
%   so the right answer is known, because we made it - runs align_take on each
%   and writes results/alignment_selftest.csv. It stops with an error if the new
%   method misses any offset by more than 10 ms or a hold by more than 0.1 s.
%   Run:  cd C:/Users/Robotics/Documents/alzona-matlab; addpath takecheck; alignment_selftest
%
%   A fake take is what the player would send to the speaker: the parts mixed
%   with the player's gain, delayed by a known amount, plus noise only 10 dB
%   below the music (much worse than the real right channel). Three cases:
%     delay    - one delay, 0.137 s, for the whole take
%     hold     - the same delay, then the music held for 0.35 s at song time 30 s
%     one part - ALZONA plays alto only, matched against the alto alone (new)
%                and against soprano+alto (old) - why the parts sung matter
%   "old" rows are the method singing_check used before (one offset, all parts).

here = fileparts(mfilename('fullpath'));
root = fileparts(here);
songDir = fullfile(fileparts(root), 'alzona-final', 'source', 'harmony', 'isang-mundo');
fs = 48000;
P = load_parts(songDir, fs);
n = min(numel(P.soprano.audio), numel(P.alto.audio));
alto = P.alto.audio(1:n);
both = (P.soprano.audio(1:n) + alto) / sqrt(2);    % the player's gain for two parts
rng(1);                                            % the same noise on every run
delay = 0.137;
holdAt = 30; holdFor = 0.35;

rows = [];
take = fake_take(both, fs, delay, [], 0);
rows = [rows; compare("delay", "new", align_take(take, both, fs), delay, NaN)];
rows = [rows; compare("delay", "old", align_take(take, both, fs, Holds=false), delay, NaN)];

take = fake_take(both, fs, delay, holdAt, holdFor);
truth = [delay, delay + holdFor];
rows = [rows; compare("hold", "new", align_take(take, both, fs), truth, holdAt)];
rows = [rows; compare("hold", "old", align_take(take, both, fs, Holds=false), truth, holdAt)];

take = fake_take(alto, fs, delay, [], 0);
rows = [rows; compare("one part", "new (alto only)", align_take(take, alto, fs), delay, NaN)];
rows = [rows; compare("one part", "old (soprano+alto)", align_take(take, both, fs, Holds=false), delay, NaN)];

T = struct2table(rows);
writetable(T, fullfile(root, 'results', 'alignment_selftest.csv'));
disp(T);
isNew = startsWith(T.method, "new");
assert(all(T.pass(isNew)), 'alignment_selftest: the new method missed a known offset or hold');
fprintf('alignment_selftest: all %d checks of the new method passed\n', nnz(isNew));
end

function x = fake_take(music, fs, delay, holdAt, holdFor)
% The music delayed by `delay`, optionally silent for holdFor s at song time
% holdAt (then carrying on from the same place), with noise 10 dB down.
x = [zeros(round(delay * fs), 1); music];
if ~isempty(holdAt)
    cut = round((delay + holdAt) * fs);
    x = [x(1:cut); zeros(round(holdFor * fs), 1); x(cut + 1:end)];
end
x = x + randn(size(x)) * rms(music) * 10 ^ (-10 / 20);
end

function rows = compare(name, method, A, trueOffsets, trueHold)
% One row per true segment: what align_take found for it.
rows = [];
for k = 1:numel(trueOffsets)
    s = A.segments(min(k, numel(A.segments)));   % the old method has one segment
    foundHold = NaN;
    if ~isnan(trueHold) && numel(A.segments) >= 2, foundHold = A.segments(1).song_to; end
    err = 1000 * (s.offset_s - trueOffsets(k));
    ok = abs(err) <= 10 && numel(A.segments) == numel(trueOffsets);
    if ~isnan(trueHold), ok = ok && abs(foundHold - trueHold) <= 0.1; end
    rows = [rows; struct('case', string(name), 'method', string(method), 'segment', k, ...
        'true_offset_s', trueOffsets(k), 'found_offset_s', s.offset_s, 'error_ms', err, ...
        'segments_found', numel(A.segments), 'true_hold_song_s', trueHold, ...
        'found_hold_song_s', foundHold, 'match', A.match, 'wave_corr', s.wave_corr, 'pass', ok)]; %#ok<AGROW>
end
end
