function n = sung_note(t, f0, sung, a, b, target)
%SUNG_NOTE  The singer's pitch on one target note.
%   n = sung_note(t, f0, sung, a, b, target)
%   t, f0, sung - the singer's pitch track (from track_pitch)
%   a, b        - the stretch of the note to judge, in the track's seconds
%                 (singing_check uses 20%..85% of the note: the start and the
%                 end are where a voice slides between notes)
%   target      - the note's frequency at A440 equal temperament (Hz)
%   n.voiced    - share of the frames in the stretch that are clearly sung
%   n.sung_hz   - median pitch of those frames (NaN if fewer than 2)
%   n.cents     - its distance from the target in cents, whole octaves taken
%                 away (a voice an octave down still counts); n.octave = how
%                 many octaves were taken away
%   Example:  n = sung_note(t, f0, sung, 12.3, 12.6, 261.63)

inNote = t >= a & t <= b;
sel = inNote & sung;
n = struct('voiced', nnz(sel) / max(1, nnz(inNote)), 'sung_hz', NaN, ...
    'cents', NaN, 'octave', NaN);
if nnz(sel) >= 2
    n.sung_hz = median(f0(sel));
    raw = 1200 * log2(n.sung_hz / target);
    n.octave = round(raw / 1200);
    n.cents = raw - 1200 * n.octave;
end
end
