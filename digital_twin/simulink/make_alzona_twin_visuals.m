function V = make_alzona_twin_visuals(opts)
%MAKE_ALZONA_TWIN_VISUALS  A still and a video of the JOINED twin doing a mano (Stateflow firmware + Simscape plant).
%   V = make_alzona_twin_visuals()                      still + video
%   V = make_alzona_twin_visuals(struct('video', false)) still only
%   opts.run   which run of results/alzona_twin_runs.mat to draw:
%              "manoClimbUnplugged" (default since 1 Dec 2026) = firmware
%              2282fbf3 as written (mano target 120 firmware deg = ~91 real
%              deg with armAngleScale 0.76, plant_params) with the CLIMB NOT
%              CONNECTED, as the team left the robot ON PURPOSE for the mano
%              video of 30 Nov 2026 and the manos of 1 Dec 2026 (not a robot
%              fault): no climb motor torque and no climb encoder counts. The
%              firmware still runs its climb logic (the robot's log of 1 Dec:
%              "no encoder count at all" at +2 s, the way down refused at +5 s
%              because BOTTOM is pressed), and the head stays still while the
%              hand rests at the visor, as in the video.
%              "mano" = the robot as designed (climb connected, its encoder
%              working): the head bows (about 7 deg in the top pause) and the
%              visor moves toward the hand (contact is not modelled).
%              (Until 1 Dec 2026 17:42 the default was "manoEncoderDead": the
%              climb's encoder dead but its motor driven, so the head bowed
%              8.4 deg at 3.0-6.5 s with the visor over the hand. Retired.)
%
%   WHAT IT DOES
%     1. Takes that run of the joined model simulink/alzona_twin.slx from
%        results/alzona_twin_runs.mat (made by compare_alzona_twin.m; it is
%        run first if the file does not have it).
%     2. Draws ALZONA in 3D from the joined model's joint angles, with
%        simscape/render_alzona_sm.m (the real 3D-print parts, the same joint
%        rule as the Simscape joints). The pose mapping is the one of
%        poseAt() in simscape/make_alzona_sm_visuals.m.
%     3. Writes
%          results/alzona_twin_mano.png   the middle of the firmware's 3 s top pause
%                                         (S_TOP_PAUSE: arm up, elbow bent, wrist turned),
%                                         with the caption (before 30 Nov 2026: the
%                                         arm at its highest, wrist still turning)
%          results/alzona_twin_mano_closeup.png  the same moment, upper body only,
%                                         seen from her right front, about where the
%                                         team's phone was in the mano video of
%                                         30 Nov 2026 (data/video/), to compare with
%                                         results/video_mano_2026-11-30_frames.png
%          results/alzona_twin_mano.mp4   the whole mano, 20 frames per second
%          results/alzona_clone_mano_top.png  the same moment, for the award
%                                         report: no text, light background,
%                                         seen from a camera like the team's
%                                         phone at 8.0 s of the 30 Nov video
%                                         (helmet, hand, forearm and sleeve;
%                                         compare results/video_mano_top_real.png)
%        Every frame's caption: time, the firmware's phase (rightSide.phase and
%        manoClimb, straight from the Stateflow chart) and the two motor duties.
%   Unlike simscape/simscape_mano_demo.mp4 (a scripted DEMO controller), here
%   the motion comes from the robot's firmware logic in closed loop.

if nargin < 1, opts = struct(); end
if ~isfield(opts, 'video'), opts.video = true; end
if ~isfield(opts, 'fps'), opts.fps = 20; end
if ~isfield(opts, 'run'), opts.run = "manoClimbUnplugged"; end
runName = char(opts.run);
root = twin_paths();
resDir = fullfile(root, 'results');
matFile = fullfile(resDir, 'alzona_twin_runs.mat');
if ~isfile(matFile) || ~ismember(runName, who('-file', matFile))
    compare_alzona_twin(string(runName));
end
S = load(matFile, runName);
J = S.(runName).joined;
Y = J.Y;
E = J.events;
P = sm_params();
geo = sm_geometry(P);
phaseNames = J.phaseNames;
mcNames = J.manoClimbNames;
ks = P.right.armAngleScale;
line2 = sprintf('firmware as written: target 120 firmware deg = %.0f real deg (armAngleScale %.2f, ESTIMATE: video 30 Nov + log 1 Dec)', ...
    120 * ks, ks);
unplugged = strcmp(runName, 'manoClimbUnplugged');
if unplugged
    line3 = sprintf(['climb not connected (team, on purpose) as on 30 Nov / 1 Dec: ' ...
        'no climb torque or counts, head still (|bow| <= %.2f deg)'], max(abs(Y.bow_deg)));
else
    line3 = 'climb connected, its encoder working (the robot as designed): the head bows (contact with the hand is not modelled)';
