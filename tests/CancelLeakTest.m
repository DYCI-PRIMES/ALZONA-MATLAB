classdef CancelLeakTest < AlzonaTestCase
%CANCELLEAKTEST  takecheck/cancel_leak takes ALZONA's leak out of a fake singer channel and leaves the singer.
%   Run (from the alzona-matlab folder):  runtests('tests/CancelLeakTest.m')
%   A made-up song (synthetic_song, 16 s): ALZONA plays the soprano; the
%   "singer" sings the alto line in another voice (three harmonics, 10 cents
%   sharp). The microphone hears the singer plus ALZONA through a made-up room
%   (0.8x, 0.2 ms late, and an echo 6 ms later), like the takes' left channel.

    properties (Constant)
        FS = 48000
    end

    properties
        Singer     % the singer alone
        Her        % ALZONA, exactly as sent to the speaker (the right channel)
    end

    methods (TestClassSetup)
        function make_channels(testCase)
            alzona = synthetic_song(testCase.FS, 16, 0, 5);
            voice = synthetic_song(testCase.FS, 16, 10, 3);
            testCase.Her = alzona.soprano;
            testCase.Singer = voice.alto;
        end
    end

    methods (Test)
        function removes_the_leak(testCase)
            her = testCase.Her;
            room = 0.8 * delayed(her, 10) + 0.3 * delayed(her, 300);
            mic = testCase.Singer + room;
            [clean, info] = cancel_leak(mic, her, testCase.FS);
            testCase.verifyGreaterThan(info.leak_share_before, 0.3, 'the fake channel must really leak');
            testCase.verifyLessThan(info.leak_share_after, 0.02);
            testCase.verifyLessThan(rms(clean - testCase.Singer) / rms(testCase.Singer), 0.1, ...
                'what is left must be the singer');
            testCase.verifyEqual(info.leak_delay_ms, 1000 * 10 / testCase.FS, 'AbsTol', 0.01, ...
                'the strongest tap is the 10-sample path');
        end

        function leaves_a_clean_channel_alone(testCase)
            % No leak at all: there is nothing to take out, and the singer's
            % voice (a different sound from ALZONA's) must not be taken either.
            [clean, info] = cancel_leak(testCase.Singer, testCase.Her, testCase.FS);
            testCase.verifyLessThan(rms(clean - testCase.Singer) / rms(testCase.Singer), 0.1);
            testCase.verifyLessThan(info.leak_share_before, 0.05);
        end
    end
end

function y = delayed(x, d)
% x, d samples later, the same length.
y = [zeros(d, 1); x(1:end - d)];
end
