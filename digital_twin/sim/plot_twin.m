function file = plot_twin(out, opts)
%PLOT_TWIN  One picture of a twin run: shoulder, motor duties, climb, elbow and wrist.
%   file = plot_twin(out)          out = run_twin(...), or one run loaded
%                                  from results/twin_mano_runs.mat; saves a PNG in
%                                  digital_twin/results/twin_<label>.png
%   file = plot_twin(out, opts)    opts.file = where to save the PNG
%                                  opts.title = your own title
%   The figure is drawn without showing a window, saved with
%   exportgraphics (light theme) and closed again.
%
%   THE FOUR PANELS (time in seconds, all on the same time axis)
%     1. Right shoulder: the real arm angle (plant) and the target the
%        firmware gives it (posTarget). Grey bands = the mano's phases
%        (rightSide.phase: arm up, top pause, wrist back, arm down, ...).
%     2. Motor duties: what each BTS7960 driver gets (%), and the
%        firmware's integral term holdI (dotted) that learns the push
%        needed against gravity.
%     3. Climb: the real climb angle (plant; climbing = negative), the
%        angles where the TOP and BOTTOM switches close, and the moments the
%        firmware reports them. Grey bands = the mano climb's states.
%     4. Elbow (D26) and wrist (D8): the angle each servo pulse asks for
%        (dashed) and where the servo really is (solid), in servo degrees
%        (0 = 1500 us). D27 never moves in a mano (1472 us).

if nargin < 2, opts = struct(); end
here = fileparts(mfilename('fullpath'));
if ~isfield(opts, 'file') || isempty(opts.file)
    opts.file = fullfile(fileparts(here), 'results', "twin_" + string(out.opts.label) + ".png");
end
if ~isfield(opts, 'title') || isempty(opts.title)
    if out.opts.fixClimbOverflow
        how = "with the line-827 fix (climb runs start at climbSpeed)";
    else
        how = "firmware as on the robot (line-827 overflow: climb runs start at 5 %)";
    end
    opts.title = "ALZONA digital twin - " + string(out.opts.label) + ": " + how;
end
folder = fileparts(opts.file);
if strlength(string(folder)) > 0 && ~isfolder(folder), mkdir(folder); end

% Colours: categorical slots in a fixed order (arm, climb, elbow, wrist),
% text in neutral inks, recessive grid.
col.arm    = hex('#2a78d6');
col.climb  = hex('#eb6834');
col.elbow  = hex('#1baf7a');
col.wrist  = hex('#eda100');
col.ink    = hex('#0b0b0b');
col.ink2   = hex('#52514e');
col.ref    = hex('#8a8985');
col.band   = [hex('#ecebe7'); hex('#f6f5f2')];

ts = out.ts;
t = ts.t_s;
fig = figure('Visible', 'off', 'Units', 'pixels', 'Position', [50 50 1400 1150], 'Color', 'w');
theme(fig, "light");
tl = tiledlayout(fig, 4, 1, 'TileSpacing', 'compact', 'Padding', 'compact');
title(tl, opts.title, 'FontWeight', 'bold', 'FontSize', 13, 'Color', col.ink, 'Interpreter', 'none');
fwTxt = "";
if isfield(out.info, 'fwId') && strlength(string(out.info.fwId)) > 0
    fwTxt = "Firmware " + string(out.info.fwId) + ".  ";
end
subtitle(tl, [fwTxt + firstCommandTime(out) + encoderText(out); ...
    "Plant: fitted to the tests of 24-27 Nov where data exist; values marked ESTIMATE in plant_params.m are not."], ...
    'FontSize', 10, 'Color', col.ink2, 'Interpreter', 'none');

sideNames = containers.Map(num2cell(0:11), {'', 'elbow up', 'arm up', 'top pause', ...
    'wrist back', 'settle', 'servo up', 'wrist turn', 'wrist back', 'servo back', ...
    'arm down', 'wait for climb'});
climbNames = containers.Map(num2cell(0:3), {'', 'climb up', 'top wait', 'climb down'});

% ---- 1. right shoulder --------------------------------------------------
ax1 = nexttile(tl);
yl = padLimits([ts.armAngle_deg; ts.armTarget_deg; 0; 125]);
bands(ax1, t, ts.sidePhase, sideNames, yl, col, true);
hA = plot(ax1, t, ts.armAngle_deg, '-', 'Color', col.arm, 'LineWidth', 2);
hT = plot(ax1, t, ts.armTarget_deg, '--', 'Color', col.ink2, 'LineWidth', 1.2);
hR = [];
if isfield(ts, 'armReal_deg') && any(abs(ts.armReal_deg - ts.armAngle_deg) > 1e-9)
    % the REAL arm angle = armAngleScale x the gearbox angle (plant_params, 1 Dec 2026)
    hR = plot(ax1, t, ts.armReal_deg, ':', 'Color', col.arm, 'LineWidth', 1.8);
