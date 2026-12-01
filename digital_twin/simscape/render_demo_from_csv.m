function R = render_demo_from_csv(opts)
%RENDER_DEMO_FROM_CSV  Draw the demo-mano pictures and video again from the saved joint angles (no simulation).
%   R = render_demo_from_csv()                         stills + front view + video
%   R = render_demo_from_csv(struct('video', false))   pictures only
%   options (all optional):
%     opts.video    true/false   make the video (default true)
%     opts.frames   draw only the first N video frames (quick test)
%     opts.outDir   folder for the files (default: digital_twin/results)
%     opts.P        the model numbers to use (default: sm_params())
%   The captions say whether the CSV's demo bowed the head (it did if its
%   climb ever left BOTTOM). Without a bow they say "no head bow: climb not
%   connected (team, on purpose)", as the robot was for the 30 Nov video and
%   the 1 Dec 2026 manos.
%
%   Run it with:
%     matlab -batch "addpath('<digital_twin>/simscape'); render_demo_from_csv"
%
%   WHY? make_alzona_sm_visuals.m SIMULATES the Simscape model and then
%   draws it. The simulation's joint angles are already saved in
%   results/simscape_mano_demo.csv (one row every 10 ms). To change only
%   the LOOK of the robot, there is no need to simulate again: this file
%   reads the CSV and draws with render_alzona_sm, exactly like
%   make_alzona_sm_visuals does (same pose rule poseAt, same captions,
%   same picture times). Simulink is not loaded at all.
%
%   WRITES (in results/)
%     simscape_rest.png           t = 0, the power-on pose (whole robot)
%     simscape_arm120_elbow.png   at the "still" time of sm_demo_numbers (8.5 s); the
%                                 name is from 28 Nov: 120 firmware deg = ~91 real deg
%     alzona_look_front.png       the same moment, seen straight from the front
%     simscape_mano_demo.mp4      the whole demo, 25 frames/s, two views side
%                                 by side (front-right and the right side),
%                                 upper body, so the arm and the head bow
%                                 are big enough to see
%   R.frameDraw_ms   time to MOVE the robot for one frame (both views)
%   R.frameTotal_ms  time per frame including drawing + grabbing the image

if nargin < 1, opts = struct(); end
if ~isfield(opts, 'video'), opts.video = true; end
if ~isfield(opts, 'frames'), opts.frames = Inf; end
here = fileparts(mfilename('fullpath'));
addpath(here, fullfile(here, '..', 'plant'), fullfile(here, '..', 'fw'));
resDir = fullfile(here, '..', 'results');
outDir = resDir;
if isfield(opts, 'outDir'), outDir = opts.outDir; end
if isfield(opts, 'P'), P = opts.P; else, P = sm_params(); end
geo = sm_geometry(P);
% the saved simulation: one column per signal, one row every 10 ms
Y = table2struct(readtable(fullfile(resDir, 'simscape_mano_demo.csv')), 'ToScalar', true);
cp = sm_demo_numbers(P);
cp.bow = any(Y.bottomPressed < 0.5);                          % did the simulated demo bow the head?
fprintf('render_demo_from_csv: %d samples, t = %.2f ... %.2f s\n', numel(Y.t_s), Y.t_s(1), Y.t_s(end));

%% stills (same moments as make_alzona_sm_visuals), whole robot, 840 x 1000
q0 = poseAt(Y, 1, P);
h = stillFigure(geo, q0);
caption(h.fig, Y, 1, 'at rest (power-on pose)', cp);
R.stills{1} = saveStill(h, fullfile(outDir, 'simscape_rest.png'));
[~, kUp] = min(abs(Y.t_s - cp.tStill));
qUp = poseAt(Y, kUp, P);
h = stillFigure(geo, qUp);
caption(h.fig, Y, kUp, demoPoseText(cp), cp);
R.stills{2} = saveStill(h, fullfile(outDir, 'simscape_arm120_elbow.png'));
h = stillFigure(geo, qUp);
h.setView(90, 4);                          % straight from the front
caption(h.fig, Y, kUp, 'front view of the mano pose', cp);
R.stills{3} = saveStill(h, fullfile(outDir, 'alzona_look_front.png'));
fprintf('  stills:\n%s', sprintf('    %s\n', R.stills{:}));
R.stlUsed = h.look.stlUsed;

