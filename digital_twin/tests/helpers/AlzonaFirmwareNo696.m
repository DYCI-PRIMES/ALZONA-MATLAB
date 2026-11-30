classdef AlzonaFirmwareNo696 < AlzonaFirmware
    %ALZONAFIRMWARENO696  The firmware replica with ONE line taken out, for an experiment.
    %   enforceSwitches() (firmware lines 693-697) does, while TOP is pressed:
    %       694  if (m.target < 0) m.target = 0;              cut the push UP
    %       695  if (m.current < 0) outputMotor(m, 0);        ... at once
    %       696  if (m.holdI < 0 && !running) m.holdI = 0;    forget the learned lift
    %   This copy behaves exactly like AlzonaFirmware, EXCEPT that line 696
    %   is undone: holdI keeps the value it had before enforceSwitches ran.
    %   TwinScenarioTest runs both and compares the sag of the climb below
    %   its hold target after the TOP event, to see which line causes it.
    %   It is NOT the robot's firmware: only tests use it.

    methods
        function obj = AlzonaFirmwareNo696(varargin)
            obj@AlzonaFirmware(varargin{:});
        end

        function enforceSwitches(obj, k)
            m = obj.motor(k);
            running = m.posMode && ~m.posReached;        % (662) as enforceSwitches sees it
            holdBefore = m.holdI;
            top = obj.topHit();
            enforceSwitches@AlzonaFirmware(obj, k);
            % Undo only line 696 (nothing else in enforceSwitches lowers a
            % negative holdI to 0 while TOP is pressed: the BOTTOM block
            % only zeroes a positive holdI, and endMoveHere leaves it alone).
            if top && holdBefore < 0 && ~running && obj.motor(k).holdI == 0
                obj.motor(k).holdI = holdBefore;
            end
        end
    end
end
