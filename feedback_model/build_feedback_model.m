function build_feedback_model()
%BUILD_FEEDBACK_MODEL  Build tuning_feedback.slx: the singer's "in tune" display in Simulink + Stateflow.
%   Run:  cd C:/Users/Robotics/Documents/alzona-matlab/feedback_model; build_feedback_model
%   Writes tuning_feedback.slx (rebuilt from scratch every time, so this file
%   IS the model's source) and pictures of it: results/tuning_feedback_model.png
%   and results/tuning_feedback_chart.png.
%
%   The model runs once per frame, every 1/60 s - the live page analyses the
%   microphone once per screen refresh:
%
%     hz (Hz, -1 = no pitch) --+--> Deviation --voiced--> Feedback --> state
%     ref_cents (vs A440) -----+    (MATLAB      --dev---> (Stateflow)
%                                    Function)
%
%   Deviation: cents from the nearest semitone of the REFERENCE tuning - ALZONA's
%   measured tuning - not of A440. If ALZONA sings 9.4 cents sharp of A440, a
%   singer matching her exactly reads 0 here.
%   Feedback: the Stateflow chart that decides what the screen shows -
%   0 Silent, 1 Listening, 2 InTune, 3 Flat, 4 Sharp - with four parameters,
%   kept in the model workspace and changed per run by run_feedback_model:
%     TOL_IN          enter InTune when |dev| <= TOL_IN (cents)
%     TOL_OUT         leave InTune only when |dev| > TOL_OUT (hysteresis)
%     HOLD_FRAMES     a new verdict must hold for more than this many voiced
%                     frames in a row before the screen changes (HOLD = HOLD_FRAMES/60 s)
%     SILENCE_FRAMES  this many frames with no pitch in a row -> Silent
%   The chart counts frames with five counters, one per condition (nIn, nFlat,
%   nSharp with TOL_IN; nFlatOut, nSharpOut with TOL_OUT) and a silence counter.
%   feedback_reference.m is the same display written as plain MATLAB with a
%   single "pending verdict"; check_model_vs_reference.m proves they agree.

model = 'tuning_feedback';
here = fileparts(mfilename('fullpath'));
file = fullfile(here, [model '.slx']);
if bdIsLoaded(model), close_system(model, 0); end
if isfile(file), delete(file); end
new_system(model);
set_param(model, 'Solver', 'FixedStepDiscrete', 'FixedStep', '1/60', 'StopTime', '1', ...
    'SaveOutput', 'on', 'OutputSaveName', 'yout', 'SaveFormat', 'Dataset', ...
    'SaveTime', 'on', 'LimitDataPoints', 'off', 'ReturnWorkspaceOutputs', 'on');

% Defaults: the live page's own numbers (15 cents, no hysteresis, no hold).
P = feedback_params(15, 15, 0, 300);
ws = get_param(model, 'ModelWorkspace');
for name = ["TOL_IN" "TOL_OUT" "HOLD_FRAMES" "SILENCE_FRAMES"]
    assignin(ws, name, P.(name));
end

% Interpolation off: a frame's pitch is that frame's, never a blend of two.
add_block('simulink/Sources/In1', [model '/hz'], 'Position', [40 103 70 117], ...
    'SampleTime', '1/60', 'Interpolate', 'off', 'OutDataTypeStr', 'double');
add_block('simulink/Sources/In1', [model '/ref_cents'], 'Position', [40 163 70 177], ...
    'SampleTime', '1/60', 'Interpolate', 'off', 'OutDataTypeStr', 'double');
add_block('simulink/User-Defined Functions/MATLAB Function', [model '/Deviation'], ...
    'Position', [150 90 290 190]);
dev = find(sfroot, '-isa', 'Stateflow.EMChart', 'Path', [model '/Deviation']);
dev.Script = deviation_code();
add_block('sflib/Chart', [model '/Feedback'], 'Position', [390 90 540 190]);
chart = find(sfroot, '-isa', 'Stateflow.Chart', 'Path', [model '/Feedback']);
build_chart(chart);
add_block('simulink/Sinks/Out1', [model '/state'], 'Position', [640 133 670 147]);
add_block('simulink/Sinks/Out1', [model '/dev'], 'Position', [640 213 670 227]);
% hz_seen only proves, in the checks, that each frame read its own input.
add_block('simulink/Sinks/Out1', [model '/hz_seen'], 'Position', [640 263 670 277]);
% Named lines: the names label the diagram and the logged outputs (yout).
connect(model, 'hz/1', 'Deviation/1', 'hz');
connect(model, 'ref_cents/1', 'Deviation/2', 'ref_cents');
connect(model, 'Deviation/1', 'Feedback/1', 'voiced');
connect(model, 'Deviation/2', 'Feedback/2', 'dev');
connect(model, 'Feedback/1', 'state/1', 'state');
connect(model, 'Deviation/2', 'dev/1');     % a branch carries the same signal: named once
connect(model, 'hz/1', 'hz_seen/1');
note = Simulink.Annotation([model '/note']);
note.Text = sprintf([ ...
    'One frame every 1/60 s, as the browser analyses the microphone.\n' ...
    'state: 0 Silent, 1 Listening, 2 InTune, 3 Flat, 4 Sharp.\n' ...
    'Parameters (model workspace): TOL_IN, TOL_OUT, HOLD_FRAMES, SILENCE_FRAMES.']);
note.Position = [40 300 600 350];

set_param(model, 'SimulationCommand', 'update');     % compile once: stops here on any error
save_system(model, file);
outDir = fullfile(here, 'results');
print(['-s' model], '-dpng', '-r150', fullfile(outDir, 'tuning_feedback_model.png'));
sfprint(chart, 'png', fullfile(outDir, 'tuning_feedback_chart.png'));   % the inside of the chart
close_system(model, 0);
fprintf('built %s\n', file);
end

function build_chart(chart)
% The five display states and the rules between them.
chart.ActionLanguage = 'MATLAB';
chart.ExecuteAtInitialization = true;       % the first frame is judged like any other
add_data(chart, 'voiced', 'Input', 'boolean', 1);
add_data(chart, 'dev', 'Input', 'double', 2);
add_data(chart, 'state', 'Output', 'double', 1);
for name = ["TOL_IN" "TOL_OUT" "HOLD_FRAMES" "SILENCE_FRAMES"]
    add_data(chart, name, 'Parameter', 'double');
end
for name = ["nIn" "nFlat" "nSharp" "nFlatOut" "nSharpOut" "quiet"]
    add_data(chart, name, 'Local', 'double');
end

held = Stateflow.EMFunction(chart);
held.LabelString = 'next = held(count, yes)';
held.Position = [1220 60 280 70];
held.Script = sprintf([ ...
    'function next = held(count, yes)\n' ...
    '%% One more frame in a row if the condition holds this frame, else back to 0.\n' ...
    'if yes\n' ...
    '    next = count + 1;\n' ...
    'else\n' ...
    '    next = 0;\n' ...
    'end\n']);

% Display's "during" action runs every frame BEFORE any of its states tests a
% transition (Stateflow runs a parent's du: before its active child), so the
% counters always include the current frame.
display = add_state(chart, [30 60 1160 770], [ ...
    'Display\n' ...
    'du:\n' ...
    '%% Every frame, before any decision: for how many voiced\n' ...
    '%% frames in a row has each condition held? A frame with\n' ...
    '%% no pitch changes nothing but the silence count.\n' ...
    'if voiced\n' ...
    '    quiet = 0;\n' ...
    '    nIn = held(nIn, abs(dev) <= TOL_IN);\n' ...
    '    nFlat = held(nFlat, dev < -TOL_IN);\n' ...
    '    nSharp = held(nSharp, dev > TOL_IN);\n' ...
    '    nFlatOut = held(nFlatOut, dev < -TOL_OUT);\n' ...
    '    nSharpOut = held(nSharpOut, dev > TOL_OUT);\n' ...
    'else\n' ...
    '    quiet = quiet + 1;\n' ...
    'end']);
silent = add_state(display, [700 100 240 80], [ ...
    'Silent\n' ...
    'en:\n' ...
    'state = 0;\n' ...
    '%% a new phrase starts with no verdict\n' ...
    'nIn = 0; nFlat = 0; nSharp = 0;\n' ...
    'nFlatOut = 0; nSharpOut = 0;']);
voice = add_state(display, [60 330 1100 470], 'Voice');
listening = add_state(voice, [520 370 180 60], 'Listening\nen: state = 1;');
flat = add_state(voice, [100 590 180 70], 'Flat\nen: state = 3;');
inTune = add_state(voice, [520 590 180 70], 'InTune\nen: state = 2;');
sharp = add_state(voice, [940 590 180 70], 'Sharp\nen: state = 4;');

add_default(chart, display);
add_default(display, silent);
add_default(voice, listening);
% After the label: where the arrow leaves and arrives (o'clock on the
% state's edge), execution order, the point it bends through ([] =
% Stateflow's choice) and where its label goes (chart pixels).
% Both stay inside Display, so taking them does not exit and re-enter Display.
add_transition(display, silent, voice, '[voiced]', 6, 0, 1, [], [640 250]);
add_transition(display, voice, silent, '[~voiced && quiet >= SILENCE_FRAMES]', 0.6, 4.5, 1, ...
    [], [900 240]);
% Entering InTune needs |dev| <= TOL_IN; leaving it needs |dev| > TOL_OUT.
add_transition(voice, listening, inTune, '[voiced && nIn > HOLD_FRAMES]', 6, 0, 1, [], [620 490]);
add_transition(voice, listening, flat, '[voiced && nFlat > HOLD_FRAMES]', 8, 1, 2, [], [200 465]);
add_transition(voice, listening, sharp, '[voiced && nSharp > HOLD_FRAMES]', 4, 11, 3, [], [800 465]);
add_transition(voice, flat, inTune, '[voiced && nIn > HOLD_FRAMES]', 2.5, 9.5, 1, [], [300 582]);
add_transition(voice, inTune, flat, '[voiced && nFlatOut > HOLD_FRAMES]', 8.5, 3.5, 1, [], [285 668]);
add_transition(voice, sharp, inTune, '[voiced && nIn > HOLD_FRAMES]', 9.5, 2.5, 1, [], [720 582]);
add_transition(voice, inTune, sharp, '[voiced && nSharpOut > HOLD_FRAMES]', 3.5, 8.5, 2, [], [705 668]);
add_transition(voice, flat, sharp, '[voiced && nSharp > HOLD_FRAMES]', 5, 7, 2, [610 730], [500 702]);
add_transition(voice, sharp, flat, '[voiced && nFlat > HOLD_FRAMES]', 6, 6, 2, [610 772], [500 776]);
end

function connect(model, from, to, name)
h = add_line(model, from, to, 'autorouting', 'on');
if nargin > 3
    set_param(h, 'Name', name);
end
end

function d = add_data(parent, name, scope, type, port)
d = Stateflow.Data(parent);
d.Name = char(name);
d.Scope = scope;
d.DataType = type;
if any(strcmp(scope, {'Output', 'Local'}))
    d.Props.InitialValue = '0';
end
if nargin > 4
    d.Port = port;
end
end

function s = add_state(parent, position, label)
s = Stateflow.State(parent);
s.Position = position;
s.LabelString = sprintf(label);
end

function add_default(parent, target)
% The default transition: the state entered first, drawn from just above it.
t = Stateflow.Transition(parent);
t.Destination = target;
t.DestinationOClock = 0;
x = target.Position(1) + target.Position(3) / 2;
y = target.Position(2) - 30;
t.SourceEndpoint = [x y];
t.MidPoint = [x y + 15];
end

function add_transition(parent, from, to, label, fromOClock, toOClock, order, midPoint, labelAt)
t = Stateflow.Transition(parent);
t.Source = from;
t.Destination = to;
t.SourceOClock = fromOClock;
t.DestinationOClock = toOClock;
t.LabelString = label;
t.ExecutionOrder = order;
if ~isempty(midPoint)
    t.MidPoint = midPoint;              % where the arrow bends: keeps it clear of other states
end
t.LabelPosition(1:2) = labelAt;         % only where the label sits; its size stays Stateflow's
end

function code = deviation_code()
code = sprintf([ ...
    'function [voiced, dev] = deviation(hz, ref_cents)\n' ...
    '%% Cents from the nearest semitone of the REFERENCE tuning, not A440.\n' ...
    '%% ref_cents is that tuning in cents vs A440: when ALZONA sings 9.4 cents\n' ...
    '%% sharp of A440, her semitones sit 9.4 cents above A440''s, and a singer\n' ...
    '%% exactly on one of them reads 0.\n' ...
    'voiced = hz > 0;                 %% pitch.js answers -1 when it hears no pitch\n' ...
    'dev = 0;\n' ...
    'if voiced\n' ...
    '    semis = 12 * log2(hz / 440) - ref_cents / 100;   %% semitones from A4 on her grid\n' ...
    '    dev = 100 * (semis - floor(semis + 0.5));        %% -50 <= dev < 50\n' ...
    'end\n']);
end
