function out = run_alzona_twin(what)
%RUN_ALZONA_TWIN  ONE command: build (if needed), run and show ALZONA's joined digital twin in Simulink.
%
%   run_alzona_twin              the robot does a full "mano" (right-arm greeting + head bow)
%   run_alzona_twin("bow")       the robot only bows its head (the Climb button), with the
%                                climb encoder dead, as in every bow of 27 Nov (only the dead
%                                encoder matches: the twin's head goes further than the real
%                                one, which stopped after ~95 deg of shaft, and run 14 on this
%                                firmware never left BOTTOM)
%   out = run_alzona_twin(...)   also gives you the results (see sim_alzona_twin)
%
%   WHAT YOU GET
%     * simulink/alzona_twin.slx is built the first time (about a minute) and
%       whenever its parts changed; it opens on screen if MATLAB has a desktop.
%     * The model runs: the robot's firmware (a Stateflow chart, one loop() pass
%       every millisecond) drives the robot's body (a Simscape Multibody 3D
%       model with the numbers fitted from the real tests of 24-27 Nov).
%     * A figure shows the arm and climb angles, the motor duties and the
%       firmware's phases; the command window lists every line the firmware
%       "printed" (as events) with its time.
%
%   THE IDEA IN ONE PICTURE
%       typed command --> [ CONTROLLER: firmware 2282fbf3 (Stateflow) ]
%                              |  motor duties, servo pulses   ^  encoder counts,
%                              v                               |  limit switches
%                         [ PLANT: ALZONA's arm, head and motors (Simscape Multibody) ]
%
%   MORE
%     simulink/build_alzona_twin.m        how the model is made (and why)
%     simulink/compare_alzona_twin.m      the joined model next to sim/run_twin.m
%     simulink/make_alzona_twin_visuals.m the 3D still and video of the mano
%     tests/JoinedModelTest.m             the checks
%
%   No robot is needed: everything runs on this computer.

if nargin < 1, what = "mano"; end
what = lower(string(what));
here = fileparts(mfilename('fullpath'));
addpath(fullfile(here, 'simulink'));
twin_paths(here);
switch what
    case "mano"
        opts = struct('duration_s', 50, 'commands', {{1.0, "mano"}}, 'encoderDead', false, 'label', "mano");
    case "bow"
        opts = struct('duration_s', 12, 'commands', {{1.0, "climb"}}, 'encoderDead', true, 'label', "bow");
    otherwise
        error('run_alzona_twin:what', 'Say "mano" or "bow".');
end

% 1) build if needed
mdl = twin_ensure_built();
if usejava('desktop')
    open_system(fullfile(here, 'simulink', [mdl '.slx']));
end

% 2) run
fprintf('run_alzona_twin: simulating a %s, %.0f s of robot time (Simscape is about as fast as real time) ...\n', ...
    what, opts.duration_s);
out = sim_alzona_twin(opts);
fprintf('run_alzona_twin: done in %.0f s.\n\nWhat the firmware printed (as events):\n', out.wall_s);
disp(out.events(:, {'t_s', 'name', 'v1'}));

% 3) show
ts = out.ts;
fig = figure('Name', "ALZONA joined twin - " + what, 'Position', [80 80 1100 800], ...
    'Visible', matlab.lang.OnOffSwitchState(usejava('desktop')));
theme(fig, "light");
tl = tiledlayout(fig, 4, 1, 'TileSpacing', 'compact');
encTxt = "climb encoder working";  if opts.encoderDead, encTxt = "climb encoder dead"; end
title(tl, "ALZONA joined twin (Stateflow firmware + Simscape plant): " + what + " (" + encTxt + ")");
ax = nexttile(tl);
plot(ax, ts.t_s, ts.armAngle_deg, 'LineWidth', 1.5); hold(ax, 'on');
plot(ax, ts.t_s, ts.armTarget_deg, '--');
% 1 Dec 2026: armAngle_deg is the gearbox output = the firmware's (encoder)
% degrees; the arm itself turns armAngleScale (plant_params, ESTIMATE) of that
pp = plant_params();  ks = pp.right.armAngleScale;
plot(ax, ts.t_s, ks * ts.armAngle_deg, ':', 'LineWidth', 1.5);
ylabel(ax, 'arm (deg)'); grid(ax, 'on');
legend(ax, {'arm, encoder (firmware deg)', 'firmware target', sprintf('real arm = %.2f x encoder (ESTIMATE)', ks)}, 'Location', 'best');
ax = nexttile(tl);
plot(ax, ts.t_s, ts.climbAngle_deg, 'LineWidth', 1.5); hold(ax, 'on');
plot(ax, ts.t_s, 10 * ts.bow_deg, '--');
ylabel(ax, 'climb'); legend(ax, {'climb shaft (deg)', 'head bow x10 (deg)'}, 'Location', 'best'); grid(ax, 'on');
ax = nexttile(tl);
plot(ax, ts.t_s, ts.armDuty_pct, ts.t_s, ts.climbDuty_pct);
ylabel(ax, 'duty (%)'); legend(ax, {'arm motor', 'climb motor'}, 'Location', 'best'); grid(ax, 'on');
ax = nexttile(tl);
stairs(ax, ts.t_s, ts.sidePhase, 'LineWidth', 1.2); hold(ax, 'on');
stairs(ax, ts.t_s, ts.manoClimb, 'LineWidth', 1.2);
ylabel(ax, 'phase'); xlabel(ax, 'time (s)');
legend(ax, {'rightSide.phase (S\_...)', 'manoClimb (MC\_...)'}, 'Location', 'best'); grid(ax, 'on');
linkaxes(findall(fig, 'Type', 'axes'), 'x');
if ~usejava('desktop')                               % no screen: save the figure instead
    f = fullfile(here, 'results', "alzona_twin_" + what + "_run.png");
    exportgraphics(fig, f, 'Resolution', 120);
    close(fig);
    fprintf('run_alzona_twin: no desktop, figure saved to %s\n', f);
end
end
