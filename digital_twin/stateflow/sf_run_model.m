function Y = sf_run_model(c, mdl)
%SF_RUN_MODEL  Feed a recorded case's inputs to the Stateflow controller and return its outputs.
%   Y = sf_run_model(c)     c = one case of sf_record_cases (c.rec.IN, c.fix)
%   Y is N x L.nCols (sf_io_layout): one row per loop pass, the logged outports.
%   One model step = one pass: time 0, 1, 2, ... is the pass number, and the
%   pass's millis() is the input t_ms (passes need not be 1 ms apart).

here = fileparts(mfilename('fullpath'));
if nargin < 2, mdl = 'alzona_controller'; end
restore = sf_cache_folder(); %#ok<NASGU> build files go to stateflow/cache
if ~bdIsLoaded(mdl), load_system(fullfile(here, [mdl '.slx'])); end
IN = c.rec.IN;
n = size(IN, 1);
in = Simulink.SimulationInput(mdl);
in = in.setExternalInput([(0:n - 1)', IN]);
in = in.setModelParameter('StopTime', num2str(n - 1));
in = in.setVariable('FIX_CLIMB_OVERFLOW', logical(c.fix), 'Workspace', mdl);
so = sim(in);
Y = so.yout;
L = sf_io_layout();
if size(Y, 1) ~= n || size(Y, 2) ~= L.nCols
    error('sf_run_model:size', 'The model gave %d x %d outputs, expected %d x %d.', size(Y, 1), size(Y, 2), n, L.nCols);
end
end
