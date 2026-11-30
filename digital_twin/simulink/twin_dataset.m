function Y = twin_dataset(ds)
%TWIN_DATASET  The logged outports of alzona_twin (a Simulink Dataset) as a struct, one field per outport.
%   Y = twin_dataset(so.yout)
%   Y.t_s   the time of every sample (s), one row per 1 ms loop pass
%   Y.<outport name>   N x 1 (or N x width for vectors: eventCodes N x 16, ...)
%   Every outport of alzona_twin is logged every 1 ms, so all have the same times.
Y = struct();
for k = 1:ds.numElements
    el = ds{k};
    name = el.BlockPath.getBlock(1);
    name = name(find(name == '/', 1, 'last') + 1:end);
    d = el.Values.Data;
    if ndims(d) == 3                     % [w x 1 x N] -> [N x w]
        d = permute(d, [3 1 2]);
    end
    d = double(d);
    if ~isfield(Y, 't_s')
        Y.t_s = double(el.Values.Time(:));
    elseif numel(el.Values.Time) ~= numel(Y.t_s)
        error('twin_dataset:time', 'Outport %s has %d samples, the others %d.', name, ...
            numel(el.Values.Time), numel(Y.t_s));
    end
    Y.(matlab.lang.makeValidName(name)) = d;
end
end
