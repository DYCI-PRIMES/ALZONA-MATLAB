function V = make_alzona_twin_visuals(opts)
%MAKE_ALZONA_TWIN_VISUALS  A still and a video of the JOINED twin doing a mano (Stateflow firmware + Simscape plant).
%   V = make_alzona_twin_visuals()                      still + video
%   V = make_alzona_twin_visuals(struct('video', false)) still only
%
%   WHAT IT DOES
%     1. Takes the mano run of the joined model simulink/alzona_twin.slx from
%        results/alzona_twin_runs.mat (made by compare_alzona_twin.m; it is
%        run first if the file has no mano).
%     2. Draws ALZONA in 3D from the joined model's joint angles, with
%        simscape/render_alzona_sm.m (the real 3D-print parts, the same joint
%        rule as the Simscape joints). The pose mapping is the one of
%        poseAt() in simscape/make_alzona_sm_visuals.m.
%     3. Writes
%          results/alzona_twin_mano.png   the arm at its highest, with the caption
%          results/alzona_twin_mano.mp4   the whole mano, 20 frames per second
%        Every frame's caption: time, the firmware's phase (rightSide.phase and
%        manoClimb, straight from the Stateflow chart) and the two motor duties.
%   Unlike simscape/simscape_mano_demo.mp4 (a scripted DEMO controller), here
%   the motion comes from the robot's firmware logic in closed loop.

if nargin < 1, opts = struct(); end
if ~isfield(opts, 'video'), opts.video = true; end
if ~isfield(opts, 'fps'), opts.fps = 20; end
root = twin_paths();
resDir = fullfile(root, 'results');
matFile = fullfile(resDir, 'alzona_twin_runs.mat');
if ~isfile(matFile) || ~ismember('mano', who('-file', matFile))
    compare_alzona_twin("mano");
end
S = load(matFile, 'mano');
J = S.mano.joined;
Y = J.Y;
E = J.events;
P = sm_params();
geo = sm_geometry(P);
phaseNames = J.phaseNames;
mcNames = J.manoClimbNames;
title1 = 'ALZONA joined twin: Stateflow firmware 2282fbf3 + Simscape plant (fitted), a mano typed at 1 s';

% ---- the still: the arm at its highest
[~, kUp] = max(Y.shoulder_deg);
h = render_alzona_sm(geo, poseAt(Y, kUp, P));
caption(h, title1, captionText(Y, kUp, phaseNames, mcNames));
f1 = fullfile(resDir, 'alzona_twin_mano.png');
exportgraphics(h.fig, f1, 'Resolution', 150);
close(h.fig);
fprintf('make_alzona_twin_visuals: still %s (t = %.2f s, arm %.1f deg)\n', f1, Y.t_s(kUp), Y.shoulder_deg(kUp));
V.still = f1;
V.still_t_s = Y.t_s(kUp);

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
    txt = caption(h, title1, captionText(Y, 1, phaseNames, mcNames));
    wall = tic;
    nF = 0;
    for tf = 0.5:1 / vw.FrameRate:tEnd
        [~, k] = min(abs(Y.t_s - tf));
        render_alzona_sm(geo, poseAt(Y, k, P), h);
        set(txt, 'String', captionText(Y, k, phaseNames, mcNames));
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
q.shoulder = Y.shoulder_deg(k);
q.elbow = Y.elbowJoint_deg(k);
q.wrist = P.sm.wristSign * (Y.servo_d8_deg(k) - P.smx.servoInit_deg(2));
q.d27 = P.sm.d27Sign * (Y.servo_d27_deg(k) - P.smx.servoInit_deg(3)) + P.right.elbowPlane_deg;
q.bow = Y.bow_deg(k);
q.climb = Y.climb_deg(k);
end

function t = caption(h, title1, s)
annotation(h.fig, 'textbox', [0.02 0.90 0.96 0.08], 'String', title1, ...
    'EdgeColor', 'none', 'FontSize', 12, 'Color', [0.1 0.1 0.1]);
t = annotation(h.fig, 'textbox', [0.02 0.02 0.96 0.12], 'String', s, ...
    'EdgeColor', 'none', 'FontSize', 11, 'FontName', 'Consolas', 'Color', [0.2 0.2 0.2], ...
    'Interpreter', 'none');
end

function s = captionText(Y, k, phaseNames, mcNames)
ph = phaseNames{Y.sidePhase(k) + 1};
mc = mcNames{Y.manoClimb(k) + 1};
s = sprintf(['t = %5.2f s   phase %-13s climb %-11s   duty: arm %+4.0f %%  climb %+4.0f %%\n' ...
             'shoulder %6.1f deg   elbow bend %6.1f deg   climb shaft %7.1f deg   head bow %5.2f deg   TOP %d BOTTOM %d'], ...
    Y.t_s(k), ph, mc, Y.dutyRight(k), Y.dutyClimb(k), Y.shoulder_deg(k), Y.elbowJoint_deg(k), ...
    Y.climb_deg(k), Y.bow_deg(k), round(Y.topPressed(k)), round(Y.bottomPressed(k)));
end
