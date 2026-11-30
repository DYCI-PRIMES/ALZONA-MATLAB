function takes = load_takes(channel)
%LOAD_TAKES  The four recorded takes, ready for the display model.
%   takes = load_takes(channel)
%   channel - "cancelled" (default: the singer with ALZONA's leak taken out)
%             or "raw" (the left channel as saved) - see singer_frames
%   takes(k):
%     name     - the take, e.g. 2026-11-19_18-05-36_Isang-Mundo-Isang-Awit_alto
%     label    - short, for tables and plots, e.g. "18:05 Isang Mundo"
%     t, hz    - the singer's pitch per frame from the browser's own detector
%                (frame centre in take seconds; Hz, -1 = no pitch)
%     clarity  - the detector's clarity per frame (it refuses a pitch below 0.5)
%     ref      - ALZONA's measured tuning in this take, cents vs A440, to
%                0.01 cent (alzona_tuning_cents in ../results/<take>_check.json)
%     notes    - the truth per judged note (take_truth)
%     alzona   - ALZONA's own notes in take time (t_take, d, midi), used to
%                see what the live page's self-hearing guard would do
%   Example:  takes = load_takes("cancelled");
%   Needs ../results/<take>_check.json from ../analyze_all_takes.m.

if nargin < 1, channel = "cancelled"; end
here = fileparts(mfilename('fullpath'));
root = fileparts(here);
wavs = dir(fullfile(fileparts(root), 'alzona-final', 'recordings', 'analysis', '*.wav'));
assert(~isempty(wavs), 'no takes found');
takes = struct('name', {}, 'label', {}, 't', {}, 'hz', {}, 'clarity', {}, 'ref', {}, ...
    'notes', {}, 'alzona', {});
for k = 1:numel(wavs)
    [~, name] = fileparts(wavs(k).name);
    check = fullfile(root, 'results', [name '_check.json']);
    S = jsondecode(fileread(check));
    F = singer_frames(fullfile(wavs(k).folder, wavs(k).name), channel);
    hers = S.notes(ismember({S.notes.part}, S.alzona_parts));
    takes(k).name = string(name);
    takes(k).label = string(name(12:13)) + ":" + name(15:16) + " " + short_song(S.song);
    takes(k).t = F.t;
    takes(k).hz = F.hz;
    takes(k).clarity = F.clarity;
    takes(k).ref = round(S.alzona_tuning_cents, 2);
    takes(k).notes = take_truth(check);
    takes(k).alzona = table([hers.t_take]', [hers.d]', [hers.midi]', ...
        'VariableNames', ["t_take" "d" "midi"]);
end
end

function s = short_song(song)
if startsWith(song, "Isang Mundo"), s = "Isang Mundo"; else, s = string(song); end
end
