function m = pitch_metrics(f0True, voicing, says, hz, candidate)
%PITCH_METRICS  Score one pitch detector against the truth, frame by frame.
%   m = pitch_metrics(f0True, voicing, says, hz, candidate)
%     f0True    true pitch of each frame, Hz (NaN when there is none)
%     voicing   1 = voiced, 0 = unvoiced, -1 = left out (see make_test_signals)
%     says      true where the detector reports a pitch
%     hz        the pitch it reports (Hz)
%     candidate its best guess even where it reports nothing (NaN if none)
%   Returns a struct of percentages and cents:
%     recall_pct        voiced frames it reported a pitch for
%     false_alarm_pct   unvoiced frames it reported a pitch for
%     -- over frames that are voiced AND reported (what the singer is shown):
%     gross_pct         |error| > 50 cents (more than half a semitone)
%     gpe_pct           classic gross pitch error: more than 20% away
%     octave_pct        an octave out: |error| within 100 cents of 1200
%     fine_median_c     median |error| of the frames that are not gross, cents
%     fine_p95_c        95th percentile of the same, cents
%     over15_pct        |error| > 15 cents: the detector alone would move a
%                       perfectly sung note out of the page's in-tune window
%     -- over all voiced frames:
%     correct_pct       reported AND within 50 cents (MIREX "raw pitch accuracy")
%     cand_gross_pct    the best guess is missing or > 50 cents out, whatever
%                       the voicing decision: the pitch finder on its own

voiced = voicing == 1;
unvoiced = voicing == 0;
shown = voiced & says;
err = 1200 * log2(hz(shown) ./ f0True(shown));
fine = abs(err(abs(err) <= 50));
errCand = 1200 * log2(candidate(voiced) ./ f0True(voiced));

m.voiced_frames = nnz(voiced);
m.unvoiced_frames = nnz(unvoiced);
m.recall_pct = pct(says(voiced));
m.false_alarm_pct = pct(says(unvoiced));
m.gross_pct = pct(abs(err) > 50);
m.gpe_pct = pct(abs(hz(shown) ./ f0True(shown) - 1) > 0.2);
m.octave_pct = pct(abs(abs(err) - 1200) <= 100);
m.fine_median_c = percentile_or_nan(fine, 50);
m.fine_p95_c = percentile_or_nan(fine, 95);
m.over15_pct = pct(abs(err) > 15);
m.correct_pct = 100 * nnz(abs(err) <= 50) / nnz(voiced);   % 0/0 = NaN when nothing is voiced
m.cand_gross_pct = pct(~(abs(errCand) <= 50));   % NaN guesses count as wrong
end

function p = pct(tf)
% Percentage of true values; NaN when there is nothing to count.
if isempty(tf)
    p = NaN;
else
    p = 100 * mean(tf);
end
end

function q = percentile_or_nan(v, p)
if isempty(v)
    q = NaN;
else
    q = prctile(v, p);
end
end
