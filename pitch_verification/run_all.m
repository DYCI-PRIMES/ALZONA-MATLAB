%RUN_ALL  Rebuild every pitch-detector check in this folder, in order.
%   Run (about 30 minutes on the team laptop, most of it pitch.js in Node):
%     matlab -batch "cd('C:/Users/Robotics/Documents/alzona-matlab/pitch_verification'); run_all"
%
%   1. make_test_signals         sounds whose true pitch is known  -> test_signals/
%   2. verify_pitch_detector     pitch.js and 5 MATLAB methods scored on them
%   3. explain_pitchjs_failures  why pitch.js went wrong, on two failing frames
%   4. clarity_roc               is pitch.js's clarity cut-off of 0.5 a good one?
%   5. compare_real_takes        pitch.js vs MATLAB on the team's real takes
%   6. review_checks             the reviewer's independent checks of 1-5
%   Tables and figures land in results/.
%   Steps 2-6 keep pitch.js's answers in work/ and reuse them while the audio
%   is unchanged; rebuilding the test set (step 1) makes them run again.

make_test_signals();
verify_pitch_detector();
explain_pitchjs_failures();
clarity_roc();
compare_real_takes();
review_checks();
