classdef AlzonaFirmwareTxRoom < AlzonaFirmware
    %ALZONAFIRMWARETXROOM  The replica with a transmit buffer that is not always empty.
    %   FOR TESTS ONLY. AlzonaFirmware models Serial.availableForWrite() as
    %   63 (an empty 64-byte buffer: a telemetry line is never skipped unless
    %   it is longer than 61 characters). This copy lets a test choose the
    %   free room at every millisecond, to check what telemetryService()
    %   (2968-2997) does when there is NO room: a START or END line is tried
    %   again in the next pass, a data line is skipped and counted.
    %       fw = AlzonaFirmwareTxRoom(struct('P', P));
    %       fw.roomFcn = @(t_ms) 20;          % free bytes at millis() = t_ms

    properties
        roomFcn = @(t_ms) 63      % free room in the transmit buffer, bytes
    end

    methods
        function obj = AlzonaFirmwareTxRoom(varargin)
            obj@AlzonaFirmware(varargin{:});
        end

        function n = availableForWrite(obj)
            n = obj.roomFcn(obj.nowMs);
        end
    end
end
