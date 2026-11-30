function T = compare_results(beforeDir, afterDir, outFile)
%COMPARE_RESULTS  Did running the code again change its results? File by file, before vs after.
%   T = compare_results(beforeDir, afterDir) compares every file under
%   beforeDir with the file at the same place under afterDir.
%   T = compare_results(beforeDir, afterDir, outFile) also writes T as CSV.
%   T has one row per file: file (path under beforeDir), kind, same (true
%   when nothing that matters changed) and note (what differs).
%   Example (a copy of the results was made before run_all):
%     T = compare_results('C:/temp/before', 'C:/Users/Robotics/Documents/alzona-matlab', ...
%         'results/quality/regeneration_check.csv');
%
%   How each kind of file is compared:
%     .csv .json .txt   the text, line by line; note = the first line that differs
%     .png              the pixels (imread): a picture drawn again that looks
%                       exactly the same counts as the same, whatever bytes
%                       the PNG writer put in its header
%     .wav              the samples and the rate (audioread): audiowrite puts
%                       the time of writing in the file's header
%     .mat              every variable (isequaln, so NaN equals NaN)
%     anything else     the bytes

f = dir(fullfile(beforeDir, '**', '*'));
f = f(~[f.isdir]);
rows = cell(numel(f), 1);
for k = 1:numel(f)
    before = fullfile(f(k).folder, f(k).name);
    rel = string(extractAfter(before, strlength(beforeDir) + 1));
    after = fullfile(afterDir, rel);
    [~, ~, ext] = fileparts(before);
    kind = string(lower(ext));
    if ~isfile(after)
        same = false;
        note = "missing after the run";
    else
        [same, note] = compare_one(before, after, kind);
    end
    rows{k} = struct('file', replace(rel, '\', '/'), 'kind', kind, 'same', same, 'note', note);
end
T = struct2table(vertcat(rows{:}));
if nargin > 2
    writetable(T, outFile);
end
fprintf('compare_results: %d of %d files the same\n', nnz(T.same), height(T));
end

function [same, note] = compare_one(before, after, kind)
note = "";
switch kind
    case {".csv", ".json", ".txt"}
        a = readlines(before);
        b = readlines(after);
        same = isequal(a, b);
        if ~same
            n = min(numel(a), numel(b));
            first = find(a(1:n) ~= b(1:n), 1);
            if isempty(first)
                note = sprintf("%d lines before, %d after", numel(a), numel(b));
            else
                note = sprintf("line %d: %s | %s", first, shorten(a(first)), shorten(b(first)));
            end
        end
    case ".png"
        same = isequal(imread(before), imread(after));
        if ~same, note = "the pixels differ"; end
    case ".wav"
        [a, fa] = audioread(before, 'native');
        [b, fb] = audioread(after, 'native');
        same = fa == fb && isequal(a, b);
        if ~same, note = "the samples differ"; end
    case ".mat"
        same = isequaln(load(before), load(after));
        if ~same, note = "a variable differs"; end
    otherwise
        same = isequal(read_bytes(before), read_bytes(after));
        if ~same, note = "the bytes differ"; end
end
end

function s = shorten(s)
% At most 80 characters of a line, for the note.
if strlength(s) > 80, s = extractBefore(s, 78) + "..."; end
end

function b = read_bytes(file)
fid = fopen(file, 'r');
b = fread(fid, Inf, '*uint8');
fclose(fid);
end
