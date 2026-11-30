function code = sf_command_code(text)
%SF_COMMAND_CODE  The number the Stateflow controller gets on its "cmd" input for a typed line.
%   C = sf_command_code()        struct of every code: C.NONE = 0, C.MANO = 1, ...
%   c = sf_command_code("mano")  the code of one typed line
%
%   The chart reads one typed line per loop pass, as a number (0 = nothing
%   typed in this pass). The commands it knows are the ones that start,
%   stop or take over the mano and the bow:
%     1 MANO   "mano"                       startSide(rightSide)
%     2 CLIMB  "climb"                      the Climb button's bow (bowAlone)
%     3 STOP   "d", "x", "stop", "home"     armsCommand('d')
%     4 ESTOP  "estop"                      cancelServoMoves + emergencyStop
%     5 CSTOP  "cs", "cstop"                the climb holds where it is
%     6 CH     "ch"                         the climb DOWN to the BOTTOM switch
%     7 RS     "rs"                         the right arm stops and goes back to 0
%   Any other line is an error: the chart does not model it.

C = struct('NONE', 0, 'MANO', 1, 'CLIMB', 2, 'STOP', 3, 'ESTOP', 4, 'CSTOP', 5, 'CH', 6, 'RS', 7);
if nargin == 0
    code = C;
    return
end
t = lower(strtrim(char(text)));
switch t
    case 'mano',                     code = C.MANO;
    case 'climb',                    code = C.CLIMB;
    case {'d', 'x', 'stop', 'home'}, code = C.STOP;
    case 'estop',                    code = C.ESTOP;
    case {'cs', 'cstop'},            code = C.CSTOP;
    case 'ch',                       code = C.CH;
    case 'rs',                       code = C.RS;
    otherwise
        error('sf_command_code:unknown', 'The Stateflow controller does not model the command "%s".', t);
end
end
