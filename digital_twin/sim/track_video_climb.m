function R = track_video_climb(opts)
%TRACK_VIDEO_CLIMB  What the climb ("bow") REALLY did in the phone video of 27 Nov 14:13, while its encoder was dead.
%   R = track_video_climb()        everything with the defaults (about 4 min). Writes
%                                    results/video_frames.png      contact sheet, one frame every 0.5 s
%                                    results/video_climb_track.png the measurement, next to the telemetry
%                                    results/video_climb_track.csv one row per video frame
%                                    results/video_climb_events.csv the events of each bow
%   R = track_video_climb(opts)    opts is a struct; any field you leave out keeps its default
%
%   WHY
%     On 27 Nov 2026 the climb encoder counted nothing: climbCnt is 0 in every
%     telemetry line, and each bow stopped after ~2 s with "no encoder count
%     at all" (firmware 0079d570 line 920). So the robot itself could not say
%     whether the bow moved. The team filmed two bows (the Climb button,
%     ~14:13, firmware 0079d570). This script measures the bow in the video.
%
%   HOW (plain image measurement; nothing about the robot is assumed)
%     1. VIDEO. VideoReader reads the frames and their time stamps. The video
%        is only DATA: nothing in it is ever run.
%     2. CAMERA SHAKE. The phone was held by hand, so the whole picture moves.
%        The poster behind the robot is flat and does not move: ~500 corners
%        on it are tracked (KLT point tracker) and every frame gets the
%        projective transform that puts the poster back where it was in
%        frame 1. All positions below are in these "poster pixels" (pixels
%        of frame 1).
%     3. THE ROBOT. Corners on the head and on the jacket ("torso") are
%        tracked the same way, moved into poster pixels, and each part gets
%        ONE similarity per frame (shift + turn + size, fitted with RANSAC):
%        how far it moved and how much it turned since frame 1 (at rest).
%     4. EVENTS. The head's turn (deg) shows each bow clearly. For each bow:
%        motion start (the first frame above the noise), 10/50/90 % of the
%        rise, when it settled, where the way back starts and ends, the speed,
%        and whether it sagged while the motor was off.
%     5. SYNC. The phone's clock is ~3.5 min ahead of the PC, so its file name
%        only says roughly when it was filmed (it picks WHICH telemetry runs).
%        The telemetry (pc_time of each T line, every 50 ms) says when the
%        BOTTOM switch opened (sw 2 -> 0). Each bow's motion start is matched
%        to its run's BOTTOM release; the offset (PC time - video time) is the
%        mean over the bows, and how much the bows disagree is the sync error.
%        CROSS-CHECK: the switch opens after a little TRAVEL, so a bow that
%        creeps off slowly opens it later after its motion start than one
%        that jumps. switchSync also matches the release to 10 % of each
%        bow's rise (R.sync.switch*, and R.sync.levels for 5-30 %); the
%        difference between the two syncs is the honest sync uncertainty.
%
%   WHAT THE NUMBERS MEAN (and what they do not)
%     head_turn_deg  the head's turn IN THE PICTURE, + = clockwise on screen =
%                    the face (right) goes down = the bow. If the bow's axis
%                    is tilted by a from the camera's line of sight, the real
%                    turn is about head_turn / cos(a) (bigger): 1.5 % more at
%                    10 deg, 6 % at 20 deg, 15 % at 30 deg. The camera looked
%                    roughly along that axis (the ring on the side of the head
%                    looks nearly round), so this is close to the real bow.
%     *_dx_px/_dy_px poster pixels of frame 1, + = right / down. They are NOT
%                    centimetres: no known length is in the picture, and the
%                    robot is nearer the phone than the poster.
%     torso_*        the jacket. It moves a little with the phone (parallax: it
%                    is nearer than the poster), so its slow drift is the
%                    method's noise floor for positions.
%     Rolling shutter: a phone reads its rows over ~20-30 ms; at the bow's
%     fastest (~14 deg/s) that skews the head by well under 0.5 deg mid-move
%     and does not matter at rest.
%
%   WHAT IT FOUND (first run, 27 Nov 2026; the numbers are printed again
%   on every run)
%     - The video is the bows of 14:13:18.958 (A) and 14:13:27.801 (B),
%       firmware 0079d570; the 14:12:25/33 pair does not fit (1.2 s off).
%     - BOTH bows moved: the head turned 4.85 / 4.66 deg (to 4.85 / 4.80 deg,
%       the same end both times) while climbCnt stayed 0. So "no encoder
%       count at all" was the ENCODER (signal/cable), not a jammed bow.
%     - The motor cut at 2.03 s did not let it sag: it held within 0.1 deg
%       until the way back was typed ~3 s later.
%     - Rise 10-90 % in 0.74-0.75 s (~5 deg/s, peaks ~11 deg/s), in two
%       strokes at the same -35 % push (to ~3 deg, back 0.2-0.6 deg, then
%       to the end), then it rings at ~3 Hz (+/-0.3 deg) for ~0.5 s: a
%       springy drive. Way back in ~0.8 s (peaks 11-14 deg/s), starting
%       ~0.5 s after the command.
%     - Only the head (and neck) turns, about a point at chest height;
%       the jacket hardly moves.
%
%   OPTIONS (fields of opts)
%     videoFile       data/video/Video_20261127_141652_495.mp4
%     telemetryFile   data/telemetry_2026-11-27_snapshot.csv (robot_link's
%                     static/telemetry.csv: "pc_time,<T line without T,>")
%     logFile         alzona-final/static/arduino.log ('' = do not read it):
%                     only for the typed commands after the telemetry ends
%     resultsDir      digital_twin/results
%     phoneAhead_s    210       the phone clock minus the PC clock (about 3.5 min);
%                               only used to pick the candidate runs
%     priorWindow_s   90        how far off that guess may be
%     headPoly, torsoPoly       the two regions in frame 1 (x, y pixel corners)
%     posterMinX      185       poster corners only right of this x (left of it:
%                               a glass case and lights at another depth)
%     robotMargin_px  45        poster corners stay this far from the robot
%     contactStep_s   0.5       contact sheet: one frame every this many seconds
%     writeFiles      true      false = only return R
%     syncAnchor      "start"   what the BOTTOM release is matched to:
%                               "start"  = each bow's motion start (the first
%                                          frame above the noise)
%                               "switch" = the moment each bow has done
%                                          switchFrac of its rise (the switch
%                                          is a POSITION: it opens after the
%                                          same small travel every time).
%                               Both are always computed (R.sync); see SYNC above.
%     switchFrac      0.10      the "switch" level, a fraction of the rise (an
%                               assumption; R.sync.levels shows 5-30 %)
%
%   R (struct)
%     R.t_s                 video time of each frame, s
%     R.pc_s                its PC time (posix seconds); R.pcTime as datetime
%     R.head, R.torso       turn_deg, dx_px, dy_px, n (points), rmse_px, S (similarities)
%     R.headTurnSpeed       deg/s (5-frame smoothing)
%     R.poster              n, rmse_px of the camera-shake fit
%     R.episodes            one struct per bow seen in the video (times in video s)
%     R.runs                the telemetry runs the bows were matched to
%     R.sync                offset_s (PC = video + offset, posix s), videoStart (datetime),
%                           halfSpread_s, phoneAhead_s, alternatives (other run pairs),
%                           switchFrac / switchTurn_deg / switchOffset_s (the cross-check),
%                           startMinusSwitch_s (how much later the motion-start sync is)
%     R.events              table of every event, video + telemetry + log
%     R.pivot_px            the point the head turns about (frame-1 pixels),
%                           R.pivotSpread_px its 25-75 % spread over the held frames

if nargin < 1, opts = struct(); end
here = fileparts(mfilename('fullpath'));
root = fileparts(here);                                % ...\digital_twin
addpath(fullfile(root, 'fw'));                         % AlzonaFirmware.parseTelemetry, fw_versions
def.videoFile      = fullfile(root, 'data', 'video', 'Video_20261127_141652_495.mp4');
def.telemetryFile  = fullfile(root, 'data', 'telemetry_2026-11-27_snapshot.csv');
def.logFile        = fullfile(fileparts(fileparts(root)), 'alzona-final', 'static', 'arduino.log');
def.resultsDir     = fullfile(root, 'results');
def.phoneAhead_s   = 210;
def.priorWindow_s  = 90;
def.headPoly  = [120 560; 135 450; 175 390; 240 340; 330 308; 430 306; 500 322; 560 370; 612 430; ...
                 605 460; 560 485; 555 560; 560 720; 530 770; 470 795; 300 800; 200 780; 140 720; 120 640];
