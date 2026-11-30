function R = reference_tone_check(T)
%REFERENCE_TONE_CHECK  Is the starting tone ALZONA plays before each song in tune with her own recordings?
%   R = reference_tone_check()    measures every song first (measure_part_tuning, ~1 min)
%   R = reference_tone_check(T)   uses measure_part_tuning's answer T
%   R - table, one row per song; also written to ../results/reference_tone.csv
%   Example:  T = measure_part_tuning(); R = reference_tone_check(T);
%
%   Before each song, songs/Leader.jsx plays a 1.6 s tone at
%   manifest.parts.soprano.start_hz (385.4 Hz if there is none) so that the
%   singer tunes to ALZONA rather than to a piano. start_hz was made by
%   alzona-final/scripts/analyze_harmony.py: the median pitch over the first
%   second of singing in soprano.mp3. All cents below are 1200 x log2 of a
%   ratio; > 0 means the tone is higher. For each song:
%   - the soprano's FIRST contour note (contours.json): the tone against that
%     note at A440, against the same note at ALZONA's measured soprano tuning,
%     and against the pitch measured on that note in soprano.mp3 (median over
%     the middle 20-85% of the note, as measure_part_tuning);
%   - the same three for the START note (the A440 semitone nearest start_hz,
%     which is the manifest's start_note): the first long note the tone is
%     meant to give;
%   - the soprano's whole-song tuning, all parts together, and the
%     manifest's tuning_cents_vs_a440 (where there is one) against them;
%   - first_second_cents: the median of every clearly sung frame from 0.10
%     to 1.10 s after the first note is heard, against the start note at
%     A440 - roughly the window analyze_harmony.py took its median over;
%   - match_hz: the tone that would match ALZONA - the start note at her
%     soprano tuning (match_hz_all_parts: at her tuning over all parts).

if nargin < 1, T = measure_part_tuning(); end
here = fileparts(mfilename('fullpath'));
harmony = fullfile(fileparts(fileparts(here)), 'alzona-final', 'source', 'harmony');
FALLBACK_HZ = 385.4;                        % Leader.jsx: start_hz ?? 385.4
rows = cell(numel(T), 1);
for k = 1:numel(T)
    s = T(k);
    songDir = fullfile(harmony, s.dir);
    M = jsondecode(fileread(fullfile(songDir, 'manifest.json')));
    C = jsondecode(fileread(fullfile(songDir, 'contours.json')));
    toneHz = FALLBACK_HZ;
    source = "fallback 385.4 Hz (no soprano start_hz)";
    if isfield(M.parts, 'soprano') && isfield(M.parts.soprano, 'start_hz')
        toneHz = M.parts.soprano.start_hz;
        source = "manifest.parts.soprano.start_hz";
    end
    sop = s.parts.soprano;
    notes = C.soprano.notes;
    first = notes(1);
    startMidi = round(69 + 12 * log2(toneHz / 440));
    k0 = find([notes.midi] == startMidi, 1);
    start = notes(k0);
    manifestTuning = NaN;
    if isfield(M, 'tuning_cents_vs_a440'), manifestTuning = M.tuning_cents_vs_a440; end
    partText = strjoin(cellfun(@(p) sprintf('%s %+.2f', p, s.parts.(p).cents), ...
        fieldnames(s.parts), UniformOutput=false), ', ');
    firstSecond = first_second(songDir, M.parts.soprano.file, sop, s.song_lag_ms / 1000, ...
        first.t, hz_of(startMidi));
    rows{k} = struct('song', s.id, 'title', s.title, 'tone_hz', toneHz, 'tone_source', source, ...
        'manifest_start_note', string(field_or(M.parts.soprano, 'start_note', "")), ...
        'first_note', string(first.name), 'first_note_t', first.t, 'first_note_d', first.d, ...
        'tone_vs_first_note_a440', cents(toneHz, hz_of(first.midi)), ...
        'tone_vs_first_note_at_soprano_tuning', cents(toneHz, hz_of(first.midi)) - sop.cents, ...
        'first_note_measured_vs_a440', sop.note_cents(1), ...
        'tone_vs_first_note_measured', cents(toneHz, hz_of(first.midi)) - sop.note_cents(1), ...
        'start_note', string(start.name), 'start_note_index', k0, 'start_note_t', start.t, ...
        'start_note_d', start.d, ...
        'tone_vs_start_note_a440', cents(toneHz, hz_of(startMidi)), ...
        'tone_vs_start_note_at_soprano_tuning', cents(toneHz, hz_of(startMidi)) - sop.cents, ...
        'start_note_measured_vs_a440', sop.note_cents(k0), ...
        'tone_vs_start_note_measured', cents(toneHz, hz_of(startMidi)) - sop.note_cents(k0), ...
        'first_second_cents_vs_start_note', firstSecond, ...
        'soprano_tuning', sop.cents, 'soprano_notes_measured', sop.notes_measured, ...
        'all_parts_tuning', s.all_parts_cents, 'part_tunings', string(partText), ...
        'manifest_tuning', manifestTuning, ...
        'manifest_minus_soprano', manifestTuning - sop.cents, ...
        'manifest_minus_all_parts', manifestTuning - s.all_parts_cents, ...
        'match_hz', round(hz_of(startMidi) * 2 ^ (sop.cents / 1200), 1), ...
        'match_hz_all_parts', round(hz_of(startMidi) * 2 ^ (s.all_parts_cents / 1200), 1));
end
R = struct2table(vertcat(rows{:}));
writetable(R, fullfile(fileparts(here), 'results', 'reference_tone.csv'));
disp(R(:, ["song" "tone_hz" "first_note" "start_note" "tone_vs_start_note_at_soprano_tuning" ...
    "start_note_measured_vs_a440" "soprano_tuning" "match_hz"]));
end

function c = first_second(songDir, file, sop, lag, firstT, startHz)
% The median of every clearly sung frame 0.10-1.10 s after the first note is
% heard, in cents from the start note at A440 - on the clock load_parts uses.
[y, fy] = audioread(fullfile(songDir, file));
[t, f0, sung] = track_pitch(mean(y, 2), fy);
songT = t - sop.cut_frames * 1152 / fy;     % the MP3 frames load_parts cut
heard = firstT + lag;
in = sung & songT >= heard + 0.10 & songT <= heard + 1.10;
c = median(1200 * log2(f0(in) / startHz));
end

function hz = hz_of(midi)
hz = 440 * 2 ^ ((midi - 69) / 12);
end

function c = cents(a, b)
c = 1200 * log2(a / b);
end

function v = field_or(s, name, default)
if isfield(s, name), v = s.(name); else, v = default; end
end
