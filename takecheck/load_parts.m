function P = load_parts(songDir, fs)
%LOAD_PARTS  Read a song's part recordings, lined up the way the browser plays them.
%   P = load_parts(songDir, fs) reads every part in songDir/manifest.json,
%   mixes it to mono and resamples it to fs. One field per part:
%     P.(part).audio         - the part as the browser plays it (column, rate fs)
%     P.(part).raw           - the part exactly as MATLAB decodes it
%     P.(part).cut_frames    - MP3 frames cut from the start of raw to get audio
%     P.(part).contour_lag_s - where the part's sound sits against its notes
%                              in contours.json (see below)
%     P.(part).song_lag_s    - the same for the whole song (median over its
%                              parts): a note written at t is HEARD from
%                              t + song_lag_s. Every note window is moved by it.
%     P.(part).note_cents    - each note's distance from A440 equal temperament
%                              in this part file alone (median over the middle of
%                              the note; NaN = not measured), one per note of
%                              contours.json - ALZONA's own pitch on that note,
%                              with no other part in the way
%     P.(part).tuning_cents  - the recording's own tuning: median of note_cents
%     P.(part).notes_measured - how many of its notes that median is over
%   Example:  P = load_parts('C:/Users/Robotics/Documents/alzona-final/source/harmony/isang-mundo', 48000);
%
%   WHY the cut: an MP3 is a chain of 1152-sample frames. Some decoders play the
%   encoder's "Info" frame at the start of a file as one frame of silence, others
%   skip it. MATLAB reads Lupang Hinirang's alto.mp3 (the only constant-bitrate
%   file) one frame (26 ms) later than the browser and Python do, so a mix built
%   from MATLAB's decoding does not match what ALZONA played.
%   The check: contours.json was made from these files by the team's Python
%   script, so every part of a song should sit at the SAME place against its own
%   notes. A part that sits a whole number of frames later than the others (the
%   median) has that many frames cut from its start.

M = jsondecode(fileread(fullfile(songDir, 'manifest.json')));
C = jsondecode(fileread(fullfile(songDir, 'contours.json')));
names = fieldnames(M.parts);
tracks = cell(numel(names), 1);
lags = zeros(numel(names), 1);
for k = 1:numel(names)
    [y, fy] = audioread(fullfile(songDir, M.parts.(names{k}).file));
    y = mean(y, 2);
    [t, f0, sung] = track_pitch(y, fy);
    tracks{k} = struct('y', y, 'fy', fy, 't', t(sung), 'f0', f0(sung));
    lags(k) = contour_lag(tracks{k}.t, tracks{k}.f0, C.(names{k}).notes);
end

mp3Frame = 1152;                      % samples per MP3 frame
songLag = median(lags);
P = struct();
for k = 1:numel(names)
    tr = tracks{k};
    cut = round((lags(k) - songLag) * tr.fy / mp3Frame);
    if cut > 0
        fixed = tr.y(cut * mp3Frame + 1:end);
    else
        fixed = [zeros(-cut * mp3Frame, 1); tr.y];
    end
    % Song time of each pitch frame once the cut is made - the same clock the
    % take's alignment uses - less the song's lag, so each note is measured
    % where it is heard, exactly as in the take (singing_check).
    noteCents = file_note_cents(tr.t - cut * mp3Frame / tr.fy - songLag, tr.f0, C.(names{k}).notes);
    P.(names{k}) = struct( ...
        'audio', resample(fixed, fs, tr.fy), ...
        'raw', resample(tr.y, fs, tr.fy), ...
        'cut_frames', cut, ...
        'contour_lag_s', lags(k), ...
        'song_lag_s', songLag, ...
        'note_cents', noteCents, ...
        'tuning_cents', median(noteCents, 'omitnan'), ...
        'notes_measured', nnz(~isnan(noteCents)));
end
end

function lag = contour_lag(t, f0, notes)
% How late the part's sound sits against its notes: the shift that puts the
% most sung pitch frames within 50 cents of the note written there.
shifts = -0.06:0.002:0.10;
score = zeros(size(shifts));
for k = 1:numel(shifts)
    [c, active] = cents_to_note(f0, t - shifts(k), notes);
    score(k) = mean(abs(c(active)) <= 50);
end
[~, best] = max(score);
lag = shifts(best);
end

function c = file_note_cents(t, f0, notes)
% Each note's distance from A440, measured over the middle of the note
% exactly as for ALZONA in a take (singing_check).
c = NaN(numel(notes), 1);
for k = 1:numel(notes)
    in = t >= notes(k).t + 0.20 * notes(k).d & t <= notes(k).t + 0.85 * notes(k).d;
    c(k) = note_cents(f0(in), 440 * 2 ^ ((notes(k).midi - 69) / 12));
end
end
