classdef CentsMathTest < AlzonaTestCase
%CENTSMATHTEST  The cents and octave-folding maths of the take analysis, on numbers worked out by hand.
%   Run (from the alzona-matlab folder):  runtests('tests/CentsMathTest.m')
%   100 cents = one semitone, 1200 cents = one octave. A pitch f against a
%   note at frequency g is 1200*log2(f/g) cents. "Folding" takes whole octaves
%   away, so a singer an octave below the written note still counts as on it.
%   Tested: takecheck/cents_to_note, note_cents, sung_note and offset_at.

    methods (Test)
        function cents_to_note_folds_octaves(testCase)
            notes = struct('t', {0, 1}, 'd', {1, 1}, 'midi', {69, 60});   % A4, then C4
            c4 = 440 * 2 ^ (-9 / 12);
            f0 = [440 * 2 ^ (10 / 1200);        % A4, 10 cents sharp
                  880 * 2 ^ (-20 / 1200);       % an octave up, 20 cents flat -> -20
                  c4 / 2;                       % C3 against C4 -> 0 (an octave down)
                  440];
            tSong = [0.5; 0.5; 1.5; 2.5];       % the last one is after the song
            [cents, active] = cents_to_note(f0, tSong, notes);
            testCase.verifyEqual(cents(1:3), [10; -20; 0], AbsTol=1e-9);
            testCase.verifyEqual(active, [true; true; true; false]);
            testCase.verifyTrue(isnan(cents(4)), 'no note is sounding after the song');
        end

        function cents_to_note_stays_within_half_an_octave(testCase)
            % 700 cents above the note is nearer to the note's octave above:
            % 700 - 1200 = -500.
            notes = struct('t', {0, 1}, 'd', {1, 1}, 'midi', {69, 71});
            [cents, active] = cents_to_note(440 * 2 ^ (700 / 1200), 0.5, notes);
            testCase.verifyEqual(cents, -500, AbsTol=1e-9);
            testCase.verifyTrue(active);
            [cents, active] = cents_to_note(440, -0.1, notes);   % before the first note
            testCase.verifyTrue(isnan(cents) && ~active);
        end

        function note_cents_is_the_median_of_the_note(testCase)
            target = 261.63;
            c = [10 12 14 11];
            f0 = [target * 2 .^ (c / 1200), ...
                  2 * target * 2 ^ (13 / 1200), ...   % an octave up: counts as +13
                  target * 2 ^ (300 / 1200)];         % another part's note: left out
            testCase.verifyEqual(note_cents(f0, target), median([c 13]), AbsTol=1e-9);
        end

        function note_cents_needs_two_frames(testCase)
            target = 261.63;
            testCase.verifyTrue(isnan(note_cents(target * 2 ^ (5 / 1200), target)));
            testCase.verifyTrue(isnan(note_cents(target * 2 .^ ([300 400] / 1200), target)), ...
                'frames more than 100 cents away do not count');
        end

        function sung_note_reports_the_octave(testCase)
            t = (0:0.01:1)';
            target = 440;
            f0 = repmat(target / 2 * 2 ^ (-25 / 1200), size(t));   % an octave down, 25 cents flat
            sung = true(size(t));
            n = sung_note(t, f0, sung, 0.2, 0.85, target);
            testCase.verifyEqual(n.cents, -25, AbsTol=1e-9);
            testCase.verifyEqual(n.octave, -1);
            testCase.verifyEqual(n.voiced, 1);
            testCase.verifyEqual(n.sung_hz, f0(1), AbsTol=1e-9);
        end

        function sung_note_only_counts_sung_frames(testCase)
            t = (0:0.01:1)';
            f0 = repmat(440, size(t));
            sung = t >= 0.5 & t < 0.515;                 % 2 sung frames inside 0.2..0.85
            n = sung_note(t, f0, sung, 0.2, 0.85, 440);
            testCase.verifyEqual(n.voiced, 2 / nnz(t >= 0.2 & t <= 0.85), AbsTol=1e-12);
            testCase.verifyEqual(n.cents, 0, AbsTol=1e-9);
            sung(51) = false;                            % only one left: not a note
            n = sung_note(t, f0, sung, 0.2, 0.85, 440);
            testCase.verifyTrue(isnan(n.cents) && isnan(n.octave));
        end

        function offset_at_follows_the_holds(testCase)
            % Like the 18:05 take: -0.115 s, then +0.134 s after the hold at 22.75 s.
            seg = struct('song_from', {-Inf, 22.75}, 'offset_s', {-0.115, 0.134});
            testCase.verifyEqual(offset_at(seg, 10), -0.115);
            testCase.verifyEqual(offset_at(seg, 22.75), 0.134, 'the hold itself belongs to the next stretch');
            testCase.verifyEqual(offset_at(seg, 60), 0.134);
            testCase.verifyEqual(offset_at(seg, -1), -0.115, 'before the song: the first stretch');
        end
    end
end
