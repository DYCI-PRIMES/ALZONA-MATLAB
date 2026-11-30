function m = fit_mano_explains(R, row, tolT)
%FIT_MANO_EXPLAINS  Does a simulated mano (fit_mano_reduced output) explain one real run?
%   m = fit_mano_explains(R, row)        row = one row of fit_mano_specs
%   m = fit_mano_explains(R, row, tolT)  extra timing tolerance, s (default 0.1)
%   A stalled run (group C): the lag guard fired within +-1 s (+tolT) of the
%   log's stop time. A normal run: the rise was done and the "wrist back"
%   line came within +-1 s (+tolT) of the log's; for A1/A2 runs also the
%   descent ended "back at the start" within +-1 s (+tolT) of the log's
%   descent time. +-1 s: both log times are whole-second stamps.
%   The same rule as fit_arm (its local function "explains").
if nargin < 3, tolT = 0.1; end
if row.obs == "stall"
    m = R.outcome == 2 & abs(R.tStop_s - row.stopAfter_s) < 1 + tolT;
    return
end
m = R.outcome == 1 & abs(R.upS - row.up_s) < 1 + tolT;
if row.descentDone && isfinite(row.descentRamp_s)
    m = m & R.descOutcome == 1 & abs(R.descDur_s - row.descentRamp_s) < 1 + tolT;
end
end