end
title1 = {'ALZONA joined twin: Stateflow firmware 2282fbf3 + Simscape plant (fitted), a mano typed at 1 s', line2, line3};

% ---- the still: the middle of the 3 s top pause = the full mano pose (the
% wrist has turned). Without a top pause (a failed mano): the arm at its highest.
kPause = find(strcmp(phaseNames(Y.sidePhase + 1), 'S_TOP_PAUSE'));
if isempty(kPause)
    [~, kUp] = max(Y.shoulder_deg);
else
    kUp = kPause(round(numel(kPause) / 2));
end
h = render_alzona_sm(geo, poseAt(Y, kUp, P));
caption(h, title1, captionText(Y, kUp, phaseNames, mcNames, ks, unplugged));
f1 = fullfile(resDir, 'alzona_twin_mano.png');
exportgraphics(h.fig, f1, 'Resolution', 150);
close(h.fig);
fprintf('make_alzona_twin_visuals: still %s (t = %.2f s, arm %.1f firmware deg = %.1f real deg, head bow %.2f deg)\n', ...
    f1, Y.t_s(kUp), Y.shoulder_deg(kUp), ks * Y.shoulder_deg(kUp), Y.bow_deg(kUp));
V.still = f1;
V.still_t_s = Y.t_s(kUp);

% ---- the same moment, close up on the arm and head, from her right front
fig = figure('Visible', 'off', 'Position', [1 1 1100 1000]);
theme(fig, "light");
ax = axes(fig, 'Position', [0 0.13 1 0.80]);
h = render_alzona_sm(geo, poseAt(Y, kUp, P), ax);
fig.Color = h.look.bg;
h.setView(40, 6, 5.5, [0.10 -0.06 0.465]);   % az 40 = 50 deg from straight ahead, on her right; chest up
ax.Clipping = 'on';  zlim(ax, [0.18 1.3]);  % cut the picture at the chest, above the caption
caption(h, title1, captionText(Y, kUp, phaseNames, mcNames, ks, unplugged));
f3 = fullfile(resDir, 'alzona_twin_mano_closeup.png');
exportgraphics(h.fig, f3, 'Resolution', 150, 'BackgroundColor', 'current');
close(h.fig);
fprintf('make_alzona_twin_visuals: close-up %s\n', f3);
V.closeup = f3;

% ---- the same moment for the award report: a camera like the team's phone
% at 8.0 s of the 30 Nov video, no text, light background
if unplugged
    V.report = reportStill(geo, poseAt(Y, kUp, P), fullfile(resDir, 'alzona_clone_mano_top.png'));
    fprintf('make_alzona_twin_visuals: report still %s\n', V.report);
end

% ---- the video: from just before the command to 1.5 s after "MANO DONE"
if opts.video
    tEnd = Y.t_s(end);
    kDone = find(E.name == "MANO_DONE", 1);
    if ~isempty(kDone), tEnd = min(tEnd, E.t_s(kDone) + 1.5); end
    f2 = fullfile(resDir, 'alzona_twin_mano.mp4');
    vw = VideoWriter(f2, 'MPEG-4');
    vw.FrameRate = opts.fps;
    vw.Quality = 90;
    open(vw);
    h = render_alzona_sm(geo, poseAt(Y, 1, P));
    txt = caption(h, title1, captionText(Y, 1, phaseNames, mcNames, ks, unplugged));
    wall = tic;
    nF = 0;
    for tf = 0.5:1 / vw.FrameRate:tEnd
        [~, k] = min(abs(Y.t_s - tf));
        render_alzona_sm(geo, poseAt(Y, k, P), h);
        set(txt, 'String', captionText(Y, k, phaseNames, mcNames, ks, unplugged));
        drawnow;
        try
            fr = getframe(h.fig);
            img = fr.cdata;
        catch
            img = print(h.fig, '-RGBImage', '-r0');
        end
        writeVideo(vw, img);
        nF = nF + 1;
    end
    close(vw);
    close(h.fig);
    fprintf('make_alzona_twin_visuals: video %s (%d frames, %.1f s of robot time, %.0f s wall)\n', ...
        f2, nF, tEnd - 0.5, toc(wall));
    V.video = f2;
    V.frames = nF;
end
end

% =====================================================================
function q = poseAt(Y, k, P)
% Joint angles (deg) of sample k - the SAME mapping as poseAt() in
% simscape/make_alzona_sm_visuals.m (the joined model logs the same outports).
q.shoulder = P.right.armAngleScale * Y.shoulder_deg(k);   % the REAL arm angle (shoulder_deg = gearbox output = firmware degrees; plant_params armAngleScale, 1 Dec 2026)
q.elbow = Y.elbowJoint_deg(k);
q.wrist = P.sm.wristSign * (Y.servo_d8_deg(k) - P.smx.servoInit_deg(2));
q.d27 = P.sm.d27Sign * (Y.servo_d27_deg(k) - P.smx.servoInit_deg(3)) + P.right.elbowPlane_deg;
q.bow = Y.bow_deg(k);
q.climb = Y.climb_deg(k);
end

