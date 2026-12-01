function T = video_mano_timeline()
%VIDEO_MANO_TIMELINE  The twin's mano next to the team video of 30 Nov 2026 and the robot's log of 1 Dec 2026: a plain comparison, NOT a fit.
%   T = video_mano_timeline()   writes results/video_mano_timeline_compare.csv
%
%   WHAT IS COMPARED
%     video    results/video_mano_2026-11-30.csv: the real mano, read frame by
%              frame from the team's phone video of 30 Nov 2026
%              (Video_20261130_151010_675.mp4). Video time in s, rough. Which
%              firmware the robot ran that day is NOT known.
%     log      the robot's own serial log, alzona-final/static/arduino.log
%              (read only), the complete manos of 1 Dec 2026 10:18:33,
%              10:32:07 and 10:49:14. Which firmware ran is NOT pinned: the
%              log prints no hash and fw_versions.m has no upload record
%              after 27 Nov 14:22. The team says the robot ran this PC's
%              wro_puertorico.ino, 7057ae73 before 10:47 and 6e83347e after
%              (only the top wait and the elbow/wrist return changed; the
%              twin has no copy of 6e83347e); the arm's rise is the same in
%              2282fbf3 and 7057ae73. The log's stamps are WHOLE SECONDS
%              (+-1 s); the numbers below are typed from it (s after the
%              "MANO: arm up ..." line).
%     twin     run_twin with the default plant (armAngleScale 0.76, fitted
%              arm): firmware 2282fbf3 with the climb connected (the twin's
%              default, the robot as designed), and 2282fbf3 / 7057ae73 with
%              the CLIMB NOT CONNECTED (climbConnected = false: no climb motor
%              torque, no climb counts), as the team left the robot on purpose
%              for the 30 Nov video and the 1 Dec manos (not a robot fault).
%     joined   the joined Simulink model's "manoClimbUnplugged" run from
%              results/alzona_twin_runs.mat (compare_alzona_twin), if there.
%   (Until 1 Dec 2026 17:44 columns 2-4 had the climb ENCODER dead but its
%   motor driven, so the twins' heads bowed for a few seconds; replaced.)
%   TWO TIME BASES (column time_base):
%     "video clock"  the video has no command time, so every twin time is put
%                    on it by lining up the first arm motion (> 1 firmware deg
%                    after "mano") with the video's 0.2 s;
%     "s after mano" the log's and the twin's times after the mano command.
%   Arm ANGLES: "real" = the arm itself (video; twin = armAngleScale x the
%   firmware angle); "firmware" = the encoder's degrees (log; twin).

here = fileparts(mfilename('fullpath'));
root = fileparts(here);
addpath(fullfile(root, 'fw'), fullfile(root, 'plant'), here);
resDir = fullfile(root, 'results');
Vt = readtable(fullfile(resDir, 'video_mano_2026-11-30.csv'), 'TextType', 'string', 'Delimiter', ',');
vid = @(item) Vt(Vt.item == item, :);
w = warning('off', 'run_twin:liveIno');
c0 = onCleanup(@() warning(w));
base = struct('duration_s', 46, 'recordEvery_ms', 5, 'commands', {{1.0, "mano"}});
o1 = base;  o1.label = "2282fbf3";
o2 = base;  o2.label = "2282fbf3 climb not connected";  o2.climbConnected = false;
o3 = base;  o3.label = "7057ae73 climb not connected";  o3.climbConnected = false;  o3.fwVersion = "7057ae73";
A = struct();
A.t1 = metricsOf(run_twin(o1), 1.0);
A.t2 = metricsOf(run_twin(o2), 1.0);
A.t3 = metricsOf(run_twin(o3), 1.0);
mf = fullfile(resDir, 'alzona_twin_runs.mat');
if isfile(mf) && ismember('manoClimbUnplugged', who('-file', mf))
    S = load(mf, 'manoClimbUnplugged');
    A.j = metricsJoined(S.manoClimbUnplugged.joined, 1.0);
end
cols = {'t1', 't2', 't3', 'j'};

% the log of 1 Dec 2026 (typed from alzona-final/static/arduino.log, whole seconds)
LG.wristBack = [8 10 NaN];        % "MANO: wrist back, then the arm down with the elbow" (6e83347e prints no such line)
LG.down      = [11 14 8];         % "> Right -> 120.9 deg at up to 8%" = the arm starts down
LG.downDeg   = [120.9 120.9 120.9];
LG.home      = [32 34 28];        % "Right arm back at the start"
LG.climbStop = [2 2 2];           % "! Climb angle move stopped: no encoder count at all" (the climb was not connected, team)
LG.bottom    = [5 5 5];           % "! BOTTOM limit switch (D14) is pressed" (the mano's way down refused: D14 still read pressed)
LG.startDeg  = [16.3 0.0 0.0];    % the arm's firmware angle when "mano" came ("> Right -> X deg" at the start)

rows = {};
    function add(q, unit, basis, vb, vl, vh, lg, key, note)
        vals = NaN(1, 4);
        for i = 1:4
            if isfield(A, cols{i}) && isfield(A.(cols{i}), key), vals(i) = A.(cols{i}).(key); end
        end
        rows(end + 1, :) = {q, unit, basis, vb, vl, vh, lg(1), lg(2), lg(3), vals(1), vals(2), vals(3), vals(4), note}; %#ok<SETNU>
    end
none = [NaN NaN NaN];
% ---------------- against the video (video clock)
r = vid("arm starts rising");
add("arm starts rising", "s", "video clock", r.best, r.low, r.high, none, 'vRise', ...
    "the time base: the twin's first arm motion (> 1 firmware deg) is put here");
r = vid("hand reaches the visor (arm up)");
add("hand at the top (video: fingertips reach the visor, arm and elbow stop; twin: real arm within 1 deg of its top and the elbow fully bent)", ...
    "s", "video clock", r.best, r.low, r.high, none, 'vPose', ...
    "twin: the firmware's ramp reaches 120 firmware deg after 4 s at 30 deg/s, so the REAL arm (x 0.76) is still rising after the elbow is done");
add("arm reaches its top (twin: real arm within 1 deg of its highest)", "s", "video clock", 3.25, 3.2, 3.3, none, 'vArmTop', ...
    "video: the arm and the elbow stop together when the hand reaches the visor");
r = vid("hold ends: hand leaves the visor");
add("hold ends (video: hand leaves the visor; twin: the 'MANO: wrist back' line)", "s", "video clock", r.best, r.low, r.high, none, 'vWristBack', ...
    "twin: wrist up (1.5 s) + top pause (3 s) after the rise ends; then the wrist goes back (3.6 s) before the arm moves");
r = vid("hold (hand on the visor)");
add("hold (hand at the top -> hold ends)", "s", "video clock", r.best, r.low, r.high, none, 'vHold', "");
r = vid("arm coming down slowly");
add("arm starts down (video: the earliest frame of 'arm coming down slowly'; twin: '> Right -> X deg')", "s", "video clock", r.low, NaN, NaN, none, 'vDown', ...
    sprintf("video: %.1f s is the earliest frame of the slow way down (results/video_mano_2026-11-30.csv row 'arm coming down slowly': %.1f s, %.1f-%.1f); the start itself is not seen more exactly", ...
    r.low, r.best, r.low, r.high));
add("REAL arm angle at video time 16.0 s", "deg", "video clock", 45, 35, 55, none, 'a16', "video: upper arm ~35-55 deg (image, rough)");
add("REAL arm angle at video time 23.5 s", "deg", "video clock", 20, 15, 25, none, 'a235', "video: sleeve within ~15-25 deg of vertical (image, rough)");
add("arm back at its start", "s", "video clock", NaN, 24.05, NaN, none, 'vHome', "video: not seen (the robot leaves the picture at 24.05 s)");
% ---------------- the pose at the top
r = vid("upper arm, from hanging down");
add("REAL upper arm angle during the hold", "deg", "pose", r.best, r.low, r.high, none, 'armReal', ...
    "twin: median over the top pause; armAngleScale 0.76 = 92 / 120.9 was CHOSEN from this video value and the log's 120.9 (so not an independent check)");
add("FIRMWARE (encoder) arm angle at the top", "deg", "pose", NaN, NaN, NaN, LG.downDeg, 'armFw', ...
    "log: '> Right -> 120.9 deg' when the arm starts down (goToAngle(here)); twin: the same line");
r = vid("elbow bend (0 = straight, + = flexion, forearm up)");
add("elbow bend at the top (+ = forearm up)", "deg", "pose", r.best, r.low, r.high, none, 'bend', ...
    "twin: D26 40 -> 120 on the 180-deg hobby scale (ESTIMATE since 1 Dec 2026)");
add("wrist turn during the hold", "deg", "pose", 0, 0, 0, none, 'wristTurn', ...
    "twin: D8 90 -> 150 on the REV 270-deg scale (ESTIMATE) - the firmware turns it, the video shows no turn (not explained)");
add("head bow during the hold", "deg", "pose", 0, -3, 3, none, 'bow', ...
    "joined model only (the MATLAB twin has no head): the largest bow in the top pause. With the climb not connected (team, on purpose) the head stays still; with the climb connected (the robot as designed) the joined twin bows ~7 deg in the top pause. Video: no bow seen, but a teammate's hand rests on the back of her neck/helmet the whole time (0-19.5 s) and could hold the head");
% ---------------- against the robot's log of 1 Dec 2026 (s after the mano command)
add("'MANO: wrist back, then the arm down with the elbow'", "s", "s after mano", NaN, NaN, NaN, LG.wristBack, 'wristBack', ...
    "log stamps are whole seconds (+-1 s); 10:18 started at 16.3 deg (shorter rise); the 10:49 mano (6e83347e, per the team) prints no such line");
add("arm starts down ('> Right -> X deg')", "s", "s after mano", NaN, NaN, NaN, LG.down, 'down', "");
add("'Right arm back at the start'", "s", "s after mano", NaN, NaN, NaN, LG.home, 'home', "");
add("'! Climb angle move stopped: no encoder count at all'", "s", "s after mano", NaN, NaN, NaN, LG.climbStop, 'climbStop', ...
    "the climb was not connected (team, on purpose) in every mano of 1 Dec; twin columns 2-4 have it not connected too, column 1 has it connected");
add("'! BOTTOM limit switch (D14) is pressed'", "s", "s after mano", NaN, NaN, NaN, LG.bottom, 'bottom', ...
    "the mano's way down is refused because D14 reads pressed: the climb never left BOTTOM. (D14 also read pressed away from the bottom at 10:52:41 and 10:52:43, during the bows with the climb plugged in, so D14 alone is weak evidence.) Column 1: the climb arriving back at BOTTOM");
T = cell2table(rows, 'VariableNames', {'quantity', 'unit', 'time_base', 'video_best', 'video_low', 'video_high', ...
    'log_1Dec_1018', 'log_1Dec_1032', 'log_1Dec_1049', 'twin_2282fbf3', 'twin_2282fbf3_climbNotConnected', ...
    'twin_7057ae73_climbNotConnected', 'joined_2282fbf3_climbNotConnected', 'note'});
T.source = repmat("video: SOURCE team video 30 Nov 2026 (Video_20261130_151010_675.mp4), rough; log: alzona-final/static/arduino.log 1 Dec 2026 (firmware not pinned by the log; the team says 7057ae73 at 10:18 and 10:32, 6e83347e at 10:49); twin: " + ...
    string(datetime('now', 'Format', 'yyyy-MM-dd HH:mm')), height(T), 1);
writetable(T, fullfile(resDir, 'video_mano_timeline_compare.csv'));
fprintf('video_mano_timeline: wrote %s\n', fullfile(resDir, 'video_mano_timeline_compare.csv'));
disp(T(:, [1 3:13]));
end

% =====================================================================
function m = metricsOf(out, tCmd)
ts = out.ts;  t = ts.t_s;  a = ts.armAngle_deg;  ar = ts.armReal_deg;  pp = out.plantParams;
iR = find(a > 1.0 & t > tCmd, 1);  off = 0.2 - t(iR);      % twin time -> video clock
aTop = max(ar);
iReach = find(ar >= aTop - 1.0, 1);
straight = AlzonaPlant.servoUsToDeg(pp.right.elbowStraight_us, pp.servo, 'd26');
bend = pp.right.elbowBendSign * (ts.d26_deg - straight);
iE = find(bend >= max(bend) - 1.0, 1);
tPose = max(t(iReach), t(iE));
L = out.log;
tl = @(pat) firstAt(L, pat, -Inf);
tW = tl("MANO: wrist back");
tD = firstAt(L, "> Right -> ", tW);
tH = tl("Right arm back at the start");
m.vRise = 0.2;
m.vPose = tPose + off;
m.vArmTop = t(iReach) + off;
m.vWristBack = tW + off;
m.vHold = tW - tPose;
m.vDown = tD + off;
m.a16 = interp1(t + off, ar, 16.0);
m.a235 = interp1(t + off, ar, 23.5);
m.vHome = tH + off;
ph = out.phaseNames(ts.sidePhase + 1);
k = strcmp(ph, 'S_TOP_PAUSE');
m.armReal = median(ar(k));
kd = find(startsWith(L.text, "> Right -> ") & L.t_s > tW, 1);
if isempty(kd), m.armFw = NaN; else, m.armFw = str2double(regexp(L.text(kd), '-> (-?[0-9.]+)', 'tokens', 'once')); end
m.bend = max(bend);
m.wristTurn = max(ts.d8_deg(k)) - ts.d8_deg(1);
m.bow = NaN;
m.wristBack = tW - tCmd;
m.down = tD - tCmd;
m.home = tH - tCmd;
m.climbStop = tl("! Climb angle move stopped") - tCmd;
m.bottom = firstAt(L, "! BOTTOM limit switch", tCmd) - tCmd;
end

function m = metricsJoined(J, tCmd)
Y = J.Y;  t = Y.t_s;  a = Y.shoulder_deg;
P = sm_paramsLite();
ar = P * a;
iR = find(a > 1.0 & t > tCmd, 1);  off = 0.2 - t(iR);
aTop = max(ar);
iReach = find(ar >= aTop - 1.0, 1);
iE = find(Y.elbowJoint_deg >= max(Y.elbowJoint_deg) - 1.0, 1);
tPose = max(t(iReach), t(iE));
E = J.events;
kw = find(E.name == "MANO_WRIST_BACK", 1);
tW = NaN;  tD = NaN;  tH = NaN;  dDeg = NaN;
if ~isempty(kw)
    tW = E.t_s(kw);
    kd = find(E.name == "GOTO Right" & E.t_s > tW, 1);
    if isempty(kd), kd = find(startsWith(E.name, "GOTO") & E.t_s > tW, 1); end
    if ~isempty(kd), tD = E.t_s(kd); if ismember('value', E.Properties.VariableNames), dDeg = E.value(kd); end, end
end
kh = find(E.name == "SIDE_BACK_AT_START", 1);
if ~isempty(kh), tH = E.t_s(kh); end
ph = J.phaseNames(Y.sidePhase + 1);
k = strcmp(ph, 'S_TOP_PAUSE');
m.vRise = 0.2;
m.vPose = tPose + off;
m.vArmTop = t(iReach) + off;
m.vWristBack = tW + off;
m.vHold = tW - tPose;
m.vDown = tD + off;
m.a16 = interp1(t + off, ar, 16.0);
m.a235 = interp1(t + off, ar, 23.5);
m.vHome = tH + off;
m.armReal = median(ar(k));
m.armFw = dDeg;
m.bend = max(Y.elbowJoint_deg);
m.wristTurn = max(Y.servo_d8_deg(k)) - Y.servo_d8_deg(1);
m.bow = max(abs(Y.bow_deg(k)));
m.wristBack = tW - tCmd;
m.down = tD - tCmd;
m.home = tH - tCmd;
kc = find(E.name == "ABORT_SILENT Climb", 1);        % "! Climb angle move stopped: no encoder count at all"
m.climbStop = NaN;  if ~isempty(kc), m.climbStop = E.t_s(kc) - tCmd; end
kb = find(E.name == "BOTTOM_REFUSE" & E.t_s > tCmd, 1);   % "! BOTTOM limit switch (D14) is pressed"
m.bottom = NaN;  if ~isempty(kb), m.bottom = E.t_s(kb) - tCmd; end
end

function ks = sm_paramsLite()
% armAngleScale of the default plant (real arm deg per firmware deg)
P = plant_params();
ks = P.right.armAngleScale;
end

function v = firstAt(L, pat, after)
k = find(startsWith(L.text, pat) & L.t_s > after, 1);
if isempty(k), v = NaN; else, v = L.t_s(k); end
end
