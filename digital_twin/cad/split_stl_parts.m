function T = split_stl_parts(opts)
%SPLIT_STL_PARTS  Split the team's print-bed STL files into separate parts and make small copies for the 3D pictures.
%   T = split_stl_parts()                      every .stl file in cad/original
%   T = split_stl_parts(struct('files', {{'belt_ALL_3_pieces.stl'}}))   only these
%
%   Run it with:
%     matlab -batch "addpath('<digital_twin>/cad'); split_stl_parts"
%
%   WHY IS THIS NEEDED?
%   Each STL file is a PRINT-BED layout: several parts lie side by side on
%   the printer bed (z starts at 0). They are not put together the way they
%   sit on the robot. Here one "part" = one connected piece of surface
%   (triangles that share corners).
%
%   WHAT IT WRITES (folder cad/parts)
%     <file>_pNN.mat   one part:
%        F, V        faces + vertices, REDUCED to a few thousand triangles
%                    (mm, moved so the middle of the part's box is at 0 0 0)
%        offset_mm   how far it was moved (add it back to put the part on the bed)
%        info        the numbers of the FULL part: triangles, bbox_mm,
%                    volume_cm3 (only for closed meshes), closed, openEdges
%     parts.csv        one row per part. The column "guess" (what the part
%                      is) is filled in by hand after looking at the pictures.
%     overview_<file>.png   every part drawn small, with its number
%
%   SAFETY: the STL files are only read as numbers (stlread). Nothing in
%   them is ever run.

if nargin < 1, opts = struct(); end
here = fileparts(mfilename('fullpath'));
inDir = fullfile(here, 'original');
outDir = fullfile(here, 'parts');
if ~exist(outDir, 'dir'), mkdir(outDir); end
if isfield(opts, 'files')
    names = cellstr(opts.files);
else
    d = dir(fullfile(inDir, '*.stl'));
    names = {d.name};
end
minTri = 200;        % pieces with fewer triangles are counted together as "small bits"
rows = {};
for i = 1:numel(names)
    wall = tic;
    file = names{i};
    TR = stlread(fullfile(inDir, file));
    P = double(TR.Points);
    F = double(TR.ConnectivityList);
    nAll = size(F, 1);
    % 1) Corners that are the same point (to 1 micrometre) become ONE corner,
    %    so touching triangles really share their corners.
    [P, ~, ic] = unique(round(P * 1000) / 1000, 'rows');
    F = ic(F);
    if size(F, 2) ~= 3, F = reshape(F, [], 3); end
    bad = F(:, 1) == F(:, 2) | F(:, 2) == F(:, 3) | F(:, 1) == F(:, 3);
    F(bad, :) = [];          % triangles squashed to a line or a point
    % 2) Connected pieces: corners linked by triangle edges.
    G = graph([F(:, 1); F(:, 2); F(:, 3)], [F(:, 2); F(:, 3); F(:, 1)], [], size(P, 1));
    bin = conncomp(G);
    fb = bin(F(:, 1))';
    counts = accumarray(fb, 1);
    [counts, order] = sort(counts, 'descend');
    big = order(counts >= minTri);
    fprintf('%s: %d triangles, %d pieces (%d with >= %d triangles)\n', file, nAll, ...
        numel(counts), numel(big), minTri);
    [~, stem] = fileparts(file);
    parts = struct('F', {}, 'V', {}, 'label', {});
    for k = 1:numel(big)
        Fp = F(fb == big(k), :);
        [used, ~, jj] = unique(Fp(:));
        Vp = P(used, :);
        Fp = reshape(jj, [], 3);
        info = partNumbers(Fp, Vp);
        % small copy for drawing
        nT = 4000;
        if info.triangles > 150000, nT = 6000; end
        if info.triangles > nT
            [Fr, Vr] = reducepatch(Fp, Vp, nT / info.triangles);
        else
            Fr = Fp;  Vr = Vp;
        end
        lo = min(Vp, [], 1);  hi = max(Vp, [], 1);
        S = struct();
        S.offset_mm = (lo + hi) / 2;
        S.F = Fr;
        S.V = Vr - S.offset_mm;
        V = S.V;
        S.info = info;
        S.file = file;
        matName = sprintf('%s_p%02d.mat', stem, k);
        save(fullfile(outDir, matName), '-struct', 'S');
        rows(end+1, :) = {file, k, info.triangles, sprintf('%.0f x %.0f x %.0f', info.bbox_mm), ...
            info.volume_cm3, info.closed, info.openEdges, size(Fr, 1), matName, ''}; %#ok<AGROW>
        parts(end+1) = struct('F', Fr, 'V', V, 'label', sprintf('p%02d  %d tri  %.0fx%.0fx%.0f mm', ...
            k, info.triangles, info.bbox_mm)); %#ok<AGROW>
        fprintf('  p%02d  %7d tri  bbox %s mm  closed %d  vol %.2f cm3  -> %d tri\n', k, ...
            info.triangles, sprintf('%.0f x %.0f x %.0f', info.bbox_mm), info.closed, info.volume_cm3, size(Fr, 1));
    end
    small = counts(counts < minTri);
    if ~isempty(small)
        rows(end+1, :) = {file, 0, sum(small), sprintf('%d small bits', numel(small)), NaN, false, NaN, 0, '', ...
            'small loose bits (not used)'}; %#ok<AGROW>
    end
    overview(parts, stem, outDir);
    fprintf('  done in %.1f s\n', toc(wall));
