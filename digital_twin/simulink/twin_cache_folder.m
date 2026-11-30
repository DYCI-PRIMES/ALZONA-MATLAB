function restore = twin_cache_folder(here)
%TWIN_CACHE_FOLDER  Keep Simulink's build files of the joined twin in simulink/cache.
%   restore = twin_cache_folder()   sets the Simulink cache and code-generation
%   folders to simulink/cache (not the current folder, wherever MATLAB is);
%   the old ones come back when "restore" is cleared. Nothing is taken off
%   the MATLAB path ('keepPreviousPath', see stateflow/sf_cache_folder.m).
if nargin < 1, here = fileparts(mfilename('fullpath')); end
cache = fullfile(here, 'cache');
old = Simulink.fileGenControl('getConfig');
Simulink.fileGenControl('set', 'CacheFolder', cache, 'CodeGenFolder', cache, 'createDir', true, ...
    'keepPreviousPath', true);
restore = onCleanup(@() Simulink.fileGenControl('set', 'CacheFolder', old.CacheFolder, ...
    'CodeGenFolder', old.CodeGenFolder, 'keepPreviousPath', true));
end
