function F = singer_frames(wavPath, channel, gate)
%SINGER_FRAMES  The singer's pitch, frame by frame, from the browser's own detector.
%   F = singer_frames(wavPath, channel)
%   F = singer_frames(wavPath, channel, gate)
%   wavPath - alzona-final/recordings/analysis/<take>.wav
%             (left = the singer, right = ALZONA exactly as she went to the speaker)
%   channel - "cancelled": the left channel with ALZONA's leak taken out by
%             ../takecheck/cancel_leak.m, as singing_check.m does - the singer
%             alone, the voice the display is meant to judge
%             "raw": the left channel exactly as saved; 52-66% of it is still
%             ALZONA's leak (results/takes_summary.csv)
%   gate    - optional: "room" (default) - the NoiseFloor gate, as Sing.jsx
%             does; "none" - no gate argument, the way the live singing
%             panel (songs/Leader.jsx) calls detectPitch, so pitch.js uses
%             its own default floor; kept in work/<take>_<channel>_nogate_pitchjs.csv
%   F       - table, one row per frame: t (window centre, s), hz (-1 = no
%             pitch), raw, clarity, rms, gate, why - written by
%             ../tools/run_pitchjs.mjs, which runs dycinovus/src/pitch.js the
%             way Sing.jsx does: a 2048-sample window, the NoiseFloor gate, one
%             frame per screen refresh (800 samples at 48 kHz = 60 per second)
%   Example:  F = singer_frames(wav, "cancelled");
%
%   The detector's answer is kept in work/<take>_<channel>_pitchjs.csv and
%   reused while it is newer than the recording (it takes about a minute per take).

FS = 48000;                                        % the live page's audio rate
if nargin < 3, gate = "room"; end
here = fileparts(mfilename('fullpath'));
root = fileparts(here);
[~, take] = fileparts(wavPath);
switch gate
    case "room"
        tag = "";
        flag = "";
    case "none"
        tag = "_nogate";
        flag = " --no-gate";
    otherwise
        error('gate must be "room" or "none", not "%s"', gate);
end
csv = fullfile(here, 'work', take + "_" + channel + tag + "_pitchjs.csv");
if is_stale(csv, wavPath)
    [x, fs] = audioread(wavPath);
    assert(fs == FS, '%s is %d Hz; the live page runs at %d Hz', wavPath, fs, FS);
    switch channel
        case "cancelled"
            addpath(fullfile(root, 'takecheck'));
            voice = cancel_leak(x(:, 1), x(:, 2), fs);
        case "raw"
            voice = x(:, 1);
        otherwise
            error('channel must be "cancelled" or "raw", not "%s"', channel);
    end
    f32 = fullfile(here, 'work', take + "_" + channel + ".f32");   % what the runner reads
    fid = fopen(f32, 'w');
    fwrite(fid, voice, 'float32');
    fclose(fid);
    runner = fullfile(root, 'tools', 'run_pitchjs.mjs');
    fprintf('pitch.js on %s (%s%s)...\n', take, channel, tag);
    [status, out] = system(sprintf('node "%s" "%s" %d "%s"%s', runner, f32, FS, csv, flag));
    delete(f32);                                   % 14 MB each; the CSV is the result
    assert(status == 0, 'run_pitchjs.mjs failed:\n%s', out);
end
opts = setvartype(detectImportOptions(csv), 'why', 'string');
F = readtable(csv, opts);
end

function stale = is_stale(result, source)
% True when the result is missing or older than the recording it came from.
stale = ~isfile(result);
if ~stale
    r = dir(result);
    s = dir(source);
    stale = r.datenum < s.datenum;
end
end
