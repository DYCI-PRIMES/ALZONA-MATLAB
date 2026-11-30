classdef SingingCheckTest < AlzonaTestCase
%SINGINGCHECKTEST  singing_check from start to end on a fake take whose answers are known.
%   Run (from the alzona-matlab folder):  runtests('tests/SingingCheckTest.m')
%   A made-up song (synthetic_song, 16 s, soprano + alto) is written as a song
%   folder the way the robot project keeps one (manifest.json, contours.json
%   and one audio file per part); ALZONA's recordings are 5 cents sharp of
%   A440. A fake take (stereo, 48 kHz) is made from it:
%     right channel - ALZONA plays the soprano only, starting 0.137 s into the take
%     left channel  - a singer on the ALTO line, 10 cents sharp of A440, in
%                     another voice (three harmonics instead of five), plus
%                     ALZONA leaking in through a made-up room
%   singing_check must find the delay to the sample, no hold, the alto as the
%   part sung, ALZONA's tuning (+5 c), the singer's (+10 c, so +5 c against
%   ALZONA), and the leak taken out. It runs once; each test checks one answer.

    properties (Constant)
        FS = 48000
        DELAY = 0.137           % s: where the song starts in the take
        ALZONA_CENTS = 5        % ALZONA's part files against A440
        SINGER_CENTS = 10       % the singer against A440
    end

    properties
        S          % singing_check's answer
        Notes      % the song's notes, as in contours.json
        OutDir     % where singing_check wrote its file and pictures
    end

    methods (TestClassSetup)
        function run_singing_check(testCase)
            folder = testCase.applyFixture(matlab.unittest.fixtures.TemporaryFolderFixture).Folder;
            songDir = fullfile(folder, 'song');
            mkdir(songDir);
            [alzona, notes] = synthetic_song(testCase.FS, 16, testCase.ALZONA_CENTS, 5);
            write_song_folder(songDir, alzona, notes, testCase.FS);
            voice = synthetic_song(testCase.FS, 16, testCase.SINGER_CENTS, 3);

            lead = zeros(round(testCase.DELAY * testCase.FS), 1);
            tail = zeros(round(0.5 * testCase.FS), 1);
            right = [lead; alzona.soprano; tail];
            room = 0.8 * delayed(right, 10) + 0.3 * delayed(right, 300);
            left = [lead; voice.alto; tail] + room;
            wav = fullfile(folder, 'fake_take.wav');
            audiowrite(wav, [left right], testCase.FS, BitsPerSample=32);

            testCase.Notes = notes;
            testCase.OutDir = fullfile(folder, 'out');
            testCase.S = singing_check(wav, songDir, testCase.OutDir, {'soprano'});
        end
    end

    methods (Test)
        function finds_the_delay_to_the_sample(testCase)
            S = testCase.S;
            testCase.verifyEqual(S.holds, 0);
            testCase.verifyEqual(S.offset_s, testCase.DELAY, AbsTol=0.5 / testCase.FS);
            testCase.verifyGreaterThan(S.segments.wave_corr, 0.99, ...
                'at that offset the right channel IS the soprano file');
            % The loudness-rise score is only a relative measure (here ~0.57
            % for a perfect line-up), but matching only the part ALZONA played
            % must beat matching the mix of every part, as the old method did.
            testCase.verifyGreaterThan(S.alignment_match, S.alignment_match_before);
        end

        function places_every_note_in_the_take(testCase)
            % t_take = written time + the song's lag + the offset; the song's
            % lag is ~0 here because the audio was made from the notes.
            S = testCase.S;
            sop = S.notes(strcmp({S.notes.part}, 'soprano'));
            testCase.verifyEqual([sop.t_take], [testCase.Notes.soprano.t] + testCase.DELAY, AbsTol=0.010);
            testCase.verifyLessThan(abs(S.song_lag_ms), 10);
        end

        function names_the_part_sung(testCase)
            testCase.verifyEqual(testCase.S.sang_part, 'alto');
            testCase.verifyEqual(testCase.S.part_choice.runner_up, 'soprano');
            testCase.verifyEqual(testCase.S.octave_vs_part, 0);
        end

        function measures_alzonas_tuning_on_her_part_file(testCase)
            testCase.verifyEqual(testCase.S.alzona_tuning_cents, testCase.ALZONA_CENTS, AbsTol=0.5);
        end

        function measures_the_singer_against_a440_and_alzona(testCase)
            alto = testCase.S.summary.alto;
            testCase.verifyEqual(alto.tuning_cents, testCase.SINGER_CENTS, AbsTol=1);
            testCase.verifyEqual(alto.median_abs_err_vs_alzona, ...
                testCase.SINGER_CENTS - testCase.ALZONA_CENTS, AbsTol=1);
            testCase.verifyEqual(alto.within_15_vs_alzona, 1, 'every note is 5 cents from ALZONA');
            testCase.verifyGreaterThan(alto.notes_sung, 0.9 * alto.notes);
        end

        function takes_the_leak_out(testCase)
            testCase.verifyGreaterThan(testCase.S.leak.leak_share_before, 0.3);
            testCase.verifyLessThan(testCase.S.leak.leak_share_after, 0.02);
        end

        function writes_its_file_and_pictures(testCase)
            for suffix = ["_check.json" "_check.png" "_align.png" "_tuning.png"]
                testCase.verifyTrue(isfile(fullfile(testCase.OutDir, "fake_take" + suffix)), suffix);
            end
            J = jsondecode(fileread(fullfile(testCase.OutDir, 'fake_take_check.json')));
            testCase.verifyEqual(J.sang_part, 'alto');
            testCase.verifyEqual(J.offset_s, testCase.S.offset_s, AbsTol=1e-12);
        end
    end
end

function write_song_folder(songDir, audio, notes, fs)
% manifest.json, contours.json and one WAV per part, laid out like
% alzona-final/source/harmony/<song>.
parts = fieldnames(audio);
for k = 1:numel(parts)
    p = parts{k};
    audiowrite(fullfile(songDir, [p '.wav']), audio.(p), fs, BitsPerSample=32);
    manifest.parts.(p) = struct('file', [p '.wav'], ...
        'start_hz', 440 * 2 ^ ((notes.(p)(1).midi - 69) / 12));
    contours.(p).notes = notes.(p);
end
manifest.song = 'Test Song';
manifest.duration = numel(audio.(parts{1})) / fs;
manifest.lead_in = 0;
write_json(fullfile(songDir, 'manifest.json'), manifest);
write_json(fullfile(songDir, 'contours.json'), contours);
end

function write_json(file, value)
fid = fopen(file, 'w');
fwrite(fid, jsonencode(value), 'char');
fclose(fid);
end

function y = delayed(x, d)
% x, d samples later, the same length.
y = [zeros(d, 1); x(1:end - d)];
end
