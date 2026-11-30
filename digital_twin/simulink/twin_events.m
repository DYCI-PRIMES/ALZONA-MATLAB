function E = twin_events(src, P)
%TWIN_EVENTS  The lines the firmware printed, as a table of EVENTS (one row per line).
%   E = twin_events(Y, P)     from the joined Simulink twin (Y = twin_dataset(...)):
%                             the chart's eventCodes / eventV1 / eventV2 outputs
%   E = twin_events(log, P)   from sim/run_twin's printed lines (out.log: t_ms, text):
%                             each line is turned into the SAME code with the
%                             patterns of stateflow/sf_event_codes.m
%   P = fw_params("2282fbf3")
%   Columns of E: t_ms, t_s, code, name (e.g. "REACHED Right", "BOW_AT_TOP CLIMB"),
%   v1, v2 (the numbers the line shows, NaN = none).
%   All lines of the first pass (setup()'s boot text) are ONE event "SETUP",
%   as in stateflow/sf_compare_case.m.
T = sf_event_codes(P);
if isstruct(src)                                     % ---- the joined twin
    Y = src;
    L = sf_io_layout();
    tms = round(Y.t_s * 1000);
    evN = Y.internals(:, strcmp(L.internals, 'evN'));
    n = sum(min(evN, L.nEv));
    t = zeros(n, 1);  c = zeros(n, 1);  v1 = NaN(n, 1);  v2 = NaN(n, 1);
    j = 0;
    for k = find(evN > 0).'
        for s = 1:min(evN(k), L.nEv)
            j = j + 1;
            t(j) = tms(k);
            c(j) = Y.eventCodes(k, s);
            v1(j) = Y.eventV1(k, s);
            v2(j) = Y.eventV2(k, s);
        end
    end
    nv = arrayfun(@(x) nVals(x, T), c);
    v1(nv < 1) = NaN;
    v2(nv < 2) = NaN;
    v1 = double(single(v1));
else                                                 % ---- run_twin's printed lines
    lg = src;
    first = lg.t_ms == lg.t_ms(1);
    keep = [find(first, 1); find(~first)];
    t = double(lg.t_ms(keep));
    c = zeros(numel(keep), 1);  v1 = NaN(numel(keep), 1);  v2 = NaN(numel(keep), 1);
    c(1) = 1;                                        % SETUP
    for i = 2:numel(keep)
        [c(i), v1(i), v2(i)] = mapLine(char(lg.text(keep(i))), T);
    end
end
name = arrayfun(@(x) codeName(x, T), c);
E = table(t, t / 1000, c, name, v1, v2, 'VariableNames', {'t_ms', 't_s', 'code', 'name', 'v1', 'v2'});
end


function [code, v1, v2] = mapLine(line, T)
% A printed line -> its event code and the numbers in it (as sf_compare_case.m).
code = 999;  v1 = NaN;  v2 = NaN;
motors = ["Left", "Right", "Climb"];
for i = 1:height(T)
    if strlength(T.pattern(i)) == 0, continue; end
    tok = regexp(line, T.pattern(i), 'tokens', 'once');
    if isempty(tok) && isempty(regexp(line, T.pattern(i), 'once')), continue; end
    code = T.code(i);
    vals = string(tok);
    switch T.kind(i)
        case "motor"
            code = code + find(motors == vals(1));
            vals(1) = [];
        case "who"
            code = code + double(vals(1) == "CLIMB");
            vals(1) = [];
    end
    if T.nVals(i) >= 1, v1 = str2double(vals(1)); end
    if T.nVals(i) >= 2, v2 = str2double(vals(2)); end
    return
end
end

function [i, extra] = findCode(code, T)
% The row of T for a code, and the motor / who part.
i = find(T.code == code & T.kind == "plain", 1);
extra = "";
if ~isempty(i), return; end
motors = ["Left", "Right", "Climb"];
for m = 1:3
    i = find(T.code == code - m & T.kind == "motor", 1);
    if ~isempty(i), extra = motors(m); return; end
end
who = ["MANO", "CLIMB"];
for w = 0:1
    i = find(T.code == code - w & T.kind == "who", 1);
    if ~isempty(i), extra = who(w + 1); return; end
end
i = [];
end

function s = codeName(code, T)
[i, extra] = findCode(code, T);
if isempty(i)
    s = "code " + code;
else
    s = strtrim(T.name(i) + " " + extra);
end
end

function n = nVals(code, T)
i = findCode(code, T);
if isempty(i), n = 0; else, n = T.nVals(i); end
end
