function N = take_truth(checkFile)
%TAKE_TRUTH  What each of the singer's notes really was: in tune, flat or sharp.
%   N = take_truth(checkFile)
%   checkFile - ../results/<take>_check.json, written by singing_check.m
%   N         - table, one row per judged note of the part the singer sang:
%               t_take (where the note starts in the take, s), d (s), name,
%               err (the singer's median pitch on the note, cents from the
%               note at ALZONA's measured tuning), verdict
%   Example:  N = take_truth('../results/2026-11-19_18-05-36_Isang-Mundo-Isang-Awit_alto_check.json');
%
%   The verdict, judged on the whole note (the middle 20-85% of it, with
%   ALZONA's leak taken out - see singing_check.m):
%     2 IN_TUNE  |err| <= 25 cents
%     3 FLAT     err < -50
%     4 SHARP    err > +50
%   Notes in between (25 < |err| <= 50) are borderline and left out, as are
%   notes the singer was not heard on. A take where no part was clearly sung
%   (16:00) gives an empty table.
%   t_take already holds the offset of the note's own stretch of the take
%   (offset_s, per stretch between ALZONA's holds), so it is right after a hold.

S = jsondecode(fileread(checkFile));
N = table('Size', [0 5], 'VariableTypes', ["double" "double" "string" "double" "double"], ...
    'VariableNames', ["t_take" "d" "name" "err" "verdict"]);
if isempty(S.sang_part)
    return
end
notes = S.notes(strcmp({S.notes.part}, S.sang_part));
err = arrayfun(@(n) value_or_nan(n.cents_vs_alzona), notes);
verdict = NaN(size(err));
verdict(abs(err) <= 25) = 2;
verdict(err < -50) = 3;
verdict(err > 50) = 4;
keep = ~isnan(verdict);
N = table([notes(keep).t_take]', [notes(keep).d]', string({notes(keep).name})', ...
    err(keep), verdict(keep), 'VariableNames', ["t_take" "d" "name" "err" "verdict"]);
end

function v = value_or_nan(x)
% jsondecode turns JSON null into [], a note the singer was not heard on.
if isempty(x), v = NaN; else, v = x; end
end
