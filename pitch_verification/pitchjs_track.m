function J = pitchjs_track(wavFiles, csvFiles, cfg, fresh, channel)
%PITCHJS_TRACK  Run ALZONA's own browser pitch detector (pitch.js) on recordings.
%   J = pitchjs_track(wavFiles, csvFiles, cfg)          reuse up-to-date results
%   J = pitchjs_track(wavFiles, csvFiles, cfg, true)    run every file again
%   J = pitchjs_track(..., fresh, channel)              analyse that channel (default 1)
%
%   J{k} is a table with one row per analysis frame, exactly as the team's
%   runner ../tools/run_pitchjs.mjs writes it: t (window centre, s), hz
%   (-1 = no pitch), raw (the candidate even when refused), clarity, rms,
%   gate, why (ok|gate|trimmed|window|nopeak|range|unclear).
%
%   Every recording goes through that runner unchanged - the live
%   configuration: 2048-sample window, hop 800 (60 per second), a fresh
%   NoiseFloor gate per recording. tools/run_pitchjs_many.mjs runs
%   cfg.parallel of them at once. A result is kept in csvFiles(k) and only
%   recomputed when it is missing, older than its recording, or fresh is true.

if nargin < 4, fresh = false; end
if nargin < 5, channel = 1; end
wavFiles = string(wavFiles);
csvFiles = string(csvFiles);

todo = find(arrayfun(@(k) fresh || is_stale(csvFiles(k), wavFiles(k)), 1:numel(wavFiles)));
if ~isempty(todo)
    folder = fileparts(csvFiles(todo(1)));
    if ~exist(folder, 'dir'), mkdir(folder); end
    jobs = strings(numel(todo), 1);
    f32 = strings(numel(todo), 1);
    for j = 1:numel(todo)
        k = todo(j);
        [x, fs] = audioread(wavFiles(k));
        assert(fs == cfg.fs, '%s is %d Hz; the live page runs at %d Hz', wavFiles(k), fs, cfg.fs);
        [p, name] = fileparts(csvFiles(k));
        f32(j) = fullfile(p, name + ".f32");    % raw float32, what the runner reads
        fid = fopen(f32(j), 'w');
        fwrite(fid, x(:, channel), 'float32');
        fclose(fid);
        jobs(j) = f32(j) + char(9) + csvFiles(k);
    end
    jobFile = fullfile(folder, 'jobs.txt');
    writelines(jobs, jobFile);
    fprintf('pitch.js on %d recordings (%d at a time)...\n', numel(todo), cfg.parallel);
    [status, out] = system(sprintf('node "%s" "%s" %d %d', cfg.runMany, jobFile, cfg.fs, cfg.parallel));
    delete(jobFile);
    arrayfun(@delete, f32);                     % the CSVs are the result; the raw copies are not needed
    if status ~= 0
        error('pitch.js runner failed:\n%s', out);
    end
end

opts = setvartype(detectImportOptions(csvFiles(1)), 'why', 'string');
J = arrayfun(@(f) readtable(f, opts), csvFiles, UniformOutput=false);
end

function stale = is_stale(csvFile, wavFile)
stale = ~isfile(csvFile);
if ~stale
    result = dir(csvFile);
    audio = dir(wavFile);
    stale = result.datenum < audio.datenum;
end
end