function f = reportStill(geo, q, f)
% The clone at the top of the mano, framed like results/video_mano_top_real.png
% (frame 8.0 s of the team video of 30 Nov 2026, 560 x 1110 px): helmet, hand,
% forearm and sleeve, seen from her right front at about helmet height.
% CAMERA: FITTED on 1 Dec 2026 to that frame by matching the twin's helmet
% (ear ring + the helmet's back/top outline; focal length fixed at 1000 px,
% fit error 5.8 px rms; scratchpad work, ESTIMATE): it sits 66.8 deg from
% her straight-ahead, about 8 cm above the helmet centre, 0.66 m away.
% Its position is relative to the head (it moves with the bow pivot).
Rc = [0.95573020 0.29424442 0; 0.08662589 -0.28136805 -0.95568194; -0.28120408 0.91337410 -0.29440112];   % rows: image right, image down, view direction (world)
C0 = [0.25819941 -0.60361678 0.67583937];      % camera centre for the head pivot at x = 0 (m, world)
fpx = 1000;  pp = [360 470];  win = [560 1110];  % focal length, principal point and size of the real frame (px)
piv = geo.joints(strcmp({geo.joints.name}, 'bow')).p_m;
Cc = C0 + [piv(1) 0 0];
k = 2;                                          % render at 2x: the still is 1120 x 2220 px
fig = figure('Visible', 'off', 'Position', [1 1 1280 1280], 'Color', [0.96 0.965 0.97]);
theme(fig, "light");
ax = axes(fig, 'Position', [0 0 1 1]);
h = render_alzona_sm(geo, q, ax);
fig.Color = [0.96 0.965 0.97];
camproj(ax, 'perspective');  campos(ax, Cc);  camtarget(ax, Cc + Rc(3, :));  camup(ax, -Rc(2, :));
camva(ax, 2 * atand(640 / fpx));
delete(findobj(ax, 'Type', 'light'));
l = [camlight(ax, -38, 34, 'infinite'), camlight(ax, 55, 12, 'infinite'), camlight(ax, 'headlight')];
l(1).Color = [0.80 0.78 0.74];  l(2).Color = [0.36 0.38 0.42];  l(3).Color = [0.30 0.30 0.30];
ax.Clipping = 'off';
drawnow;
img = print(fig, '-RGBImage', sprintf('-r%d', round(96 * k)));
close(fig);
s = size(img, 1) / 1280;                        % pixels per figure pixel
c = round(s * (640 + [-pp(1), win(1) - pp(1)]));   % columns of the real frame's window
r = round(s * (640 + [-pp(2), win(2) - pp(2)]));   % rows
c = max(1, c(1) + 1):min(size(img, 2), c(2));
r = max(1, r(1) + 1):min(size(img, 1), r(2));
imwrite(img(r, c, :), f);
end

function t = caption(h, title1, s)
annotation(h.fig, 'textbox', [0.02 0.88 0.96 0.11], 'String', title1, ...
    'EdgeColor', 'none', 'FontSize', 10, 'Color', [0.1 0.1 0.1], 'Interpreter', 'none');
t = annotation(h.fig, 'textbox', [0.02 0.02 0.96 0.12], 'String', s, ...
    'EdgeColor', 'none', 'FontSize', 11, 'FontName', 'Consolas', 'Color', [0.2 0.2 0.2], ...
    'Interpreter', 'none');
end

function s = captionText(Y, k, phaseNames, mcNames, ks, unplugged)
% unplugged: the climb is not connected, so its duty is only what the
% firmware SENDS (no motor is there to get it)
ph = phaseNames{Y.sidePhase(k) + 1};
mc = mcNames{Y.manoClimb(k) + 1};
sent = '';  cTxt = '';
if unplugged, sent = ' (sent)';  cTxt = 'climb not connected:  '; end
s = sprintf(['t = %5.2f s   phase %-13s climb %-11s   duty: arm %+4.0f %%  climb %+4.0f %%%s\n' ...
             'shoulder %6.1f deg (firmware) = %5.1f deg real   elbow bend %5.1f deg\n' ...
             '%sclimb shaft %5.1f deg   head bow %5.2f deg'], ...
    Y.t_s(k), ph, mc, Y.dutyRight(k), Y.dutyClimb(k), sent, Y.shoulder_deg(k), ks * Y.shoulder_deg(k), Y.elbowJoint_deg(k), ...
    cTxt, Y.climb_deg(k), Y.bow_deg(k));
end
