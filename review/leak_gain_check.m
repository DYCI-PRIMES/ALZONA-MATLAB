function T = leak_gain_check()
%LEAK_GAIN_CHECK  Reviewer's check: how loud was ALZONA's leak really, in each take?
%   T = leak_gain_check() writes review/results/leak_gain_check.csv.
%   Run:  cd C:/Users/Robotics/Documents/alzona-matlab/review; leak_gain_check
%
%   The take analysis reports cancel_leak's leak_gain - the single largest tap
%   of the fitted room filter - as "the leak was up to 9.3 times louder than
%   ALZONA's output". One tap of a filter is not a loudness: a filter fitted
%   from the data can have a large, ringing tap where the music has little
%   energy. Three figures per take, all over the whole take:
%     max_tap          - cancel_leak's leak_gain (what was reported)
%     loudness_ratio   - rms of the leak cancel_leak took out / rms of the
%                        right channel: how loud the leak really was
%     one_gain_left    - the least-squares single gain of the right channel
%                        still in the saved left channel (the backend removes
%                        one gain, clamped at 1; what it left behind)

here = fileparts(mfilename('fullpath'));
root = fileparts(here);
addpath(fullfile(root, 'takecheck'));
wavs = dir(fullfile(fileparts(root), 'alzona-final', 'recordings', 'analysis', '*.wav'));
rows = cell(numel(wavs), 1);
for k = 1:numel(wavs)
    [x, fs] = audioread(fullfile(wavs(k).folder, wavs(k).name));
    mic = x(:, 1);
    her = x(:, 2);
    [clean, info] = cancel_leak(mic, her, fs);
    leak = mic - clean;
    rows{k} = struct('take', string(wavs(k).name(1:19)), 'max_tap', info.leak_gain, ...
        'max_tap_delay_ms', info.leak_delay_ms, 'loudness_ratio', rms(leak) / rms(her), ...
        'one_gain_left', (mic' * her) / (her' * her), ...
        'leak_share_before', info.leak_share_before, 'leak_share_after', info.leak_share_after);
end
T = struct2table(vertcat(rows{:}));
outDir = fullfile(here, 'results');
if ~exist(outDir, 'dir'), mkdir(outDir); end
writetable(T, fullfile(outDir, 'leak_gain_check.csv'));
disp(T);
end
