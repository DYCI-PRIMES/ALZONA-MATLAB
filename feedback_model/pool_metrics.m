function s = pool_metrics(Ms, judged)
%POOL_METRICS  One row of figures from feedback_metrics over several takes.
%   s = pool_metrics(Ms, judged)
%   Ms     - struct array from feedback_metrics, one per take
%   judged - which of those takes count for the note figures (default all);
%            flicker always uses every take given - it needs no truth
%   s      - flicker (display changes per second of singing), verdict_flicker
%            (only changes between in-tune / out-of-tune states), notes,
%            agreement (exact), agreement_binary, agree_in_tune (share of
%            in-tune notes shown IN_TUNE), agree_out_exact / agree_out_binary
%            (share of flat/sharp notes shown as such / as out of tune),
%            balanced_binary (the mean of agree_in_tune and
%            agree_out_binary), discrimination (agree_in_tune +
%            agree_out_binary - 1: 0 means the display's in/out answer does
%            not depend on how the note was sung - a light that is always
%            green scores 0 however many in-tune notes it "gets right"; 1 is
%            perfect), ttv_median (s, exact; notes where the verdict
%            appeared), ttv_shown (share of notes where it appeared at all),
%            and the same two for binary
%   Example:  s = pool_metrics(Ms, [2 3 4]);
%   WHY discrimination: 55% of the judged notes are in tune, so a display
%   that nearly always says "in tune" scores well on plain agreement while
%   telling the singer nothing.

if nargin < 2, judged = 1:numel(Ms); end
s.flicker = sum([Ms.changes]) / sum([Ms.singing_s]);
s.verdict_flicker = sum([Ms.verdict_changes]) / sum([Ms.singing_s]);
J = Ms(judged);
verdict = vertcat(J.verdict);
exact = vertcat(J.exact);
binary = vertcat(J.binary);
ttv = vertcat(J.ttv);
ttvBinary = vertcat(J.ttv_binary);
inTune = verdict == 2;
s.notes = numel(verdict);
s.agreement = mean(exact);
s.agreement_binary = mean(binary);
s.agree_in_tune = mean(exact(inTune));
s.agree_out_exact = mean(exact(~inTune));
s.agree_out_binary = mean(binary(~inTune));
s.balanced_binary = (s.agree_in_tune + s.agree_out_binary) / 2;
s.discrimination = s.agree_in_tune + s.agree_out_binary - 1;
s.ttv_median = median(ttv, 'omitnan');
s.ttv_shown = mean(~isnan(ttv));
s.ttv_binary_median = median(ttvBinary, 'omitnan');
s.ttv_binary_shown = mean(~isnan(ttvBinary));
end