end
T = cell2table(rows, 'VariableNames', {'file', 'part_no', 'triangles', 'bbox_mm', 'volume_cm3', ...
    'closed', 'open_edges', 'triangles_small_copy', 'mat_file', 'guess'});
csvFile = fullfile(outDir, 'parts.csv');
if exist(csvFile, 'file')    % keep guesses that were already written by hand
    old = readtable(csvFile, 'TextType', 'char', 'Delimiter', ',');
    for r = 1:height(T)
        m = strcmp(old.file, T.file{r}) & old.part_no == T.part_no(r);
        if any(m) && ~isempty(old.guess{find(m, 1)}), T.guess{r} = old.guess{find(m, 1)}; end
    end
end
writetable(T, csvFile);
fprintf('wrote %s\n', csvFile);
end

% ---------------------------------------------------------------------
function info = partNumbers(F, V)
% Size, closedness and volume of one part (full resolution, mm).
info.triangles = size(F, 1);
lo = min(V, [], 1);  hi = max(V, [], 1);
info.bbox_mm = hi - lo;
% closed = every edge belongs to exactly two triangles
E = sort([F(:, [1 2]); F(:, [2 3]); F(:, [3 1])], 2);
[~, ~, ie] = unique(E, 'rows');
cnt = accumarray(ie, 1);
info.openEdges = sum(cnt ~= 2);
info.closed = info.openEdges == 0;
% volume by the divergence theorem: sum of signed tetrahedra (origin, triangle)
p1 = V(F(:, 1), :);  p2 = V(F(:, 2), :);  p3 = V(F(:, 3), :);
vol_mm3 = abs(sum(dot(p1, cross(p2, p3, 2), 2)) / 6);
if info.closed
    info.volume_cm3 = vol_mm3 / 1000;
else
    info.volume_cm3 = NaN;      % not a closed skin: the number would mean nothing
end
info.volumeIfClosed_cm3 = vol_mm3 / 1000;   % kept only as a hint for open meshes
end

function overview(parts, stem, outDir)
% Draw every part small (top view + a slanted view) so a person can see what it is.
% At most 6 parts per picture (the screen of this PC is small).
n = numel(parts);
if n == 0, return; end
perPage = 6;
for page = 1:ceil(n / perPage)
    ks = (page - 1) * perPage + 1:min(n, page * perPage);
    fig = figure('Visible', 'off', 'Color', 'w', 'Position', [20 20 980 560]);
    theme(fig, "light");
    fig.Color = 'w';
    tl = tiledlayout(fig, 3, 4, 'TileSpacing', 'compact', 'Padding', 'compact');
    for k = ks
        for j = 1:2
            ax = nexttile(tl);
            patch(ax, 'Faces', parts(k).F, 'Vertices', parts(k).V, 'FaceColor', [0.85 0.8 0.7], ...
                'EdgeColor', 'none', 'FaceLighting', 'gouraud', 'AmbientStrength', 0.4);
            axis(ax, 'equal');  axis(ax, 'tight');  grid(ax, 'on');
            if j == 1
                view(ax, 0, 90);
                title(ax, parts(k).label, 'FontSize', 7);
            else
                view(ax, -35, 25);
                title(ax, 'slanted view', 'FontSize', 7);
            end
            camlight(ax, 'headlight');
            xlabel(ax, 'x');  ylabel(ax, 'y');  zlabel(ax, 'z');
            ax.FontSize = 6;
        end
    end
    title(tl, strrep(stem, '_', '\_'), 'FontSize', 9);
    exportgraphics(fig, fullfile(outDir, sprintf('overview_%s_%d.png', stem, page)), 'Resolution', 110);
    close(fig);
end
end
