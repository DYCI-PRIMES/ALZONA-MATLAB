classdef PartTuningTest < AlzonaTestCase
%PARTTUNINGTEST  measure_part_tuning finds the tuning we gave each part file on purpose.
%   Run (from the alzona-matlab folder):  runtests('tests/PartTuningTest.m')
%   A made-up song (synthetic_song, 16 s) is written as a song folder the
%   way the robot project keeps one (manifest.json, contours.json and one
%   audio file per part). Its soprano file is 7 cents SHARP of A440 and its
%   alto file 3 cents FLAT. measure_part_tuning - the measurement behind
%   results/part_tuning.json - must give each part its own tuning to half a
%   cent, count every note, and find no lag (the audio was made from the
%   notes themselves).

    properties (Constant)
        FS = 48000
        SOPRANO_CENTS = 7
        ALTO_CENTS = -3
    end

    properties
        T          % measure_part_tuning's answer for the song folder
        Notes      % the song's notes, as in contours.json
    end

    methods (TestClassSetup)
        function measure_once(testCase)
            folder = testCase.applyFixture(matlab.unittest.fixtures.TemporaryFolderFixture).Folder;
            [sharp, notes] = synthetic_song(testCase.FS, 16, testCase.SOPRANO_CENTS, 5);
            flat = synthetic_song(testCase.FS, 16, testCase.ALTO_CENTS, 5);
            write_song_folder(folder, struct('soprano', sharp.soprano, 'alto', flat.alto), ...
                notes, testCase.FS);
            testCase.Notes = notes;
            testCase.T = measure_part_tuning(folder);
        end
    end

    methods (Test)
        function finds_each_parts_own_tuning(testCase)
            parts = testCase.T.parts;
            testCase.verifyEqual(parts.soprano.cents, testCase.SOPRANO_CENTS, 'AbsTol', 0.5, ...
                'soprano file made 7 cents sharp');
            testCase.verifyEqual(parts.alto.cents, testCase.ALTO_CENTS, 'AbsTol', 0.5, ...
                'alto file made 3 cents flat');
        end

        function measures_nearly_every_note(testCase)
            for p = ["soprano" "alto"]
                part = testCase.T.parts.(p);
                testCase.verifyEqual(part.notes, numel(testCase.Notes.(p)), p);
                testCase.verifyEqual(numel(part.note_cents), part.notes, p);
                testCase.verifyGreaterThan(part.notes_measured, 0.9 * part.notes, p);
            end
            testCase.verifyEqual(testCase.T.all_parts_notes_measured, ...
                testCase.T.parts.soprano.notes_measured + testCase.T.parts.alto.notes_measured);
        end

        function finds_no_lag(testCase)
            testCase.verifyLessThan(abs(testCase.T.song_lag_ms), 10);
        end
    end
end

function write_song_folder(songDir, audio, notes, fs)
% manifest.json, contours.json and one WAV per part, laid out like
% alzona-final/source/harmony/<song> (as in SingingCheckTest).
parts = fieldnames(audio);
for k = 1:numel(parts)
    p = parts{k};
    audiowrite(fullfile(songDir, [p '.wav']), audio.(p), fs, BitsPerSample=32);
    manifest.parts.(p) = struct('file', [p '.wav'], ...
        'start_hz', 440 * 2 ^ ((notes.(p)(1).midi - 69) / 12));
    contours.(p).notes = notes.(p);
end
manifest.song = 'Test Song';
manifest.lead_in = 0;
write_json(fullfile(songDir, 'manifest.json'), manifest);
write_json(fullfile(songDir, 'contours.json'), contours);
end

function write_json(file, value)
fid = fopen(file, 'w');
fwrite(fid, jsonencode(value), 'char');
fclose(fid);
end
