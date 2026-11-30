classdef RecordingFirmware < AlzonaFirmware
    %RECORDINGFIRMWARE  The firmware replica, unchanged, plus a recorder of every loop pass.
    %   The back-to-back test needs, for every pass of a closed-loop run, what
    %   the replica got (millis(), encoder totals, switches, the typed line)
    %   and what it gave (motor duties, servo pulses, states, printed lines,
    %   its inside). run_twin and replay_telemetry accept a subclass of the
    %   replica (option fwClass), so this class only WATCHES: loopPass()
    %   first notes the inputs, then calls AlzonaFirmware.loopPass unchanged,
    %   then notes the outputs. Nothing of the firmware logic is changed.
    %
    %   out = run_twin(struct('fwClass', "RecordingFirmware", ...));
    %   rec = out.fw.recording();               % struct, see recording()
    %   (replay_telemetry does not return its replica: RecordingFirmware.lastMade()
    %   gives the last one that was built.)

    properties (SetAccess = private)
        IN        % N x 7: t_ms encLeft encRight encClimb topPressed bottomPressed cmd
        OUT       % N x 8: dutyRight dutyClimb usD26 usD8 usD27 sidePhase manoClimb armPhase
        INT       % N x 67: the inside (sf_io_layout internals 1..67)
        LOGR      % N x 2: the first and last index in obj.log printed in this pass (last < first: none)
        nRec = 0  % passes recorded
    end

    methods
        function obj = RecordingFirmware(varargin)
            obj@AlzonaFirmware(varargin{:});
            obj.grow(60000);
            RecordingFirmware.lastMade(obj);
        end

        function act = loopPass(obj, t_ms, sens)
            % The typed line this pass reads (serialService reads every line due)
            code = 0;
            if ~isempty(obj.rxQueue)
                due = [obj.rxQueue.t_ms] <= t_ms;
                if nnz(due) > 1
                    error('RecordingFirmware:twoLines', ...
                        'Two typed lines in the pass at %d ms: the Stateflow controller reads one per pass.', t_ms);
                elseif nnz(due) == 1
                    code = sf_command_code(obj.rxQueue(due).text);
                end
            end
            encLeft = 0;
            if isfield(sens, 'encLeft'), encLeft = double(sens.encLeft); end
            n0 = numel(obj.log);
            act = loopPass@AlzonaFirmware(obj, t_ms, sens);       % the replica, unchanged
            n1 = numel(obj.log);
            k = obj.nRec + 1;
            if k > size(obj.IN, 1), obj.grow(2 * size(obj.IN, 1)); end
            obj.nRec = k;
            obj.IN(k, :) = [t_ms, encLeft, double(sens.encRight), double(sens.encClimb), ...
                double(logical(sens.topPressed)), double(logical(sens.bottomPressed)), code];
            us = [act.servoUs.d26, act.servoUs.d8, act.servoUs.d27];
            us(isnan(us)) = -1;                                     % no pulses = -1 (as the chart)
            obj.OUT(k, :) = [act.dutyRight, act.dutyClimb, us, obj.rightSide.phase, obj.manoClimb, obj.phase];
            obj.INT(k, :) = obj.inside();
            obj.LOGR(k, :) = [n0 + 1, n1];
        end

        function r = recording(obj)
            %RECORDING  The recorded passes: IN, OUT, INT, LOGR (see the properties)
            %   and log = the replica's printed lines (t_ms, text).
            n = obj.nRec;
            r = struct('IN', obj.IN(1:n, :), 'OUT', obj.OUT(1:n, :), 'INT', obj.INT(1:n, :), ...
                'LOGR', obj.LOGR(1:n, :), 'log', {{obj.log.text}}, 'fwId', obj.fwId, ...
                'fixClimbOverflow', logical(obj.opts.fixClimbOverflow));
        end
    end

    methods (Access = private)
        function grow(obj, n)
            m = size(obj.IN, 1);
            obj.IN(m + 1:n, 7) = 0;
            obj.OUT(m + 1:n, 8) = 0;
            obj.INT(m + 1:n, 67) = 0;
            obj.LOGR(m + 1:n, 2) = 0;
        end

        function v = inside(obj)
            % The same 67 values, in the same order, as the chart's output
            % "internals" (sf_io_layout), read from the replica's properties.
            L = obj.LEFT;  R = obj.RIGHT;  C = obj.CLIMB;
            m = obj.motor;
            s = obj.manoServos;
            d = @double;
            v = [d(m(R).holdI), d(m(C).holdI), d(m(R).posTarget), d(m(C).posTarget), ...
                 d(m(L).holdI), d(m(L).posTarget), ...
                 m(L).current, m(R).current, m(C).current, m(L).target, m(R).target, m(C).target, ...
                 d(m(L).posMode), d(m(R).posMode), d(m(C).posMode), ...
                 d(m(L).posReached), d(m(R).posReached), d(m(C).posReached), ...
                 obj.climbRunDir, d(obj.bowAlone), d(obj.manoRamping), ...
                 obj.topSamples, obj.bottomSamples, d(obj.climbOnBottom), ...
                 s(1).pos, s(2).pos, s(3).pos, s(1).target, s(2).target, s(3).target, ...
                 d(obj.manoTarget), obj.readCount(R), obj.readCount(C), ...
                 m(R).silentSince, m(C).silentSince, m(R).maxSinceMs, m(C).maxSinceMs, ...
                 obj.cProgCount, obj.cProgMs, obj.rateAt, obj.rateCount, obj.rateRun, obj.lastRampMs, ...
                 m(R).lastMoveMs, m(C).lastMoveMs, m(R).moveStartCount, m(C).moveStartCount, ...
                 m(R).moveStartOut, m(C).moveStartOut, ...
                 obj.manoClimbAt, d(obj.manoLastAngle), obj.manoLastMoveMs, ...
                 d(m(R).posStartErr), d(m(C).posStartErr), m(R).lastCount, m(C).lastCount, ...
                 m(R).posMaxSpeed, m(C).posMaxSpeed, obj.rightSide.mark, ...
                 d(obj.manoRampFrom), d(obj.manoRampTo), obj.manoSweepAt, obj.manoBackAt, ...
                 d(m(R).atLimit), d(m(C).atLimit), obj.encOffset(R), obj.encOffset(C)];
        end
    end

    methods (Static)
        function r = lastMade(obj)
            %LASTMADE  The last RecordingFirmware built (for replay_telemetry,
            %   which does not return its replica).
            persistent last
            if nargin == 1, last = obj; end
            r = last;
        end
    end
end
