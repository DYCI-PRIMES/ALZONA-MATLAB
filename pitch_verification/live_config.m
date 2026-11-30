function cfg = live_config()
%LIVE_CONFIG  The settings ALZONA's singing page uses to hear a pitch.
%   cfg = live_config() is called by every script in this folder, so they all
%   test the detector the way the singer meets it. The numbers are copied
%   from the live page (alzona-final/dycinovus/src):
%     Sing.jsx  - a 2048-sample analyser window, read once per screen refresh
%                 (~60 per second), audio context at 48 kHz; the note is shown
%                 "in tune" when it is within 15 cents of a semitone
%     pitch.js  - searches 65-1200 Hz and refuses a pitch with clarity < 0.5

cfg.fs = 48000;                  % audio context rate on the team's laptop
cfg.win = 2048;                  % analyser.fftSize in Sing.jsx
cfg.hop = round(cfg.fs / 60);    % one analysis per animation frame = 800 samples
cfg.range = [65 1200];           % MIN_HZ and MAX_HZ in pitch.js
cfg.clarity = 0.5;               % pitch.js refuses a pitch below this clarity
cfg.inTuneCents = 15;            % Sing.jsx: Math.abs(info.cents) <= 15

% pitch() never says "no pitch", so MATLAB's voicing decision is
% harmonicRatio >= 0.75 - the same rule singing_check.m uses on the takes.
cfg.hrVoiced = 0.75;
cfg.matlabMethods = ["NCF" "PEF" "CEP" "LHS" "SRH"];

% Node runs this many copies of pitch.js at once; the laptop is shared with
% the robot's backend, so not all 8 threads.
cfg.parallel = 3;

cfg.root = fileparts(mfilename('fullpath'));                   % pitch_verification
cfg.runMany = fullfile(cfg.root, 'tools', 'run_pitchjs_many.mjs');
cfg.alzona = fullfile(fileparts(fileparts(cfg.root)), 'alzona-final');
end
