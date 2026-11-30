function [E, known, win] = mano_events(t_s, text, tStart_s, maxWindow_s)
%MANO_EVENTS  Find the events of one "mano" in a list of printed serial lines.
%   The SAME function reads the robot's real log (real_mano_timeline.m) and
%   the twin's log (run_twin.m), so the two are compared event by event.
%
%   known = mano_events()
%       The catalogue: every line the firmware prints during a mano,
%       as a table (see below). No events are searched.
%   E = mano_events(t_s, text)
%       The events of the FIRST mano in the lines (t_s = times in seconds,
%       text = the printed lines, same length).
%   E = mano_events(t_s, text, tStart_s)
%       The events of the mano whose "MANO: arm up ..." line is at tStart_s.
%   E = mano_events(t_s, text, tStart_s, maxWindow_s)
%       Look at most maxWindow_s seconds after the start (default 60 s; use
%       mano_events('window', P) for the firmware you read).
%   [E, known, win] = mano_events(...)
%       also gives the catalogue (known) and the indexes of the lines that
%       belong to this mano (win, see "the window" below).
%
%   TWO HELPERS (for real_mano_timeline and run_twin)
%   w  = mano_events('window', P)
%       The longest a mano of firmware P (fw_params) can last, in seconds:
%       the climb's time-outs up + the 3 s wait at the TOP + down, plus 2 s:
%       (MANO_CLIMB_UP_MAX_MS + MANO_CLIMB_TOP_MS + MANO_CLIMB_DOWN_MAX_MS)/1000 + 2.
%       35 + 3 + 20 + 2 = 60 s up to 19f75294; 60 + 3 + 60 + 2 = 125 s from
%       70f999cd on. (The arm part is shorter: about 32-40 s.)
%   ok = mano_events('printedBy', inoText)
%       true for each catalogue row that the firmware text inoText can print:
%       every F("...") piece of the row is in it (with its quotes), or the
%       whole line is in it as one F("...") text (the 26 Nov firmware
%       printed "MANO: ..." lines as one text; since dc737298 it is
%       bowWho() + the rest). So a mano's lines are checked against the
%       firmware it really ran, not against a hand-made list of versions.
%
%   E is a table with one row per catalogue EVENT (in catalogue order):
%     event   short name, e.g. "TOP switch"
%     rel_s   time after the "MANO: arm up" line, s (NaN = did not happen)
%     abs_s   the same time as given in t_s (NaN = did not happen)
%     line    the printed line that marked it ("" = did not happen)
%
%   WHICH LINES BELONG TO THE MANO (the "window"):
%     from the "MANO: arm up ..." line up to the FIRST of
%       * the next "MANO: arm up ..." line (not included),
%       * "MANO DONE - arm and climb back" (included),
%       * maxWindow_s after the start (see 'window' above: 60 s for the
%         firmware with the 35 s / 20 s climb time-outs, 125 s for the one
%         with 60 s / 60 s, 2282fbf3 lines 1645-1647).
%     Each event is the nth matching line inside the window (nth = 1,
%     except the second "> Right -> ... at up to 8%" = the ramp DOWN).
%
%   THE CATALOGUE (known), one row per message:
%     event     short name ("" = a known line that is not a timeline event)
%     pattern   the line, with * where the firmware prints a number/word
%     nth       which matching line in the window is the event
%     inoLine   where the DEFAULT firmware prints it: the line number in
%               spec/firmware/wro_puertorico_2282fbf3.ino (NaN = the default
%               does not print it: an older or a newer version does)
%     inoText   the F("...") text pieces the line is built from; the
%               twin's tests check that each piece is in the versions
%               the fw column names, so a firmware change that edits a
%               message is noticed.
%     fw        which firmware versions print it (fw_versions.m):
%                 "all"      every version the replica models
%                 "hold"     26 Nov (a028a41b, fab7a083): "climb" = UP and hold
%                 "bow"      27 Nov, dc737298 on: "climb" = the mano's bow
%                 "35s"      the climb time-outs say "35 s" / "20 s":
%                            a028a41b up to 19f75294
%                 "bow35s"   bow AND 35 s: dc737298, 4fae5dc7, 19f75294
%                 "60s"      the time-outs say "60 s": 70f999cd on (all bow)
%                 "capHold"  7057ae73 (a climb that stalls going UP holds)

