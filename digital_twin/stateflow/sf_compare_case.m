function R = sf_compare_case(c, Y, P)
%SF_COMPARE_CASE  Compare the Stateflow controller with the replica, pass by pass.
%   R = sf_compare_case(c, Y, P)
%     c  one case of sf_record_cases (the replica's recorded passes)
%     Y  the model's outputs for the same inputs (sf_run_model)
%     P  fw_params("2282fbf3")
%
%   Compared in EVERY pass:
%     outputs    dutyRight, dutyClimb, usD26, usD8, usD27, sidePhase,
%                manoClimb, armPhase                          exactly
%     events     the lines the replica printed, turned into event codes
%                (sf_event_codes), against the chart's eventCodes: same
%                number, same codes, same order; and the numbers in the
%                lines: the chart's float printed like the Arduino does
%                (Serial.print(x, 1), AlzonaFirmware.printFloat) must give
%                the replica's text exactly, whole numbers equal
%     internals  67 values of the inside (sf_io_layout): whole numbers and
%                states exactly; the 12 floats both exactly ("exact") and
%                to the single-precision level: |a - b| <= eps(single(max(|a|,|b|)))
%   R: passes, mismatches (passes with any difference, floats at single
%   precision), mismatchesExact (floats bit for bit), per-kind counts, the
%   largest float difference, the events compared and the first mismatch.

L = sf_io_layout();
E = sf_event_codes(P);
rec = c.rec;
n = size(rec.IN, 1);

% ---- outputs
outDiff = Y(:, L.col.out) ~= rec.OUT;
outBad = any(outDiff, 2);

% ---- internals
nI = size(rec.INT, 2);
Ym = Y(:, L.col.int(1:nI));
Yr = rec.INT;
isF = L.isFloat(1:nI);
dAbs = abs(Ym - Yr);
exactDiff = Ym ~= Yr;
tol = double(eps(single(max(abs(Ym), abs(Yr)))));
tolDiff = exactDiff;
tolDiff(:, isF) = dAbs(:, isF) > tol(:, isF);
intBad = any(tolDiff, 2);
intBadExact = any(exactDiff, 2);
fd = dAbs(:, isF);
maxFloatDiff = max([0; fd(:)]);

% ---- events
evBad = false(n, 1);
evWhy = strings(n, 1);
nLines = 0;  nUnknown = 0;  nValues = 0;
cache = containers.Map('KeyType', 'char', 'ValueType', 'any');
for k = 1:n
    a = rec.LOGR(k, 1);  b = rec.LOGR(k, 2);
    if k == 1                                         % setup()'s boot text = one SETUP event
        rc = 1;  rv = {[]};
        nLines = nLines + 1;
    else
        rc = zeros(1, max(0, b - a + 1));  rv = cell(1, numel(rc));
        for j = a:b
            key = rec.log{j};
            if isKey(cache, key)
                m = cache(key);
            else
                m = mapLine(key, E);
                cache(key) = m;
            end
            rc(j - a + 1) = m.code;
            rv{j - a + 1} = m;
            nLines = nLines + 1;
            if m.code == 999, nUnknown = nUnknown + 1; end
        end
    end
    evN = Y(k, L.col.int(end));
    if evN ~= numel(rc)
        evBad(k) = true;
        evWhy(k) = sprintf('%d lines vs %d events', numel(rc), evN);
        continue
    end
    if evN == 0, continue; end
    if evN > L.nEv                                    % the chart has 16 slots per pass: never cut lines off silently
        evBad(k) = true;  evWhy(k) = sprintf('more than %d lines in one pass', L.nEv);
        continue
    end
    nk = min(evN, L.nEv);
    mc = Y(k, L.col.ev(1:nk));
    if ~isequal(mc, rc(1:nk))
        evBad(k) = true;
        evWhy(k) = "codes " + mat2str(rc) + " vs " + mat2str(mc);
        continue
    end
    for j = 1:nk                                      % the numbers in the lines
        m = rv{j};
        if isempty(m) || m.nVals == 0, continue; end
        nValues = nValues + 1;
        txt = string(AlzonaFirmware.printFloat(single(Y(k, L.col.v1(j))), 1));
        if txt ~= m.v1
            evBad(k) = true;
            evWhy(k) = "value " + m.v1 + " vs " + txt;
        end
        if m.nVals >= 2 && Y(k, L.col.v2(j)) ~= m.v2
            evBad(k) = true;
            evWhy(k) = "value2 " + m.v2 + " vs " + Y(k, L.col.v2(j));
        end
    end
end

bad = outBad | intBad | evBad;
badExact = outBad | intBadExact | evBad;
R = struct('name', string(c.name), 'passes', n, 'mismatches', nnz(bad), ...
    'mismatchesExact', nnz(badExact), 'outputMismatches', nnz(outBad), ...
    'internalMismatches', nnz(intBad), 'eventMismatches', nnz(evBad), ...
    'eventsCompared', nLines, 'valuesCompared', nValues, 'unknownLines', nUnknown, ...
    'maxFloatDiff', maxFloatDiff, 'first', "");
k = find(badExact, 1);
if ~isempty(k)
    what = strings(0, 1);
    for j = find(outDiff(k, :))
        what(end + 1) = sprintf('%s replica %g model %g', L.outputs{j}, rec.OUT(k, j), Y(k, L.col.out(j))); %#ok<AGROW>
    end
    for j = find(exactDiff(k, :))
        what(end + 1) = sprintf('%s replica %.9g model %.9g', L.internals{j}, Yr(k, j), Ym(k, j)); %#ok<AGROW>
    end
    if evBad(k), what(end + 1) = "events: " + evWhy(k); end
    R.first = sprintf('pass %d (t_ms %d): %s', k, rec.IN(k, 1), strjoin(what(1:min(end, 6)), '; '));
end
end


function m = mapLine(line, E)
% A printed line -> its event code and the numbers in it.
m = struct('code', 999, 'nVals', 0, 'v1', "", 'v2', NaN);
motors = ["Left", "Right", "Climb"];
for i = 1:height(E)
    if strlength(E.pattern(i)) == 0, continue; end
    tok = regexp(line, E.pattern(i), 'tokens', 'once');
    if isempty(tok) && isempty(regexp(line, E.pattern(i), 'once')), continue; end
    code = E.code(i);
    vals = string(tok);
    switch E.kind(i)
        case "motor"
            code = code + find(motors == vals(1));
            vals(1) = [];
        case "who"
            code = code + double(vals(1) == "CLIMB");
            vals(1) = [];
    end
    m.code = code;
    m.nVals = E.nVals(i);
    if m.nVals >= 1, m.v1 = vals(1); end
    if m.nVals >= 2, m.v2 = str2double(vals(2)); end
    return
end
end
