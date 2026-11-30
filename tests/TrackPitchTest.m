classdef TrackPitchTest < AlzonaTestCase
%TRACKPITCHTEST  takecheck/track_pitch measures a tone we made to a fraction of a cent, and ignores noise.
%   Run (from the alzona-matlab folder):  runtests('tests/TrackPitchTest.m')
%   pitch() answers whole samples per period, so a tone whose period falls
%   half-way between two whole samples is where it is worst. track_pitch must
%   refine that to well under a cent (takecheck/pitch_resolution_check does the
%   same on 60 tones; this is the quick version).

    properties (Constant)
        FS = 48000
    end

    methods (Test)
        function refines_between_whole_samples(testCase)
            hz = testCase.FS / 91.5;                  % period 91.5 samples (524.6 Hz)
            [~, f0, sung, f0raw] = track_pitch(testCase.tone(hz), testCase.FS);
            testCase.assertGreaterThan(mean(sung), 0.8, 'a clean steady tone is sung');
            raw = median(abs(1200 * log2(f0raw(sung) / hz)));
            refined = median(abs(1200 * log2(f0(sung) / hz)));
            testCase.verifyGreaterThan(raw, 5, 'pitch() alone is several cents off here');
            testCase.verifyLessThan(refined, 0.5, 'refined: within half a cent');
        end

        function noise_is_not_sung(testCase)
            noise = RandStream('twister', Seed=5);
            [~, ~, sung] = track_pitch(0.1 * randn(noise, testCase.FS, 1), testCase.FS);
            testCase.verifyLessThan(mean(sung), 0.05, 'white noise has no pitch to sing');
        end
    end

    methods
        function x = tone(testCase, hz)
            % One second of a voice-like tone: five harmonics falling 1/k.
            t = (0:testCase.FS - 1)' / testCase.FS;
            x = 0.2 * sum(sin(2 * pi * hz * t * (1:5)) ./ (1:5), 2);
        end
    end
end
