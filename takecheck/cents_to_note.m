function [cents, active] = cents_to_note(f0, tSong, notes)
%CENTS_TO_NOTE  How far each pitch is from the note written at its time.
%   [cents, active] = cents_to_note(f0, tSong, notes)
%   f0     - pitches in Hz (column)
%   tSong  - their times in song seconds (column, same size; NaN = nowhere)
%   notes  - one part's notes from contours.json (fields t, d, midi)
%   cents  - distance from that note at equal temperament, A = 440 Hz, with
%            whole octaves taken away (a voice an octave down still counts),
%            so always between -600 and +600; NaN where no note is sounding
%   active - true where a note of this part is sounding at that time
%   Example:  [c, on] = cents_to_note(f0, t - offset, C.alto.notes);

nt = [notes.t]'; nd = [notes.d]'; nm = [notes.midi]';
% The note started last: j(i) = k when nt(k) <= tSong(i) < nt(k+1); NaN before
% the first note. (interp1 'previous', used here before, gave NaN after the
% LAST note's start too, so the last note of a part was never counted.)
j = discretize(tSong, [nt; Inf]);
active = ~isnan(j);
active(active) = tSong(active) < nt(j(active)) + nd(j(active));   % ...not over yet
cents = NaN(size(f0));
c = 1200 * log2(f0(active) ./ (440 * 2 .^ ((nm(j(active)) - 69) / 12)));
cents(active) = c - 1200 * round(c / 1200);
end
