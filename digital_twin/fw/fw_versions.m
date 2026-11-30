function V = fw_versions(what, t)
%FW_VERSIONS  Every version of the robot's firmware the twin knows about, each pinned by its SHA-256.
%
%   WHY THIS FILE EXISTS
%     The team changes wro_puertorico.ino often (on 27 Nov 2026 alone at
%     13:05, 13:12, 13:24, 13:27, ~13:40, 13:49, 13:53, 13:56, 14:08, 14:14
%     and 14:30). A twin that quietly reads "the .ino on disk" would mix old
%     MATLAB logic with new numbers. So the twin only runs firmware it has a
%     pinned copy of (spec/firmware/), and each copy is identified by its
%     SHA-256 (a fingerprint of the file: change one character and the
%     fingerprint changes completely).
%
%   V = fw_versions()            a table, one row per known version (oldest first):
%       id          the first 8 hex digits of the SHA-256, e.g. "2282fbf3"
%       sha256      the full SHA-256 of the .ino file
%       file        the pinned copy in spec/firmware ("" = we have no copy)
%       editedAt    when that text was saved on the robot PC (the backup
%                   files' times; NaT = not known)
%       until       when the next version was saved (NaT = still the newest)
%       uploadedAt  when the robot GOT it: the backend reconnects after an
%                   upload and the robot answers "Unknown command" (see
%                   alzona-final/static/arduino.log; the first such line
%                   after the save). NaT = never uploaded. Every
%                   "Unknown command" of 26-27 Nov was checked: 26 Nov
%                   15:39:11 a028a41b, 15:58:45 fab7a083; 27 Nov 13:07:45
%                   155980e2 (13:11:52 = a reconnect, nothing new was saved),
%                   13:15:51 dc737298, 13:52:25 4fae5dc7, 13:59:14 70f999cd,
%                   14:12:11 0079d570, 14:22:11 2282fbf3 (14:27:06 = a
%                   reconnect; 16:29:12 and 16:31:50-51 = typed lines in the
%                   middle of a head shake, no restart). The three of 26 Nov
%                   09:58:57, 14:14:32 and 15:24:13 are versions the twin
%                   has no copy of (before a028a41b).
%       supported   true = the replica (AlzonaFirmware) models this version
%       bow         true = "climb" runs the mano's bow (bowAlone, 27 Nov)
%       speedLimit  the yuko's speed limit: "none", "up" (UP runs, 28 deg/s),
%                   "updown" (UP and DOWN, 20 deg/s); "other" = a try that
%                   the replica does not model
%       powerCap    the climb's power cap: "none", "cap" (0079d570), "capUp"
%                   (2282fbf3), "capHold" (7057ae73); "other" = not modelled
%       telemetry   true = it prints the "T,..." lines for the twin
%       note        what changed, in plain words
%   (bow, speedLimit, powerCap and telemetry are also found in the text by
%   fw_params; AlzonaFirmware stops if the two do not agree.)
%
%   id  = fw_versions('default')  the version the twin uses when none is given:
%                                 the one the robot runs (the newest UPLOADED
%                                 supported version)
%   f   = fw_versions('liveFile') the path of the robot's live .ino
%   id  = fw_versions('runningAt', t)   the version the robot ran at time t
%                                 (datetime): the newest one uploaded at or
%                                 before t. "" = before the first known upload
%                                 (26 Nov 15:39:11). It can be a version the
%                                 replica does not model (155980e2, 27 Nov
%                                 13:07:45-13:15:51): check V.supported.
%   row = fw_versions(<id or sha256>)   one row (error if unknown)
%
%   The tests (FirmwareReplicaTest) check that the robot's live .ino is a
%   version the twin models and that the default is the newest upload, so
%   the twin is re-checked every time the team changes the .ino.
%
%   0079d570 IS A RECONSTRUCTION: no copy of it was kept on 27 Nov. Its
%   pinned file is 70f999cd (Desktop\climb-switch-backup\
%   wro_puertorico_before_power_cap.ino) + the other session's power_cap.diff
%   of 14:08:03, and its SHA-256 is exactly the one noted when it was
%   uploaded (0079d570...aa64), so it is the same text, byte for byte.

here = fileparts(mfilename('fullpath'));                 % ...\digital_twin\fw
pinned = fullfile(fileparts(here), 'spec', 'firmware');  % ...\digital_twin\spec\firmware
pin = @(id) string(fullfile(pinned, "wro_puertorico_" + id + ".ino"));
d26 = @(h, m, s) datetime(2026, 11, 26, h, m, s);
d27 = @(h, m, s) datetime(2026, 11, 27, h, m, s);

rows = {
  % id          sha256                                                              file              editedAt                       uploadedAt       supported bow   speedLimit powerCap  telemetry note
  "a028a41b", "a028a41b2f13b514b00137ab757fdbaeda8e684ca50ac84e438e7cf35cce5a49", pin("a028a41b"), datetime(2026,11,26,15,36,51), d26(15,39,11),   true,  false, "none",   "none",    false, "wrist 150 deg; the climb still set as 3:1+4:1+5:1 (C_GEAR_RATIO 54.83) although the gearbox was probably already 5:1+5:1 (fab7a083 corrected the number 20 min later). Uploaded 26 Nov 15:39:11: the real manos of 26 Nov 15:39:17 and 15:40:57 ran it."
  "fab7a083", "fab7a0835b999555cad2adaa846904150a2966327eff17b5be7d0dd17b137024", pin("fab7a083"), datetime(2026,11,26,15,57,26), d26(15,58,45),   true,  false, "none",   "none",    false, "C_GEAR_RATIO 5:1+5:1 (27.36). spec/firmware_spec.md was written from this text. ""climb"" = run UP and HOLD at the TOP. Uploaded 26 Nov 15:58:45."
  "155980e2", "155980e2b390742c",                                                  "",              d27(13,5,55),                  d27(13,7,45),    false, true,  "none",   "none",    false, "first bow version (climb = the mano's bow). No copy was kept (only the start of its SHA-256 is known), so the twin cannot run it. Uploaded 13:07:45 (the backend reconnected again at 13:11:52, before dc737298 was saved: a reconnect or the same upload again)."
  "dc737298", "dc73729859057f68240c61f6fc0a26de1ebe66770eea3d1ca53e50f85013d829", pin("dc737298"), d27(13,12,55),                 d27(13,15,51),   true,  true,  "none",   "none",    false, "climb = the mano's bow (bowAlone, bowWho prefixes); climb refused during a mano; mano refused while a bow runs; STOP/E-STOP/ls/rs end a bow. Uploaded 13:15:51 (the robot ran it until 13:52:25)."
  "28e0dc7c", "28e0dc7c23f52bc21aa731ba05331a076cf27593917f5a2983426c066b057028", "",              d27(13,24,6),                  NaT,             false, true,  "none",   "other",   false, "work in progress (yuko slower, try 1): climb push capped at climbSpeed. Replaced 3 min later; not modelled."
  "423135c3", "423135c32c05ed9aa8d9b3efaff3d5fe05fe898fabfd8ade5e0b9f91517f6866", "",              d27(13,27,23),                 NaT,             false, true,  "other",  "none",    false, "work in progress (yuko slower, try 2): the climb's push eases off by 2 % per 100 ms when faster than 6 counts / 100 ms. Not modelled."
  "50868d60", "50868d600e146ed7b6274b2c7d8bf291d190278f3e829d70c4001d54a3fd965b", "",              NaT,                           NaT,             false, true,  "other",  "none",    false, "work in progress, saved some time between 13:27:23 and 13:49:03 (unknown: its window is counted as 423135c3's). Not modelled."
  "4fae5dc7", "4fae5dc7a322d65fe17deb4115adbb4b786aefd2f767321729f78097584140ae", pin("4fae5dc7"), d27(13,49,3),                  d27(13,52,25),   true,  true,  "up",     "none",    false, "C_GEAR_RATIO back to 3:1+4:1+5:1 (54.83, team); the yuko's speed limit on runs UP: above C_MAX_DEG_S 28 deg/s (12 counts / 100 ms) holdI eases 0.5 % per 100 ms, never past min(moveStartOut,0)+spd. Uploaded 13:52:25."
  "19f75294", "19f75294f6c2330c5f81879e9d7b05c1c77a34de685976828871617cdc3188ba", pin("19f75294"), d27(13,53,35),                 NaT,             true,  true,  "up",     "none",    true,  "4fae5dc7 + telemetry (telemetryService: T,START,1 / a T line every 50 ms during a mano or bow / T,END,skipped). Never uploaded (70f999cd followed)."
  "70f999cd", "70f999cd5a14d133ca8cac85be5ec4e92823e6ba8d912aa5efe8c2e86d6fc4a9", pin("70f999cd"), d27(13,56,18),                 d27(13,59,14),   true,  true,  "updown", "none",    true,  "yuko 20 deg/s (9 counts / 100 ms), UP and DOWN (down: holdI -0.5 % per 100 ms, floor -60); MANO_CLIMB_UP_MAX_MS and DOWN_MAX_MS 60 s (messages say 60 s). Uploaded 13:59:14."
  "0079d570", "0079d570f619f8006a74db5490137bef0f43437d2da1d40c6c2273c50a59aa64", pin("0079d570"), d27(14,8,3),                   d27(14,12,11),   true,  true,  "updown", "cap",     true,  "RECONSTRUCTED copy (70f999cd + power_cap.diff, SHA-256 matches). climbReturnSpeed 30; power cap: the climb's push in its run direction and holdI at most fullOut = constrain(climbSpeed UP / climbReturnSpeed DOWN, 5, 60); stall guard |current| < fullOut. Uploaded 14:12:11."
  "2282fbf3", "2282fbf3536a74b39c1e08087f5a6f86f0626eacfc665ac138b6a9bd866df4c8", pin("2282fbf3"), d27(14,14,45),                 d27(14,22,11),   true,  true,  "updown", "capUp",   true,  "upCap = max(climbSpeed, -min(moveStartOut,0)); holdI within fullOut - spd; stall guard counts only the push in the run's direction. Uploaded 14:22:11: the robot runs it."
  "7057ae73", "7057ae733c010397f0299e8436b0c041eb31585a9e1b044af12a8224474c2a37", pin("7057ae73"), d27(14,30,26),                 NaT,             true,  true,  "updown", "capHold", true,  "ON DISK, NOT UPLOADED (27 Nov 14:36): holdI limit fullOut - spd never below 0; real climb progress also resets the stall timer; a climb going UP off the BOTTOM that stalls at its cap HOLDS (! CLIMB: not moving at its power cap - holding here) instead of stopping."
};
V = cell2table(rows, 'VariableNames', {'id', 'sha256', 'file', 'editedAt', 'uploadedAt', 'supported', ...
    'bow', 'speedLimit', 'powerCap', 'telemetry', 'note'});
% until = the next KNOWN save time (a version saved at an unknown time is
% folded into the window before it)
V.until = NaT(height(V), 1);
for i = 1:height(V)
    later = V.editedAt(i + 1:end);
    later = later(~isnat(later));
    if ~isempty(later), V.until(i) = later(1); end
end
V = V(:, {'id', 'sha256', 'file', 'editedAt', 'until', 'uploadedAt', 'supported', 'bow', ...
    'speedLimit', 'powerCap', 'telemetry', 'note'});

if nargin == 0
    return
end
what = string(what);
switch what
    case "default"
        % the robot's firmware: the newest upload the replica models
        % (2282fbf3, uploaded 27 Nov 14:22:11)
        up = V.supported & ~isnat(V.uploadedAt);
        ids = V.id(up);
        [~, j] = max(V.uploadedAt(up));
        V = ids(j);
    case "liveFile"
        docs = fileparts(fileparts(fileparts(here)));      % ...\Documents
        V = string(fullfile(docs, 'alzona-final', 'arduino', 'wro_puertorico', 'wro_puertorico.ino'));
    case "runningAt"
        up = ~isnat(V.uploadedAt) & V.uploadedAt <= t;       % uploaded by then
        if ~any(up)
            V = "";
        else
            ids = V.id(up);
            [~, j] = max(V.uploadedAt(up));                   % the newest of those uploads
            V = ids(j);
        end
    otherwise
        h = lower(what);
        k = V.id == what | V.sha256 == h | ...
            (strlength(h) >= 8 & startsWith(V.sha256, h)) | ...   % the start of a hash
            arrayfun(@(s) startsWith(h, s), V.sha256);            % a version we know only the start of
        if ~any(k)
            error('fw_versions:unknown', ...
                'Firmware "%s" is not one of the versions the twin knows (fw_versions.m).', what);
        end
        V = V(find(k, 1), :);
end
end
