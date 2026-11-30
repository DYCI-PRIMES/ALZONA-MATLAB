function h = render_alzona_sm(geo, q, target)
%RENDER_ALZONA_SM  Draw ALZONA in 3D (looking like the real robot), moved by the Simscape model's joint rule.
%   h = render_alzona_sm(geo, q)          new figure (invisible), robot in pose q
%   h = render_alzona_sm(geo, q, ax)      draw into these axes
%   render_alzona_sm(geo, q, h)           move an already drawn robot to pose q (fast, for videos)
%
%   geo  from sm_geometry(sm_params())
%   q    joint angles in degrees: q.shoulder, q.elbow, q.wrist, q.d27, q.bow, q.climb
%   h    struct: h.fig, h.ax, h.tf (one hgtransform per moving body),
%        h.bodyNames, h.patches (every drawn object), h.lights, h.look
%        (camera numbers, background, which real 3D-print parts were used)
%        h.setView(az, el)              turn the camera (and its lights)
%        h.setView(az, el, va, target)  ... also zoom (view angle, deg) and aim (m)
%
%   The new figure is 960 x 1000 pixels, made lower when the screen is
%   lower (this PC: 960 x 530), so that getframe can grab the whole figure.
%
%   HOW IT WORKS
%   1. alzona_look(geo) gives the LOOK: every piece of the robot (helmet,
%      sleeves, gold vines, skirt, ...) as triangles in the frame of the
%      body it rides on ('torso', 'head', 'shoulder', 'upper', 'forearm',
%      'hand', 'climbShaft').
%   2. Each body gets ONE hgtransform (a "moving frame" in MATLAB
%      graphics). All its pieces are drawn inside it once.
%   3. To move the robot, sm_fk(geo, q) gives each body's 4x4 matrix -
%      the SAME joint rule as the Simscape joints - and only the
%      hgtransform matrices are changed (one per drawn body). Nothing is
%      built again, so a video frame is fast (~3 ms to move the robot).
%   So the pictures look like ALZONA, but the joints move exactly as the
%   physics says. check_alzona_sm.m shows that sm_fk puts the palm exactly
%   where Simscape's Transform Sensor says it is.
%
%   WHY NOT THE MECHANICS EXPLORER? Simscape's own 3D window needs Java and
%   a desktop session; the twin's scripts run in "matlab -batch" (no Java).

% ---- fast path: move an existing drawing ----
if nargin >= 3 && isstruct(target) && isfield(target, 'tf')
    h = target;
    T = sm_fk(geo, q);
    for k = 1:numel(h.bodyNames)
        h.tf(k).Matrix = T.(h.bodyNames{k});
    end
    return
end

% ---- first call: build the drawing ----
L = alzona_look(geo);
if nargin >= 3 && isgraphics(target, 'axes')
    ax = target;
    fig = ancestor(ax, 'figure');
else
    % 960 x 1000 pixels, lower if the screen is lower: getframe only grabs
    % the part of a figure that is on the screen. 960 wide keeps the two
    % caption lines on two lines. The top 10 % and bottom 13 % stay free
    % for caption text.
    scr = get(groot, 'ScreenSize');
    fig = figure('Visible', 'off', 'Position', [1 1 min(960, scr(3) - 24) min(1000, scr(4) - 70)]);
    theme(fig, "light");
    fig.Color = L.bg;
    ax = axes(fig, 'Position', [0 0.13 1 0.77]);
end
hold(ax, 'on');
axis(ax, 'off');
ax.Color = 'none';
T = sm_fk(geo, q);

% one hgtransform per body, with all its pieces inside
bodyNames = unique({L.parts.body}, 'stable');
tf = gobjects(numel(bodyNames), 1);
objs = gobjects(0);
for k = 1:numel(bodyNames)
    tf(k) = hgtransform('Parent', ax, 'Matrix', T.(bodyNames{k}));
    inBody = L.parts(strcmp({L.parts.body}, bodyNames{k}));
    % painted skirt: a surface with a picture on it
    isPic = arrayfun(@(p) ~isempty(p.C), inBody);
    for p = inBody(isPic)
        m = L.mat.(p.mat);
        objs(end+1) = surface('Parent', tf(k), 'XData', p.X, 'YData', p.Y, 'ZData', p.Z, ...
            'CData', p.C, 'FaceColor', 'texturemap', 'EdgeColor', 'none', 'FaceLighting', 'flat', ...
            'AmbientStrength', m.amb, 'DiffuseStrength', m.diff, 'SpecularStrength', m.spec, ...
            'SpecularExponent', m.exp, 'BackFaceLighting', 'reverselit'); %#ok<AGROW>
    end
    % everything else: ONE patch per material (fewer objects = faster)
    rest = inBody(~isPic);
    mats = unique({rest.mat}, 'stable');
    for j = 1:numel(mats)
        grp = rest(strcmp({rest.mat}, mats{j}));
        [F, V] = joinParts(grp);
        m = L.mat.(mats{j});
        objs(end+1) = patch('Parent', tf(k), 'Faces', F, 'Vertices', V, 'FaceColor', m.color, ...
            'EdgeColor', 'none', 'FaceLighting', 'gouraud', 'AmbientStrength', m.amb, ...
            'DiffuseStrength', m.diff, 'SpecularStrength', m.spec, 'SpecularExponent', m.exp, ...
            'SpecularColorReflectance', m.scr, 'BackFaceLighting', 'reverselit'); %#ok<AGROW>
    end