def.torsoPoly = [255 830; 300 800; 450 790; 520 830; 555 880; 560 1000; 600 1100; 640 1200; 665 1280; ...
                 60 1280; 70 1100; 170 1060; 230 1000; 250 900];
def.posterMinX     = 185;
def.robotMargin_px = 45;
def.contactStep_s  = 0.5;
def.writeFiles     = true;
def.syncAnchor     = "start";
def.switchFrac     = 0.10;
def.nPoster        = 600;     % poster corners kept (spread over the poster)
def.nBody          = 300;     % corners per robot part
f = fieldnames(def);
for i = 1:numel(f)
    if ~isfield(opts, f{i}) || isempty(opts.(f{i})), opts.(f{i}) = def.(f{i}); end
end
if opts.writeFiles && ~isfolder(opts.resultsDir), mkdir(opts.resultsDir); end

% ---- 1. the video: gray frames + their time stamps --------------------
[G, t] = readFrames(opts.videoFile);
N = numel(t);
[H, W] = size(G, [1 2]);
fprintf('Video: %d frames, %d x %d, time stamps %.3f-%.3f s, frame steps %.1f-%.1f ms.\n', ...
    N, W, H, t(1), t(end), 1000 * min(diff(t)), 1000 * max(diff(t)));

% ---- 2. the regions, in frame 1 ----------------------------------------
headMask  = poly2mask(opts.headPoly(:, 1),  opts.headPoly(:, 2),  H, W);
torsoMask = poly2mask(opts.torsoPoly(:, 1), opts.torsoPoly(:, 2), H, W);
posterMask = ~imdilate(headMask | torsoMask, strel('disk', opts.robotMargin_px));
posterMask(:, 1:opts.posterMinX) = false;
% robot corners only well inside the outline: a corner on the outline is
% half background and slides along the edge
headSeed  = imerode(headMask,  strel('disk', 10));
torsoSeed = imerode(torsoMask, strel('disk', 10));

% ---- 3. camera shake: the poster, frame k -> frame 1 -------------------
[bgT, poster] = trackPoster(G, posterMask, opts);
fprintf('Poster: %d-%d corners per frame, fit error (rms) up to %.2f px.\n', ...
    min(poster.n), max(poster.n), max(poster.rmse_px));

% ---- 4. the robot: head and jacket in poster pixels ---------------------
head  = trackBody(G, headSeed,  bgT, opts);
torso = trackBody(G, torsoSeed, bgT, opts);
head.top0 = [mean(opts.headPoly(opts.headPoly(:, 2) == min(opts.headPoly(:, 2)), 1), 1), min(opts.headPoly(:, 2))];
headTop = zeros(N, 2);
for k = 1:N, headTop(k, :) = transformPointsForward(head.S(k), head.top0); end
head.top_dx_px = headTop(:, 1) - head.top0(1);
head.top_dy_px = headTop(:, 2) - head.top0(2);
head.turnHalves_deg = halvesTurn(head);              % check: upper and lower half of the head alone
headSmooth = movmean(head.turn_deg, 5);
headTurnSpeed = gradient(headSmooth, t);              % deg/s, smoothed over 5 frames (~0.17 s)

% ---- 5. the bows in the video -------------------------------------------
E = findEpisodes(t, head.turn_deg, headTurnSpeed);
fprintf('Bows seen in the video: %d.\n', numel(E));

% ---- 6. telemetry runs, and which of them the video shows ---------------
runs = readTelemetryRuns(opts.telemetryFile);
prior = videoStartGuess(opts);                         % posix s (PC clock), rough
cand = find([runs.startPc] >= prior - opts.priorWindow_s & ...
            [runs.startPc] <= prior + t(end) + opts.priorWindow_s);
sync = matchRuns(E, runs, cand, prior, opts.phoneAhead_s);
runs = runs(sync.runIdx);
sync = switchSync(sync, E, runs, t, head.turn_deg, opts.switchFrac);   % the cross-check (see switchSync)
sync.anchor = string(opts.syncAnchor);
if sync.anchor == "switch"
    sync.offset_s = sync.switchOffset_s;
    sync.halfSpread_s = sync.switchHalfSpread_s;
    sync.videoStart = toTime(sync.offset_s);
    sync.phoneAhead_s = sync.phoneAhead_s + sync.startMinusSwitch_s;
end
offset = sync.offset_s;
pc = t + offset;
E2 = struct([]);
for e = 1:numel(E)
    E2 = [E2, sagCheck(E(e), runs(e), offset, t, head.turn_deg, headTurnSpeed)]; %#ok<AGROW>
end
E = E2;
logEv = readLog(opts.logFile, pc(1) - 1, pc(end) + 1);

% ---- 7. where the head turns about (the fixed point of its similarity) ---
[pivot, pivotSpread] = headPivot(head, E);

% ---- 8. results -----------------------------------------------------------
R = struct();
R.opts = opts;  R.t_s = t;  R.pc_s = pc;  R.pcTime = toTime(pc);
R.head = rmfield(head, 'pts');  R.torso = rmfield(torso, 'pts');
R.headTurnSpeed = headTurnSpeed;  R.poster = poster;
R.episodes = E;  R.runs = runs;  R.sync = sync;  R.log = logEv;
R.pivot_px = pivot;  R.pivotSpread_px = pivotSpread;
R.firmware = strings(numel(runs), 1);
for e = 1:numel(runs)
    R.firmware(e) = fw_versions('runningAt', toTime(runs(e).startPc));
end
R.events = eventTable(E, runs, logEv, offset);
R.frames = frameTable(R, runs);
printSummary(R);
if opts.writeFiles
    writetable(R.frames, fullfile(opts.resultsDir, 'video_climb_track.csv'));
    writetable(R.events, fullfile(opts.resultsDir, 'video_climb_events.csv'));
    plotTrack(R, G(:, :, 1), head, torso, fullfile(opts.resultsDir, 'video_climb_track.png'));
    contactSheet(R, fullfile(opts.resultsDir, 'video_frames.png'));
    fprintf('Wrote video_frames.png, video_climb_track.png/.csv and video_climb_events.csv in %s\n', opts.resultsDir);
end
end

% =====================================================================
%  1-4. READING AND TRACKING
% =====================================================================
function [G, t] = readFrames(file)
% VideoReader is the only thing that opens the video (it is data).
v = VideoReader(file);
G = zeros(v.Height, v.Width, v.NumFrames, 'uint8');
t = zeros(v.NumFrames, 1);
k = 0;
while hasFrame(v)
    k = k + 1;
    t(k) = v.CurrentTime;          % the time stamp of the frame readFrame returns next
    G(:, :, k) = im2gray(readFrame(v));
end
G = G(:, :, 1:k);
t = t(1:k);
end

function p = seedPoints(I, mask, n, minQuality)
% Corners (minimum-eigenvalue detector) inside the mask, spread out evenly.
c = detectMinEigenFeatures(I, 'MinQuality', minQuality, 'FilterSize', 5);
xy = round(c.Location);
xy(:, 1) = min(max(xy(:, 1), 1), size(I, 2));
xy(:, 2) = min(max(xy(:, 2), 1), size(I, 1));
c = c(mask(sub2ind(size(mask), xy(:, 2), xy(:, 1))));
if c.Count > n
    c = selectUniform(c, n, size(I));
end
p = double(c.Location);
end

function tr = newTracker()
% KLT: each corner is followed by matching its 31 x 31 neighbourhood; a
% corner that does not come back to itself when tracked backwards
% (> 1 px) is dropped.
tr = vision.PointTracker('MaxBidirectionalError', 1, 'BlockSize', [31 31], ...
    'NumPyramidLevels', 4, 'MaxIterations', 40);
end

