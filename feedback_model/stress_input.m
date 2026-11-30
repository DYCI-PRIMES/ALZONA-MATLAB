function [hz, ref] = stress_input()
%STRESS_INPUT  Made-up singing that drives the display through every one of its rules.
%   [hz, ref] = stress_input()
%   hz  - pitch per frame (Hz, -1 = no pitch), 60 frames per second, rounded
%         to 0.001 Hz like pitch.js's output
%   ref - reference tuning per frame (cents vs A440): the same script three
%         times, at 0, +9.42 (ALZONA in Lupang Hinirang) and -20.9 (the
%         manifest's figure), so the reference really moves the semitone grid
%   Used by check_model_vs_reference (model vs feedback_reference) and
%   export_feedback_vectors (the JavaScript back-to-back test). Real takes
%   rarely hit every corner - e.g. Flat straight to Sharp, or a gap one frame
%   shorter than SILENCE - so this script does it on purpose.
%   Each piece is a deviation from the nearest semitone of the reference
%   (cents) on a random note; NaN = no pitch. The numbers stay a little away
%   from the tolerances so that MATLAB, Simulink and JavaScript, which may
%   differ in the last digit of a logarithm, cannot disagree on which side of
%   a threshold a frame is.

rng(7);                                        % the same input every run
hz = [];
ref = [];
for r = [0 9.42 -20.9]
    dev = [ ...
        gap(25), ...                           % silence
        steady(50, 0, 3), ...                  % in tune
        steady(60, 17, 6), ...                 % hovering at the edge of the window
        steady(40, -35, 4), ...                % flat
        steady(30, 0, 2), ...                  % back in tune
        steady(40, 35, 4), ...                 % sharp
        repmat([32 32 -32 -32], 1, 10), ...    % flickering every 2 frames
        steady(30, -35, 2), steady(30, 35, 2), steady(30, -35, 2), ...   % flat <-> sharp directly
        dropouts(steady(60, 0, 2), 3), ...     % in tune, every 3rd frame lost
        steady(30, 0, 2), gap(18), steady(30, 0, 2), gap(17), ...        % SILENCE vs one frame less
        steady(20, -30, 2), gap(18), steady(20, 30, 2), gap(40), ...
        quarter_tone(40), ...                  % a quarter tone off: dev wraps between +50 and -50
        clear_of_thresholds(22 * sin(2 * pi * 5.5 * (0:119) / 60) + 5), ...   % vibrato around the edge
        random_singing(400), ...
        repmat([steady(2, 0, 2), gap(25)], 1, 3)];   % blips too short for a verdict
    midi = note_per_piece(numel(dev));
    semis = midi - 69 + (r + dev) / 100;
    h = round(440 * 2 .^ (semis / 12) * 1000) / 1000;
    h(isnan(dev)) = -1;
    hz = [hz; h(:)]; %#ok<AGROW>
    ref = [ref; repmat(r, numel(h), 1)]; %#ok<AGROW>
end
end

function d = steady(n, centre, spread)
% n frames around one deviation, kept 0.3 cents away from the tolerances.
d = centre + spread * randn(1, n);
d = clear_of_thresholds(d);
end

function d = gap(n)
d = NaN(1, n);
end

function d = dropouts(d, every)
d(every:every:end) = NaN;
end

function d = quarter_tone(n)
% Half a semitone off, either side of the midpoint between two notes: 49..49.7
% reads as SHARP of the lower note, 50.3..51 as FLAT of the upper one (-49.7..-49).
d = 49 + 0.7 * rand(1, n);
up = rand(1, n) < 0.5;
d(up) = d(up) + 1.3;
end

function d = random_singing(n)
% Anything at all: deviation anywhere, 15% of frames with no pitch.
d = clear_of_thresholds(-50 + 100 * rand(1, n));
d(rand(1, n) < 0.15) = NaN;
end

function d = clear_of_thresholds(d)
% Move values within 0.3 cents of a tolerance (5..50 in steps of 5) off it.
edge = 5 * round(d / 5);
near = abs(d - edge) < 0.3 & edge ~= 0;
d(near) = edge(near) + 0.3 * sign(d(near) - edge(near) + eps);
d = min(max(d, -49.7), 49.7);                  % the +-50 wrap is tested on purpose elsewhere
end

function midi = note_per_piece(n)
% A new random note (G3..E5) every 30 frames, like a melody.
notes = randi([55 76], 1, ceil(n / 30));
midi = repelem(notes, 30);
midi = midi(1:n);
end
