%#group The arms' return (armsService 1201-1246)
%#parent ArmGesture
% Source of chart MATLAB functions (see arithmetic.m for how it is used).

function b = armsStopped()
%#types b=boolean
% armsStopped (1118-1120): both arms done (angle mode off, or reached).
b = (~m_posMode(LEFT) || m_posReached(LEFT)) && (~m_posMode(RIGHT) || m_posReached(RIGHT));
