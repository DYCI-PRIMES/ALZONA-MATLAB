function cases = sf_record_cases(which, opts)
%SF_RECORD_CASES  Closed-loop runs of the replica, recorded pass by pass, for the back-to-back test.
%   cases = sf_record_cases()           every case (about 6 minutes)
%   cases = sf_record_cases("short")    a quick set for the unit test (about 1 minute)
%   cases = sf_record_cases(names)      only these case names
%
%   Each case is a run of the firmware replica (fw/AlzonaFirmware.m, version
%   2282fbf3, through RecordingFirmware which only watches) with the plant
%   (sim/run_twin.m, closed loop), or with the robot's REAL sensor history of
%   27 Nov (sim/replay_telemetry.m). 13 of the 14 telemetry runs were
%   recorded while the robot ran 70f999cd (runs 1-9) or 0079d570 (runs
%   10-13), only run 14 on 2282fbf3. Both sides here run 2282fbf3, so these
%   runs test chart = replica on real input sequences, not chart = robot.
%   Every pass keeps the replica's inputs
%   (millis(), encoders, switches, the typed line) and its outputs. The
%   Stateflow controller is then fed the same inputs (sf_run_model.m).
%
%   case fields: name, source, note, fix (fixClimbOverflow), rec (see
%   RecordingFirmware.recording), seconds of the replica run.

here = fileparts(mfilename('fullpath'));
root = fileparts(here);
addpath(fullfile(root, 'fw'), fullfile(root, 'plant'), fullfile(root, 'sim'), here);
if nargin < 1, which = "all"; end
if nargin < 2, opts = struct(); end
quiet = isfield(opts, 'quiet') && opts.quiet;
which = string(which);
P = fw_params("2282fbf3");
heavy = plant_params(P);                       % both arm masses x2 (the fitted plant_params values, doubled)
heavy.right.upperMass_kg = 2 * heavy.right.upperMass_kg;
heavy.right.foreMass_kg  = 2 * heavy.right.foreMass_kg;

% name, duration_s, commands, extra run_twin options, note
defs = {
  'nominalMano',     60, {1, "mano"}, struct(), ...
      'the full mano, default firmware (fixClimbOverflow = false: line 827 overflows, climb runs at 5 %)'
  'fixClimbOverflow', 40, {1, "mano"}, struct('fixClimbOverflow', true), ...
      'the full mano with the proposed line-827 fix (chart parameter FIX_CLIMB_OVERFLOW = true)'
  'climbBlocked',    40, {1, "mano"}, struct('scenario', "climbBlocked"), ...
      'mano, the climb locked from power-on'
  'encoderDead',     40, {1, "mano"}, struct('scenario', "encoderDead"), ...
      'mano, the climb encoder dead (as every bow of 27 Nov)'
  'armHeavyAbort',   30, {1, "mano"}, struct('plantParams', heavy), ...
      'mano with both arm masses x2: the 35 % cap is not enough, lag guard, sideFailed'
  'armLocked',       12, {1, "mano"}, struct('plantEvents', {{0, @(p) p.setLocked("right", true)}}), ...
      'mano with the shoulder held: the mano''s encoder-silent guard'
  'bowAlone',        50, {1, "climb"}, struct(), ...
      'the Climb button''s bow alone (bowAlone), default firmware'
  'stopMidMano',     20, {1, "mano"; 3, "stop"}, struct(), ...
      '"stop" 2 s into the mano (arm rising, climb going UP)'
  'estopMidMano',    12, {1, "mano"; 6, "estop"}, struct(), ...
      '"estop" in the middle of the mano'
  'cstopBow',        10, {1, "climb"; 3, "cs"}, struct(), ...
      '"cs" takes the climb from the bow'
  'commandsBusy',    25, {1, "mano"; 2, "climb"; 2.5, "mano"; 4, "rs"; 6, "mano"; 8, "ch"}, struct(), ...
      'refusals ("Busy - the mano is running", "Already doing that"), "rs", a second mano, "ch"'
  % paths no case above reaches (early check B, 28 Nov); each note says what the run
  % really printed (checked 28 Nov 23:26, results/stateflow_equivalence.csv event_codes_seen)
  'busyWhileReturning', 12, {1, "mano"; 3, "stop"; 3.5, "mano"; 3.6, "estop"}, struct(), ...
      '"mano" while the arms go back after "stop" (BUSY_D), then "estop" while they go back (the return ends without ARMS_DONE). estop at 3.6 s since 1 Dec 2026 (was 4 s): with the arm-angle scale and the refitted arm the return is over at 3.89 s'
  'busyClimb',       10, {1, "climb"; 2, "mano"}, struct(), ...
      '"mano" during the Climb button''s bow (BUSY_CLIMB)'
  'stopDuringBow',   10, {1, "climb"; 3, "stop"}, struct(), ...
      '"stop" during the Climb button''s bow (the bow ends: STOP, ARMS_DONE)'
  'chOnBottom',       5, {1, "ch"}, struct(), ...
      '"ch" with the climb resting on BOTTOM: refused (BOTTOM_REFUSE); CH_BOTTOM_AWAY is still not reached'
  'armLockedNoBow',   6, {1, "mano"; 1.2, "cs"}, struct('plantEvents', {{0, @(p) p.setLocked("right", true)}}), ...
      'shoulder held: encoder-silent guard, sideFailed -> S_IDLE (SIDE_FAIL_STOP); the bow taken by "cs" (CLIMB_STOPPED_HOLD)'
};
shortSet = ["bowAlone", "stopMidMano", "armHeavyAbort", "encoderDead", "telemetryRun14", "commandsBusy", ...
            "busyWhileReturning", "busyClimb", "stopDuringBow", "chOnBottom", "armLockedNoBow"];
