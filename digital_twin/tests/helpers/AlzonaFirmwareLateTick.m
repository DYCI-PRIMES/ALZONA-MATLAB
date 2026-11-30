classdef AlzonaFirmwareLateTick < AlzonaFirmware
    %ALZONAFIRMWARELATETICK  The replica where millis() moves on by 1 ms DURING chosen loop passes.
    %   FOR TESTS ONLY. On the robot, loop() reads millis() once at its
    %   start (now, 2282fbf3 line 3017) and gives that to serialService,
    %   manoClimbService and telemetryService. But updateArmMotors (969) and
    %   updatePosition (807) call millis() AGAIN. If the millisecond changes
    %   between the two reads, the 10 ms motor tick runs at now + 1 while the
    %   telemetry of that pass still says now. AlzonaFirmware gives every
    %   millis() of a pass the same value (a real pass takes well under 1 ms,
    %   so this is rare); this copy lets a test choose passes where every
    %   millis() call reads one more than the pass's now.
    %       fw = AlzonaFirmwareLateTick(struct('P', P));
    %       fw.lateAt = 2928;          % the pass at millis() 2928: millis() reads 2929
    %       fw.setLate(2928);          % the same, usable in an anonymous function
    %   (replay_telemetry's options fwClass / fwSetup use it: TelemetryReplayTest.)

    properties
        lateAt = zeros(1, 0)      % the passes (their loop "now", ms) in which millis() reads now + 1
    end

    methods
        function obj = AlzonaFirmwareLateTick(varargin)
            obj@AlzonaFirmware(varargin{:});
        end

        function t = millis(obj)
            t = obj.nowMs + double(any(obj.nowMs == obj.lateAt));
        end

        function setLate(obj, t)
            % fw.setLate(t): the passes at millis() t (a vector) read t + 1
            % (for an anonymous function, which cannot assign a property)
            obj.lateAt = t;
        end
    end
end
