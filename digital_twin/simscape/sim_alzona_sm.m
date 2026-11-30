function Y = sim_alzona_sm(U, P)
%SIM_ALZONA_SM  Run the Simscape model alzona_arm_sm.slx with given inputs; outputs every 1 ms.
%   Y = sim_alzona_sm(U)        uses sm_params()
%   Y = sim_alzona_sm(U, P)     uses your own copy of the numbers (e.g. to fit them)
%
%   U  struct of column vectors, one row per millisecond:
%        t_s        0, 0.001, 0.002, ... (must start at 0, 1 ms apart)
%        dutyRight  -100..100 %   (held for the 1 ms after each time)
%        dutyClimb  -100..100 %
%        us26, us8, us27   servo pulses, microseconds (NaN = no pulse)
%   Y  struct, same times: t_s plus one field per outport of the model
%      (shoulder_deg, climb_deg, encRight, ... palm_xyz_m [N x 3] ...),
%      and Y.wallTime_s = how long the simulation took.
%
%   The model is rebuilt automatically when build_alzona_sm.m, sm_params.m
%   or sm_geometry.m is newer than alzona_arm_sm.slx.

here = fileparts(mfilename('fullpath'));
addpath(here, fullfile(here, '..', 'plant'), fullfile(here, '..', 'fw'));
if nargin < 2 || isempty(P)
    P = sm_params();
end
mdl = 'alzona_arm_sm';
ensureBuilt(here, mdl);
load_system(fullfile(here, [mdl '.slx']));

t = U.t_s(:);
if abs(t(1)) > 1e-12 || any(abs(diff(t) - 0.001) > 1e-9)
    error('sim_alzona_sm:time', 'U.t_s must be 0, 0.001, 0.002, ... (1 ms steps).');
end
T = t(end);
u = [t, U.dutyRight(:), U.dutyClimb(:), U.us26(:), U.us8(:), U.us27(:)];

in = Simulink.SimulationInput(mdl);
in = in.setExternalInput(u);
in = in.setVariable('smP', P, 'Workspace', mdl);
in = in.setModelParameter('StopTime', sprintf('%.6f', T), ...
    'Decimation', num2str(P.sm.num.outputDecimation), ...  % outputs every 1 ms
    'TimeOut', P.sm.num.timeOut_s, ...                  % never let a run hang for ever
    'SimMechanicsOpenEditorOnUpdate', 'off');           % no 3D window (batch mode has no Java)
wall = tic;
out = sim(in);
Y.wallTime_s = toc(wall);
if ~isempty(out.ErrorMessage)
    error('sim_alzona_sm:sim', 'Simulation failed: %s', out.ErrorMessage);
end
if out.tout(end) < T - 1e-9
    error('sim_alzona_sm:timeout', 'The simulation stopped at t = %.3f s (wall-clock limit %g s).', ...
        out.tout(end), P.sm.num.timeOut_s);
end

% Outputs -> struct fields named like the outports, on the input's time grid.
Y.t_s = t;
ds = out.yout;
for k = 1:ds.numElements
    el = ds{k};
    name = el.BlockPath.getBlock(1);
    name = name(find(name == '/', 1, 'last') + 1:end);
    v = el.Values;
    d = v.Data;
    if ndims(d) == 3                     % [3 x 1 x N] -> [N x 3]
        d = permute(d, [3 1 2]);
    end
    d = double(d);
    tv = v.Time(:);
    if numel(tv) == numel(t) && max(abs(tv - t)) < 1e-9
        Y.(name) = d;
    else                                 % (should not happen with SpecifiedOutputTimes)
        Y.(name) = interp1(tv, d, t, 'previous', 'extrap');
    end
end
end

function ensureBuilt(here, mdl)
slx = dir(fullfile(here, [mdl '.slx']));
srcs = [dir(fullfile(here, 'build_alzona_sm.m')), dir(fullfile(here, 'sm_params.m')), dir(fullfile(here, 'sm_geometry.m'))];
if isempty(slx) || any([srcs.datenum] > slx.datenum)
    fprintf('sim_alzona_sm: (re)building %s.slx ...\n', mdl);
    if bdIsLoaded(mdl), close_system(mdl, 0); end
    build_alzona_sm();
    close_system(mdl, 0);
end
end
