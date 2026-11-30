function clips = make_test_signals()
%MAKE_TEST_SIGNALS  Build test sounds whose true pitch is known for every sample.
%   clips = make_test_signals()
%   Run (about a minute):
%     matlab -batch "cd('C:/Users/Robotics/Documents/alzona-matlab/pitch_verification'); make_test_signals"
%
%   Writes into test_signals/:
%     <id>.wav      one clip: mono, 48 kHz, 32-bit float - listen to any of them
%     clips.csv     what each clip contains (voice range, sound, noise, level, room)
%     truth.mat     clips (the same table) and frames: the true pitch of every
%                   analysis frame - exactly the frames the live page analyses
%                   (a 2048-sample window, a new one every 800 samples)
%     examples.png  spectrograms of three clips with the true pitch drawn on
%
%   Truth for a frame = the tone's pitch at the window centre. A frame is
%   VOICED only when one tone fills the whole 2048-sample window, UNVOICED when
%   no tone (and no room echo of one) touches it, and left out of the voicing
%   score otherwise: a half-filled window has no single right answer.
%
%   The set (fixed random seeds, so every run builds the same sounds). The
%   notes of a clip depend only on its voice range and sound: every noise,
%   level and room version of a sound sings exactly the same notes, so any
%   difference between them is caused by the noise, level or room alone.
%     core      4 voice ranges x 6 sounds x 7 noise conditions, at -20 dBFS.
%               Ranges: bass 82-330 Hz, tenor 130-440, alto 175-700,
%               soprano 260-1050. Sounds: pure sine; the sung vowels /a/ /i/
%               /u/ (glottal pulses through formant filters); /a/ with
%               vibrato (5.5 Hz, +-40 cents); /a/ gliding 4 semitones a
%               second. Noise: none, or white or pink at 30, 20 or 10 dB SNR.
%     level     /a/ at -40, -30, -10 and -6 dBFS; clean and with 20 dB white
%               or pink noise (-20 dBFS is in core)
%     room      /a/ and vibrato in a small room (RT60 0.4 s) and a hall (1.0 s)
%     noiseonly no tone at all: white or pink noise bursts from -40 to -6 dBFS
%               in a quiet room - any pitch "heard" there is a false alarm
%     intune    steady and vibrato notes exactly on the A440 scale, and the
%               same steady notes 20.9 cents flat (manifest.json's tuning
%               for ALZONA's Lupang Hinirang, taken from the parts' first
%               notes; over all their notes the part files measure -0.5 to
%               +8 cents, see review_checks.m - so read these clips as "a
%               singer 21 cents flat", not as ALZONA's real tuning)
%     lowedge   the bottom of pitch.js's search: sine, /a/ and /u/, clean,
%               notes fixed at 65, 70, ... 100 Hz - a stress test kept out
%               of the overall scores
%   Levels are RMS against full scale (dBFS). Like a real microphone input the
%   samples are clipped at +-1; clips.csv says how much of each clip clipped.

cfg = live_config();
outDir = fullfile(cfg.root, 'test_signals');
if ~exist(outDir, 'dir'), mkdir(outDir); end

specs = test_set_plan();
% One seed per voice range and sound for the notes (steady_alzona shares the
% notes of steady), and one seed per clip for its noise.
toneKey = [specs.range] + " " + replace([specs.sound], "steady_alzona", "steady");
[~, ~, toneSeed] = unique(toneKey, "stable");
frames = cell(numel(specs), 1);
for k = 1:numel(specs)
    [s, clipped] = render_clip(specs(k), cfg, toneSeed(k), 1000 + k);
    audiowrite(fullfile(outDir, specs(k).id + ".wav"), single(s.x), cfg.fs, BitsPerSample=32);
    T = frame_truth(s, cfg);
    T = addvars(T, repmat(k, height(T), 1), Before=1, NewVariableNames="clip");
    frames{k} = T;
    specs(k).duration_s = numel(s.x) / cfg.fs;
    specs(k).clipped_pct = clipped;
    specs(k).frames = height(T);
    specs(k).voiced_frames = nnz(T.voicing == 1);
    specs(k).unvoiced_frames = nnz(T.voicing == 0);
end
clips = struct2table(specs);
frames = vertcat(frames{:});
writetable(clips, fullfile(outDir, 'clips.csv'));
save(fullfile(outDir, 'truth.mat'), 'clips', 'frames', 'cfg');
plot_examples(outDir, clips, frames, ...
    ["core_alto_vowel_a_clean" "core_soprano_vibrato_pink10" "core_bass_glide_white20"]);
fprintf('%d clips, %.0f s of audio, %d frames (%d voiced, %d unvoiced) -> %s\n', ...
    height(clips), sum(clips.duration_s), height(frames), nnz(frames.voicing == 1), ...
    nnz(frames.voicing == 0), outDir);
end

%% ---------------------------------------------------------------- the plan
function specs = test_set_plan()
% Every clip in the set, as a list of recipes.
ranges = struct('name', {"bass" "tenor" "alto" "soprano"}, ...
    'lo', {82 130 175 260}, 'hi', {330 440 700 1050});
noises = struct('kind', {"none" "white" "white" "white" "pink" "pink" "pink"}, ...
    'snr', {Inf 30 20 10 30 20 10});
specs = [];
for r = ranges
    for sound = ["sine" "vowel_a" "vowel_i" "vowel_u" "vibrato" "glide"]
        for nz = noises
            specs = [specs; recipe("core", r, sound, nz, -20, 0)]; %#ok<AGROW>
        end
    end
end
for r = ranges
    for level = [-40 -30 -10 -6]
        for nz = noises([1 3 6])                % clean, white 20 dB, pink 20 dB
            specs = [specs; recipe("level", r, "vowel_a", nz, level, 0)]; %#ok<AGROW>
        end
    end
end
for r = ranges
    for sound = ["vowel_a" "vibrato"]
        for rt60 = [0.4 1.0]
            specs = [specs; recipe("room", r, sound, noises(1), -20, rt60)]; %#ok<AGROW>
        end
    end
end
noRange = struct('name', "none", 'lo', NaN, 'hi', NaN);
for sound = ["white_bursts" "pink_bursts"]
    specs = [specs; recipe("noiseonly", noRange, sound, noises(1), NaN, 0)]; %#ok<AGROW>
end
for r = ranges
    for sound = ["steady" "vibrato" "steady_alzona"]
        specs = [specs; recipe("intune", r, sound, noises(1), -20, 0)]; %#ok<AGROW>
    end
end
low = struct('name', "low", 'lo', 65, 'hi', 100);
for sound = ["sine" "vowel_a" "vowel_u"]
    specs = [specs; recipe("lowedge", low, sound, noises(1), -20, 0)]; %#ok<AGROW>
end
end

function c = recipe(set, r, sound, nz, level, rt60)
c.id = "";
c.set = set;
c.range = r.name;
c.lo_hz = r.lo;
c.hi_hz = r.hi;
c.sound = sound;
c.noise = nz.kind;
c.snr_db = nz.snr;
c.level_dbfs = level;
c.rt60_s = rt60;
noiseName = "clean";
if nz.kind ~= "none", noiseName = nz.kind + nz.snr; end
parts = [set r.name sound noiseName];
if set == "noiseonly", parts = [set sound]; end
c.id = join(parts, "_");
if set == "level", c.id = c.id + "_m" + abs(level) + "dBFS"; end
if rt60 > 0, c.id = c.id + "_rt" + replace(string(rt60), ".", "p"); end
end

function [notes, duration] = plan_notes(c)
% Four notes, one from each quarter of the voice range in shuffled order, so
% every clip covers its range from bottom to top (intune clips: five notes;
% lowedge clips: fixed notes every 5 Hz from 65 to 100 Hz, low to high).
lead = 0.4;                                     % the room before the first note
dur = 0.7;
if c.sound == "glide", dur = 1.0; end
if c.set == "lowedge", dur = 0.5; end
gap = 0.25;
if c.rt60_s > 0, gap = 0.5; end                 % let the echo die down a little
nNotes = 4;
if c.set == "intune", nNotes = 5; end
vib = 0;                                        % vibrato depth, cents
if c.sound == "vibrato", vib = 40; end
span = 0;                                       % glide size, semitones
if c.sound == "glide", span = 4; end
% Keep vibrato peaks and glide ends inside the voice range.
lo = hz2midi(c.lo_hz) + vib / 100 + span / 2;
hi = hz2midi(c.hi_hz) - vib / 100 - span / 2;
if c.set == "lowedge"
    centre = hz2midi(c.lo_hz:5:c.hi_hz);
    nNotes = numel(centre);
else
    edges = linspace(lo, hi, nNotes + 1);
    centre = edges(1:end-1) + rand(1, nNotes) .* diff(edges);
    if c.set == "intune"
        centre = min(max(round(centre), ceil(lo)), floor(hi));   % exactly on the A440 scale
        if c.sound == "steady_alzona"
            centre = centre - 0.209;     % manifest.json: the takes sit 20.9 cents flat
        end
    end
    centre = centre(randperm(nNotes));
end
updown = (-1) .^ (1:nNotes);                    % glides alternate up and down
t0 = lead + (0:nNotes - 1) * (dur + gap);
notes = struct('t0', num2cell(t0), 'dur', dur, 'centre', num2cell(centre), ...
    'midiA', num2cell(centre - updown * span / 2), ...
    'midiB', num2cell(centre + updown * span / 2), 'vib', vib);
duration = lead + nNotes * (dur + gap);
end

%% ---------------------------------------------------------------- the sound
function [s, clippedPct] = render_clip(c, cfg, toneSeed, noiseSeed)
% One clip: its tones (or bursts), the background noise, the +-1 limit.
% The notes (and the room's reflections) come from toneSeed, shared by every
% version of the same sound; the noise comes from noiseSeed, one per clip.
if c.set == "noiseonly"
    rng(noiseSeed, "twister");
    s = render_bursts(c, cfg);
else
    rng(toneSeed, "twister");
    s = render_notes(c, cfg);
end
rng(noiseSeed, "twister");
if c.noise ~= "none"                            % SNR is against the tone's RMS
    toneDb = 20 * log10(rms(s.x(~isnan(s.f0))));
    s.x = s.x + scaled(noise_of(c.noise, numel(s.x)), toneDb - c.snr_db);
end
clippedPct = 100 * mean(abs(s.x) > 1);
s.x = min(max(s.x, -1), 1);                     % a microphone input cannot exceed full scale
end

function s = render_notes(c, cfg)
fs = cfg.fs;
[notes, duration] = plan_notes(c);
n = round(duration * fs);
x = zeros(n, 1);
f0 = nan(n, 1);                                 % the truth, sample by sample
midi = nan(n, 1);                               % the note's intended centre
for nt = notes
    idx = round(nt.t0 * fs) + (1:round(nt.dur * fs))';
    tt = (0:numel(idx) - 1)' / fs;
    m = nt.midiA + (nt.midiB - nt.midiA) * tt / nt.dur ...
        + nt.vib / 100 * sin(2 * pi * 5.5 * tt + 2 * pi * rand);
    f = 440 * 2 .^ ((m - 69) / 12);
    w = tone(cumsum(f) / fs, c.sound, fs);      % phase in cycles follows f exactly
    x(idx) = w / rms(w) .* fade(numel(idx), fs);   % every note equally loud
    f0(idx) = f;
    midi(idx) = nt.centre;
end
inNote = ~isnan(f0);
near = inNote;                                  % tone or its echo present
if c.rt60_s > 0
    x = fftfilt(room_ir(c.rt60_s, fs), x);
    for nt = notes                              % the echo outlives the note by up to RT60
        e = round((nt.t0 + nt.dur) * fs);
        near(e + 1:min(n, e + round(c.rt60_s * fs))) = true;
    end
end
x = x * 10 ^ (c.level_dbfs / 20) / rms(x(inNote));
s = struct('x', x, 'f0', f0, 'near', near, 'burst', nan(n, 1), 'midi', midi);
end

function s = render_bursts(c, cfg)
% No tone at all: noise bursts, each louder than the last, in a quiet room.
% Breaths, hiss and claps reach the microphone like this; any pitch
% reported here is a false alarm.
fs = cfg.fs;
lead = 0.4; len = 0.6; gap = 0.6;
levels = [-40 -30 -20 -10 -6];
n = round((lead + numel(levels) * (len + gap)) * fs);
x = scaled(pinknoise(n), -70);                  % a quiet room, not digital silence
burst = nan(n, 1);
kind = extractBefore(c.sound, "_");             % "white" or "pink"
for k = 1:numel(levels)
    idx = round((lead + (k - 1) * (len + gap)) * fs) + (1:round(len * fs))';
    x(idx) = x(idx) + scaled(noise_of(kind, numel(idx)), levels(k)) .* fade(numel(idx), fs);
    burst(idx) = levels(k);
end
s = struct('x', x, 'f0', nan(n, 1), 'near', false(n, 1), 'burst', burst, 'midi', nan(n, 1));
end

function w = tone(phase, sound, fs)
% A pure sine, or a sung vowel: the voice's buzz (glottal pulses) shaped by
% the mouth's resonances (formants). Adult formant frequencies, Hz.
if sound == "sine"
    w = sin(2 * pi * phase);
    return
end
switch sound
    case "vowel_i", F = [270 2290 3010 3600];
    case "vowel_u", F = [300 870 2240 3300];
    otherwise,      F = [730 1090 2440 3400];   % /a/: vowel_a, vibrato, glide, intune
end
flow = glottal_pulse(mod(phase, 1));
w = formant_filter([0; diff(flow)], F, [80 100 150 200], fs);   % diff: sound radiating from the lips
end

function g = glottal_pulse(p)
% Rosenberg's glottal pulse, p = position in the cycle (0-1): the vocal folds
% open smoothly for 40% of the cycle, snap shut over 16%, then stay closed.
% The sudden closing is what makes a voice rich in harmonics.
openPart = 0.40; closePart = 0.16;
g = zeros(size(p));
rising = p < openPart;
falling = p >= openPart & p < openPart + closePart;
g(rising) = 0.5 * (1 - cos(pi * p(rising) / openPart));
g(falling) = cos(pi / 2 * (p(falling) - openPart) / closePart);
end

function y = formant_filter(x, F, B, fs)
% One two-pole resonance per formant (frequency F, bandwidth B), in cascade.
y = x;
for k = 1:numel(F)
    r = exp(-pi * B(k) / fs);
    a = [1, -2 * r * cos(2 * pi * F(k) / fs), r ^ 2];
    y = filter(sum(a), a, y);                   % sum(a): unity gain at 0 Hz
end
end

function h = room_ir(rt60, fs)
% A simple room: the direct sound, then from 5 ms on a tail of random
% reflections dying away by 60 dB in rt60 seconds, as strong in total as
% the direct sound.
t = (0:round(rt60 * fs) - 1)' / fs;
h = randn(size(t)) .* 10 .^ (-3 * t / rt60);
h(t < 0.005) = 0;
h = h / norm(h);
h(1) = 1;
end

function e = fade(len, fs)
% 5 ms fade in and out, so notes start without a click.
m = round(0.005 * fs);
ramp = 0.5 * (1 - cos(pi * (0:m - 1)' / m));
e = ones(len, 1);
e(1:m) = ramp;
e(end - m + 1:end) = flipud(ramp);
end

function w = noise_of(kind, n)
if kind == "white"
    w = randn(n, 1);
else
    w = pinknoise(n);                           % 1/f: most energy low down, like room rumble
end
end

function y = scaled(w, db)
y = w / rms(w) * 10 ^ (db / 20);
end

function m = hz2midi(hz)
m = 69 + 12 * log2(hz / 440);
end

%% ---------------------------------------------------------------- the truth
function T = frame_truth(s, cfg)
% The right answer for every frame the live page would analyse.
n = numel(s.x);
start = (0:cfg.hop:n - cfg.win)';               % first sample (0-based), as run_pitchjs.mjs
t = (start + cfg.win / 2) / cfg.fs;             % window centre, the runner's clock
centre = start + cfg.win / 2 + 1;               % 1-based index of that sample
inNote = window_count(~isnan(s.f0), start, cfg.win);
nearTone = window_count(s.near, start, cfg.win);
voicing = -ones(numel(start), 1, 'int8');       % -1: left out of the voicing score
voicing(nearTone == 0) = 0;                     %  0: unvoiced
voicing(inNote == cfg.win) = 1;                 %  1: voiced
f0_true = s.f0(centre);
f0_true(voicing ~= 1) = NaN;
% A burst touching any part of the window counts for that frame.
burst_dbfs = max([s.burst(start + 1), s.burst(centre), s.burst(start + cfg.win)], [], 2, 'omitnan');
note_midi = s.midi(centre);
note_midi(voicing ~= 1) = NaN;
T = table(t, f0_true, voicing, burst_dbfs, note_midi);
end

function c = window_count(mask, start, win)
% How many samples of each window are true.
cs = [0; cumsum(double(mask(:)))];
c = cs(start + win + 1) - cs(start + 1);
end

%% ---------------------------------------------------------------- picture
function plot_examples(outDir, clips, frames, ids)
fig = figure(Visible="off", Position=[0 0 1500 420]);
theme(fig, "light");
tiledlayout(fig, 1, numel(ids), TileSpacing="compact");
for id = ids
    k = find(clips.id == id);
    [x, fs] = audioread(fullfile(outDir, id + ".wav"));
    [S, F, T] = spectrogram(x, hann(2048, "periodic"), 2048 - 480, 4096, fs);
    nexttile
    db = 20 * log10(abs(S) + 1e-9);
    imagesc(T, F, db);
    axis xy
    clim(max(db(:)) + [-80 0]);
    ylim([0 3000]);
    hold on
    tf = frames(frames.clip == k, :);
    plot(tf.t, tf.f0_true, '-', Color=[1 0.15 0.15], LineWidth=1.5);
    title(id, Interpreter="none");
    xlabel("time (s)"); ylabel("frequency (Hz)");
end
colormap(fig, "parula");
exportgraphics(fig, fullfile(outDir, 'examples.png'), Resolution=110);
close(fig);
end