end
yline(ax1, out.info.manoTarget_deg, ':', 'Color', col.ref, 'LineWidth', 1, ...
    'HandleVisibility', 'off');
ylabel(ax1, {'shoulder angle (deg)', '0 = hanging down'});
title(ax1, 'Right shoulder', 'FontWeight', 'normal', 'Color', col.ink);
if isempty(hR)
    legend(ax1, [hA hT], {'real angle (plant)', 'firmware target (posTarget)'}, ...
        'Location', 'northeast', 'Box', 'off');
else
    legend(ax1, [hA hT hR], {'gearbox output = the firmware''s degrees (plant)', 'firmware target (posTarget)', ...
        sprintf('REAL arm angle (x armAngleScale %.2f, ESTIMATE)', out.plantParams.right.armAngleScale)}, ...
        'Location', 'northeast', 'Box', 'off');
end

% ---- 2. duties ------------------------------------------------------------
ax2 = nexttile(tl);
yl = padLimits([ts.armDuty_pct; ts.climbDuty_pct; ts.armHoldI_pct; ts.climbHoldI_pct; -40; 40]);
bands(ax2, t, ts.sidePhase, sideNames, yl, col, false);
yline(ax2, [-35 35], ':', 'Color', col.ref, 'LineWidth', 1, 'HandleVisibility', 'off');
h1 = plot(ax2, t, ts.armDuty_pct, '-', 'Color', col.arm, 'LineWidth', 1.6);
h2 = plot(ax2, t, ts.climbDuty_pct, '-', 'Color', col.climb, 'LineWidth', 1.6);
h3 = plot(ax2, t, ts.armHoldI_pct, ':', 'Color', col.arm, 'LineWidth', 1.4);
h4 = plot(ax2, t, ts.climbHoldI_pct, ':', 'Color', col.climb, 'LineWidth', 1.4);
ylabel(ax2, {'duty (%)', '+ = RPWM side'});
title(ax2, 'Motor duties (dotted lines at +/-35 % = mano hold cap)', 'FontWeight', 'normal', 'Color', col.ink);
legend(ax2, [h1 h2 h3 h4], {'arm duty', 'climb duty', 'arm holdI', 'climb holdI'}, ...
    'Location', 'northeast', 'Box', 'off', 'NumColumns', 2);

% ---- 3. climb -------------------------------------------------------------
ax3 = nexttile(tl);
Pp = out.plantParams.climb;
yl = padLimits([ts.climbAngle_deg; Pp.topSwitch_deg; Pp.bottomSwitch_deg + 5]);
bands(ax3, t, ts.manoClimb, climbNames, yl, col, true);
yline(ax3, Pp.topSwitch_deg, ':', 'TOP switch closes', 'Color', col.ref, 'LineWidth', 1, ...
    'LabelHorizontalAlignment', 'left', 'FontSize', 8, 'HandleVisibility', 'off');
yline(ax3, Pp.bottomSwitch_deg, ':', 'BOTTOM switch closes', 'Color', col.ref, 'LineWidth', 1, ...
    'LabelHorizontalAlignment', 'right', 'LabelVerticalAlignment', 'bottom', 'FontSize', 8, ...
    'HandleVisibility', 'off');
hC = plot(ax3, t, ts.climbAngle_deg, '-', 'Color', col.climb, 'LineWidth', 2);
hM = plot(ax3, t, ts.climbMeasured_deg, '--', 'Color', col.ink2, 'LineWidth', 1.2);   % what the encoder tells the firmware
% The switch events the firmware printed (enforceSwitches 676 / 683: the
% 3rd 10 ms sample with the switch pressed). The power-on BOTTOM event at
% 30 ms is left out.
L = out.log;
evTop = L.t_s(L.text == "! TOP limit switch (D15) - stopped climbing" & L.t_s > 0.1);
evBot = L.t_s(L.text == "! BOTTOM limit switch (D14) - stopped going down" & L.t_s > 0.1);
hE = plot(ax3, NaN, NaN, '-', 'Color', col.ink2, 'LineWidth', 1);
for x = evTop.'
    xline(ax3, x, '-', 'TOP event', 'Color', col.ink2, 'LineWidth', 1, 'FontSize', 8, ...
        'LabelVerticalAlignment', 'middle', 'HandleVisibility', 'off');
end
for x = evBot.'
    xline(ax3, x, '-', 'BOTTOM event', 'Color', col.ink2, 'LineWidth', 1, 'FontSize', 8, ...
        'LabelVerticalAlignment', 'middle', 'HandleVisibility', 'off');
end
ylabel(ax3, {'climb angle (deg)', 'climbing = negative'});
title(ax3, 'Climb (bow) motor', 'FontWeight', 'normal', 'Color', col.ink);
legend(ax3, [hC hM hE], {'real climb angle (plant)', 'angle the firmware reads (encoder; its 0 = rest)', ...
    'switch event printed by the firmware'}, ...
    'Location', 'southeast', 'Box', 'off');

