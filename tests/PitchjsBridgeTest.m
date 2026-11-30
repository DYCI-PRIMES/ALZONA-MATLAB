classdef PitchjsBridgeTest < AlzonaTestCase
%PITCHJSBRIDGETEST  MATLAB runs the browser's own pitch.js on a known tone, on the very frames pitch() uses.
%   Run (from the alzona-matlab folder):  runtests('tests/PitchjsBridgeTest.m')
%   Needs Node.js and ../alzona-final/dycinovus/src/pitch.js (only read).
%   The tone: 0.3 s of near-silence (so pitch.js's noise gate learns the
%   quiet room first, as it does live), then 1 s of a voice-like tone at
%   A4 + 7 cents. pitchjs_track runs it through tools/run_pitchjs.mjs exactly
%   as the live page analyses the microphone; matlab_pitch_track runs pitch()
%   on the same audio. Every comparison in pitch_verification/ relies on the
%   two answering for the SAME frames.

    properties (Constant)
        HZ = 440 * 2 ^ (7 / 1200)
        QUIET_S = 0.3
    end

    properties
        Cfg        % live_config(): the live page's settings
        Frames     % pitch.js's answer, one row per frame
        Matlab     % pitch() (NCF) on the same audio
    end

    methods (TestClassSetup)
        function run_both_detectors(testCase)
            [status, ~] = system('node --version');
            testCase.assumeEqual(status, 0, 'needs Node.js on the PATH');
            cfg = live_config();
            folder = testCase.applyFixture(matlab.unittest.fixtures.TemporaryFolderFixture).Folder;
            quiet = 1e-4 * randn(RandStream('twister', Seed=6), round(testCase.QUIET_S * cfg.fs), 1);
            t = (0:cfg.fs - 1)' / cfg.fs;
            tone = 0.2 * sum(sin(2 * pi * testCase.HZ * t * (1:5)) ./ (1:5), 2);
            x = [quiet; tone];
            wav = fullfile(folder, 'tone.wav');
            audiowrite(wav, x, cfg.fs, BitsPerSample=32);
            J = pitchjs_track(wav, fullfile(folder, 'tone_pitchjs.csv'), cfg, true);
            testCase.Cfg = cfg;
            testCase.Frames = J{1};
            testCase.Matlab = matlab_pitch_track(x, cfg, "NCF");
        end
    end

    methods (Test)
        function pitchjs_hears_the_tone_to_a_cent(testCase)
            F = testCase.Frames;
            half = testCase.Cfg.win / 2 / testCase.Cfg.fs;      % half a window, s
            inTone = F.t - half >= testCase.QUIET_S;            % the whole window is tone
            beforeTone = F.t + half <= testCase.QUIET_S;
            testCase.assertGreaterThan(nnz(inTone), 50);
            testCase.verifyTrue(all(F.hz(inTone) > 0), 'every frame of the tone has a pitch');
            cents = 1200 * log2(F.hz(inTone) / testCase.HZ);
            testCase.verifyLessThan(max(abs(cents)), 1, 'within a cent on every frame');
            testCase.verifyTrue(all(F.hz(beforeTone) == -1), 'no pitch in the quiet start');
        end

        function same_frames_as_matlab_pitch(testCase)
            F = testCase.Frames;
            M = testCase.Matlab;
            testCase.assertEqual(height(M), height(F), 'one answer per frame from each');
            testCase.verifyEqual(M.t, F.t, 'AbsTol', 1e-4, 'the same window centres');
            inTone = F.t - testCase.Cfg.win / 2 / testCase.Cfg.fs >= testCase.QUIET_S;
            cents = 1200 * log2(M.NCF(inTone) / testCase.HZ);
            testCase.verifyLessThan(max(abs(cents)), 50, 'pitch() finds the same note');
        end
    end
end
