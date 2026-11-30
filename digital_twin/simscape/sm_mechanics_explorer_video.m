function sm_mechanics_explorer_video()
%SM_MECHANICS_EXPLORER_VIDEO  DESKTOP MATLAB ONLY: the demo mano in Simscape's own Mechanics Explorer.
%   sm_mechanics_explorer_video()
%
%   Simscape's 3D window (Mechanics Explorer) needs MATLAB with Java and a
%   screen, so it cannot run in "matlab -batch" (where the twin's scripts
%   run). Open MATLAB normally, then type:
%       addpath('C:/Users/Robotics/Documents/alzona-matlab/digital_twin/simscape')
%       sm_mechanics_explorer_video
%   It runs the same demo mano as make_alzona_sm_visuals.m, opens Mechanics
%   Explorer, and records it with smwritevideo to
%       results/simscape_mano_explorer.mp4
%   For a still picture: pause the playback where you like and use the
%   Mechanics Explorer toolbar ("Save" / screenshot). Tip: choose the
%   "Z up" view and the front-right isometric view.
%   (Written for the desktop; it could not be tested in batch mode here.)

if ~usejava('desktop')
    error('sm_mechanics_explorer_video:desktop', ...
        ['Mechanics Explorer needs desktop MATLAB (Java + screen). ' ...
         'In batch mode use make_alzona_sm_visuals (MATLAB-graphics pictures of the same model).']);
end
here = fileparts(mfilename('fullpath'));
addpath(here, fullfile(here, '..', 'plant'), fullfile(here, '..', 'fw'));
demo = 'alzona_sm_mano_demo';
if ~exist(fullfile(here, [demo '.slx']), 'file')
    make_alzona_sm_visuals(struct('video', false));      % builds the demo model
end
open_system(fullfile(here, [demo '.slx']));
set_param(demo, 'SimMechanicsOpenEditorOnUpdate', 'on');
cp = sm_demo_numbers(sm_params());
set_param(demo, 'StopTime', num2str(cp.tEnd));
sim(demo);                                                % Mechanics Explorer opens and plays
file = fullfile(here, '..', 'results', 'simscape_mano_explorer');
smwritevideo(demo, file, 'PlaybackSpeedRatio', 1, 'FrameRate', 25, 'VideoFormat', 'mpeg-4');
fprintf('Mechanics Explorer video: %s.mp4\n', file);
end