win = zeros(1, 0);
if nargin == 0
    E = catalogue();
    known = E;
    return
end
if (ischar(t_s) || isstring(t_s)) && any(strcmp(string(t_s), ["window" "printedBy"]))
    switch string(t_s)
        case "window"                                   % mano_events('window', P)
            P = text;
            E = double(P.MANO_CLIMB_UP_MAX_MS + P.MANO_CLIMB_TOP_MS + P.MANO_CLIMB_DOWN_MAX_MS) / 1000 + 2;
        case "printedBy"                                % mano_events('printedBy', inoText)
            E = printedBy(catalogue(), char(text));
    end
    known = [];
    return
end
if nargin < 3, tStart_s = []; end
if nargin < 4 || isempty(maxWindow_s), maxWindow_s = 60; end
known = catalogue();

t_s  = double(t_s(:));
text = string(text(:));
isStart = matchLines(text, known.pattern(known.event == "mano start"));

% Which "MANO: arm up" line starts this mano?
if isempty(tStart_s)
    iStart = find(isStart, 1);
else
    iStart = find(isStart & abs(t_s - tStart_s) < 1e-9, 1);
end

ev = known(known.event ~= "", :);
nEv = height(ev);
E = table(ev.event, NaN(nEv, 1), NaN(nEv, 1), strings(nEv, 1), ...
    'VariableNames', {'event', 'rel_s', 'abs_s', 'line'});
if isempty(iStart)
    return                                   % no mano in these lines
end
t0 = t_s(iStart);