end

% a soft floor and a shadow under the skirt (they do not move)
objs = [objs, floorAndShadow(ax, L)];

% camera + lights
axis(ax, 'equal');
lim = 1.3;
xlim(ax, [-lim lim]);  ylim(ax, [-lim lim]);  zlim(ax, [L.floorZ - 0.05, 1.3]);
ax.Clipping = 'off';
lights = aimCamera(ax, L.cam, L.cam.az, L.cam.el);

h.fig = fig;
h.ax = ax;
h.tf = tf;
h.bodyNames = bodyNames;
h.patches = objs;
h.lights = lights;
h.look = struct('cam', L.cam, 'stlUsed', {L.stlUsed}, 'bg', L.bg);
h.setView = @(az, el, varargin) aimCamera(ax, L.cam, az, el, varargin{:});
end

% =====================================================================
function [F, V] = joinParts(grp)
% Put several pieces into one face/vertex list.
nV = arrayfun(@(p) size(p.V, 1), grp);
nF = arrayfun(@(p) size(p.F, 1), grp);
F = zeros(sum(nF), 4);  V = zeros(sum(nV), 3);
iv = 0;  jf = 0;
for p = grp
    Fp = p.F;
    if size(Fp, 2) == 3, Fp = Fp(:, [1 2 3 3]); end
    F(jf + (1:size(Fp, 1)), :) = Fp + iv;
    V(iv + (1:size(p.V, 1)), :) = p.V;
    iv = iv + size(p.V, 1);  jf = jf + size(Fp, 1);
end
end

function objs = floorAndShadow(ax, L)
% A round floor that fades into the background, and a soft shadow.
t = linspace(0, 2*pi, 73);  t(end) = [];
r = [0 0.35 0.7 1.0 1.25];
a = [1 1 0.85 0.4 0];                     % floor: solid in the middle, fading out
[F, V, A] = discMesh(t, r, a, L.floorZ - 0.002);
fl = patch(ax, 'Faces', F, 'Vertices', V, 'FaceColor', L.bg * 0.93, 'EdgeColor', 'none', ...
    'FaceVertexAlphaData', A, 'FaceAlpha', 'interp', 'AlphaDataMapping', 'none', 'FaceLighting', 'none');
r = [0 0.30 0.40 0.48];
a = [0.55 0.45 0.15 0];                   % shadow under the hem
[F, V, A] = discMesh(t, r, a, L.floorZ - 0.001);
sh = patch(ax, 'Faces', F, 'Vertices', V, 'FaceColor', [0.30 0.30 0.34], 'EdgeColor', 'none', ...
    'FaceVertexAlphaData', A, 'FaceAlpha', 'interp', 'AlphaDataMapping', 'none', 'FaceLighting', 'none');
objs = [fl, sh];
end

function [F, V, A] = discMesh(t, r, a, z)
% Rings of points (radius r, angle t) with one alpha per ring.
[R, T] = ndgrid(r, t);
V = [R(:) .* cos(T(:)), R(:) .* sin(T(:)), z + 0 * R(:)];
A = repmat(a(:), numel(t), 1);
m = numel(r);  n = numel(t);
idx = reshape(1:m * n, m, n);
idx = [idx, idx(:, 1)];
p = idx(1:end-1, 1:end-1);  b = idx(2:end, 1:end-1);  c = idx(2:end, 2:end);  e = idx(1:end-1, 2:end);
F = [p(:), b(:), c(:), e(:)];
end

function lights = aimCamera(ax, cam, az, el, va, target)
% Point the camera (az, el in degrees, like view(az, el)) and put soft
% lights around it: a warm key light from the upper left, a cool fill
% from the right, and a weak light from the camera itself.
% Optional: va = view angle (deg, smaller = closer), target = point looked at (m).
if nargin >= 5 && ~isempty(va), cam.va = va; end
if nargin >= 6 && ~isempty(target), cam.target = target; end
dirv = [sind(az) * cosd(el), -cosd(az) * cosd(el), sind(el)];
camproj(ax, 'perspective');
camtarget(ax, cam.target);
campos(ax, cam.target + cam.dist * dirv);
camup(ax, [0 0 1]);
camva(ax, cam.va);
delete(findobj(ax, 'Type', 'light'));
lights = [camlight(ax, -38, 34, 'infinite'), camlight(ax, 55, 12, 'infinite'), camlight(ax, 'headlight')];
lights(1).Color = [0.80 0.78 0.74];
lights(2).Color = [0.36 0.38 0.42];
lights(3).Color = [0.30 0.30 0.30];
end
