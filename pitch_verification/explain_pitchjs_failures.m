function T = explain_pitchjs_failures()
%EXPLAIN_PITCHJS_FAILURES  Why pitch.js goes wrong in the two ways the tests found.
%   T = explain_pitchjs_failures()
%   Run after verify_pitch_detector.m (under a minute):
%     matlab -batch "cd('C:/Users/Robotics/Documents/alzona-matlab/pitch_verification'); explain_pitchjs_failures"
%
%   pitch.js compares each 2048-sample window with itself shifted by a lag
%   (the normalised square difference function, NSDF: 1 = identical). A
%   note with period P gives a peak at lag P. pitch.js looks at lags 40-739
%   (1200 Hz down to 65 Hz) and takes the EARLIEST peak that reaches 90% of
%   the highest one. This picks one failing frame of each kind from the
%   test set, recomputes the NSDF with a MATLAB copy of detectPitch, checks
%   that the copy gives the same pitch as pitch.js itself gave for that
%   frame, and draws it:
%     search edge   a low, smooth sound (a sine below about 87 Hz) has an NSDF
%                   that is still falling from lag 0 when the search starts
%                   at lag 40. pitch.js counts that slope as a "peak", so it
%                   reports ~1200 Hz. The same happens on pink noise alone.
%                   Example: the sung frame reported at the edge with the
%                   highest true pitch, from a clean clip if there is one
%                   (both examples skip a note's first and last window).
%     octave up     in a room, echo weakens the fundamental; the peak at half
%                   the period reaches 90% of the true one and is earlier,
%                   so pitch.js reports the note an octave too high.
%                   Example: the first such frame of the room clip with most.
%   Writes results/fig_pitchjs_failures.png and
%   results/pitchjs_failure_frames.csv (the two frames, true vs reported).

cfg = live_config();
load(fullfile(cfg.root, 'work', 'frames_synthetic.mat'), 'F', 'clips');
edgeHz = cfg.range(2) * 2 ^ (-20 / 1200);
err = 1200 * log2(F.pj_hz ./ F.f0_true);
% Typical frames only: not a note's first or last window, which holds its 5 ms fade.
voiced = F.voicing == 1 & [false; F.voicing(1:end-1) == 1] & [F.voicing(2:end) == 1; false];
atEdge = voiced & F.pj_hz >= edgeHz;
clean = clips.noise(F.clip) == "none";
if any(atEdge & clean), atEdge = atEdge & clean; end
atEdge = find(atEdge);
up = voiced & abs(err - 1200) <= 100 & clips.set(F.clip) == "room";
assert(~isempty(atEdge) && any(up), 'the test set has no frame of one of the two failure kinds');
[~, i] = max(F.f0_true(atEdge));
cases = {
    "search edge", atEdge(i)
    "octave up in a room", find(up & F.clip == mode(F.clip(up)), 1)
    };

fig = figure(Visible="off", Position=[0 0 1400 460]);
theme(fig, "light");
tl = tiledlayout(fig, 1, 2, TileSpacing="compact");
rows = cell(size(cases, 1), 1);
for c = 1:size(cases, 1)
    [name, row] = cases{c, :};
    id = clips.id(F.clip(row));
    x = audioread(fullfile(cfg.root, 'test_signals', id + ".wav"));
    first = round(F.t(row) * cfg.fs) - cfg.win / 2;        % 0-based first sample of the window
    r = pitchjs_copy(x(first + 1:first + cfg.win), cfg);
    % The copy must agree with what pitch.js itself reported for this frame.
    assert(abs(1200 * log2(r.hz / F.pj_hz(row))) < 1, ...
        'MATLAB copy gives %.2f Hz, pitch.js gave %.2f Hz', r.hz, F.pj_hz(row));
    trueLag = cfg.fs / F.f0_true(row);
    rows{c} = table(name, id, F.t(row), F.f0_true(row), F.pj_hz(row), r.hz, r.clarity, ...
        trueLag, r.chosen, r.best, VariableNames=["failure" "clip" "t" "true_hz" ...
        "pitchjs_hz" "matlab_copy_hz" "clarity" "true_lag" "chosen_lag" "best_lag"]);
    draw(nexttile(tl), r, trueLag, name, F.f0_true(row), F.pj_hz(row));
end
T = vertcat(rows{:});
writetable(T, fullfile(cfg.root, 'results', 'pitchjs_failure_frames.csv'));
title(tl, "Why pitch.js went wrong: its NSDF on two failing test frames");
exportgraphics(fig, fullfile(cfg.root, 'results', 'fig_pitchjs_failures.png'), Resolution=110);
close(fig);
disp(T);
end

function r = pitchjs_copy(buf, cfg)
% detectPitch from alzona-final/dycinovus/src/pitch.js, step by step in
% MATLAB (lags counted from 0 as in JavaScript), without the noise gate -
% these frames passed it. Used only to draw the picture: every measured
% result comes from the real pitch.js.
SIZE = numel(buf);
threshold = 0.2 * max(abs(buf));                % trim near-silence at both ends
s = 0;
while s < SIZE / 2 && abs(buf(s + 1)) < threshold, s = s + 1; end
e = SIZE - 1;
while e > SIZE / 2 && abs(buf(e + 1)) < threshold, e = e - 1; end
x = buf(s + 1:e);                               % buf.slice(start, end)
n = numel(x);
nsdf = zeros(n, 1);
for lag = 0:n - 1
    a = x(1:n - lag);
    b = x(1 + lag:n);
    nsdf(lag + 1) = 2 * sum(a .* b) / sum(a .^ 2 + b .^ 2);
end
minLag = max(2, floor(cfg.fs / cfg.range(2)));
maxLag = min(n - 2, ceil(cfg.fs / cfg.range(1)));
% A "peak" is the highest point of each stretch where the NSDF is above 0,
% starting at minLag - even if the stretch began before minLag.
peaks = [];
i = minLag;
while i <= maxLag
    if nsdf(i + 1) <= 0, i = i + 1; continue; end
    at = i;
    while i <= maxLag && nsdf(i + 1) > 0
        if nsdf(i + 1) > nsdf(at + 1), at = i; end
        i = i + 1;
    end
    peaks(end + 1) = at; %#ok<AGROW>
end
[~, k] = max(nsdf(peaks + 1));
best = peaks(k);
chosen = peaks(find(nsdf(peaks + 1) >= 0.9 * nsdf(best + 1), 1));   % the earliest-peak rule
y = nsdf(chosen:chosen + 2);                    % lags chosen-1, chosen, chosen+1
a = (y(1) + y(3) - 2 * y(2)) / 2;
b = (y(3) - y(1)) / 2;
T = chosen;
if a < 0 && abs(-b / (2 * a)) < 0.5, T = chosen - b / (2 * a); end   % parabolic interpolation
r = struct('nsdf', nsdf, 'minLag', minLag, 'maxLag', maxLag, 'peaks', peaks, ...
    'best', best, 'chosen', chosen, 'hz', cfg.fs / T, 'clarity', min(1, max(0, nsdf(chosen + 1))));
end

function draw(ax, r, trueLag, name, trueHz, shownHz)
hold(ax, "on");
lags = (0:numel(r.nsdf) - 1)';
show = lags <= min(r.maxLag, max(3 * trueLag, 200));
xregion(ax, 0, r.minLag, FaceColor=[0.6 0.6 0.6], FaceAlpha=0.25, DisplayName="not searched (above 1200 Hz)");
plot(ax, lags(show), r.nsdf(show), '-', Color=[0 0 0], LineWidth=1.2, DisplayName="NSDF");
xline(ax, trueLag, "-", "true period", Color=[0.47 0.67 0.19], LineWidth=2, HandleVisibility="off");
yline(ax, 0.9 * r.nsdf(r.best + 1), ":", "90% of the highest peak", HandleVisibility="off");
p = r.peaks(r.peaks <= lags(find(show, 1, "last")));
plot(ax, p, r.nsdf(p + 1), 'o', Color=[0 0.45 0.74], DisplayName="peaks pitch.js considers");
plot(ax, r.chosen, r.nsdf(r.chosen + 1), 'o', MarkerSize=11, LineWidth=2, Color=[0.85 0.1 0.1], ...
    DisplayName="peak pitch.js chose");
xlabel(ax, "lag (samples)");
ylabel(ax, "NSDF");
ylim(ax, [-1 1.05]);
title(ax, sprintf("%s: true %.0f Hz, pitch.js said %.0f Hz", name, trueHz, shownHz));
legend(ax, Location="southwest");
grid(ax, "on");
end
