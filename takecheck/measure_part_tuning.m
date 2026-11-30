function T = measure_part_tuning(songDir)
%MEASURE_PART_TUNING  ALZONA's own tuning, part by part, for every song she sings.
%   T = measure_part_tuning()         every song in alzona-final/source/harmony/songs.json;
%                                     writes ../results/part_tuning.json
%   T = measure_part_tuning(songDir)  one song folder (manifest.json, contours.json and
%                                     the part recordings); writes nothing
%   T - one element per song: id, title, dir, song_lag_ms (how much later a
%       note is heard than contours.json writes it), all_parts_cents (the
%       median over every measured note of every part: her tuning when she
%       plays all of them), all_parts_notes_measured, and parts.<part>:
%         cents          - the part file's tuning, cents vs A440 equal temperament
%         notes_measured - how many of its notes that median is over
%         notes          - how many notes contours.json has for the part
%         contour_lag_ms, cut_frames - load_parts's line-up of the part
%         note_cents     - every note's own cents (NaN = not measured); kept in
%                          MATLAB only, not written to the JSON
%       Songs with ends_at in songs.json (stopped before the recording ends)
%       also get parts.<part>.cents_until_ends_at and notes_until_ends_at.
%   Example:  T = measure_part_tuning();
%             T = measure_part_tuning('C:/Users/Robotics/Documents/alzona-final/source/harmony/isang-mundo');
%
%   The measurement is singing_check's for ALZONA's file tuning, unchanged:
%   load_parts reads each part file, tracks its pitch every 10 ms with
%   track_pitch (MATLAB pitch(), NCF, refined between samples), moves every
%   contours.json note by the song's lag, takes the median pitch over the
%   middle 20-85% of each note in cents from that note at A440, and the
%   part's tuning is the median over its notes. So for the songs in the
%   takes it must give exactly alzona.file_tuning_by_part of
%   ../results/<take>_check.json.

here = fileparts(mfilename('fullpath'));
FS = 48000;                                     % the rate load_parts lines the audio up at
if nargin == 1
    T = measure_song(songDir, FS);
    return
end
harmony = fullfile(fileparts(fileparts(here)), 'alzona-final', 'source', 'harmony');
list = jsondecode(fileread(fullfile(harmony, 'songs.json')));
songs = list.songs;
if isstruct(songs), songs = num2cell(songs); end   % one struct array or a cell of differing ones
T = struct('id', {}, 'title', {}, 'dir', {}, 'song_lag_ms', {}, 'all_parts_cents', {}, ...
    'all_parts_notes_measured', {}, 'parts', {});
json = containers.Map();
for k = 1:numel(songs)
    s = songs{k};
    fprintf('part tuning: %s\n', s.title);
    one = measure_song(fullfile(harmony, s.dir), FS);
    if isfield(s, 'ends_at') && ~isempty(s.ends_at)
        one = until_ends_at(one, fullfile(harmony, s.dir), s.ends_at);
    end
    one.id = string(s.id);
    one.title = string(s.title);
    one.dir = string(s.dir);
    T(k) = one;
    json(s.id) = for_json(T(k));
end
J = struct('made_by', sprintf('takecheck/measure_part_tuning.m (MATLAB %s), %s', ...
        version('-release'), string(datetime('now', Format='yyyy-MM-dd HH:mm'))), ...
    'method', ['Each part file as ALZONA plays it, measured exactly as singing_check.m measures ' ...
        'her file tuning: takecheck/load_parts (the song''s lag applied to every contours.json ' ...
        'note), takecheck/track_pitch (MATLAB pitch(), NCF, 40 ms window, refined between ' ...
        'samples; only clearly sung frames), the median pitch over the middle 20-85% of each ' ...
        'note in cents from that note at A440 equal temperament, then the median over the ' ...
        'part''s notes. cents > 0 = sharp of A440. all_parts_cents is the median over every ' ...
        'note of every part (her tuning when she plays them all, as alzona_tuning_cents in a ' ...
        'take where she played every part).'], ...
    'songs', json);
file = fullfile(fileparts(here), 'results', 'part_tuning.json');
fid = fopen(file, 'w');
fwrite(fid, jsonencode(J, PrettyPrint=true), 'char');
fclose(fid);
fprintf('wrote %s\n', file);
end

function S = measure_song(songDir, fs)
% One song: every part's tuning, and all parts together.
P = load_parts(songDir, fs);
names = fieldnames(P);
parts = struct();
allCents = [];
for k = 1:numel(names)
    p = P.(names{k});
    parts.(names{k}) = struct('cents', p.tuning_cents, 'notes_measured', p.notes_measured, ...
        'notes', numel(p.note_cents), 'contour_lag_ms', 1000 * p.contour_lag_s, ...
        'cut_frames', p.cut_frames, 'note_cents', p.note_cents);
    allCents = [allCents; p.note_cents(:)]; %#ok<AGROW> a few parts
end
S = struct('id', "", 'title', "", 'dir', "", 'song_lag_ms', 1000 * P.(names{1}).song_lag_s, ...
    'all_parts_cents', median(allCents, 'omitnan'), ...
    'all_parts_notes_measured', nnz(~isnan(allCents)), 'parts', parts);
end

function S = until_ends_at(S, songDir, endsAt)
% The tuning over the notes the panel plays: songs.json's ends_at is in
% seconds from the first sung note, contours.json in seconds of the file,
% and the two clocks differ by the manifest's lead_in.
M = jsondecode(fileread(fullfile(songDir, 'manifest.json')));
C = jsondecode(fileread(fullfile(songDir, 'contours.json')));
cutoff = endsAt + M.lead_in;
for p = fieldnames(S.parts)'
    played = [C.(p{1}).notes.t]' < cutoff;
    c = S.parts.(p{1}).note_cents(played);
    S.parts.(p{1}).cents_until_ends_at = median(c, 'omitnan');
    S.parts.(p{1}).notes_until_ends_at = nnz(~isnan(c));
end
end

function s = for_json(S)
% What part_tuning.json keeps of one song: no per-note lists.
s = rmfield(S, 'parts');
for p = fieldnames(S.parts)'
    s.parts.(p{1}) = rmfield(S.parts.(p{1}), 'note_cents');
end
end
