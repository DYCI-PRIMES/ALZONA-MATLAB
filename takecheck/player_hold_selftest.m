function T = player_hold_selftest()
%PLAYER_HOLD_SELFTEST  Prove the alignment on holds made exactly the way ALZONA's player makes them.
%   T = player_hold_selftest() writes results/player_hold_selftest.csv and stops
%   with an error if any note of the song is given an offset more than 2 ms
%   from the truth.
%   Run:  cd C:/Users/Robotics/Documents/alzona-matlab; addpath takecheck; player_hold_selftest
%
%   alignment_selftest makes a hold by inserting clean silence. The real
%   player (dycinovus/src/songs/harmonyPlayer.js) does it differently:
%     hold()   notes the song position, but the music runs on for 60 ms while
%              its gain dies away (time constant 12 ms);
%     resume() starts the music again 60 ms after it is called, from the noted
%              position, the gain rising from 0 (time constant 20 ms).
%   So the music around a hold is faded, a little of it is heard twice, and in
%   the real takes the offset jumps by only 0.11-0.25 s. The take also starts
%   with the song already under way (the player starts at the manifest's
%   lead_in), so the offset is negative. Two fake takes copy the real ones,
%   with the holds where the robot's log (static/sing_debug.log) put them:
%     like 18:05 - alto alone, offset -0.115 s; hold at 22.75 s (+0.249 s)
%     like 18:08 - soprano+alto, offset -0.127 s; two holds 30 ms apart at
%                  22.76 and 22.79 s (+0.090, +0.094 s) and one at 56.13 s (+0.111 s)
%   Noise 10 dB below the music, as in alignment_selftest. What matters is
%   the offset each NOTE gets (offset_at, as singing_check uses it), so every
%   note of every part is checked, at the time it is heard.

here = fileparts(mfilename('fullpath'));
root = fileparts(here);
songDir = fullfile(fileparts(root), 'alzona-final', 'source', 'harmony', 'isang-mundo');
fs = 48000;
P = load_parts(songDir, fs);
M = jsondecode(fileread(fullfile(songDir, 'manifest.json')));
C = jsondecode(fileread(fullfile(songDir, 'contours.json')));
rng(4);                                              % the same noise on every run

cases = struct( ...
    'name', {"like 18:05 (alto)"; "like 18:08 (soprano+alto)"}, ...
    'parts', {{'alto'}; {'soprano', 'alto'}}, ...
    'offset', {-0.115; -0.127}, ...
    'holdAt', {22.75; [22.76 22.79 56.13]}, ...
    'jump', {0.249; [0.090 0.094 0.111]});
rows = cell(numel(cases), 1);
for c = 1:numel(cases)
    k = cases(c);
    y = cellfun(@(p) P.(p).audio, k.parts, UniformOutput=false);
    n = min(cellfun(@numel, y));
    music = sum(cell2mat(cellfun(@(v) v(1:n), y, UniformOutput=false)), 2) / sqrt(numel(y));
    take = player_take(music, fs, M.lead_in, k.offset, k.holdAt, k.jump);
    A = align_take(take, music, fs);
    truth = struct('song_from', num2cell([-Inf k.holdAt]), ...
        'offset_s', num2cell(k.offset + [0 cumsum(k.jump)]));
    % Every note of every part, where it is heard.
    heard = [];
    for p = fieldnames(C)'
        heard = [heard; [C.(p{1}).notes.t]' + P.(p{1}).song_lag_s]; %#ok<AGROW>
    end
    err = arrayfun(@(t) 1000 * (offset_at(A.segments, t) - offset_at(truth, t)), heard);
    found = A.segments;
    rows{c} = struct('case', k.name, 'true_offsets_s', list(k.offset + [0 cumsum(k.jump)]), ...
        'found_offsets_s', list([found.offset_s]), ...
        'true_holds_song_s', list(k.holdAt), ...
        'found_holds_song_s', list([found(1:end - 1).song_to]), ...
        'notes', numel(heard), 'notes_offset_wrong', nnz(abs(err) > 2), ...
        'worst_note_error_ms', max(abs(err)), 'match', A.match, ...
        'min_wave_corr', min([found.wave_corr]), 'pass', all(abs(err) <= 2));
end
T = struct2table(vertcat(rows{:}));
writetable(T, fullfile(root, 'results', 'player_hold_selftest.csv'));
disp(T);
assert(all(T.pass), 'player_hold_selftest: a note was given the wrong offset');
fprintf('player_hold_selftest: every note of both fake takes got the right offset\n');
end

function s = list(v)
% Numbers as one line of text for the table, e.g. "-0.1150 0.1340".
s = string(strtrim(sprintf('%.4f ', v)));
end

function x = player_take(music, fs, leadIn, offset, holdAt, jump)
% What the player sends to the speaker: take time = song time + offset(k),
% the offset jumping by jump(k) at each hold, with harmonyPlayer.js's fades.
off = offset + [0 cumsum(jump)];
nSeg = numel(off);
tHold = [holdAt + off(1:end - 1), Inf];             % take time of each hold
tStart = [leadIn + off(1), holdAt + off(2:end)];    % take time the music (re)starts
n = round((numel(music) / fs + off(end)) * fs);
t = (0:n - 1)' / fs;
x = zeros(n, 1);
for k = 1:nSeg
    in = t >= tStart(k) & t < tHold(k) + 0.060;     % the 60 ms tail after a hold
    tt = t(in);
    g = ones(size(tt));
    after = tt >= tHold(k);
    g(after) = exp(-(tt(after) - tHold(k)) / 0.012);
    if k > 1                                        % resume() was called 60 ms earlier
        g = g .* (1 - exp(-(tt - (tStart(k) - 0.060)) / 0.020));
    end
    idx = round((tt - off(k)) * fs) + 1;            % the song's sample at each take sample
    ok = idx >= 1 & idx <= numel(music);
    seg = zeros(size(tt));
    seg(ok) = music(idx(ok));
    x(in) = x(in) + g .* seg;
end
x = x + randn(n, 1) * rms(music) * 10 ^ (-10 / 20);
end
