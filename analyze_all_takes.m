function T = analyze_all_takes()
%ANALYZE_ALL_TAKES  Check every recorded take and put them side by side.
%   T = analyze_all_takes() runs singing_check on every take in
%   alzona-final/recordings/analysis (left = the singer, right = ALZONA), each
%   with the parts ALZONA played in it (the take's .json "parts"), and writes
%   results/takes_summary.csv and results/takes_summary.png.
%   Run:  cd C:/Users/Robotics/Documents/alzona-matlab; analyze_all_takes
%
%   One row per take:
%   - alignment: holds found, envelope match before (one offset, all parts)
%     and after (only her parts, one offset per stretch between holds), and the
%     share of ALZONA's sung frames that land on her own notes before / after
%   - ALZONA's tuning: from her part files (the reference used for the
%     singer), as measured on the right channel, and the manifest's figure
%   - how much of the left channel was still ALZONA's leak, before and after
%     singing_check takes it out, and the singer's figures with it left in
%     (no_cancel_*), to show what it changed
%   - the singer: which part, tuning vs A440, and the share of notes within
%     15 cents of the target note at A440, within 15 cents of the NEAREST A440
%     semitone (what the live page's rule says of the note) and within 15/25/50 cents of
%     ALZONA's tuning (what singing in harmony with her needs), and the median
%     distance from ALZONA's own pitch on the notes they both sang

here = fileparts(mfilename('fullpath'));
alz = fullfile(fileparts(here), 'alzona-final');
recDir = fullfile(alz, 'recordings');
outDir = fullfile(here, 'results');
takes = dir(fullfile(recDir, 'analysis', '*.wav'));
assert(~isempty(takes), 'No analysis takes in %s', fullfile(recDir, 'analysis'));

rows = cell(numel(takes), 1);
for k = 1:numel(takes)
    [~, name] = fileparts(takes(k).name);
    meta = jsondecode(fileread(fullfile(recDir, [name '.json'])));
    S = singing_check(fullfile(takes(k).folder, takes(k).name), ...
        song_dir(alz, meta.song), outDir, meta.parts);
    r = struct();
    r.take = string(name);
    r.song = string(S.song);
    r.alzona_sang = string(strjoin(cellstr(meta.parts), '+'));
    r.holds = S.holds;
    r.offset_s = S.offset_s;
    r.alignment_before = S.alignment_match_before;
    r.alignment = S.alignment_match;
    r.on_her_notes_before = S.pitch_check.on_her_notes_before;
    r.on_her_notes_after = S.pitch_check.on_her_notes_after;
    r.pitch_peak_shift_ms = 1000 * S.pitch_check.best_shift_s;
    r.alzona_tuning_cents = S.alzona_tuning_cents;          % from her part files
    r.alzona_tuning_take_cents = S.alzona_tuning_cents_take; % measured on the right channel
    r.manifest_tuning_cents = S.manifest_tuning_cents;
    r.alzona_notes_measured = S.alzona.notes_measured;
    r.alzona_notes = S.alzona.notes;
    r.alzona_within_25_of_tuning = S.alzona.within_25_of_tuning;
    r.leak_share_before = S.leak.leak_share_before;
    r.leak_share_after = S.leak.leak_share_after;
    r.drift_share_after = S.leak.drift_share_after;
    r.singer_frames_before = S.leak.singer_frames_before;
    r.singer_frames_after = S.leak.singer_frames_after;
    r.singer_sang = string(S.sang_part);
    r.part_spread_cents = S.part_choice.spread_cents;
    r.runner_up = string(S.part_choice.runner_up);
    r.runner_up_spread_cents = S.part_choice.runner_up_spread_cents;
    if strlength(r.singer_sang) > 0
        s = S.summary.(S.sang_part);
        r.notes = s.notes;
        r.notes_heard = s.notes_sung;
        r.tuning_vs_a440_cents = s.tuning_cents;
        r.median_error_cents = s.median_abs_err_cents;
        r.median_error_vs_a440 = s.median_abs_err_vs_a440;
        r.median_error_vs_alzona = s.median_abs_err_vs_alzona;
        r.within_15_a440 = s.within_15_vs_a440;
        r.within_15_nearest_a440 = s.within_15_nearest_a440;
        r.within_15_alzona = s.within_15_vs_alzona;
        r.within_25_alzona = s.within_25_vs_alzona;
        r.within_50_alzona = s.within_50_vs_alzona;
        r.notes_vs_alzona_note = s.notes_vs_alzona_note;
        r.median_error_vs_alzona_note = s.median_abs_err_vs_alzona_note;
        r.within_25_alzona_note = s.within_25_vs_alzona_note;
        r.within_25 = s.within_25_cents;
        r.within_50 = s.within_50_cents;
        r.off_notes = numel(S.off_notes);
        w = S.leak.without_cancel;            % the same, leak left in
        r.no_cancel_notes_heard = w.notes_sung;
        r.no_cancel_tuning_vs_a440 = w.tuning_cents;
        r.no_cancel_median_error = w.median_abs_err_cents;
        r.no_cancel_within_15_a440 = w.within_15_vs_a440;
        r.no_cancel_within_25_alzona = w.within_25_vs_alzona;
        r.no_cancel_error_vs_alzona_note = w.median_abs_err_vs_alzona_note;
    else
        [r.notes, r.notes_heard, r.tuning_vs_a440_cents, r.median_error_cents, ...
            r.median_error_vs_a440, r.median_error_vs_alzona, r.within_15_a440, ...
            r.within_15_nearest_a440, ...
            r.within_15_alzona, r.within_25_alzona, r.within_50_alzona, ...
            r.notes_vs_alzona_note, r.median_error_vs_alzona_note, ...
            r.within_25_alzona_note, r.within_25, r.within_50, r.off_notes, ...
            r.no_cancel_notes_heard, r.no_cancel_tuning_vs_a440, r.no_cancel_median_error, ...
            r.no_cancel_within_15_a440, r.no_cancel_within_25_alzona, ...
            r.no_cancel_error_vs_alzona_note] = deal(NaN);
    end
    rows{k} = r;
end
T = struct2table([rows{:}]);
writetable(T, fullfile(outDir, 'takes_summary.csv'));
disp(T(:, ["take" "holds" "alignment_before" "alignment" "on_her_notes_after" ...
    "alzona_tuning_cents" "singer_sang" "tuning_vs_a440_cents" "within_15_a440" ...
    "within_15_alzona" "within_25_alzona" "within_50_alzona"]));
plot_summary(T, fullfile(outDir, 'takes_summary.png'));
end

function plot_summary(T, file)
% Left: how many of the singer's notes each reference calls in tune.
% Middle: how well each take lines up, before and after the new alignment.
% Right: how much of the singer's channel was ALZONA, before and after.
fig = figure(Visible="off", Position=[0 0 2000 520]);
theme(fig, "light");
tl = tiledlayout(fig, 1, 3, TileSpacing="compact");
part = T.singer_sang;
part(part == "") = "no part";
labels = replace(extractBetween(T.take, 6, 16), "_", " ") + " " + part;   % date time + part
cats = categorical(labels, labels);

ax = nexttile(tl);
b = bar(ax, cats, 100 * [T.within_15_a440 T.within_15_alzona T.within_25_alzona T.within_50_alzona]);
names = ["within 15 c of A440 (live page)", "within 15 c of ALZONA", ...
    "within 25 c of ALZONA", "within 50 c of ALZONA"];
for k = 1:numel(b), b(k).DisplayName = names(k); end
ylabel(ax, "% of the singer's notes"); ylim(ax, [0 100]); grid(ax, "on");
legend(ax, Location="northoutside", NumColumns=2);
title(ax, "The singer's notes against each reference");

ax = nexttile(tl);
b = bar(ax, cats, [T.alignment_before T.alignment T.on_her_notes_before T.on_her_notes_after]);
names = ["envelope match, old", "envelope match, new", ...
    "ALZONA frames on her notes, old", "ALZONA frames on her notes, new"];
for k = 1:numel(b), b(k).DisplayName = names(k); end
ylabel(ax, "share (1 = perfect)"); ylim(ax, [0 1]); grid(ax, "on");
legend(ax, Location="northoutside", NumColumns=2);
title(ax, "How well each take lines up with the song");

ax = nexttile(tl);
b = bar(ax, cats, 100 * [T.leak_share_before T.leak_share_after]);
b(1).DisplayName = "as the backend saved it";
b(2).DisplayName = "after cancel\_leak";
text(ax, b(2).XEndPoints, b(2).YEndPoints + 2, compose("%.1f%%", b(2).YData), ...
    HorizontalAlignment="center");          % the "after" bars are too small to see
ylabel(ax, "% of the singer's channel that is ALZONA"); ylim(ax, [0 100]); grid(ax, "on");
legend(ax, Location="northoutside", NumColumns=2);
title(ax, "ALZONA's leak in the singer's channel (100-4000 Hz)");
exportgraphics(fig, file, Resolution=110);
close(fig);
end

function d = song_dir(alz, song)
% Lupang Hinirang lives at the top of source/harmony; other songs have a folder.
base = fullfile(alz, 'source', 'harmony');
if strcmp(song, 'lupang-hinirang')
    d = base;
else
    d = fullfile(base, song);
end
end
