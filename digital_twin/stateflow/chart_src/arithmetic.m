%#group Arduino arithmetic (numbers like on the Mega)
% Source of chart MATLAB functions for stateflow/alzona_controller.slx.
% build_alzona_controller.m copies every "function" below into the chart
% as its own MATLAB Function. This file is NOT on the MATLAB path and is
% never run by itself. "%#types" says the data type of each argument.
%
% On the Arduino Mega: "int" = 16 bits, "long" = 32 bits, "float" = 32-bit
% single precision, millis() = unsigned 32 bits. Whole numbers are kept in
% MATLAB doubles (exact up to 2^53), floats in singles.

function y = wrap16(x)
%#types x=double y=double
% Keep the low 16 bits as a signed AVR "int": 100000 -> -31072.
y = mod(x + 32768, 65536) - 32768;

function y = wrap32(x)
%#types x=double y=double
% A signed 32-bit "long", e.g. (long)(a - b) of two millis() times.
y = mod(x + 2147483648, 4294967296) - 2147483648;

function y = u32(x)
%#types x=double y=double
% "unsigned long" arithmetic (millis): the difference modulo 2^32.
y = mod(x, 4294967296);

function v = toInt(x)
%#types x=single v=double
% (int)x of a float on the Mega: cut the decimals toward zero, then keep
% the low 16 bits (avr-gcc makes a 32-bit long and keeps its low half).
% This is what makes line 827 overflow: (int)(100000.0) = -31072.
v = wrap16(double(fix(x)));

function y = iclamp(x, lo, hi)
%#types x=double lo=double hi=double y=double
% Arduino constrain() for whole numbers: ((x)<(lo)?(lo):((x)>(hi)?(hi):(x)))
if x < lo
    y = lo;
elseif x > hi
    y = hi;
else
    y = x;
end

function y = fclamp(x, lo, hi)
%#types x=single lo=single hi=single y=single
% Arduino constrain() for a float.
if x < lo
    y = lo;
elseif x > hi
    y = hi;
else
    y = x;
end

function y = fmin2(a, b)
%#types a=single b=single y=single
% Arduino min(a,b) = ((a)<(b)?(a):(b)) for floats (a tie gives b).
if a < b
    y = a;
else
    y = b;
end

function y = fmax2(a, b)
%#types a=single b=single y=single
% Arduino max(a,b) = ((a)>(b)?(a):(b)) for floats (a tie gives b).
if a > b
    y = a;
else
    y = b;
end

function y = imin2(a, b)
%#types a=double b=double y=double
% Arduino min(a,b) for whole numbers.
if a < b
    y = a;
else
    y = b;
end

function y = imax2(a, b)
%#types a=double b=double y=double
% Arduino max(a,b) for whole numbers.
if a > b
    y = a;
else
    y = b;
end
