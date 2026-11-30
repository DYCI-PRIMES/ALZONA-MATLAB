function A = align_take(her, mix, fs, opts)
%ALIGN_TAKE  Find where the song sits in a take, hold by hold.
%   A = align_take(her, mix, fs) lines up HER - the take's right channel,
%   ALZONA's harmony exactly as it went to the speaker - with MIX, the sum of
%   the part recordings she played (same sample rate fs).
%   A = align_take(..., Holds=false) assumes ONE offset for the whole take, to
%   the nearest 10 ms: the method singing_check used before, kept to compare.
%   A = align_take(..., Parts={y1, y2}) also lines up each part on its own, to
%   prove the parts agree with each other (A.part_offsets_ms, should be ~0).
%
%   Why holds matter: the robot's player (harmonyPlayer.js) waits for the
%   singer. hold() freezes the music, resume() starts it again from the same
%   place, so everything after a hold lands later in the take. A take is
%   therefore a chain of segments:   take time = song time + offset(k).
%
%   1. Coarse - the "loudness rises" of the take against those of the mix
%      (10 ms frames), in 6 s windows every 1 s: how well each window matches
%      at every offset within 8 s of the whole-take best.
%   2. Path - the chain of offsets that matches best overall, where the offset
%      may only stay or jump LATER (a hold) and each jump costs a penalty.
%      Dynamic programming (Viterbi) finds it, so one window that happens to
%      look like a repeated phrase cannot pull the answer away.
%   3. Fine - each segment's offset to the sample, by cross-correlating the
%      waveforms: her channel IS the part files, so they match sample for sample.
%   4. Hold - where the take stops agreeing with one offset and starts agreeing
%      with the next (20 ms steps).
%
%   A.segments(k) : song_from, song_to (song s), offset_s, take_from, take_to
%                   (take s), env_match (envelope agreement, 1 = identical) and
%                   wave_corr (waveform agreement at the found offset)
%   A.match       : envelope agreement over the whole take (comparable between
%                   the old and the new method)
%   A.local       : the window-by-window best offsets, for the picture
%   Example:  A = align_take(x(:, 2), mix, 48000);

arguments
    her (:, 1) double
    mix (:, 1) double
    fs (1, 1) double {mustBePositive}
    opts.Holds (1, 1) logical = true
    opts.Parts cell = {}
end

hop = round(0.010 * fs);
envHer = onset_env(her, hop);
envMix = onset_env(mix, hop);
[c, lags] = xcorr(envHer, envMix);
[cBest, i] = max(c);
wholeLag = lags(i);                          % frames: take = song + lag

if ~opts.Holds
    A.match = cBest / (norm(envHer) * norm(envMix) + eps);
    A.segments = segment(-Inf, Inf, wholeLag * hop / fs, -Inf, Inf, A.match, NaN);
    A.local = [];
    A.part_offsets_ms = [];
    return
end

%% 1. Coarse: every 6 s window against every offset
win = 600;                                   % 6 s of 10 ms frames
step = 100;                                  % a new window every 1 s
lagGrid = (wholeLag - 800:wholeLag + 800)';  % +-8 s
starts = (1:step:numel(envHer) - win + 1)';
score = window_scores(envHer, envMix, starts, win, lagGrid);
centre = (starts + win / 2 - 1) * hop / fs;  % window centres, take seconds

%% 2. Path: stay, or jump later (a hold) at a cost
jumpCost = 2;     % a hold has to win back about four windows' worth of match
minJump = 3;      % frames: an offset change under 30 ms is not a hold
path = best_path(score, jumpCost, minJump);
pathLag = lagGrid(path);
first = [1; find(diff(pathLag) ~= 0) + 1];   % first window of each segment
last = [first(2:end) - 1; numel(starts)];
nSeg = numel(first);

%% 3. Fine: each segment's offset to the sample
takeEnd = numel(her) / fs;
off = zeros(nSeg, 1);
wc = zeros(nSeg, 1);
for k = 1:nSeg
    % Stay 1 s inside the windows that chose this offset, clear of the holds.
    t1 = centre(first(k)) + 1;  if k == 1, t1 = 0; end
    t2 = centre(last(k)) - 1;   if k == nSeg, t2 = takeEnd; end
    if t2 - t1 < 3, t1 = (t1 + t2) / 2 - 1.5; t2 = t1 + 3; end
    [off(k), wc(k)] = wave_offset(her, mix, fs, [t1 t2], pathLag(first(k)) * hop / fs);
end

%% 4. Holds: where one offset stops fitting and the next starts
songFrom = -Inf(nSeg, 1); songTo = Inf(nSeg, 1);
takeFrom = -Inf(nSeg, 1); takeTo = Inf(nSeg, 1);
for k = 1:nSeg - 1
    T = hold_time(her, mix, fs, [centre(last(k)) - 2, centre(first(k + 1)) + 2], off(k), off(k + 1));
    songTo(k) = T - off(k);                  % the song position where she held
    songFrom(k + 1) = songTo(k);             % ...and resumed from
    takeTo(k) = T;
    takeFrom(k + 1) = songTo(k) + off(k + 1);
end

