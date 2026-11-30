function [ts, duty] = fit_climb_duty(T, t0, tEnd)
%FIT_CLIMB_DUTY  The climb duty of a real 27 Nov bow at 1 ms steps, from its 50 ms telemetry lines.
%   [ts, duty] = fit_climb_duty(T)            from START (0 s) to 50 ms after the last line
%   [ts, duty] = fit_climb_duty(T, t0, tEnd)  only that time span (s)
%   T = runs(k).T of read_telemetry (ms, climbOut). The rule:
%     - linear between two lines (the firmware's ramp and its holdI move
%       the output a few % per 10 ms tick, so straight lines are close);
%     - a jump of more than 15 % between two lines (the abort to 0 %, the
%       +5 % push) is placed 10 ms after the earlier line (one motor tick;
%       the replay of these runs puts the abort at 2.010-2.017 s);
%     - after the last line the last value is kept for 50 ms.
%   Used by fit_climb and tests/FitPastTestsTest, so both drive the plant
%   with exactly the same input.
if nargin < 2 || isempty(t0), t0 = 0; end
tt = T.ms / 1000;  du = double(T.climbOut);
if nargin < 3 || isempty(tEnd), tEnd = tt(end) + 0.05; end
ts = (round(t0 * 1000):round(tEnd * 1000)) / 1000;
duty = interp1(tt, du, ts, 'linear', du(end));
duty(ts < tt(1)) = du(1);
jump = find(abs(diff(du)) > 15);
for j = jump.'
    m = ts > tt(j) + 0.010 & ts <= tt(j + 1);
    duty(m) = du(j + 1);
    m = ts > tt(j) & ts <= tt(j) + 0.010;
    duty(m) = du(j);
end
end
