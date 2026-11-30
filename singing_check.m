function S = singing_check(wavPath, songDir, outDir, partsSung)
%SINGING_CHECK  How well did the singer stay in tune with ALZONA in one take?
%   S = singing_check(wavPath, songDir, outDir, partsSung)
%   wavPath   - recordings/analysis/<take>.wav (left = the singer, with part of
%               ALZONA's leak removed by the backend; right = ALZONA's harmony
%               exactly as it went to the speaker)
%   songDir   - source/harmony/<song> (contours.json = the target notes,
%               manifest.json = the part files)
%   outDir    - where <take>_check.json and the three pictures go
%   partsSung - optional: the parts ALZONA played in this take (the take's
%               JSON "parts", e.g. {'alto'}). Left out: all the song's parts.
%   Example (run from the alzona-matlab folder):
%     alz = 'C:/Users/Robotics/Documents/alzona-final';
%     singing_check([alz '/recordings/analysis/2026-11-19_18-05-36_Isang-Mundo-Isang-Awit_alto.wav'], ...
%         [alz '/source/harmony/isang-mundo'], 'results', {'alto'});
%   analyze_all_takes runs it on every take.
%
%   1. Where is the song in the take? ALZONA's parts are in the right channel,
%      so line them up with the part files she played (takecheck/align_take):
%      one offset per stretch between the player's holds, to the sample.
%   2. Check that with ALZONA's own pitch: on the right channel her notes must
%      sit on the contours of the parts she played. Her TUNING - the pitch the
%      singer is really singing against - is measured on the part files
%      themselves (takecheck/load_parts: each part alone, every note), because
%      the right channel IS those files, sample for sample, and in a mix of
%      parts the pitch tracker is pulled by the other voices (in Lupang's
%      4-part take it put the tenor 17 cents off its own file).
%      Every note window is moved by the song's lag (load_parts song_lag_s):
%      contours.json marks a note 12-26 ms before it is heard.
%   3. Take the rest of ALZONA's leak out of the singer's channel
%      (takecheck/cancel_leak), then track the singer's pitch there and keep
%      only clearly sung frames.
%   4. For every target note: the singer's median pitch over the middle of the
%      note -> cents from the note (octaves folded). The part with the
%      smallest spread is the one they sang.
%   5. Each note's error, three ways:
%        vs A440        - the target note at equal temperament. NOTE: the live
%                         page judges the NEAREST semitone, so a wrong note
%                         sung on pitch is green there but not here
%        vs ALZONA      - against ALZONA's tuning (from her part files); what
%                         matters in harmony
%        vs own median  - against the singer's own average tuning
%      and, where ALZONA played the singer's part too, vs ALZONA's own pitch
%      on the same note in her part file (cents_vs_alzona_note).
%
%   Output (<take>_check.json). Kept from before: offset_s (of the longest
%   segment), alignment_match, sang_part, summary.<part>.*, notes[] (t, d, name,
%   midi, cents = vs A440, octave, voiced, ...), octave_vs_part, off_notes.
%   Added: notes[].t_take (where the note is HEARD in the take: t + song lag +
%   offset), cents_vs_a440, cents_vs_alzona, cents_vs_own, alzona_cents
%   (ALZONA's pitch on that note measured in the take), alzona_file_cents (the
%   same note in her part file alone), cents_vs_alzona_note (singer vs
%   alzona_file_cents); summary.<part>.within_15_vs_a440,
%   *_vs_alzona, *_vs_alzona_note; segments, holds,
%   alignment_match_before, offset_s_before, part_offsets_ms,
%   decoder_cut_frames, contour_lag_ms, song_lag_ms; alzona_tuning_cents (the
%   reference, from the part files), alzona_tuning_cents_take (measured on the
%   right channel, for comparison), manifest_tuning_cents, alzona.*,
%   manifest_start_cents, reference_tone; pitch_check (the shift scan);
%   leak (how much of the left channel was ALZONA, before and after, and the
%   singer's figures had the leak been left in: leak.without_cancel);
%   part_choice (the runner-up part and how close it came).
%   Pictures: <take>_check.png (singer over the notes), <take>_align.png (the
%   alignment and its proof), <take>_tuning.png (every note vs A440 and ALZONA).
%   With the song lag applied, the pitch_check scan should peak within
%   +-10 ms of 0.

here = fileparts(mfilename('fullpath'));
addpath(fullfile(here, 'takecheck'));
if nargin < 3 || isempty(outDir), outDir = here; end
[~, take] = fileparts(wavPath);
[x, fs] = audioread(wavPath);
her = x(:, 2);
C = jsondecode(fileread(fullfile(songDir, 'contours.json')));
M = jsondecode(fileread(fullfile(songDir, 'manifest.json')));
parts = fieldnames(C);
if nargin < 4 || isempty(partsSung), partsSung = fieldnames(M.parts); end
partsSung = reshape(cellstr(partsSung), 1, []);

%% 1. Where is the song in the take?
P = load_parts(songDir, fs);
lag = P.(partsSung{1}).song_lag_s;           % a note written at t is heard from t + lag
% The old way, kept for comparison: every part, MATLAB's own decoding, one offset.
before = align_take(her, mix_of(P, fieldnames(M.parts), 'raw'), fs, Holds=false);
sungAudio = cellfun(@(p) P.(p).audio, partsSung, UniformOutput=false);
A = align_take(her, mix_of(P, partsSung, 'audio'), fs, Parts=sungAudio);
seg = A.segments;
takeLen = numel(her) / fs;
[~, main] = max(min([seg.take_to], takeLen) - max([seg.take_from], 0));

%% 2-3. Pitch on both channels, the singer's with ALZONA's leak taken out
[voice, leak] = cancel_leak(x(:, 1), her, fs);
[tHer, f0Her, okHer] = track_pitch(her, fs);
[tV, f0V, okV] = track_pitch(voice, fs);
[tRaw, f0Raw, okRaw] = track_pitch(x(:, 1), fs);   % only to show what the leak did

% ALZONA's tuning, the reference the singer is judged against: every note of
% the parts she played, measured in her part files (load_parts).
fileCents = cell2mat(cellfun(@(p) P.(p).note_cents(:), partsSung(:), UniformOutput=false));
alzT = median(fileCents, 'omitnan');

%% 4. Every target note: the singer, and ALZONA where she played that part
byPart = cell(numel(parts), 1);
for p = 1:numel(parts)
    notes = C.(parts{p}).notes;
    herPart = ismember(parts{p}, partsSung);
    partRows = cell(numel(notes), 1);
    for k = 1:numel(notes)
        nt = notes(k);
        [a, b, tTake] = note_window(seg, nt, lag);
        target = 440 * 2 ^ ((nt.midi - 69) / 12);
        n = sung_note(tV, f0V, okV, a, b, target);
        alzTake = NaN;                          % ALZONA's pitch on this note in the take
        alzFile = NaN;                          % ...and in her part file
        if herPart
            alzTake = note_cents(f0Her(tHer >= a & tHer <= b & okHer), target);
            alzFile = P.(parts{p}).note_cents(k);
        end
        partRows{k} = struct('part', parts{p}, 't', nt.t, 'd', nt.d, 'name', nt.name, ...
            'midi', nt.midi, 'target_hz', target, 'sung_hz', n.sung_hz, 'cents', n.cents, ...
            'octave', n.octave, 'voiced', n.voiced, 't_take', tTake, ...
            'cents_vs_a440', n.cents, 'cents_vs_alzona', n.cents - alzT, ...
            'cents_vs_own', NaN, ...                % filled in once the part's median is known
            'alzona_cents', alzTake, 'alzona_file_cents', alzFile, ...
            'cents_vs_alzona_note', n.cents - alzFile);
    end
    byPart{p} = vertcat(partRows{:});
end
rows = vertcat(byPart{:});

%% ALZONA: how steady she is on her own notes
mine = ismember({rows.part}, partsSung);
dev = abs(fileCents(~isnan(fileCents)) - alzT);
herCents = [rows(mine).alzona_cents];           % the same notes measured in the take
measured = ~isnan(herCents);
alzTTake = median(herCents(measured));
devTake = abs(herCents(measured) - alzTTake);
alz = struct('parts', {partsSung}, 'notes', numel(fileCents), ...
    'notes_measured', nnz(~isnan(fileCents)), 'tuning_cents', alzT, ...
    'median_abs_dev_cents', median(dev), 'within_15_of_tuning', mean(dev <= 15), ...
    'within_25_of_tuning', mean(dev <= 25), 'within_50_of_tuning', mean(dev <= 50), ...
    'notes_measured_in_take', nnz(measured), 'tuning_cents_in_take', alzTTake, ...
    'within_15_of_tuning_in_take', mean(devTake <= 15), ...
    'within_25_of_tuning_in_take', mean(devTake <= 25));
for p = partsSung
    c = [rows(strcmp({rows.part}, p{1})).alzona_cents];
    alz.tuning_by_part.(p{1}) = median(c(~isnan(c)));
    % The same measurement on the part file itself, with no take in the way.
    alz.file_tuning_by_part.(p{1}) = P.(p{1}).tuning_cents;
end

% Proof of the alignment: move it by -300..+300 ms and count how many of
% ALZONA's sung frames land on one of her notes. The peak must be at ~0.
shifts = -0.30:0.01:0.30;
agreeAfter = pitch_agreement(tHer, f0Her, okHer, C, partsSung, seg, shifts + lag);
agreeBefore = pitch_agreement(tHer, f0Her, okHer, C, partsSung, before.segments, shifts + lag);
[~, peak] = max(agreeAfter);
check = struct('shifts_s', shifts, 'agreement_before', agreeBefore, ...
    'agreement_after', agreeAfter, 'on_her_notes_before', agreeBefore(shifts == 0), ...
    'on_her_notes_after', agreeAfter(shifts == 0), 'best_shift_s', shifts(peak));

%% 5. Which part, how in tune - three references
summary = struct();
for p = 1:numel(parts)
    R = strcmp({rows.part}, parts{p});
    cents = [rows(R).cents];
    ok = ~isnan(cents);
    s = struct();
    s.notes = nnz(R);
    s.notes_sung = nnz(ok);
    s.tuning_cents = median(cents(ok));
    err = abs(cents(ok) - s.tuning_cents);       % vs the singer's own median
    s.median_abs_err_cents = median(err);
    s.within_25_cents = mean(err <= 25);
    s.within_50_cents = mean(err <= 50);
    a440 = abs(cents(ok));                        % vs the target note at A440
    s.median_abs_err_vs_a440 = median(a440);
    s.within_15_vs_a440 = mean(a440 <= 15);
    % The live page's own rule judges the NEAREST semitone, not the target:
    % a wrong note sung on pitch counts as in tune there.
    hz = [rows(R).sung_hz];
    s.within_15_nearest_a440 = mean(abs(semitone_cents(hz(ok))) <= 15);
    vsHer = abs(cents(ok) - alzT);                % vs ALZONA's tuning
    s.median_abs_err_vs_alzona = median(vsHer);
    s.within_15_vs_alzona = mean(vsHer <= 15);
    s.within_25_vs_alzona = mean(vsHer <= 25);
    s.within_50_vs_alzona = mean(vsHer <= 50);
    herNote = [rows(R).alzona_file_cents];        % vs ALZONA on the same note
    both = ok & ~isnan(herNote);
    vsNote = abs(cents(both) - herNote(both));
    s.notes_vs_alzona_note = nnz(both);
    s.median_abs_err_vs_alzona_note = median(vsNote);
    s.within_25_vs_alzona_note = mean(vsNote <= 25);
    summary.(parts{p}) = s;
    idx = find(R);
    for k = idx(:)'
        rows(k).cents_vs_own = rows(k).cents - s.tuning_cents;
    end
end
% The part sung: of the parts with at least 30% of their notes heard, the one
% whose notes sit closest together around the singer's own tuning. The
% runner-up is kept to show how clear the choice was.
spread = cellfun(@(p) summary.(p).median_abs_err_cents, parts);
heard = cellfun(@(p) summary.(p).notes_sung >= 0.3 * summary.(p).notes, parts);
spread(~heard) = Inf;
[spread, order] = sort(spread);
best = '';
if isfinite(spread(1)), best = parts{order(1)}; end
choice = struct('sang_part', best, 'spread_cents', spread(1), 'runner_up', '', ...
    'runner_up_spread_cents', NaN);
if numel(spread) > 1 && isfinite(spread(2))
    choice.runner_up = parts{order(2)};
    choice.runner_up_spread_cents = spread(2);
end

S = struct('take', take, 'song', M.song, 'offset_s', seg(main).offset_s, ...
    'alignment_match', A.match, 'sang_part', best, 'summary', summary, 'notes', rows);
if ~isempty(best)
    R = rows(strcmp({rows.part}, best));
    oc = [R.octave];
    S.octave_vs_part = mode(oc(~isnan(oc)));
    err = [R.cents_vs_own];
    worst = find(abs(err) > 50);
    S.off_notes = arrayfun(@(j) struct('t', R(j).t, 'name', R(j).name, ...
        'cents', round(err(j))), worst);
end
S.part_choice = choice;
S.alzona_parts = partsSung;
S.alignment_match_before = before.match;
S.offset_s_before = before.segments.offset_s;
S.holds = numel(seg) - 1;
S.segments = finite_segments(seg, takeLen);
S.part_offsets_ms = cell2struct(num2cell(A.part_offsets_ms(:)), partsSung(:), 1);
S.decoder_cut_frames = cell2struct(cellfun(@(p) P.(p).cut_frames, partsSung(:), ...
    UniformOutput=false), partsSung(:), 1);
S.contour_lag_ms = cell2struct(cellfun(@(p) 1000 * P.(p).contour_lag_s, partsSung(:), ...
    UniformOutput=false), partsSung(:), 1);
S.song_lag_ms = 1000 * lag;
S.alzona_tuning_cents = alzT;
S.alzona_tuning_cents_take = alzTTake;
S.manifest_tuning_cents = NaN;
if isfield(M, 'tuning_cents_vs_a440'), S.manifest_tuning_cents = M.tuning_cents_vs_a440; end
% Where each part's first sung pitch (manifest start_hz) sits. The live page
% (Leader.jsx) plays the soprano's start_hz as the singer's starting note.
for p = fieldnames(M.parts)'
    S.manifest_start_cents.(p{1}) = semitone_cents(M.parts.(p{1}).start_hz);
end
if isfield(M.parts, 'soprano')
    ref = M.parts.soprano.start_hz;
    S.reference_tone = struct('hz', ref, 'cents_vs_a440', semitone_cents(ref), ...
        'cents_vs_alzona', semitone_cents(ref) - alzT);
end
S.alzona = alz;
S.pitch_check = check;
leak.singer_frames_before = nnz(okRaw);
leak.singer_frames_after = nnz(okV);
if ~isempty(best)
    leak.without_cancel = without_cancel(tRaw, f0Raw, okRaw, rows, best, seg, lag, alzT);
end
S.leak = leak;
if ~exist(outDir, 'dir'), mkdir(outDir); end
J = S;                                   % lists stay lists in the file,
J.segments = num2cell(S.segments);       % even with only one segment
if isfield(S, 'off_notes'), J.off_notes = num2cell(S.off_notes); end
fid = fopen(fullfile(outDir, [take '_check.json']), 'w');
fwrite(fid, jsonencode(J, PrettyPrint=true), 'char');
fclose(fid);

plot_notes(S, C, M, tV, f0V, okV, seg, fullfile(outDir, [take '_check.png']));
plot_alignment(S, A, before, fullfile(outDir, [take '_align.png']));
plot_tuning(S, fullfile(outDir, [take '_tuning.png']));
fprintf(['%s: %d hold(s), match %.3f -> %.3f, ALZONA on her notes %.0f%% -> %.0f%%, ' ...
    'ALZONA tuning %+.1f c (files; %+.1f c in the take), singer on %s\n'], take, S.holds, ...
    S.alignment_match_before, S.alignment_match, 100 * check.on_her_notes_before, ...
    100 * check.on_her_notes_after, alzT, alzTTake, best);
end

function mix = mix_of(P, names, field)
% The sum of the named parts (field 'audio' or 'raw'), as long as the shortest.
y = cellfun(@(p) P.(p).(field), cellstr(names), UniformOutput=false);
n = min(cellfun(@numel, y));
mix = sum(cell2mat(cellfun(@(v) v(1:n), y(:)', UniformOutput=false)), 2);
end

function s = without_cancel(t, f0, sung, rows, part, seg, lag, alzT)
% The sung part's figures measured on the left channel exactly as saved,
% leak left in - to show how much the leak changed them.
R = rows(strcmp({rows.part}, part));
cents = NaN(1, numel(R));
for k = 1:numel(R)
    [a, b] = note_window(seg, R(k), lag);
    n = sung_note(t, f0, sung, a, b, R(k).target_hz);
    cents(k) = n.cents;
end
ok = ~isnan(cents);
herNote = [R.alzona_file_cents];
both = ok & ~isnan(herNote);
s = struct('notes_sung', nnz(ok), 'tuning_cents', median(cents(ok)), ...
    'median_abs_err_cents', median(abs(cents(ok) - median(cents(ok)))), ...
    'within_15_vs_a440', mean(abs(cents(ok)) <= 15), ...
    'within_25_vs_alzona', mean(abs(cents(ok) - alzT) <= 25), ...
    'median_abs_err_vs_alzona_note', median(abs(cents(both) - herNote(both))));
end

function [a, b, tTake] = note_window(seg, nt, lag)
% Where a note is heard in the take (tTake), and the middle of it that is
% judged (a..b, 20-85%: the start and the end are where a voice slides).
heard = nt.t + lag;                     % contours.json marks it lag s early
off = offset_at(seg, heard);
tTake = heard + off;
a = tTake + 0.20 * nt.d;
b = tTake + 0.85 * nt.d;
end

function ts = take_to_song(seg, tTake)
% Song time of each take time; NaN while the music was held.
ts = NaN(size(tTake));
for k = 1:numel(seg)
    in = tTake >= seg(k).take_from & tTake < seg(k).take_to;
    ts(in) = tTake(in) - seg(k).offset_s;
end
end

function c = semitone_cents(hz)
% Distance of a frequency from the nearest A440 equal-temperament semitone.
m = 69 + 12 * log2(hz / 440);
c = 100 * (m - round(m));
end

function score = pitch_agreement(t, f0, sung, C, partsSung, seg, shifts)
% Share of ALZONA's sung frames within 50 cents of a note of the parts she
% played, with the alignment moved by each of shifts (seconds; the caller
% adds the song's lag, so 0 means "as the note windows use it").
score = zeros(size(shifts));
for s = 1:numel(shifts)
    ts = take_to_song(seg, t) - shifts(s);
    use = sung & ~isnan(ts);
    hit = false(nnz(use), 1);
    for p = partsSung
        c = cents_to_note(f0(use), ts(use), C.(p{1}).notes);
        hit = hit | abs(c) <= 50;                % NaN (no note) is never a hit
    end
    score(s) = mean(hit);
end
end

function out = finite_segments(seg, takeLen)
% The segments for the JSON file: the open ends become the take's own ends.
out = seg;
out(1).take_from = 0;
out(1).song_from = -seg(1).offset_s;
out(end).take_to = takeLen;
out(end).song_to = takeLen - seg(end).offset_s;
end

function plot_notes(S, C, M, tV, f0V, okV, seg, file)
% The singer's pitch over the target notes, holds marked.
parts = fieldnames(C);
best = S.sang_part;
fig = figure(Visible="off", Position=[0 0 1600 600]);
theme(fig, "light");
hold on
colors = struct('soprano', [0.85 0.33 0.10], 'alto', [0.00 0.45 0.74], ...
    'tenor', [0.47 0.67 0.19], 'bass', [0.49 0.18 0.56]);
for p = 1:numel(parts)
    notes = C.(parts{p}).notes;
    col = [0.6 0.6 0.6];
    if isfield(colors, parts{p}), col = colors.(parts{p}); end
    lw = 2; if strcmp(parts{p}, best), lw = 6; end
    % One line per part, the notes separated by NaN gaps (fast to draw).
    nt = [notes.t]; nd = [notes.d]; nm = [notes.midi];
    xs = [nt; nt + nd; NaN(size(nt))];
    ys = [nm; nm; NaN(size(nm))];
    plot(xs(:), ys(:), '-', Color=col, LineWidth=lw, DisplayName=parts{p});
end
oc = 0; tune = 0;
if ~isempty(best)
    if ~isnan(S.octave_vs_part), oc = S.octave_vs_part; end
    tune = S.summary.(best).tuning_cents;
end
m = 69 + 12 * log2(f0V / 440) - 12 * oc - tune / 100;
m(~okV) = NaN;
plot(take_to_song(seg, tV), m, '.', Color=[0.1 0.1 0.1], MarkerSize=7, DisplayName="singer");
for k = 1:numel(seg) - 1
    xline(seg(k).song_to, ':', "hold", Color=[0.3 0.3 0.3], HandleVisibility="off");
end
allMidi = arrayfun(@(p) [C.(parts{p}).notes.midi], 1:numel(parts), UniformOutput=false);
allMidi = [allMidi{:}];
ylim([min(allMidi) - 5, max(allMidi) + 5]);
xlabel("song time (s)"); ylabel("MIDI note");
if isempty(best)
    title(sprintf("%s - no part clearly sung", M.song), Interpreter="none");
else
    title(sprintf("%s - singer vs %s (in tune: %.0f%% within 50 cents)", ...
        M.song, best, 100 * S.summary.(best).within_50_cents), Interpreter="none");
end
legend(Location="northeastoutside");
xlim([0 M.duration]);
grid on
exportgraphics(fig, file, Resolution=110);
close(fig);
end

function plot_alignment(S, A, before, file)
% Top: the offset window by window, the chain of segments, the old single
% offset. Bottom: ALZONA's pitch agreement as the alignment is moved.
fig = figure(Visible="off", Position=[0 0 1200 750]);
theme(fig, "light");
tl = tiledlayout(fig, 2, 1, TileSpacing="compact");
ax = nexttile(tl);
hold(ax, "on");
scatter(ax, A.local.t, 1000 * A.local.best_offset_s, 18, A.local.peak, "filled", ...
    DisplayName="best offset of each 6 s window");
cb = colorbar(ax); cb.Label.String = "window match";
clim(ax, [0 1]);
for k = 1:numel(S.segments)
    s = S.segments(k);
    plot(ax, [s.take_from s.take_to], 1000 * [s.offset_s s.offset_s], "-", ...
        Color=[0.85 0.33 0.10], LineWidth=3, HandleVisibility="off");
end
plot(ax, NaN, NaN, "-", Color=[0.85 0.33 0.10], LineWidth=3, DisplayName="segments (to the sample)");
yline(ax, 1000 * before.segments.offset_s, "--", Color=[0.3 0.3 0.3], ...
    DisplayName="old: one offset, all parts");
ylabel(ax, "offset: take - song (ms)"); xlabel(ax, "take time (s)");
title(ax, sprintf("%d hold(s) found; envelope match %.2f (old) -> %.2f (new)", ...
    S.holds, S.alignment_match_before, S.alignment_match));
legend(ax, Location="best");
grid(ax, "on");
ax = nexttile(tl);
hold(ax, "on");
c = S.pitch_check;
plot(ax, 1000 * c.shifts_s, 100 * c.agreement_before, "--", LineWidth=1.5, ...
    Color=[0.3 0.3 0.3], DisplayName="old alignment");
plot(ax, 1000 * c.shifts_s, 100 * c.agreement_after, "-", LineWidth=2, ...
    Color=[0.00 0.45 0.74], DisplayName="new alignment");
xline(ax, 0, ":", HandleVisibility="off");
ylabel(ax, "% of ALZONA's sung frames on her notes");
xlabel(ax, "alignment moved by (ms)");
title(ax, sprintf("ALZONA's own pitch: %.0f%% on her notes (old) -> %.0f%% (new), peak at %+.0f ms", ...
    100 * c.on_her_notes_before, 100 * c.on_her_notes_after, 1000 * c.best_shift_s));
legend(ax, Location="best");
grid(ax, "on");
title(tl, S.take, Interpreter="none");
exportgraphics(fig, file, Resolution=110);
close(fig);
end

function plot_tuning(S, file)
% Every note's distance from A440 equal temperament: ALZONA's and the
% singer's, with the live page's 15-cent window and ALZONA's own tuning.
fig = figure(Visible="off", Position=[0 0 1400 550]);
theme(fig, "light");
hold on
yregion(-15, 15, FaceColor=[0.47 0.67 0.19], FaceAlpha=0.15, ...
    DisplayName="live page says 'in tune' (A440 +-15)");
yregion(S.alzona_tuning_cents - 15, S.alzona_tuning_cents + 15, ...
    FaceColor=[0.85 0.33 0.10], FaceAlpha=0.12, DisplayName="in tune with ALZONA (+-15)");
mine = ismember({S.notes.part}, S.alzona_parts);
plot([S.notes(mine).t], [S.notes(mine).alzona_file_cents], ".", Color=[0.55 0.55 0.55], ...
    MarkerSize=10, DisplayName="ALZONA's notes (her part files)");
if ~isempty(S.sang_part)
    R = strcmp({S.notes.part}, S.sang_part);
    plot([S.notes(R).t], [S.notes(R).cents_vs_a440], "o", Color=[0.00 0.45 0.74], ...
        MarkerFaceColor=[0.00 0.45 0.74], MarkerSize=4, ...
        DisplayName="singer's notes (" + S.sang_part + ")");
end
yline(S.alzona_tuning_cents, "-", sprintf("ALZONA %+.1f", S.alzona_tuning_cents), ...
    Color=[0.85 0.33 0.10], LineWidth=1.5, HandleVisibility="off");
if ~isnan(S.manifest_tuning_cents)
    yline(S.manifest_tuning_cents, "--", sprintf("manifest %+.1f", S.manifest_tuning_cents), ...
        Color=[0.3 0.3 0.3], HandleVisibility="off");
end
ylim([-100 100]);
xlabel("song time (s)"); ylabel("cents from the note at A440");
title(sprintf("%s - each note's pitch against equal temperament", S.take), Interpreter="none");
legend(Location="northeastoutside");
grid on
exportgraphics(fig, file, Resolution=110);
close(fig);
end
