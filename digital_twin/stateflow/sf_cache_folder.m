function restore = sf_cache_folder()
%SF_CACHE_FOLDER  Keep Simulink's build files of the controller in stateflow/cache.
%   restore = sf_cache_folder()   sets the Simulink cache and code-generation
%   folders to stateflow/cache (instead of the current folder, wherever
%   MATLAB happens to be); when "restore" is cleared, the old ones come back.
%
%   'keepPreviousPath', true: without it, Simulink.fileGenControl REMOVES the
%   previous code-generation folder from the MATLAB path. When that folder
%   was stateflow/ itself (MATLAB had been started or cd'ed there), the
%   stateflow folder vanished from the path in the middle of sf_run_model
%   ("Unrecognized function sf_io_layout", full test run of 28 Nov 19:56).
%   Now nothing is taken off the path; stateflow/cache is only added.
here = fileparts(mfilename('fullpath'));
cache = fullfile(here, 'cache');
old = Simulink.fileGenControl('getConfig');
Simulink.fileGenControl('set', 'CacheFolder', cache, 'CodeGenFolder', cache, 'createDir', true, ...
    'keepPreviousPath', true);
restore = onCleanup(@() Simulink.fileGenControl('set', 'CacheFolder', old.CacheFolder, ...
    'CodeGenFolder', old.CodeGenFolder, 'keepPreviousPath', true));
end