%% video: two views of the upper body in one frame
if opts.video
    f3 = fullfile(outDir, 'simscape_mano_demo.mp4');
    % the figure must fit on the screen: getframe only grabs what is on it
    % (this PC's screen is 1024 x 600, so the frame is about 1000 x 530)
    scr = get(groot, 'ScreenSize');
    fig = figure('Visible', 'off', 'Position', [1 1 min(1000, scr(3) - 24) min(560, scr(4) - 70)]);
    theme(fig, "light");
    ax1 = axes(fig, 'Position', [0 0.13 0.5 0.77]);
    ax2 = axes(fig, 'Position', [0.5 0.13 0.5 0.77]);
    h1 = render_alzona_sm(geo, q0, ax1);
    h2 = render_alzona_sm(geo, q0, ax2);
    fig.Color = h1.look.bg;
    h1.setView(35, 8, 12.5, [0.08 0 0.28]);    % front-right, upper body
    h2.setView(0, 5, 12.5, [0.12 0 0.28]);     % from the robot's right side
    % the skirt goes on below the views: a plain band keeps the caption readable
    annotation(fig, 'rectangle', [0 0 1 0.135], 'FaceColor', h1.look.bg, 'EdgeColor', 'none');
    annotation(fig, 'textbox', [0.02 0.84 0.4 0.05], 'String', 'front-right view', ...
        'EdgeColor', 'none', 'FontSize', 10, 'Color', [0.35 0.35 0.35]);
    annotation(fig, 'textbox', [0.52 0.84 0.4 0.05], 'String', 'right side view', ...
        'EdgeColor', 'none', 'FontSize', 10, 'Color', [0.35 0.35 0.35]);
    txt = caption(fig, Y, 1, '', cp, 9);
    vw = VideoWriter(f3, 'MPEG-4');
    vw.FrameRate = 25;
    vw.Quality = 90;
    open(vw);
    tFrames = 0:1 / vw.FrameRate:cp.tEnd;
    tFrames = tFrames(1:min(end, opts.frames));
    tMove = zeros(size(tFrames));  tAll = tMove;
    drawnow;
    fr = getframe(fig);                       % the first grab fixes the frame size (even numbers for MPEG-4)
    H = 2 * floor(size(fr.cdata, 1) / 2);
    W = 2 * floor(size(fr.cdata, 2) / 2);
    for i = 1:numel(tFrames)
        wall = tic;
        [~, k] = min(abs(Y.t_s - tFrames(i)));
        q = poseAt(Y, k, P);
        render_alzona_sm(geo, q, h1);      % move the robot: one matrix per body, per view
        render_alzona_sm(geo, q, h2);
        set(txt, 'String', captionText(Y, k, '', cp));
        tMove(i) = toc(wall);
        drawnow;
        fr = getframe(fig);
        img = fr.cdata;
        if size(img, 1) < H || size(img, 2) < W         % (should not happen: grab it off-screen instead)
            img = print(fig, '-RGBImage', '-r0');
        end
        img = img(1:H, 1:W, :);
        writeVideo(vw, img);
        tAll(i) = toc(wall);
    end
    close(vw);
    close(fig);
    R.video = f3;
    R.frameSize = size(img);
    R.frameDraw_ms = 1000 * median(tMove);
    R.frameTotal_ms = 1000 * median(tAll);
    fprintf('  video: %s (%d frames, %dx%d)\n', f3, numel(tFrames), size(img, 2), size(img, 1));
    fprintf('  per frame: move the robot (both views) %.1f ms, total with drawing + grabbing %.0f ms (median)\n', ...
        R.frameDraw_ms, R.frameTotal_ms);
end
end

% =====================================================================
function h = stillFigure(geo, q)
% An 840 x 1000 figure for a still picture (exportgraphics draws the whole
% figure even when it is bigger than the screen).
fig = figure('Visible', 'off', 'Position', [1 1 840 1000]);
theme(fig, "light");
ax = axes(fig, 'Position', [0 0.13 1 0.77]);
h = render_alzona_sm(geo, q, ax);
fig.Color = h.look.bg;
end

function f = saveStill(h, f)
drawnow;
exportgraphics(h.fig, f, 'Resolution', 150, 'BackgroundColor', 'current');
close(h.fig);
end

function q = poseAt(Y, k, P)
% Joint angles (deg) of sample k, from the Simscape outputs.
% (the same rule as poseAt in make_alzona_sm_visuals.m)
q.shoulder = P.right.armAngleScale * Y.shoulder_deg(k);   % the REAL arm angle (shoulder_deg = gearbox output = firmware degrees; plant_params armAngleScale, 1 Dec 2026)
q.elbow = Y.elbowJoint_deg(k);
q.wrist = P.sm.wristSign * (Y.servo_d8_deg(k) - P.smx.servoInit_deg(2));
q.d27 = P.sm.d27Sign * (Y.servo_d27_deg(k) - P.smx.servoInit_deg(3)) + P.right.elbowPlane_deg;
q.bow = Y.bow_deg(k);
q.climb = Y.climb_deg(k);
end

function t = caption(fig, Y, k, extra, cp, fs)
% (the same captions as make_alzona_sm_visuals.m). fs = the top lines' font
% size (11; the two-view video uses 9 so its lines stay above the view
% labels: 1 Dec 2026, they were printed over the left label)
if nargin < 6, fs = 11; end
annotation(fig, 'textbox', [0.02 0.895 0.96 0.10], 'String', ...
    [{'ALZONA digital twin - Simscape Multibody 3D plant (alzona\_arm\_sm), scripted mano with a demo controller'}, ...
    demoSettingText(cp)], 'EdgeColor', 'none', 'FontSize', fs, 'Color', [0.1 0.1 0.1]);
t = annotation(fig, 'textbox', [0.02 0.02 0.96 0.12], 'String', captionText(Y, k, extra, cp), ...
    'EdgeColor', 'none', 'FontSize', 11, 'FontName', 'Consolas', 'Color', [0.2 0.2 0.2]);
end

function s = demoSettingText(cp)
% The setting lines of every caption (the same in make_alzona_sm_visuals.m
% and render_demo_from_csv.m), a cell: one or two lines.
s = {sprintf(['demo controller (not the firmware): arm target %.0f firmware deg (2282fbf3 line 336) = %.0f real deg ' ...
    '(armAngleScale %.2f, ESTIMATE, 1 Dec 2026)'], cp.top_deg, cp.armScale * cp.top_deg, cp.armScale)};
if ~cp.bow
    s{end + 1} = 'no head bow: climb not connected (team, on purpose), as for the 30 Nov video and the 1 Dec 2026 manos';
end
end

function s = demoPoseText(cp)
if cp.bow
    s = 'mano: arm up, elbow bent, wrist turned, head bowed';
else
    s = 'mano: arm up, elbow bent, wrist turned, hand at the visor';
end
end

function s = captionText(Y, k, extra, cp)
s = sprintf(['t = %5.2f s   shoulder %6.1f deg (firmware) = %5.1f deg real   elbow bend %6.1f deg   wrist servo %6.1f deg\n' ...
             'climb shaft %7.1f deg   head bow %4.2f deg   TOP %d  BOTTOM %d   %s'], ...
    Y.t_s(k), Y.shoulder_deg(k), cp.armScale * Y.shoulder_deg(k), Y.elbowJoint_deg(k), Y.servo_d8_deg(k), ...
    Y.climb_deg(k), Y.bow_deg(k), round(Y.topPressed(k)), round(Y.bottomPressed(k)), extra);
end
