function c = note_cents(f0, target)
%NOTE_CENTS  One recorded note's distance from its target, in cents.
%   c = note_cents(f0, target)
%   f0     - pitches (Hz) of the clearly sung frames inside the note
%   target - the note's frequency at A440 equal temperament (Hz)
%   c      - median distance in cents, whole octaves taken away; NaN if fewer
%            than 2 frames are within a semitone of the note
%   Used for ALZONA's notes (on the take's right channel and in the part files).
%   Only frames within 100 cents count: with several parts sounding, the pitch
%   tracker follows one voice at a time, and a frame on ANOTHER part's note is
%   not this note sung out of tune.
%   Example:  c = note_cents([262.1 261.0 262.5], 261.63)

c = 1200 * log2(f0 / target);
c = c - 1200 * round(c / 1200);
c = c(abs(c) <= 100);
if numel(c) >= 2
    c = median(c);
else
    c = NaN;
end
end
