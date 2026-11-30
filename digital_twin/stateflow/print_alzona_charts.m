function files = print_alzona_charts(mdl, outDir)
%PRINT_ALZONA_CHARTS  Pictures of the Stateflow controller's charts (works in matlab -batch).
%   files = print_alzona_charts()                      alzona_controller -> results/
%   files = print_alzona_charts(mdl, outDir)
%
%   Writes (PNG):
%     stateflow_loop_chart.png   the whole chart: LoopPass (= loop()), the three
%                                state machines as boxes, the firmware's functions
%     stateflow_mano_chart.png   RightArmMano: the mano (sideService(rightSide))
%     stateflow_bow_chart.png    Bow: the bow (manoClimbService)
%     stateflow_arms_chart.png   ArmGesture: the arms' phase (armsService)
%     stateflow_model.png        the Simulink model: inputs -> chart -> outputs
%   sfprint() and print('-s...') work without a display (checked in R2026b
%   -batch). In a desktop session the same pictures can be made with
%     open_system('alzona_controller'); sfprint(gcs, 'png', 'file.png')
%   or File > Print > Print to File in the Stateflow editor.

here = fileparts(mfilename('fullpath'));
if nargin < 1 || isempty(mdl), mdl = 'alzona_controller'; end
if nargin < 2 || isempty(outDir), outDir = fullfile(fileparts(here), 'results'); end
if ~bdIsLoaded(mdl), load_system(fullfile(here, [mdl '.slx'])); end
if ~isfolder(outDir), mkdir(outDir); end
ch = sfroot().find('-isa', 'Stateflow.Chart', 'Path', [mdl '/FirmwareController']);
files = struct();
files.loop = fullfile(outDir, 'stateflow_loop_chart.png');
sfprint(ch, 'png', files.loop);
parts = {'RightArmMano', 'mano'; 'Bow', 'bow'; 'ArmGesture', 'arms'};
for i = 1:size(parts, 1)
    s = ch.find('-isa', 'Stateflow.State', 'Name', parts{i, 1}, '-depth', 1);
    f = fullfile(outDir, ['stateflow_' parts{i, 2} '_chart.png']);
    sfprint(s, 'png', f);
    cropEmpty(f);                       % a subchart's canvas can be much larger than its drawing
    files.(parts{i, 2}) = f;
end
files.model = fullfile(outDir, 'stateflow_model.png');
print(['-s' mdl], '-dpng', '-r150', files.model);
fn = fieldnames(files);
for i = 1:numel(fn)
    d = dir(files.(fn{i}));
    fprintf('print_alzona_charts: %s (%d bytes)\n', files.(fn{i}), d.bytes);
end
end


function cropEmpty(file)
% Cut away empty background below and right of the drawing (the frame
% line along the border is not counted as drawing).
img = imread(file);
[h, w, ~] = size(img);
px = reshape(double(img), [], size(img, 3));
bg = mode(px, 1);                                   % the most common colour = background
ink = any(abs(double(img) - reshape(bg, 1, 1, [])) > 40, 3);
m = 8;                                              % ignore the frame along the border
inner = ink(m:h - m, m:w - m);
lastRow = find(any(inner, 2), 1, 'last') + m - 1;
lastCol = find(any(inner, 1), 1, 'last') + m - 1;
if isempty(lastRow) || isempty(lastCol), return; end
img = img(1:min(h, lastRow + 25), 1:min(w, lastCol + 25), :);
imwrite(img, file);
end
