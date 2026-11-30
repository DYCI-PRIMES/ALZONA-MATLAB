function mdl = twin_ensure_built()
%TWIN_ENSURE_BUILT  (Re)build simulink/alzona_twin.slx when it is missing or older than what it is made of.
%   mdl = twin_ensure_built()   returns the model name 'alzona_twin'
%   Rebuilt when any of these is newer than alzona_twin.slx:
%     simulink/build_alzona_twin.m       the joined model's own script
%     stateflow/alzona_controller.slx    the controller (its chart is copied in)
%     simscape/alzona_arm_sm.slx         the plant (its blocks are copied in)
%     simscape/sm_params.m               its fixed solver step is written into the model at build time
%   The plant's NUMBERS are not copied: the model reads sm_params() (which
%   reads plant_params) every time it loads, so a new fit needs no rebuild.
here = fileparts(mfilename('fullpath'));
root = fileparts(here);
mdl = 'alzona_twin';
slx = dir(fullfile(here, [mdl '.slx']));
mat = dir(fullfile(here, 'alzona_twin_controller_constants.mat'));
src = [dir(fullfile(here, 'build_alzona_twin.m')), ...
       dir(fullfile(root, 'stateflow', 'alzona_controller.slx')), ...
       dir(fullfile(root, 'simscape', 'alzona_arm_sm.slx')), ...
       dir(fullfile(root, 'simscape', 'sm_params.m'))];
if isempty(slx) || isempty(mat) || any([src.datenum] > slx.datenum)
    fprintf('twin_ensure_built: (re)building %s.slx ...\n', mdl);
    if bdIsLoaded(mdl), close_system(mdl, 0); end
    build_alzona_twin();
end
end
