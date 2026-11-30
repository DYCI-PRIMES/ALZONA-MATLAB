function L = sf_io_layout()
%SF_IO_LAYOUT  What each input and output column of the Stateflow controller is.
%   L = sf_io_layout()
%   L.inputs     names of the 7 inports, in port order (one value per loop pass):
%                t_ms (millis()), encLeft / encRight / encClimb (raw encoder
%                totals, before the encoder-invert flag), topPressed /
%                bottomPressed (1 = switch closed), cmd (sf_command_code)
%   L.outputs    names of the 8 scalar outports: dutyRight, dutyClimb (-100..100 %),
%                usD26, usD8, usD27 (servo pulse in us, -1 = no pulses),
%                sidePhase (rightSide.phase), manoClimb (MC_...), armPhase (A_...)
%   L.nEv        16: eventCodes, eventV1, eventV2 each have 16 slots per pass
%   L.internals  names of the 68 values of the outport "internals" (the
%                chart's inside, for the back-to-back test)
%   L.isFloat    true for the internals that are 32-bit floats in the firmware
%   L.col        column ranges of the logged output matrix (SaveFormat Array):
%                out, ev, v1, v2, int

L.inputs = {'t_ms', 'encLeft', 'encRight', 'encClimb', 'topPressed', 'bottomPressed', 'cmd'};
L.outputs = {'dutyRight', 'dutyClimb', 'usD26', 'usD8', 'usD27', 'sidePhase', 'manoClimb', 'armPhase'};
L.nEv = 16;
L.internals = {'holdI_R', 'holdI_C', 'posTarget_R', 'posTarget_C', 'holdI_L', 'posTarget_L', ...
    'current_L', 'current_R', 'current_C', 'target_L', 'target_R', 'target_C', ...
    'posMode_L', 'posMode_R', 'posMode_C', 'posReached_L', 'posReached_R', 'posReached_C', ...
    'climbRunDir', 'bowAlone', 'manoRamping', 'topSamples', 'bottomSamples', 'climbOnBottom', ...
    'servoPos_elbow', 'servoPos_d27', 'servoPos_wrist', 'servoTarget_elbow', 'servoTarget_d27', 'servoTarget_wrist', ...
    'manoTarget', 'count_R', 'count_C', 'silentSince_R', 'silentSince_C', 'maxSinceMs_R', 'maxSinceMs_C', ...
    'cProgCount', 'cProgMs', 'rateAt', 'rateCount', 'rateRun', 'lastRampMs', ...
    'lastMoveMs_R', 'lastMoveMs_C', 'moveStartCount_R', 'moveStartCount_C', 'moveStartOut_R', 'moveStartOut_C', ...
    'manoClimbAt', 'manoLastAngle', 'manoLastMoveMs', 'posStartErr_R', 'posStartErr_C', 'lastCount_R', 'lastCount_C', ...
    'posMaxSpeed_R', 'posMaxSpeed_C', 'sideMark', 'manoRampFrom', 'manoRampTo', 'manoSweepAt', 'manoBackAt', ...
    'atLimit_R', 'atLimit_C', 'encOffset_R', 'encOffset_C', 'evN'};
floats = {'holdI_R', 'holdI_C', 'posTarget_R', 'posTarget_C', 'holdI_L', 'posTarget_L', 'manoTarget', ...
    'manoLastAngle', 'posStartErr_R', 'posStartErr_C', 'manoRampFrom', 'manoRampTo'};
L.isFloat = ismember(L.internals, floats);
n = numel(L.outputs);
L.col.out = 1:n;
L.col.ev  = n + (1:L.nEv);
L.col.v1  = n + L.nEv + (1:L.nEv);
L.col.v2  = n + 2 * L.nEv + (1:L.nEv);
L.col.int = n + 3 * L.nEv + (1:numel(L.internals));
L.nCols = L.col.int(end);
end