% The window: start line .. (next start) / MANO DONE / t0 + maxWindow_s.
iEnd = numel(text);
iNext = find(isStart & (1:numel(text))' > iStart, 1);
if ~isempty(iNext), iEnd = iNext - 1; end
iDone = find(matchLines(text, known.pattern(known.event == "mano done")) & ...
             (1:numel(text))' >= iStart, 1);
if ~isempty(iDone), iEnd = min(iEnd, iDone); end
iLate = find(t_s > t0 + maxWindow_s & (1:numel(text))' > iStart, 1);
if ~isempty(iLate), iEnd = min(iEnd, iLate - 1); end
win = iStart:iEnd;

% Each event = the nth line in the window that matches its pattern.
for k = 1:nEv
    hit = win(matchLines(text(win), ev.pattern(k)));
    if numel(hit) >= ev.nth(k)
        i = hit(ev.nth(k));
        E.abs_s(k) = t_s(i);
        E.rel_s(k) = t_s(i) - t0;
        E.line(k)  = text(i);
    end
end
end


% =====================================================================
function known = catalogue()
% Every message the firmware can print during a mano (and around it).
% Columns: event name ("" = known line, not an event), pattern, nth,
% .ino line, the F("...") pieces the line is made of, and which firmware
% prints it (see the help: "all", "hold", "bow", "35s", "bow35s", "60s",
% "capHold"). The LINE NUMBERS are those of the default pinned copy
% spec/firmware/wro_puertorico_2282fbf3.ino (the robot's firmware since
% 27 Nov 14:22:11; a test checks them). NaN = 2282fbf3 does not print it.
% Since dc737298 the bow messages are built as bowWho() + text (2282fbf3
% line 1660): "MANO: " during a mano, "CLIMB: " for the Climb button's own
% bow. The 26 Nov firmware printed the same lines as one whole "MANO: ..."
% text.
rows = {
 % --- the start (startSide 1929, manoRampStart 1742, climbStartUp 1071)
 "mano start",                    "MANO: arm up with the elbow - and the climb up to the TOP switch", 1, 1929, {'MANO: arm up with the elbow - and the climb up to the TOP switch'}, "all"
 "arm ramp up starts",            "> Right -> * deg at up to 8%",                                    1, 1742, {'Right', ' -> ', ' deg at up to '}, "all"
 "climb run up starts",           "> Climb -> * deg at up to *%",                                    1, 1071, {'Climb', ' -> ', ' deg at up to '}, "all"
 "climb already at TOP",          "MANO: climb at the TOP switch already - down in 3 s",              1, 1871, {'MANO: ', 'climb at the TOP switch already - down in 3 s'}, "all"
 % --- the climb going up (enforceSwitches 676, climbService 1103, manoClimbService 1889-1895)
 "TOP switch",                    "! TOP limit switch (D15) - stopped climbing",                      1,  676, {'! TOP limit switch (D15) - stopped climbing'}, "all"
 "climb done at TOP",             "CLIMB DONE - at the TOP switch (D15) at * deg, holding just below it", 1, 1103, {'CLIMB DONE - at the TOP switch (D15) at ', ' deg, holding just below it'}, "all"
 "mano: climb at TOP",            "MANO: climb at the TOP switch - down in 3 s",                      1, 1893, {'MANO: ', 'climb at the TOP switch - down in 3 s'}, "all"
 "climb move aborted",            "! Climb angle move stopped: *",                                    1,  759, {'Climb', ' angle move stopped: '}, "all"
 "climb holds at its cap",        "! CLIMB: not moving at its power cap - holding here",              1,  NaN, {'! CLIMB: not moving at its power cap - holding here'}, "capHold"
 "mano: climb stopped before TOP", "! MANO: the climb stopped before the TOP switch - down in 3 s",    1, 1895, {'! ', 'MANO: ', 'the climb stopped before the TOP switch - down in 3 s'}, "all"
 "mano: no TOP in 35 s",          "! MANO: no TOP switch (D15) in 35 s - going down in 3 s",          1,  NaN, {'! ', 'MANO: ', 'no TOP switch (D15) in 35 s - going down in 3 s'}, "35s"
 "mano: no TOP in 60 s",          "! MANO: no TOP switch (D15) in 60 s - going down in 3 s",          1, 1891, {'! ', 'MANO: ', 'no TOP switch (D15) in 60 s - going down in 3 s'}, "60s"
 % --- the climb going down (manoClimbDown 1853-1860, goToAngle 727, enforceSwitches 683, climbService 1101)
 "climb run down starts",         "MANO: climb going down to the BOTTOM switch (D14)",                1, 1853, {'MANO: ', 'climb going down to the BOTTOM switch (D14)'}, "all"
 "climb down refused (on BOTTOM)", "! BOTTOM limit switch (D14) is pressed - cannot go down further", 1,  727, {'! BOTTOM limit switch (D14) is pressed - cannot go down further'}, "all"
 "mano: climb could not go down", "! MANO: the climb could not go down (BOTTOM switch D14?) - it holds there", 1, 1860, {'! ', 'MANO: ', 'the climb could not go down (BOTTOM switch D14?) - it holds there'}, "all"
 "BOTTOM switch",                 "! BOTTOM limit switch (D14) - stopped going down",                 1,  683, {'! BOTTOM limit switch (D14) - stopped going down'}, "all"
 "climb done at BOTTOM",          "CLIMB DONE - at the BOTTOM switch (D14), motor off",               1, 1101, {'CLIMB DONE - at the BOTTOM switch (D14), motor off'}, "all"
 "mano: no BOTTOM in 20 s",       "! MANO: no BOTTOM switch (D14) in 20 s - the climb holds there",   1,  NaN, {'! ', 'MANO: ', 'no BOTTOM switch (D14) in 20 s - the climb holds there'}, "35s"
 "mano: no BOTTOM in 60 s",       "! MANO: no BOTTOM switch (D14) in 60 s - the climb holds there",   1, 1910, {'! ', 'MANO: ', 'no BOTTOM switch (D14) in 60 s - the climb holds there'}, "60s"
 % --- the arm (manoRampService aborts via abortPosition 759, sideFailed 1960/1966, sideService 2017-2108)
 "arm move aborted",              "! Right angle move stopped: *",                                    1,  759, {'Right', ' angle move stopped: '}, "all"
 "arm failed, going back",        "Right arm move stopped - going back to the start",                 1, 1960, {'Right arm ', 'move stopped - going back to the start'}, "all"
 "arm failed, stopped",           "Right arm move stopped - send STATUS, check the motor / encoder",  1, 1966, {'Right arm ', 'move stopped - send STATUS, check the motor / encoder'}, "all"
 "wrist back (pause over)",       "MANO: wrist back, then the arm down with the elbow",               1, 2017, {'MANO: wrist back, then the arm down with the elbow'}, "all"
 "arm ramp down starts",          "> Right -> * deg at up to 8%",                                    2, 2029, {'Right', ' -> ', ' deg at up to '}, "all"
 "arm back at start",             "Right arm back at the start",                                      1, 2096, {'Right arm ', 'back at the start'}, "all"
 "arm done, climb pending",       "MANO: arm done - waiting for the climb",                           1, 2099, {'MANO: arm done - waiting for the climb'}, "all"
 "mano done",                     "MANO DONE - arm and climb back",                                   1, 2108, {'MANO DONE - arm and climb back'}, "all"
 % --- stops typed by the operator (armsCommand 1176, emergencyStop 1022)
 "stop command",                  "STOP - arms going back to the start",                              1, 1176, {'STOP - arms going back to the start'}, "all"
 "emergency stop",                "!!! EMERGENCY STOP: *",                                            1, 1022, {'!!! EMERGENCY STOP: all REV motors off (arms + climb). Send any move command to continue.'}, "all"
 % --- other lines the firmware prints around a mano (not events)
 "",                              "> Right -> * deg at up to *%",                                    1,  749, {'Right', ' -> ', ' deg at up to '}, "all"
 "",                              "> Right reached * deg (holding)",                                  1,  784, {'Right', ' reached ', ' deg (holding)'}, "all"
 "",                              "> Climb reached * deg (holding)",                                  1,  784, {'Climb', ' reached ', ' deg (holding)'}, "all"
 "",                              "> Climb was at * deg, now set as 0 deg (initial angle)",           1, 1008, {'Climb', ' was at ', ' deg, now set as 0 deg (initial angle)'}, "all"
 "",                              "CLIMB: holding where it is",                                       1, 1063, {'CLIMB: holding where it is'}, "all"
 "",                              "! CLIMB: no BOTTOM switch (D14) after the full distance - holding here", 1, 1107, {'! CLIMB: no BOTTOM switch (D14) after the full distance - holding here'}, "all"
 "",                              "! CLIMB: no TOP switch (D15) after the full distance - holding here",    1, 1109, {'! CLIMB: no TOP switch (D15) after the full distance - holding here'}, "all"
 "",                              "! TOP limit switch (D15) is pressed - cannot climb further",       1,  723, {'! TOP limit switch (D15) is pressed - cannot climb further'}, "all"
 "",                              "! Right at limit (* deg)",                                         1,  959, {'Right', ' at limit (', ' deg)'}, "all"
 "",                              "DONE - arms at the start",                                         1, 1242, {'DONE - arms at the start'}, "all"
 "",                              "CLIMB: stopped, holding where it is",                              1, 2849, {'CLIMB: stopped, holding where it is'}, "all"
 "",                              "CLIMB: already stopped",                                           1, 2847, {'CLIMB: already stopped'}, "all"
 "",                              "! CLIMB: BOTTOM switch (D14) reads pressed away from the bottom - holding, check D14", 1, 2845, {'! CLIMB: BOTTOM switch (D14) reads pressed away from the bottom - holding, check D14'}, "all"
 % --- "climb" of the 26 Nov "hold" firmware (fab7a083 line 2715): UP and hold
 "",                              "CLIMB",                                                            1,  NaN, {'CLIMB'}, "hold"
 % --- the Climb button's own bow, 27 Nov "bow" firmware (climbLine 2835, bowWho 1660 = "CLIMB: ")
 "",                              "CLIMB: up to the TOP switch, 3 s, down to the BOTTOM switch",      1, 2835, {'CLIMB: up to the TOP switch, 3 s, down to the BOTTOM switch'}, "bow"
 "",                              "CLIMB: climb at the TOP switch already - down in 3 s",             1, 1871, {'CLIMB: ', 'climb at the TOP switch already - down in 3 s'}, "bow"
 "",                              "CLIMB: climb at the TOP switch - down in 3 s",                     1, 1893, {'CLIMB: ', 'climb at the TOP switch - down in 3 s'}, "bow"
 "",                              "! CLIMB: the climb stopped before the TOP switch - down in 3 s",   1, 1895, {'! ', 'CLIMB: ', 'the climb stopped before the TOP switch - down in 3 s'}, "bow"
 "",                              "! CLIMB: no TOP switch (D15) in 35 s - going down in 3 s",         1,  NaN, {'! ', 'CLIMB: ', 'no TOP switch (D15) in 35 s - going down in 3 s'}, "bow35s"
 "",                              "! CLIMB: no TOP switch (D15) in 60 s - going down in 3 s",         1, 1891, {'! ', 'CLIMB: ', 'no TOP switch (D15) in 60 s - going down in 3 s'}, "60s"
 "",                              "CLIMB: climb going down to the BOTTOM switch (D14)",               1, 1853, {'CLIMB: ', 'climb going down to the BOTTOM switch (D14)'}, "bow"
 "",                              "! CLIMB: the climb could not go down (BOTTOM switch D14?) - it holds there", 1, 1860, {'! ', 'CLIMB: ', 'the climb could not go down (BOTTOM switch D14?) - it holds there'}, "bow"
 "",                              "! CLIMB: no BOTTOM switch (D14) in 20 s - the climb holds there",  1,  NaN, {'! ', 'CLIMB: ', 'no BOTTOM switch (D14) in 20 s - the climb holds there'}, "bow35s"
 "",                              "! CLIMB: no BOTTOM switch (D14) in 60 s - the climb holds there",  1, 1910, {'! ', 'CLIMB: ', 'no BOTTOM switch (D14) in 60 s - the climb holds there'}, "60s"
 "",                              "Busy - the mano is running, wait for it to finish",                1, 2813, {'Busy - the mano is running, wait for it to finish'}, "bow"
};
known = cell2table(rows, 'VariableNames', {'event', 'pattern', 'nth', 'inoLine', 'inoText', 'fw'});
known.event   = string(known.event);
known.pattern = string(known.pattern);
known.fw      = string(known.fw);
end


% =====================================================================
function ok = printedBy(known, ino)
% true for each catalogue row the firmware text ino can print: all its
% F("...") pieces are in the text (with their quotes, so "CLIMB: " is not
% found inside "CLIMB: holding where it is"), or - for a line without a
% '*' - the whole line is one F("...") text there.
ok = false(height(known), 1);
for r = 1:height(known)
    pieces = known.inoText{r};
    ok(r) = all(cellfun(@(p) contains(ino, ['"' p '"']), pieces));
    if ~ok(r) && ~contains(known.pattern(r), "*")
        ok(r) = contains(ino, ['"' char(known.pattern(r)) '"']);
    end
end
end


% =====================================================================
function tf = matchLines(text, pattern)
% true for each line that matches the pattern ('*' = any text).
re = "^" + regexptranslate('wildcard', char(pattern)) + "$";
tf = ~cellfun(@isempty, regexp(cellstr(text), re, 'once'));
tf = tf(:);
end