function [T, info] = trackPoster(G, mask, opts)
% T(k) maps frame k onto frame 1, fitted on the poster's corners (it is
% flat, so one projective transform fits all of it). Corners that fail
% (lost, or covered by the robot) are dropped; when fewer than 60 % are
% left, fresh corners are added from the current frame.
N = size(G, 3);
T = repmat(projtform2d, N, 1);
info.n = zeros(N, 1);
info.rmse_px = zeros(N, 1);
p = seedPoints(G(:, :, 1), mask, opts.nPoster, 0.01);
info.seed = p;
ref = p;
info.n(1) = size(p, 1);
tr = newTracker();
initialize(tr, single(p), G(:, :, 1));
for k = 2:N
    [p, ok] = tr(G(:, :, k));
    p = double(p);
    idx = find(ok & all(isfinite(p), 2));
    [~, inl, status] = estgeotform2d(p(idx, :), ref(idx, :), 'projective', ...       % RANSAC: which corners agree
        'MaxDistance', 1.5, 'Confidence', 99.9, 'MaxNumTrials', 3000);
    if status ~= 0 || nnz(inl) < 20
        T(k) = T(k - 1);  info.n(k) = 0;  info.rmse_px(k) = NaN;
        continue
    end
    keep = idx(inl);
    Tk = fitgeotform2d(p(keep, :), ref(keep, :), 'projective');   % least squares on the inliers
    T(k) = Tk;
    r = transformPointsForward(Tk, p(keep, :)) - ref(keep, :);
    info.rmse_px(k) = sqrt(mean(sum(r .^ 2, 2)));
    info.n(k) = numel(keep);
    p = p(keep, :);  ref = ref(keep, :);
    if numel(keep) < 0.6 * opts.nPoster
        maskK = imwarp(mask, invert(Tk), 'nearest', 'OutputView', imref2d(size(mask)));
        q = seedPoints(G(:, :, k), maskK, opts.nPoster, 0.01);
        q = q(min(pdist2(q, p), [], 2) > 8, :);
        p = [p; q]; %#ok<AGROW>
        ref = [ref; transformPointsForward(Tk, q)]; %#ok<AGROW>
    end
    setPoints(tr, single(p));
end
end

function B = trackBody(G, mask, bgT, opts)
% One robot part. Its corners are tracked in the video, moved into poster
% pixels (bgT), and fitted with ONE similarity per frame, S(k): where each
% corner was in frame 1 ("body" position) -> where it is now. RANSAC drops
% corners that do not move with the part (2.5 px).
N = size(G, 3);
B.S = repmat(simtform2d, N, 1);
B.n = zeros(N, 1);
B.rmse_px = zeros(N, 1);
B.pts = cell(N, 1);                                   % [body xy, now xy] of the inliers
p = seedPoints(G(:, :, 1), mask, opts.nBody, 0.003);
B.seed = p;
body = p;
B.c0 = mean(p, 1);                                    % the part's centre in frame 1
B.n(1) = size(p, 1);
B.pts{1} = [p p];
tr = newTracker();
initialize(tr, single(p), G(:, :, 1));
for k = 2:N
    [p, ok] = tr(G(:, :, k));
    p = double(p);
    idx = find(ok & all(isfinite(p), 2));
    q = transformPointsForward(bgT(k), p(idx, :));
    [~, inl, status] = estgeotform2d(body(idx, :), q, 'similarity', ...              % RANSAC: which corners agree
        'MaxDistance', 2.5, 'Confidence', 99.9, 'MaxNumTrials', 3000);
    if status ~= 0 || nnz(inl) < 8
        B.S(k) = B.S(k - 1);  B.n(k) = 0;  B.rmse_px(k) = NaN;
        continue
    end
    keep = idx(inl);
    qk = q(inl, :);
    Sk = fitgeotform2d(body(keep, :), qk, 'similarity');
    B.S(k) = Sk;
    r = transformPointsForward(Sk, body(keep, :)) - qk;
    B.rmse_px(k) = sqrt(mean(sum(r .^ 2, 2)));
    B.n(k) = numel(keep);
    B.pts{k} = [body(keep, :) qk];
    p = p(keep, :);  body = body(keep, :);
    if numel(keep) < 0.6 * size(B.seed, 1)
        M = invert(bgT(k)).A * Sk.A;                  % body -> frame k
        maskK = imwarp(mask, projtform2d(M), 'nearest', 'OutputView', imref2d(size(mask)));
        q2 = seedPoints(G(:, :, k), maskK, opts.nBody, 0.003);
        q2 = q2(min(pdist2(q2, p), [], 2) > 6, :);
        p = [p; q2]; %#ok<AGROW>
        body = [body; transformPointsInverse(Sk, transformPointsForward(bgT(k), q2))]; %#ok<AGROW>
    end
    setPoints(tr, single(p));
end
c = zeros(N, 2);
B.turn_deg = zeros(N, 1);
B.scale = ones(N, 1);
for k = 1:N
    A = B.S(k).A;
    c(k, :) = transformPointsForward(B.S(k), B.c0);
    B.turn_deg(k) = atan2d(A(2, 1), A(1, 1));        % + = clockwise on screen (y points down)
    B.scale(k) = hypot(A(1, 1), A(2, 1));
end
B.dx_px = c(:, 1) - B.c0(1);
B.dy_px = c(:, 2) - B.c0(2);
end

% =====================================================================
%  5. THE BOWS IN THE VIDEO
% =====================================================================
function E = findEpisodes(t, turn, speed)
% A bow = the head turned more than half of the biggest turn for > 0.5 s.
th = movmean(turn, 3);
lo = min(th);
amp = max(th) - lo;
hi = th > lo + 0.5 * amp;
d = diff([false; hi; false]);
s = find(d == 1);  e = find(d == -1) - 1;
% join pieces less than 0.3 s apart; drop pieces shorter than 0.5 s
k = 1;
while k < numel(s)
    if t(s(k + 1)) - t(e(k)) < 0.3
        e(k) = e(k + 1);  s(k + 1) = [];  e(k + 1) = [];
    else
        k = k + 1;
    end
end
long = t(e) - t(s) > 0.5;
s = s(long);  e = e(long);
E = struct([]);
for k = 1:numel(s)
    i50u = s(k);  i50d = e(k);
    if k == 1, from = t(1); else, from = t(e(k - 1)) + 1.0; end
    pre = t >= max(from, t(i50u) - 1.5) & t <= t(i50u) - 0.5;
    if nnz(pre) < 5, pre = t >= from & t <= t(i50u) - 0.3; end
    x.base_deg = median(turn(pre));
    mid = t >= t(i50u) + 1.0 & t <= t(i50d) - 0.5;
    x.hold_deg = median(turn(mid));
    jitter = turn - movmean(turn, 9);                       % frame-to-frame noise
    x.noise_deg = std(jitter([find(pre); find(mid)]));
    thr = max(5 * x.noise_deg, 0.1);
    x.threshold_deg = thr;
    % motion start: the last frame still at rest before the rise, to the crossing
    j = i50u;
    while j > 1 && th(j) > x.base_deg + thr, j = j - 1; end
    x.restIdx = j;                                           % the last frame at rest
    x.upStart_s = crossTime(t, th, j, x.base_deg + thr);
    a = x.hold_deg - x.base_deg;
    x.up10_s = firstCross(t, th, j, x.base_deg + 0.1 * a);
    x.up50_s = firstCross(t, th, j, x.base_deg + 0.5 * a);
    x.up90_s = firstCross(t, th, j, x.base_deg + 0.9 * a);
    % settled: stays within the threshold of the hold for 0.3 s
    x.upSettled_s = NaN;
    for i = find(t >= x.up90_s, 1):i50d
        w = t >= t(i) & t <= t(i) + 0.3;
        if all(abs(th(w) - x.hold_deg) < thr), x.upSettled_s = t(i); break; end
    end
    win = t >= x.upStart_s & t <= x.upSettled_s + 0.2;
    [x.peak_deg, ip] = max(th .* win - 1e9 * ~win);
    x.peak_s = t(ip);
    x.upPeakSpeed_deg_s = max(speed(win));
    x.upMeanSpeed_deg_s = 0.8 * a / (x.up90_s - x.up10_s);
    % the way back: the last frame of the hold, to the crossing
    j = i50d;
    while j > i50u && th(j) < x.hold_deg - thr, j = j - 1; end
    x.downStart_s = crossTime(t, th, j, x.hold_deg - thr);
    post = t >= t(i50d) + 0.3 & t <= t(i50d) + 1.5;
    if nnz(post) >= 5, x.after_deg = median(turn(post)); else, x.after_deg = NaN; end
    x.downEnd_s = NaN;
    if ~isnan(x.after_deg)
        i = find(t > t(i50d) & th <= x.after_deg + thr, 1);
        if ~isempty(i), x.downEnd_s = t(i); end
    end
    b = x.hold_deg - x.after_deg;
    x.down10_s = firstCrossDown(t, th, j, x.hold_deg - 0.1 * b);    % 10 % of the way back
    x.down90_s = firstCrossDown(t, th, j, x.hold_deg - 0.9 * b);
    wd = t >= x.downStart_s & t <= x.downStart_s + 1.5;
    x.downPeakSpeed_deg_s = min(speed(wd));
    x.downMeanSpeed_deg_s = -0.8 * b / (x.down90_s - x.down10_s);
    hold = t >= x.upSettled_s + 0.2 & t <= x.downStart_s - 0.1;
    x.holdStd_deg = std(turn(hold));
    pf = polyfit(t(hold), turn(hold), 1);
    x.holdSlope_deg_s = pf(1);
    x.holdIdx = find(hold);
    E = [E, x]; %#ok<AGROW>
