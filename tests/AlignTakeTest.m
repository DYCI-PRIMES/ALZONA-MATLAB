classdef AlignTakeTest < AlzonaTestCase
%ALIGNTAKETEST  takecheck/align_take finds a delay and a hold that we put into a fake take ourselves.
%   Run (from the alzona-matlab folder):  runtests('tests/AlignTakeTest.m')
%   The music is a made-up song (synthetic_song, 24 s, soprano + alto). A fake
%   take is that music as the speaker would play it: started late, or with the
%   song already under way, or held for a moment and resumed, plus noise only
%   10 dB below the music. The right answer is known because we made it, so
%   the offset must come out to the sample (take time = song time + offset).

    properties (Constant)
        FS = 48000
    end

    properties
        Music      % the song's two parts mixed, as ALZONA's player sends them
    end

    methods (TestClassSetup)
        function make_music(testCase)
            audio = synthetic_song(testCase.FS, 24, 0, 5);
            testCase.Music = (audio.soprano + audio.alto) / sqrt(2);
        end
    end

    methods (Test)
        function finds_a_delay_to_the_sample(testCase)
            delay = 0.137;
            take = testCase.noisy([zeros(round(delay * testCase.FS), 1); testCase.Music], 1);
            A = align_take(take, testCase.Music, testCase.FS);
            testCase.verifyNumElements(A.segments, 1, 'no hold was made, none may be found');
            testCase.verifyEqual(A.segments.offset_s, delay, AbsTol=0.5 / testCase.FS);
            testCase.verifyGreaterThan(A.segments.wave_corr, 0.9);
        end

        function finds_a_negative_offset(testCase)
            % The real takes start with the song already under way (the
            % player starts at the manifest's lead_in): the offset is negative.
            start = round(0.32 * testCase.FS);
            take = testCase.noisy(testCase.Music(start + 1:end), 2);
            A = align_take(take, testCase.Music, testCase.FS);
            testCase.verifyNumElements(A.segments, 1);
            testCase.verifyEqual(A.segments.offset_s, -start / testCase.FS, AbsTol=0.5 / testCase.FS);
        end

        function finds_a_hold_and_both_offsets(testCase)
            holdFor = 0.35;
            [take, truth, holdAt] = testCase.held_take(0.137, 12, holdFor);
            A = align_take(take, testCase.Music, testCase.FS);
            testCase.assertNumElements(A.segments, 2, 'one hold: two stretches');
            testCase.verifyEqual([A.segments.offset_s], truth, AbsTol=0.5 / testCase.FS);
            % Where the hold is: inside the silence, but WHERE inside cannot be
            % told from silence (both offsets fit it equally badly). So the
            % hold's song time is only known to within the silence's length -
            % a note starting in that gap would get the earlier offset. In the
            % real takes ALZONA holds in rests, where no note starts.
            testCase.verifyGreaterThanOrEqual(A.segments(1).song_to, holdAt - 0.02);
            testCase.verifyLessThanOrEqual(A.segments(1).song_to, holdAt + holdFor + 0.02);
            % Every note outside the gap gets its own stretch's offset (what
            % singing_check uses).
            testCase.verifyEqual(offset_at(A.segments, 5), truth(1), AbsTol=0.5 / testCase.FS);
            testCase.verifyEqual(offset_at(A.segments, 20), truth(2), AbsTol=0.5 / testCase.FS);
        end

        function one_offset_cannot_fit_a_held_take(testCase)
            % Holds=false is the method singing_check used before: one offset,
            % to the nearest 10 ms. Right for a plain delay, but after a hold
            % it must be wrong for one of the two halves.
            delay = 0.137;
            take = testCase.noisy([zeros(round(delay * testCase.FS), 1); testCase.Music], 3);
            A = align_take(take, testCase.Music, testCase.FS, Holds=false);
            testCase.verifyEqual(A.segments.offset_s, delay, AbsTol=0.010);
            [take, truth] = testCase.held_take(delay, 12, 0.35);
            A = align_take(take, testCase.Music, testCase.FS, Holds=false);
            testCase.verifyGreaterThan(max(abs(A.segments.offset_s - truth)), 0.1);
        end
    end

    methods
        function x = noisy(testCase, x, seed)
            % x plus white noise 10 dB below the music (its own seed: the
            % same noise on every run, whatever ran before).
            noise = RandStream('twister', Seed=seed);
            x = x + randn(noise, size(x)) * rms(testCase.Music) * 10 ^ (-10 / 20);
        end

        function [take, truth, holdAt] = held_take(testCase, delay, holdAt, holdFor)
            % The music started `delay` s late, then silent for holdFor s at
            % song time holdAt and carrying on from the same place.
            fs = testCase.FS;
            x = [zeros(round(delay * fs), 1); testCase.Music];
            cut = round((delay + holdAt) * fs);
            x = [x(1:cut); zeros(round(holdFor * fs), 1); x(cut + 1:end)];
            take = testCase.noisy(x, 4);
            truth = [delay, delay + round(holdFor * fs) / fs];
        end
    end
end
