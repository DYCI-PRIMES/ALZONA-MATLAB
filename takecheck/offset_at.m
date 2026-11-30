function off = offset_at(seg, tSong)
%OFFSET_AT  The take's offset at a song time: take time = song time + off.
%   off = offset_at(seg, tSong)
%   seg   - the take's segments from align_take (fields song_from, offset_s),
%           one per stretch between ALZONA's holds, in song order
%   tSong - one song time (s)
%   off   - the offset of the segment tSong falls in (s)
%   Used by singing_check for every note, and by player_hold_selftest to
%   check those offsets against the truth.
%   Example:  off = offset_at(A.segments, 22.9);

k = find(tSong >= [seg.song_from], 1, 'last');
if isempty(k), k = 1; end
off = seg(k).offset_s;
end