end
end

function tc = crossTime(t, th, j, level)
% the time th passes level between frame j and j+1 (linear)
if j >= numel(t), tc = t(end); return, end
tc = t(j) + (level - th(j)) / (th(j + 1) - th(j)) * (t(j + 1) - t(j));
tc = min(max(tc, t(j)), t(j + 1));
end

function tc = firstCross(t, th, j0, level)
i = find((1:numel(t))' >= j0 & th >= level, 1);
if isempty(i) || i == 1, tc = NaN; return, end
tc = crossTime(t, th, i - 1, level);
end

function tc = firstCrossDown(t, th, j0, level)
i = find((1:numel(t))' >= j0 & th <= level, 1);
if isempty(i) || i == 1, tc = NaN; return, end
tc = crossTime(t, th, i - 1, level);
end

function x = sagCheck(x, run, offset, t, turn, speed)
% Did the head sag once the firmware cut the motor ("no encoder count at
% all", climbOut -> 0)? Compare the turn just before and after the cut, and
% fit a line from the cut to the way back.
x.abortVideo_s = run.abortPc - offset;
a = x.abortVideo_s;
before = t >= a - 0.4 & t <= a - 0.05;
after  = t >= a + 0.05 & t <= a + 0.4;
x.atAbort_deg = interp1(t, movmean(turn, 3), a);
x.speedAtAbort_deg_s = interp1(t, speed, a);
x.abortStep_deg = mean(turn(after)) - mean(turn(before));
rest = t >= a + 0.05 & t <= x.downStart_s - 0.05;
if nnz(rest) >= 10
    pf = polyfit(t(rest), turn(rest), 1);
    x.afterAbortSlope_deg_s = pf(1);
    x.afterAbortChange_deg = pf(1) * (t(find(rest, 1, 'last')) - t(find(rest, 1)));
    x.afterAbortSpan_s = t(find(rest, 1, 'last')) - t(find(rest, 1));
else
    x.afterAbortSlope_deg_s = NaN;  x.afterAbortChange_deg = NaN;  x.afterAbortSpan_s = NaN;
end
x.motionStartRun_s = x.upStart_s + offset - run.startPc;      % after the run's START
x.motionStartOut_pct = outAt(run, x.motionStartRun_s);
end

function T2 = halvesTurn(B)
% The same turn, fitted on the upper and the lower half of the part's
% corners separately. A rigid head gives the same turn twice; the
% difference shows how well "one similarity" fits it.
N = numel(B.pts);
T2 = NaN(N, 2);
ymid = median(B.seed(:, 2));
for k = 1:N
    X = B.pts{k};
    if isempty(X), continue, end
    up = X(:, 2) < ymid;
    for h = 1:2
        sel = up;
        if h == 2, sel = ~up; end
        if nnz(sel) < 6, continue, end
        S = fitgeotform2d(X(sel, 1:2), X(sel, 3:4), 'similarity');
        T2(k, h) = atan2d(S.A(2, 1), S.A(1, 1));
    end
end
end

function v = outAt(run, s)
% the climb output the telemetry reported last at s (since START)
d = run.data;
i = find(d.ms / 1000 <= s, 1, 'last');
if isempty(i), v = NaN; else, v = d.climbOut(i); end
end

function [P, Pspread] = headPivot(head, E)
% A turn plus a shift is a turn about ONE point. For each held frame the
% head's corners get a RIGID fit (turn + shift, no size change), whose fixed
% point p solves (I - Rot) p = shift. The median over the held frames is the
% answer; the spread (25-75 %) shows how sure it is: with a turn of only
% ~5 deg, 1 px of error moves the point by ~12 px.
P = NaN(1, 2);  Pspread = NaN(1, 2);
idx = vertcat(E.holdIdx);
if isempty(idx), return, end
Q = NaN(numel(idx), 2);
for i = 1:numel(idx)
    X = head.pts{idx(i)};
    if size(X, 1) < 8, continue, end
    [Rot, sh] = rigidFit(X(:, 1:2), X(:, 3:4));
    Q(i, :) = ((eye(2) - Rot) \ sh).';
end
Q = Q(all(isfinite(Q), 2), :);
P = median(Q, 1);
Pspread = iqr(Q, 1);
end

function [Rot, sh] = rigidFit(b, q)
% least-squares turn + shift (no size change): q = Rot * b + sh, for
% points in rows (Kabsch / Procrustes in 2-D)
mb = mean(b, 1);  mq = mean(q, 1);
[U, ~, V] = svd((b - mb).' * (q - mq));
Rot = V * diag([1 sign(det(V * U.'))]) * U.';
sh = mq.' - Rot * mb.';
end

% =====================================================================
%  6. TELEMETRY, LOG AND SYNC
% =====================================================================
function runs = readTelemetryRuns(file)
% telemetry.csv: "pc_time,<the T line without T,>", one START ... END per run.
L = readlines(file);
L = L(strlength(strtrim(L)) > 0);
if startsWith(L(1), "pc_time"), L = L(2:end); end
pcT = str2double(extractBefore(L, ","));
T = AlzonaFirmware.parseTelemetry(extractAfter(L, ","), pcT);
st = find(T.kind == "START");
runs = struct([]);
for i = 1:numel(st)
    if i < numel(st), last = st(i + 1) - 1; else, last = height(T); end
    rows = st(i):last;
    r.startPc = T.t(st(i));
    r.data = T(rows(T.kind(rows) == "DATA"), :);
    en = rows(T.kind(rows) == "END");
    if isempty(en), r.endPc = NaN; r.skipped = NaN; else, r.endPc = T.t(en(1)); r.skipped = T.skipped(en(1)); end
    d = r.data;
    % firmware ms -> PC time: the line's pc_time minus its ms (median: USB jitter)
    r.t0Pc = median(d.t - d.ms / 1000);
    r.usbJitter_s = max(d.t - d.ms / 1000) - min(d.t - d.ms / 1000);
    bottom = bitand(d.sw, 2) > 0;
    [r.release_s, r.releaseHalf_s] = switchTime(d.ms, bottom, true);           % BOTTOM opens
    r.pushRamp_s = d.ms(find(d.climbHoldI10 ~= 0, 1)) / 1000;            % holdI starts growing
    capOut = min(d.climbOut);
    r.cap_pct = capOut;
    r.capReached_s = d.ms(find(d.climbOut == capOut, 1)) / 1000;
    [r.abort_s, r.abortHalf_s] = switchTime(d.ms, d.mc == 1, true);            % MC_UP ends (the cut)
    [r.downStart_s, ~] = switchTime(d.ms, d.mc == 3, false);                    % the bow's own way down
    r.maxAbsClimbCnt = max(abs(d.climbCnt));
    r.releasePc = r.t0Pc + r.release_s;
    r.abortPc = r.t0Pc + r.abort_s;
    runs = [runs, r]; %#ok<AGROW>
end
end

function [s, half] = switchTime(ms, x, fromTrue)
% when x changes (true -> false if fromTrue, else false -> true): the middle
% of the two 50 ms lines around it, and half their spacing (the uncertainty)
if fromTrue, i = find(x(1:end-1) & ~x(2:end), 1); else, i = find(~x(1:end-1) & x(2:end), 1); end
if isempty(i), s = NaN; half = NaN; return, end
s = (ms(i) + ms(i + 1)) / 2000;
half = (ms(i + 1) - ms(i)) / 2000;
end

function p = videoStartGuess(opts)
% The phone's file name is its clock at the start of the recording
% (Video_yyyyMMdd_HHmmss_<ms>). The phone runs ~3.5 min ahead of the PC.
[~, name] = fileparts(opts.videoFile);
tok = regexp(name, '(\d{8})_(\d{6})_(\d{1,3})', 'tokens', 'once');
if isempty(tok), p = NaN; return, end
d = datetime([tok{1} tok{2}], 'InputFormat', 'yyyyMMddHHmmss', 'TimeZone', 'local') + ...
    seconds(str2double(tok{3}) / 1000);
p = posixtime(d) - opts.phoneAhead_s;
end

function sync = matchRuns(E, runs, cand, prior, phoneAhead)
% Try every block of consecutive candidate runs against the bows in order:
% offset_i = BOTTOM release (PC) - motion start (video). The block whose
% offsets agree best wins; the others are kept to show how clear the choice is.
nE = numel(E);
best = Inf;
sync.alternatives = table();
for b = 1:numel(cand) - nE + 1
    idx = cand(b:b + nE - 1);
    off = [runs(idx).releasePc] - [E.upStart_s];
    spread = max(off) - min(off);
    sync.alternatives = [sync.alternatives; table(string(toTime(runs(idx(1)).startPc), 'HH:mm:ss'), ...
        string(toTime(runs(idx(end)).startPc), 'HH:mm:ss'), string(toTime(mean(off)), 'HH:mm:ss.SSS'), spread, ...
        'VariableNames', {'firstRun', 'lastRun', 'videoStartPc', 'spread_s'})];
    if spread < best
        best = spread;
        sync.runIdx = idx;
        sync.offsets_s = off;
    end
end
if isinf(best)
    error('track_video_climb:noRuns', 'No %d consecutive telemetry runs near the video time.', nE);
end
sync.offset_s = mean(sync.offsets_s);
sync.halfSpread_s = (max(sync.offsets_s) - min(sync.offsets_s)) / 2;
sync.videoStartPc = sync.offset_s;                     % video t = 0, posix s
sync.videoStart = toTime(sync.offset_s);
sync.phoneAhead_s = prior + phoneAhead - sync.offset_s; % file-name time - real start (PC clock)
end

function sync = switchSync(sync, E, runs, t, turn, frac)
% THE CROSS-CHECK. The BOTTOM switch is a position sensor: it opens after
% the bow has travelled a little, the same little in every bow. A slow,
% creeping start (low push) reaches that point later after its motion
% start than a sudden one, so "motion start = release" can be biased by
% ~0.1 s. Here the release is matched instead to the moment each bow
% has done frac (default 10 %) of its rise. That level is an ASSUMPTION
% (where the switch opens is not known); with only two bows it cannot be
% fitted, so the table sync.levels shows how the sync and the bows'
% agreement change for 5 / 10 / 20 / 30 %.
th = movmean(turn, 3);
f = unique([0.05; 0.10; 0.20; 0.30; frac]);
offs = NaN(numel(f), numel(E));
for i = 1:numel(f)
    for e = 1:numel(E)
        a = E(e).hold_deg - E(e).base_deg;
        offs(i, e) = runs(e).releasePc - firstCross(t, th, E(e).restIdx, E(e).base_deg + f(i) * a);
    end
end
spread = max(offs, [], 2) - min(offs, [], 2);
sync.levels = table(100 * f, f * mean([E.hold_deg] - [E.base_deg]), sync.offset_s - mean(offs, 2), spread, ...
    'VariableNames', {'level_pct', 'turn_deg', 'syncShift_s', 'spread_s'});
i = find(f == frac, 1);
sync.switchFrac = frac;
sync.switchTurn_deg = frac * mean([E.hold_deg] - [E.base_deg]);
sync.switchOffsets_s = offs(i, :);
sync.switchOffset_s = mean(offs(i, :));
sync.switchHalfSpread_s = spread(i) / 2;
sync.startMinusSwitch_s = sync.offset_s - sync.switchOffset_s;   % > 0: the "start" sync puts events later
sync.startOffsets_s = sync.offsets_s;
end

function L = readLog(file, fromPc, toPc)
% arduino.log lines ("yyyy-MM-dd HH:mm:ss  text", whole seconds) of the
% climb between fromPc and toPc (posix s).
L = table('Size', [0 2], 'VariableTypes', {'double', 'string'}, 'VariableNames', {'pc', 'text'});
if strlength(string(file)) == 0 || ~isfile(file), return, end
lines = readlines(file);
day = string(toTime(fromPc), 'yyyy-MM-dd');
lines = lines(startsWith(lines, day));
if isempty(lines), return, end
tt = datetime(extractBefore(lines, 20), 'InputFormat', 'yyyy-MM-dd HH:mm:ss', 'TimeZone', 'local');
pcs = posixtime(tt);
txt = strtrim(extractAfter(lines, 19));
keep = pcs >= floor(fromPc) & pcs <= toPc & contains(txt, ["Climb", "CLIMB", "BOTTOM", "TOP"]);
L = table(pcs(keep), txt(keep), 'VariableNames', {'pc', 'text'});
end

function d = toTime(pc)
d = datetime(pc, 'ConvertFrom', 'posixtime', 'TimeZone', 'local');
d.TimeZone = '';
d.Format = 'yyyy-MM-dd HH:mm:ss.SSS';
end

% =====================================================================
%  8. TABLES, SUMMARY, FIGURES
% =====================================================================
function T = eventTable(E, runs, logEv, offset)
run = strings(0, 1); source = strings(0, 1); event = strings(0, 1);
video_s = []; pc = []; run_s = []; unc_s = [];
    function add(r, src, ev, v, p, u)
        run(end + 1, 1) = r; source(end + 1, 1) = src; event(end + 1, 1) = ev;
        video_s(end + 1, 1) = v; pc(end + 1, 1) = p; unc_s(end + 1, 1) = u;
        run_s(end + 1, 1) = p - runs(find(names == r, 1)).startPc;
    end
names = strings(numel(runs), 1);
for e = 1:numel(runs), names(e) = string(char('A' + e - 1)); end
for e = 1:numel(runs)
    r = runs(e);  n = names(e);
    tel = @(s) r.t0Pc + s;
    add(n, "telemetry", "START (bow begins; motor -3/-5 %)", r.startPc - offset, r.startPc, 0.01);
    add(n, "telemetry", "push starts growing (holdI)", tel(r.pushRamp_s) - offset, tel(r.pushRamp_s), 0.025);
    add(n, "telemetry", "BOTTOM switch opens (sw 2 -> 0)", r.releasePc - offset, r.releasePc, r.releaseHalf_s);
    add(n, "telemetry", sprintf("push reaches the %d %% cap", r.cap_pct), tel(r.capReached_s) - offset, tel(r.capReached_s), 0.025);
    add(n, "telemetry", "motor cut: no encoder count at all (mc 1 -> 2)", r.abortPc - offset, r.abortPc, r.abortHalf_s);
    if ~isnan(r.downStart_s)
        add(n, "telemetry", "the bow's own way down starts (mc 2 -> 3)", tel(r.downStart_s) - offset, tel(r.downStart_s), 0.025);
    end
    add(n, "telemetry", "telemetry END (the bow is over)", r.endPc - offset, r.endPc, 0.01);
    x = E(e);
    vv = {"motion start (above the noise)", x.upStart_s; "10 % of the rise", x.up10_s; ...
          "50 % of the rise", x.up50_s; "90 % of the rise", x.up90_s; "peak of the rise", x.peak_s; ...
          "settled at the hold", x.upSettled_s; "way back starts", x.downStart_s; ...
          "back at rest", x.downEnd_s};
    for i = 1:size(vv, 1)
        add(n, "video", vv{i, 1}, vv{i, 2}, vv{i, 2} + offset, 1 / 30);
    end
end
for i = 1:height(logEv)
    p = logEv.pc(i);
    e = find([runs.startPc] <= p + 1, 1, 'last');
    if isempty(e), e = 1; end
    add(names(e), "arduino.log (whole s)", logEv.text(i), p + 0.5 - offset, p + 0.5, 0.5);
end
pcTime = string(toTime(pc));
T = table(run, source, event, round(video_s, 3), pcTime, round(run_s, 3), round(unc_s, 3), ...
    'VariableNames', {'run', 'source', 'event', 'video_s', 'pc_time', 'run_s', 'uncertainty_s'});
T = sortrows(T, 'video_s');
end

function F = frameTable(R, runs)
N = numel(R.t_s);
run = strings(N, 1); run_s = NaN(N, 1);
out = NaN(N, 1); hI = NaN(N, 1); bottom = NaN(N, 1); top = NaN(N, 1); mc = NaN(N, 1); cnt = NaN(N, 1);
for e = 1:numel(runs)
    r = runs(e);
    inRun = R.pc_s >= r.startPc & R.pc_s <= r.endPc;
    run(inRun) = string(char('A' + e - 1));
    run_s(inRun) = R.pc_s(inRun) - r.startPc;
    d = r.data;
    for k = find(inRun).'
        i = find(d.t <= R.pc_s(k), 1, 'last');       % the last line the PC had then
        if isempty(i), continue, end
        out(k) = d.climbOut(i);  hI(k) = d.climbHoldI10(i) / 10;
        bottom(k) = bitand(d.sw(i), 2) > 0;  top(k) = bitand(d.sw(i), 1) > 0;
        mc(k) = d.mc(i);  cnt(k) = d.climbCnt(i);
    end
end
h = R.head;  s = R.torso;
F = table((1:N).', round(R.t_s, 4), string(R.pcTime), run, round(run_s, 3), ...
    round(h.turn_deg, 3), round(h.turnHalves_deg(:, 1), 3), round(h.turnHalves_deg(:, 2), 3), ...
    round(R.headTurnSpeed, 2), round(h.dx_px, 2), round(h.dy_px, 2), round(h.scale, 4), ...
    round(h.top_dx_px, 2), round(h.top_dy_px, 2), ...
    round(s.turn_deg, 3), round(s.dx_px, 2), round(s.dy_px, 2), round(h.turn_deg - s.turn_deg, 3), ...
    R.poster.n, round(R.poster.rmse_px, 3), h.n, round(h.rmse_px, 3), s.n, round(s.rmse_px, 3), ...
    out, hI, bottom, top, mc, cnt, ...
    'VariableNames', {'frame', 'video_s', 'pc_time', 'run', 'run_s', ...
    'head_turn_deg', 'head_turn_upper_half_deg', 'head_turn_lower_half_deg', 'head_turn_speed_deg_s', 'head_dx_px', 'head_dy_px', 'head_scale', 'head_top_dx_px', 'head_top_dy_px', ...
    'torso_turn_deg', 'torso_dx_px', 'torso_dy_px', 'head_vs_torso_turn_deg', ...
    'poster_points', 'poster_rmse_px', 'head_points', 'head_rmse_px', 'torso_points', 'torso_rmse_px', ...
    'tel_climbOut_pct', 'tel_climbHoldI_pct', 'tel_bottom', 'tel_top', 'tel_mc', 'tel_climbCnt'});
end

function printSummary(R)
s = R.sync;
fprintf('\nSYNC (anchor "%s"): video t = 0 is PC %s (the bows disagree by +/- %.3f s).\n', ...
    s.anchor, string(s.videoStart), s.halfSpread_s);
fprintf('      Then the phone clock is %.1f s ahead of the PC, if its file name is the start of the recording.\n', ...
    s.phoneAhead_s);
fprintf(['      Cross-check: matching the release to %.0f %% of the rise (%.2f deg of head turn) the bows agree ', ...
    'to +/- %.3f s;\n      that sync is %.3f s EARLIER than the motion-start one, and with it ', ...
    'each bow starts moving %s s before its BOTTOM release.\n'], 100 * s.switchFrac, s.switchTurn_deg, ...
    s.switchHalfSpread_s, s.startMinusSwitch_s, mat2str(round(s.startOffsets_s - s.switchOffset_s, 3)));
fprintf('      Other levels (syncShift = how much earlier than the motion-start sync, s):\n');
disp(s.levels);
fprintf('      Candidate run pairs (the chosen one has the smallest spread):\n');
disp(s.alternatives);
for e = 1:numel(R.episodes)
    x = R.episodes(e);  r = R.runs(e);
    fprintf(['BOW %s (START %s, firmware %s): encoder max |climbCnt| %d.\n', ...
        '  motion start %.3f s after START (push %d %%); BOTTOM opened at %.3f s (+/- %.3f)\n', ...
        '  head turn %.2f -> %.2f deg (noise %.3f deg); peak %.2f deg at %.2f s video\n', ...
        '  rise 10-90 %% %.3f -> %.3f s video (%.2f s), mean %.1f deg/s, peak %.1f deg/s\n', ...
        '  settled %.2f s video = %.2f s after START; motor cut at %.2f s video (head %.2f deg, moving %.2f deg/s)\n', ...
        '  after the cut: step %+.3f deg, then %+.4f deg/s over %.2f s (%+.3f deg)\n', ...
        '  way back starts %.2f s video (%.2f s after START), back at rest %.2f s; mean %.1f deg/s, peak %.1f deg/s; rest after %.2f deg\n'], ...
        char('A' + e - 1), string(toTime(r.startPc), 'HH:mm:ss.SSS'), R.firmware(e), r.maxAbsClimbCnt, ...
        x.motionStartRun_s, x.motionStartOut_pct, r.release_s, r.releaseHalf_s, ...
        x.base_deg, x.hold_deg, x.noise_deg, x.peak_deg, x.peak_s, ...
        x.up10_s, x.up90_s, x.up90_s - x.up10_s, x.upMeanSpeed_deg_s, x.upPeakSpeed_deg_s, ...
        x.upSettled_s, x.upSettled_s + R.sync.offset_s - r.startPc, x.abortVideo_s, x.atAbort_deg, x.speedAtAbort_deg_s, ...
        x.abortStep_deg, x.afterAbortSlope_deg_s, x.afterAbortSpan_s, x.afterAbortChange_deg, ...
        x.downStart_s, x.downStart_s + R.sync.offset_s - r.startPc, x.downEnd_s, x.downMeanSpeed_deg_s, ...
        x.downPeakSpeed_deg_s, x.after_deg);
    hold = x.holdIdx;
    fprintf('  check: upper / lower half of the head alone: %.2f / %.2f deg held (%.2f deg apart)\n', ...
        median(R.head.turnHalves_deg(hold, 1)), median(R.head.turnHalves_deg(hold, 2)), ...
        abs(diff(median(R.head.turnHalves_deg(hold, :), 1))));
    fprintf('  held: head centre moved %.1f px right, %.1f px down; head top %.1f px right, %.1f px down; jacket %.1f / %.1f px, %.2f deg\n', ...
        median(R.head.dx_px(hold)), median(R.head.dy_px(hold)), median(R.head.top_dx_px(hold)), ...
        median(R.head.top_dy_px(hold)), median(R.torso.dx_px(hold)), median(R.torso.dy_px(hold)), ...
        median(R.torso.turn_deg(hold)));
end
fprintf(['Head turns about (%.0f, %.0f) px in frame 1 (25-75 %% spread %.0f x %.0f px); head centre (%.0f, %.0f); ', ...
    'head size during the holds x%.4f.\n'], R.pivot_px, R.pivotSpread_px, R.head.c0, ...
    median(R.head.scale(vertcat(R.episodes.holdIdx))));
end

function plotTrack(R, I1, head, torso, file)
col.head  = hex('#2a78d6');
col.motor = hex('#eb6834');
col.sw    = hex('#1baf7a');
col.ink   = hex('#0b0b0b');
col.ink2  = hex('#52514e');
col.ref   = hex('#8a8985');
col.grid  = hex('#e4e3df');
ref = dateshift(toTime(R.pc_s(1)), 'start', 'minute');
refZ = ref;  refZ.TimeZone = 'local';
refPc = posixtime(refZ);
x = R.pc_s - refPc;
xl = [x(1) x(end)];
refTxt = "s after " + string(ref, 'HH:mm:ss') + " (PC clock, 27 Nov 2026)";

fig = figure('Visible', 'off', 'Units', 'pixels', 'Position', [0 0 1750 1250], 'Color', 'w');
theme(fig, "light");
tl = tiledlayout(fig, 4, 3, 'TileSpacing', 'compact', 'Padding', 'compact');
title(tl, sprintf('The climb (bow) in the phone video, 27 Nov 2026 %s-%s: it moved, the encoder counted nothing', ...
    string(toTime(R.pc_s(1)), 'HH:mm:ss'), string(toTime(R.pc_s(end)), 'HH:mm:ss')), ...
    'FontWeight', 'bold', 'FontSize', 14, 'Color', col.ink, 'Interpreter', 'none');
if R.sync.anchor == "switch"
    how = sprintf('the same %.0f %% of each bow''s rise', 100 * R.sync.switchFrac);
    other = sprintf('matching the motion start instead: %+.2f s', R.sync.startMinusSwitch_s);
else
    how = 'each bow''s motion start';
    other = sprintf('matching %.0f %% of the rise instead (bows agree to +/- %.2f s): %+.2f s', ...
        100 * R.sync.switchFrac, R.sync.switchHalfSpread_s, -R.sync.startMinusSwitch_s);
end
subtitle(tl, {sprintf(['Firmware %s. Sync: %s = its run''s BOTTOM release (telemetry); ', ...
    'video t = 0 is PC %s, the two bows agree to +/- %.2f s (%s).'], strjoin(unique(R.firmware), '/'), ...
    how, string(R.sync.videoStart, 'HH:mm:ss.SS'), R.sync.halfSpread_s, other), ...
    ['Turn = in the picture (the camera looked roughly along the bow axis). Pixels = frame-1 pixels ', ...
    'on the poster plane, not cm: no known length is in view.']}, ...
    'FontSize', 10, 'Color', col.ink2, 'Interpreter', 'none');

% ---- left: what moves --------------------------------------------------
ax0 = nexttile(tl, 1, [4 1]);
imshow(uint8(0.55 * double(I1) + 0.45 * 255), 'Parent', ax0);
hold(ax0, 'on');
kp = R.episodes(1).holdIdx(round(end / 2));
sc = 2;
P = torso.pts{kp};
P = P(round(linspace(1, size(P, 1), min(90, size(P, 1)))), :);   % fewer arrows, easier to read
quiver(ax0, P(:, 1), P(:, 2), sc * (P(:, 3) - P(:, 1)), sc * (P(:, 4) - P(:, 2)), 0, ...
    'Color', col.ref, 'LineWidth', 1.2, 'MaxHeadSize', 0.5);
P = head.pts{kp};
P = P(round(linspace(1, size(P, 1), min(90, size(P, 1)))), :);
quiver(ax0, P(:, 1), P(:, 2), sc * (P(:, 3) - P(:, 1)), sc * (P(:, 4) - P(:, 2)), 0, ...
    'Color', col.head, 'LineWidth', 1.4, 'MaxHeadSize', 0.5);
hp = R.opts.headPoly([1:end 1], :);  tp = R.opts.torsoPoly([1:end 1], :);
plot(ax0, hp(:, 1), hp(:, 2), '-', 'Color', col.head, 'LineWidth', 1);
plot(ax0, tp(:, 1), tp(:, 2), '-', 'Color', col.ref, 'LineWidth', 1);
if all(isfinite(R.pivot_px))
    plot(ax0, R.pivot_px(1), R.pivot_px(2), '+', 'Color', col.ink, 'MarkerSize', 18, 'LineWidth', 2.5);
    text(ax0, R.pivot_px(1) - 14, R.pivot_px(2) + 40, {'turning point', '(fit, rough)'}, ...
        'Color', col.ink, 'FontSize', 9, 'FontWeight', 'bold', 'HorizontalAlignment', 'right', ...
        'BackgroundColor', [1 1 1]);
end
title(ax0, {'What moves: each tracked corner, frame 1 (rest) ->', ...
    sprintf('held bow (video %.1f s), arrows x%d; blue = head, grey = jacket', R.t_s(kp), sc)}, ...
    'FontWeight', 'normal', 'Color', col.ink, 'FontSize', 10);

% ---- right 1: head turn ------------------------------------------------
ax1 = nexttile(tl, 2, [1 2]);  hold(ax1, 'on');
yl = [min(R.head.turn_deg) - 0.4, max(R.head.turn_deg) + 1.9];
hb = runBands(ax1, R, refPc, yl, col, true);
hT = plot(ax1, x, R.head.turn_deg, '-', 'Color', col.head, 'LineWidth', 2);
off = R.sync.offset_s - refPc;
hS = gobjects(1);  hD = gobjects(1);
for e = 1:numel(R.episodes)
    E = R.episodes(e);
    hS = plot(ax1, E.upStart_s + off, E.base_deg + E.threshold_deg, 'o', 'MarkerSize', 8, ...
        'MarkerFaceColor', col.head, 'MarkerEdgeColor', 'w');
    hD = plot(ax1, E.downStart_s + off, E.hold_deg - E.threshold_deg, 'o', 'MarkerSize', 8, ...
        'MarkerFaceColor', 'w', 'MarkerEdgeColor', col.head, 'LineWidth', 1.5);
    text(ax1, E.abortVideo_s + off + 0.15, E.hold_deg + 0.75, {sprintf('held %.2f deg', E.hold_deg), ...
        sprintf('cut -> way back: %+.2f deg', E.afterAbortChange_deg + E.abortStep_deg)}, ...
        'Color', col.ink2, 'FontSize', 9);
end
ylim(ax1, yl);  xlim(ax1, xl);
ylabel(ax1, {'head turn (deg)', '+ = face down (bow)'});
legend(ax1, [hT hS hD hb], {'head turn (video)', 'motion start', 'way back starts', ...
    'BOTTOM opens (telemetry)', 'motor cut (telemetry)'}, 'Location', 'eastoutside', 'Box', 'off', 'TextColor', col.ink);
title(ax1, 'How much the head turned (bands: orange = motor pushing up, grey = motor off after the cut)', ...
    'FontWeight', 'normal', 'Color', col.ink);
styleAx(ax1, col);

% ---- right 2: positions ------------------------------------------------
ax2 = nexttile(tl, 5, [1 2]);  hold(ax2, 'on');
yl2 = [min([R.head.dx_px; R.head.dy_px; R.torso.dx_px; R.torso.dy_px]) - 5, ...
       max([R.head.dx_px; R.head.dy_px; R.torso.dx_px; R.torso.dy_px; R.head.top_dx_px]) + 5];
runBands(ax2, R, refPc, yl2, col, false);
h1 = plot(ax2, x, R.head.top_dx_px, '-', 'Color', col.head, 'LineWidth', 2);
h2 = plot(ax2, x, R.head.dx_px, '--', 'Color', col.head, 'LineWidth', 1.5);
h3 = plot(ax2, x, R.head.dy_px, ':', 'Color', col.head, 'LineWidth', 1.5);
h4 = plot(ax2, x, R.torso.dx_px, '-', 'Color', col.ref, 'LineWidth', 1.5);
h5 = plot(ax2, x, R.torso.dy_px, ':', 'Color', col.ref, 'LineWidth', 1.5);
ylim(ax2, yl2);  xlim(ax2, xl);
ylabel(ax2, {'moved since frame 1', '(frame-1 pixels)'});
legend(ax2, [h1 h2 h3 h4 h5], {'top of the head, right', 'head centre, right', 'head centre, down', ...
    'jacket, right', 'jacket, down'}, 'Location', 'eastoutside', 'Box', 'off', 'TextColor', col.ink);
title(ax2, 'How far (the jacket''s slow drift = phone parallax: the noise floor for positions)', ...
    'FontWeight', 'normal', 'Color', col.ink);
styleAx(ax2, col);

% ---- right 3: speed ----------------------------------------------------
ax3 = nexttile(tl, 8, [1 2]);  hold(ax3, 'on');
yl3 = [min(R.headTurnSpeed) - 2, max(R.headTurnSpeed) + 2];
runBands(ax3, R, refPc, yl3, col, false);
hV = plot(ax3, x, R.headTurnSpeed, '-', 'Color', col.head, 'LineWidth', 2);
yline(ax3, 0, '-', 'Color', col.ref, 'HandleVisibility', 'off');
ylim(ax3, yl3);  xlim(ax3, xl);
ylabel(ax3, {'turn speed (deg/s)', 'smoothed over 5 frames'});
legend(ax3, hV, {'head turn speed'}, 'Location', 'eastoutside', 'Box', 'off', 'TextColor', col.ink);
title(ax3, 'How fast', 'FontWeight', 'normal', 'Color', col.ink);
styleAx(ax3, col);

% ---- right 4: the telemetry -------------------------------------------
ax4 = nexttile(tl, 11, [1 2]);  hold(ax4, 'on');
yl4 = [-40 50];
hBot = gobjects(1);  hOut = gobjects(1);  hLog = gobjects(1);
for e = 1:numel(R.runs)
    d = R.runs(e).data;
    tt = d.t - refPc;                                  % when the PC received each line
    bot = bitand(d.sw, 2) > 0;
    on = find(diff([false; bot; false]) == 1);  of = find(diff([false; bot; false]) == -1) - 1;
    for j = 1:numel(on)
        x1 = tt(on(j));  x2 = tt(min(of(j) + 1, numel(tt)));
        hBot = patch(ax4, [x1 x2 x2 x1], [yl4(1) yl4(1) 28 28], col.sw, 'FaceAlpha', 0.18, 'EdgeColor', 'none');
    end
    hOut = stairs(ax4, tt, d.climbOut, '-', 'Color', col.motor, 'LineWidth', 2);
    text(ax4, R.runs(e).abortPc - refPc + 0.15, -14, {sprintf('run %s: climbCnt = %d', char('A' + e - 1), ...
        R.runs(e).maxAbsClimbCnt), sprintf('in all %d lines', height(d))}, 'Color', col.ink2, 'FontSize', 9);
end
% the typed commands and the switch after the telemetry ended (whole seconds)
lab = strings(0, 1);  lx = zeros(0, 1);
for i = 1:height(R.log)
    s = shortLog(R.log.text(i));
    if s == "", continue, end
    k = find(lx == R.log.pc(i), 1);
    if isempty(k)
        lx(end + 1, 1) = R.log.pc(i);  lab(end + 1, 1) = s; %#ok<AGROW>
    elseif ~contains(lab(k), s)
        lab(k) = lab(k) + " + " + s;
    end
end
for i = 1:numel(lx)
    hLog = plot(ax4, lx(i) - refPc + [0 1], [34 34], '-', 'Color', col.ink2, 'LineWidth', 3);
    text(ax4, lx(i) - refPc, 39 + 6 * mod(i, 2), lab(i), 'Color', col.ink2, 'FontSize', 8, 'Interpreter', 'none');
end
yline(ax4, 0, '-', 'Color', col.ref, 'HandleVisibility', 'off');
ylim(ax4, yl4);  xlim(ax4, xl);
ylabel(ax4, {'climb motor (%)', '- = up (bow)'});
xlabel(ax4, refTxt);
hh = [hOut hBot hLog];  nm = {'climb motor output', 'BOTTOM switch pressed', 'arduino.log second'};
okH = isgraphics(hh);
legend(ax4, hh(okH), nm(okH), 'Location', 'eastoutside', 'Box', 'off', 'TextColor', col.ink);
title(ax4, 'What the firmware did (telemetry T lines every 50 ms; bars = arduino.log lines, whole seconds)', ...
    'FontWeight', 'normal', 'Color', col.ink);
styleAx(ax4, col);
linkaxes([ax1 ax2 ax3 ax4], 'x');

exportgraphics(fig, file, 'Resolution', 110);
close(fig);
end

function s = shortLog(txt)
% the arduino.log lines worth a bar: commands typed after the telemetry
% ended, and the BOTTOM switch (the rest is in the telemetry)
if contains(txt, "holding where it is"), s = "hold";
elseif startsWith(txt, "> Climb -> 100000"), s = "down 30 %";
elseif contains(txt, "BOTTOM limit switch"), s = "BOTTOM";
else, s = "";
end
end

function h = runBands(ax, R, refPc, yl, col, labels)
% light bands: motor pushing UP (START -> cut), motor off (cut -> END);
% lines: BOTTOM opens (green dashed), motor cut (orange dash-dot)
h = gobjects(1, 2);
for e = 1:numel(R.runs)
    r = R.runs(e);
    a = r.startPc - refPc;  b = r.abortPc - refPc;  c = r.endPc - refPc;
    patch(ax, [a b b a], [yl(1) yl(1) yl(2) yl(2)], col.motor, 'FaceAlpha', 0.10, 'EdgeColor', 'none', 'HandleVisibility', 'off');
    patch(ax, [b c c b], [yl(1) yl(1) yl(2) yl(2)], col.ref, 'FaceAlpha', 0.12, 'EdgeColor', 'none', 'HandleVisibility', 'off');
    h(1) = xline(ax, r.releasePc - refPc, '--', 'Color', col.sw, 'LineWidth', 1.5);
    h(2) = xline(ax, b, '-.', 'Color', col.motor, 'LineWidth', 1.5);
    if labels
        text(ax, a + 0.05, yl(2), sprintf('%s: up', char('A' + e - 1)), 'Color', col.ink2, ...
            'FontSize', 8, 'VerticalAlignment', 'top');
        text(ax, b + 0.05, yl(2), 'motor off', 'Color', col.ink2, 'FontSize', 8, 'VerticalAlignment', 'top');
    end
end
end

function styleAx(ax, col)
ax.Color = 'w';
ax.XColor = col.ink2;  ax.YColor = col.ink2;
ax.GridColor = col.grid;  ax.GridAlpha = 1;
grid(ax, 'on');
box(ax, 'off');
end

function contactSheet(R, file)
% One frame every contactStep_s, labelled with video time, PC time and the head's turn.
v = VideoReader(R.opts.videoFile);
times = 0:R.opts.contactStep_s:v.Duration;
n = numel(times);
cols = 6;  rows = ceil(n / cols);
fig = figure('Visible', 'off', 'Units', 'pixels', 'Position', [0 0 1800 rows * 520 + 80], 'Color', 'w');
theme(fig, "light");
tl = tiledlayout(fig, rows, cols, 'TileSpacing', 'tight', 'Padding', 'tight');
title(tl, 'Phone video Video_20261127_141652_495.mp4: one frame every 0.5 s', 'Interpreter', 'none', ...
    'FontWeight', 'bold');
for i = 1:n
    v.CurrentTime = min(times(i), v.Duration - 1 / v.FrameRate);
    ts = v.CurrentTime;                                % the time stamp of the frame read next
    fr = readFrame(v);
    [~, k] = min(abs(R.t_s - ts));                     % the same frame in the tracking
    ax = nexttile(tl);
    imshow(fr, 'Parent', ax);
    title(ax, sprintf('%.2f s | PC %s | head %+.1f deg', R.t_s(k), ...
        string(R.pcTime(k), 'HH:mm:ss.SS'), R.head.turn_deg(k)), 'FontSize', 8, 'FontWeight', 'normal');
end
exportgraphics(fig, file, 'Resolution', 90);
close(fig);
end

function c = hex(h)
h = char(h);
c = [hex2dec(h(2:3)) hex2dec(h(4:5)) hex2dec(h(6:7))] / 255;
end