% ---- 4. elbow and wrist -----------------------------------------------------
ax4 = nexttile(tl);
yl = padLimits([ts.d26_deg; ts.d8_deg; ts.d26Cmd_deg; ts.d8Cmd_deg]);
bands(ax4, t, ts.sidePhase, sideNames, yl, col, false);
e1 = plot(ax4, t, ts.d26Cmd_deg, '--', 'Color', col.elbow, 'LineWidth', 1.2);
e2 = plot(ax4, t, ts.d26_deg, '-', 'Color', col.elbow, 'LineWidth', 2);
w1 = plot(ax4, t, ts.d8Cmd_deg, '--', 'Color', col.wrist, 'LineWidth', 1.2);
w2 = plot(ax4, t, ts.d8_deg, '-', 'Color', col.wrist, 'LineWidth', 2);
ylabel(ax4, {'servo angle (deg)', '0 = centre pulse'});
xlabel(ax4, 'time (s)');
title(ax4, 'Elbow D26 and wrist D8 (D27 stays at 1472 us)', 'FontWeight', 'normal', 'Color', col.ink);
legend(ax4, [e2 e1 w2 w1], {'elbow D26 real', 'elbow D26 asked', 'wrist D8 real', 'wrist D8 asked'}, ...
    'Location', 'northeast', 'Box', 'off', 'NumColumns', 2);

% ---- common look ------------------------------------------------------------
axs = [ax1 ax2 ax3 ax4];
for ax = axs
    ax.XLim = [t(1) t(end)];
    ax.Box = 'off';
    ax.TickDir = 'out';
    ax.FontSize = 10;
    ax.XColor = col.ink2;
    ax.YColor = col.ink2;
    ax.GridColor = col.ref;
    ax.GridAlpha = 0.15;
    ax.Layer = 'top';
    grid(ax, 'on');
end
for ax = axs(1:3)
    ax.XTickLabel = [];
end
linkaxes(axs, 'x');

exportgraphics(fig, opts.file, 'Resolution', 150);
close(fig);
file = string(opts.file);
end


% =====================================================================
function bands(ax, t, state, names, yl, col, withText)
% Grey bands in the background where state is not 0 (idle), alternating
% two greys, with the state's name written at the top (withText).
hold(ax, 'on');
ax.YLim = yl;
state = state(:);
change = [1; find(diff(state) ~= 0) + 1];
stop = [change(2:end) - 1; numel(state)];
busy = ~(state(change) == 0 | isnan(state(change)));
change = change(busy);
stop = stop(busy);
% first all the bands, then all the names (so no band covers a name)
for n = 1:numel(change)
    x0 = t(change(n));  x1 = t(stop(n));
    patch(ax, [x0 x1 x1 x0], [yl(1) yl(1) yl(2) yl(2)], col.band(mod(n - 1, 2) + 1, :), ...
        'EdgeColor', 'none', 'HandleVisibility', 'off');
end
if ~withText, return; end
for n = 1:numel(change)
    s = state(change(n));
    if isKey(names, s)
        text(ax, (t(change(n)) + t(stop(n))) / 2, yl(2), names(s), 'HorizontalAlignment', 'center', ...
            'VerticalAlignment', 'top', 'FontSize', 8, 'Color', col.ink2, 'Clipping', 'on');
    end
end
end

function yl = padLimits(v)
% Y limits around the data, with a little room above (for band names).
v = v(isfinite(v));
lo = min(v);  hi = max(v);
span = max(hi - lo, 1);
yl = [lo - 0.05 * span, hi + 0.15 * span];
end

function c = hex(h)
% '#rrggbb' -> [r g b] from 0 to 1
c = sscanf(h(2:end), '%2x%2x%2x', [1 3]) / 255;
end

function s = firstCommandTime(out)
% the first "mano" (or "climb" = the bow) command and its time, as text
c = out.opts.commands;
s = "";
for i = 1:size(c, 1)
    what = lower(strtrim(string(c{i, 2})));
    if any(what == ["mano" "climb"])
        s = sprintf('"%s" typed at t = %s s.  ', what, string(c{i, 1}));
        return
    end
end
end


function s = encoderText(out)
% a note when the run had the dead climb encoder (run_twin option encoderDead)
s = "";
if isfield(out.info, 'encoderDeadFrom_s') && isfinite(out.info.encoderDeadFrom_s)
    s = sprintf('Climb encoder DEAD from t = %g s (it sends no counts).  ', out.info.encoderDeadFrom_s);
end
% run_twin option climbConnected = false (1 Dec 2026): motor and encoder unplugged
if isfield(out.info, 'climbConnected') && ~out.info.climbConnected
    s = s + "Climb not connected (team, on purpose): no climb motor torque, no climb counts.  ";
end
end