%% How well the whole take agrees, segment by segment
tFrame = ((1:numel(envHer))' - 0.5) * hop / fs;
pred = zeros(size(envHer));
for k = 1:nSeg
    in = tFrame >= takeFrom(k) & tFrame < takeTo(k);
    songFrame = find(in) - round(off(k) * fs / hop);
    pred(in) = slice(envMix, songFrame);
end
A.match = envHer' * pred / (norm(envHer) * norm(envMix) + eps);
segs = cell(nSeg, 1);
for k = 1:nSeg
    in = tFrame >= takeFrom(k) & tFrame < takeTo(k);
    em = envHer(in)' * pred(in) / (norm(envHer(in)) * norm(pred(in)) + eps);
    segs{k} = segment(songFrom(k), songTo(k), off(k), takeFrom(k), takeTo(k), em, wc(k));
end
A.segments = [segs{:}];
[~, best] = max(min(takeTo, takeEnd) - max(takeFrom, 0));
[peak, bestCol] = max(score, [], 2);
A.local = struct('t', centre, 'best_offset_s', lagGrid(bestCol) * hop / fs, ...
    'peak', peak, 'path_offset_s', pathLag * hop / fs);

%% Each part on its own, over the longest segment
A.part_offsets_ms = zeros(1, numel(opts.Parts));
range = [max(takeFrom(best), 0) + 0.5, min(takeTo(best), takeEnd) - 0.5];
for p = 1:numel(opts.Parts)
    A.part_offsets_ms(p) = 1000 * (wave_offset(her, opts.Parts{p}(:), fs, range, off(best)) - off(best));
end
end

function env = onset_env(s, hop)
% Loudness rises every 10 ms - the shape of the notes' starts, which the take
% and the part files share whatever the gain or the room did to them.
n = floor(numel(s) / hop);
fr = reshape(s(1:n * hop), hop, n);
r = log(1e-4 + sqrt(mean(fr .^ 2, 1)));
env = max(0, diff([r(1) r]));
env = env(:) - mean(env);
end

function score = window_scores(envHer, envMix, starts, win, lagGrid)
% score(w, j): normalised correlation of take window w with the mix placed at
% offset lagGrid(j) (take frame = song frame + lag).
lo = min(lagGrid); hi = max(lagGrid);
score = zeros(numel(starts), numel(lagGrid));
for w = 1:numel(starts)
    a = starts(w);
    seg = envHer(a:a + win - 1);
    chunk = slice(envMix, (a - hi:a - lo + win - 1)');   % every song frame needed
    num = conv(chunk, flipud(seg), 'valid');             % j -> lag hi - j + 1
    energy = movsum(chunk .^ 2, [0 win - 1]);
    energy = energy(1:numel(num));
    s = num ./ (norm(seg) * sqrt(energy) + eps);
    score(w, :) = flipud(s)';                             % ascending lag
end
end

function path = best_path(score, jumpCost, minJump)
% Viterbi: the column (offset) for every row (window) with the highest total
% score, where moving to a later offset costs jumpCost and earlier is not allowed.
[nW, nL] = size(score);
total = score(1, :);
from = repmat(1:nL, nW, 1);
for w = 2:nW
    newTotal = total;                        % staying costs nothing
    bestLow = -Inf; bestLowAt = 0;
    for j = minJump + 1:nL
        if total(j - minJump) > bestLow       % best offset at least minJump lower
            bestLow = total(j - minJump); bestLowAt = j - minJump;
        end
        if bestLow - jumpCost > newTotal(j)
            newTotal(j) = bestLow - jumpCost;
            from(w, j) = bestLowAt;
        end
    end
    total = newTotal + score(w, :);
end
path = zeros(nW, 1);
[~, path(nW)] = max(total);
for w = nW:-1:2
    path(w - 1) = from(w, path(w));
end
end

function [offset, corr] = wave_offset(her, ref, fs, range, guess)
% The offset to the sample (take = song + offset) within 30 ms of guess.
reach = round(0.030 * fs);
a = max(1, round(range(1) * fs) + 1);
b = min(numel(her), round(range(2) * fs));
g = round(guess * fs);
x = her(a:b);
y = slice(ref, (a:b)' - g);
[r, k] = xcorr(x, y, reach);                 % r(k) = sum x(n+k) y(n)
[best, i] = max(r);
offset = (g + k(i)) / fs;
corr = best / (norm(x) * norm(y) + eps);
end

function T = hold_time(her, mix, fs, range, o1, o2)
% Take time where the take stops agreeing with offset o1 and starts agreeing
% with o2: the end of the run of 20 ms frames that favour o1.
n = round(0.020 * fs);
a = max(1, round(range(1) * fs) + 1);
b = min(numel(her), round(range(2) * fs));
nf = floor((b - a + 1) / n);
idx = a + (0:nf * n - 1)';
x = reshape(her(idx), n, nf);
m1 = reshape(slice(mix, idx - round(o1 * fs)), n, nf);
m2 = reshape(slice(mix, idx - round(o2 * fs)), n, nf);
[~, lastFirst] = max(cumsum(frame_corr(x, m1) - frame_corr(x, m2)));
T = (a - 1 + lastFirst * n) / fs;
end

function c = frame_corr(x, m)
% Normalised correlation of every column of x with the same column of m.
c = sum(x .* m) ./ (sqrt(sum(x .^ 2) .* sum(m .^ 2)) + eps);
end

function v = slice(x, idx)
% x(idx), with zeros where idx falls outside x.
v = zeros(size(idx));
ok = idx >= 1 & idx <= numel(x);
v(ok) = x(idx(ok));
end

function s = segment(songFrom, songTo, offset, takeFrom, takeTo, envMatch, waveCorr)
s = struct('song_from', songFrom, 'song_to', songTo, 'offset_s', offset, ...
    'take_from', takeFrom, 'take_to', takeTo, 'env_match', envMatch, 'wave_corr', waveCorr);
end
