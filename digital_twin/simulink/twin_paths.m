function root = twin_paths(root)
%TWIN_PATHS  Put the digital twin's folders on the MATLAB path (fw, plant, sim, simscape, stateflow, simulink).
%   root = twin_paths()       root = the digital_twin folder (found from this file)
%   twin_paths(root)          the same for a given root
if nargin < 1 || isempty(root)
    root = fileparts(fileparts(mfilename('fullpath')));
end
for d = {'fw', 'plant', 'sim', 'simscape', 'stateflow', 'simulink'}
    f = fullfile(root, d{1});
    if ~contains([pathsep path pathsep], [pathsep f pathsep], 'IgnoreCase', ispc)
        addpath(f);
    end
end
end
