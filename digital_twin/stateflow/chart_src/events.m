%#group Printed lines -> event codes
% Source of chart MATLAB functions (see arithmetic.m for how it is used).
% The robot reports what it does with Serial.println(). The chart cannot
% print text, so every line it would print becomes an EVENT CODE (and up
% to two numbers the line shows) on the output "eventCodes" of this pass.
% The codes are listed in stateflow/sf_event_codes.m.

function emit(code, v1, v2)
%#types code=double v1=double v2=double
% One printed line: its event code, and the numbers in it (0 if none).
% evN counts every line of the pass; the first EV_MAX are kept.
evN = evN + 1;
if evN <= EV_MAX
    evCode(evN) = code;
    evV1(evN) = v1;
    evV2(evN) = v2;
end

function emitWho(base)
%#types base=double
% bowWho() (1660): the bow's lines start with "MANO: " for a mano's bow,
% "CLIMB: " for the Climb button's own bow (bowAlone). Code base = MANO,
% base + 1 = CLIMB.
if bowAlone
    emit(base + 1, 0, 0);
else
    emit(base, 0, 0);
end