% s; the bow alone needs ~40 s (TOP at about 20 s, 3 s wait, ~17 s down at 5 %), so it gets 50 s
shortMax = @(nm) 15 + 35 * (nm == "bowAlone");
names = string(defs(:, 1));
cases = struct('name', {}, 'source', {}, 'note', {}, 'fix', {}, 'rec', {}, 'seconds', {});
for i = 1:size(defs, 1)
    if ~pick(names(i)), continue; end
    o = defs{i, 4};
    o.duration_s = defs{i, 2};
    o.commands = defs{i, 3};
    o.fwParams = P;
    o.fwClass = "RecordingFirmware";
    o.label = names(i);
    if which == "short"                                  % shorter runs for the unit test
        o.duration_s = min(o.duration_s, shortMax(names(i)));
    end
    t0 = tic;
    w = warning('off', 'run_twin:liveIno');
    out = run_twin(o);
    warning(w);
    r = out.fw.recording();
    cases(end + 1) = struct('name', names(i), 'source', "run_twin (closed loop, plant)", ...
        'note', string(defs{i, 5}), 'fix', r.fixClimbOverflow, 'rec', r, 'seconds', toc(t0)); %#ok<AGROW>
    say('%-18s %6d passes  %5.1f s', names(i), size(r.IN, 1), toc(t0));
end

% ---- the robot's real sensor history of 27 Nov (telemetry.csv), fed to the replica 2282fbf3
files = {fullfile(root, 'data', 'telemetry_2026-11-27_snapshot.csv'), ...
         fullfile(root, 'tests', 'data', 'telemetry_2282fbf3_2026-11-27_142721.csv')};
logFile = fullfile(root, 'data', 'arduino_2026-11-27_snapshot.log');
runs = read_telemetry(files);
for k = 1:numel(runs)
    nm = "telemetryRun" + sprintf('%02d', k);
    if ~pick(nm) || ~runs(k).complete, continue; end
    ran = string(runs(k).firmware);
    run = runs(k);
    run.firmware = "2282fbf3";                           % the chart models 2282fbf3 only
    t0 = tic;
    replay_telemetry(struct('runs', run, 'logFile', logFile, 'idealClock', false, 'explain', false, ...
        'versionCheck', false, 'write', false, 'figures', false, 'quiet', true, 'fwClass', "RecordingFirmware"));
    r = RecordingFirmware.lastMade().recording();
    if ran == "2282fbf3"
        note = "the robot's real sensor history (its run " + k + ", " + run.kind + ", firmware 2282fbf3)";
    else
        note = "the robot's real sensor history (its run " + k + ", " + run.kind + "; the robot ran " + ran + ...
            ", here both sides run 2282fbf3)";
    end
    cases(end + 1) = struct('name', nm, 'source', "replay_telemetry (real sensor history of 27 Nov, replayed open loop into 2282fbf3)", ...
        'note', note, 'fix', false, 'rec', r, 'seconds', toc(t0)); %#ok<AGROW>
    say('%-18s %6d passes  %5.1f s', nm, size(r.IN, 1), toc(t0));
end

    function tf = pick(nm)
        if any(which == "all")
            tf = true;
        elseif any(which == "short")
            tf = any(nm == shortSet);
        else
            tf = any(nm == which);
        end
    end

    function say(varargin)
        if ~quiet, fprintf('sf_record_cases: %s\n', sprintf(varargin{:})); end
    end
end
