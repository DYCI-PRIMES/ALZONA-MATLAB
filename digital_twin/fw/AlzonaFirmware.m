classdef AlzonaFirmware < handle
    %ALZONAFIRMWARE  The robot's Arduino program, copied 1:1 into MATLAB.
    %
    %   This is the "firmware replica" of the ALZONA digital twin. It does
    %   what the Arduino Mega program
    %       alzona-final/arduino/wro_puertorico/wro_puertorico.ino
    %   does for:
    %     * the RIGHT ARM motor (shoulder) during the "mano" greeting
    %     * the three mano servos: elbow D26, wrist D8, D27 below the shoulder
    %     * the CLIMB motor (bow) and its limit switches TOP D15 / BOTTOM D14
    %     * the serial commands that start and stop them (mano, climb, ch,
    %       cs/cstop, d/x/stop/home, estop, ls/rs, cspeed, ...)
    %   Function names are the firmware's names.
    %
    %   WHICH FIRMWARE (fw_versions.m)
    %     The team changes the .ino often, so the twin runs only PINNED
    %     copies (spec/firmware/wro_puertorico_<id>.ino), each known by its
    %     SHA-256. The default is 2282fbf3, the version the robot runs since
    %     27 Nov 2026 14:22 (fw_versions('default')). What differs between
    %     the versions (each one is a column of fw_versions, and fw_params
    %     finds the same in the .ino text; the two must agree):
    %       bow         "hold" (a028a41b, fab7a083, 26 Nov): "climb" runs UP to
    %                   TOP and HOLDS. "bow" (27 Nov, dc737298 on): "climb" runs
    %                   the mano's bow on its own (bowAlone): UP to TOP, 3 s,
    %                   DOWN to BOTTOM, motor off.
    %       speedLimit  the yuko's speed limit (the climb's push eases off when
    %                   it is faster than C_MAX_DEG_S): "none" (up to dc737298),
    %                   "up" (4fae5dc7, 19f75294: runs UP only, 28 deg/s),
    %                   "updown" (70f999cd on: UP and DOWN, 20 deg/s)
    %       powerCap    the climb's power cap: "none" (up to 70f999cd),
    %                   "cap" (0079d570), "capUp" (2282fbf3), "capHold" (7057ae73)
    %       telemetry   the "T,..." lines for the twin (19f75294 on)
    %     The numbers (gear 54.83, 20 deg/s, 60 s, climbReturnSpeed 30, ...)
    %     are always read from the pinned .ino by fw_params.
    %   LINE NUMBERS in the comments, e.g. "(827)", are those of the default
    %   copy spec/firmware/wro_puertorico_2282fbf3.ino. Up to line 831 every
    %   pinned version has the same numbers; the climb law (832-920) and the
    %   telemetry (2943-2998) only exist in the newer ones. Lines that exist
    %   only in an older or newer version say so, e.g. "fab7a083 line ...".
    %   (spec/firmware_spec.md was written from fab7a083: up to line 1566 the
    %   numbers are the same, after it dc737298 is 6 to 32 lines further on
    %   and 2282fbf3 another 88 (144 after line 2854).)
    %
    %   HOW TO USE IT - one call per millisecond:
    %       fw = AlzonaFirmware();                          % the robot as it is today
    %       fw = AlzonaFirmware(struct('fixClimbOverflow', true));   % with the line-827 fix
    %       fw = AlzonaFirmware(struct('fwVersion', "dc737298"));    % the first bow firmware
    %       fw = AlzonaFirmware(struct('fwVersion', "fab7a083"));    % the 26 Nov firmware
    %       fw.command(1000, "mano");                       % type "mano" at t = 1000 ms
    %       for t = 0:40000
    %           act  = fw.loopPass(t, sens);                % one pass of loop()
    %           sens = myPlant(act);                        % motors/servos -> encoders/switches
    %       end
    %       fw.logTable()                                   % everything Serial.println printed
    %       fw.telemetryTable()                             % the "T,..." lines (19f75294 on)
    %
    %   act  (firmware -> plant), each pass:
    %       act.dutyRight, act.dutyClimb   -100..100 %: what the BTS7960 sees,
    %                                      after the motor-invert flag; + = RPWM pin
    %       act.servoUs.d26 / .d8 / .d27   servo pulse in microseconds (NaN = not attached)
    %   sens (plant -> firmware), each pass:
    %       sens.encRight, sens.encClimb   raw encoder counts, as the Timer2 interrupt
    %                                      adds them up since power-on (before encInvert)
    %       sens.topPressed, sens.bottomPressed   true = switch closed (pin LOW)
    %       sens.encLeft (optional)        the left arm is not in the twin; 0 if missing
    %
    %   NUMBERS LIKE ON THE ARDUINO MEGA
    %     float          -> single()   (32 bits on the Mega; "double" too)
    %     int            -> 16 bits:   (int)x cuts the decimals (fix) and keeps
    %                                  the low 16 bits (wrap16): 100000 -> -31072
    %     long           -> 32 bits
    %     unsigned long  -> millis() times, 32 bits, differences taken mod 2^32
    %   constrain(), min(), max() are the Arduino macros (first test wins).
    %
    %   TIME
    %     millis() is the t_ms of the pass. Everything inside one pass sees
    %     the same millis() (a real pass takes well under 1 ms). The motor
    %     law runs when millis() - lastRampMs >= 10 (970), as on the robot.

    % =================================================================
    properties (Constant)
        LEFT  = 1   % index of leftMotor  in obj.motor (encoder id 0)
        RIGHT = 2   % index of rightMotor in obj.motor (encoder id 1)
        CLIMB = 3   % index of climbMotor in obj.motor (encoder id 2)

        % enum SidePhase (118). The constructor checks them against the .ino.
        S_IDLE       = 0
        S_ELBOW_UP   = 1
        S_ARM_UP     = 2
        S_TOP_PAUSE  = 3
        S_ELBOW_DOWN = 4
        S_ARM_SETTLE = 5
        S_SERVO_UP   = 6
        S_WRIST_TURN = 7
        S_WRIST_BACK = 8
        S_SERVO_BACK = 9
        S_ARM_DOWN   = 10
        S_CLIMB_WAIT = 11

        % enum ArmPhase (116): the "u" gesture and the return after "d"
        A_IDLE       = 0
        A_LEFT_UP    = 1
        A_HOLD_LEFT  = 2
        A_RIGHT_UP   = 3
        A_HOLD_RIGHT = 4
        A_RETURNING  = 5

        % mano climb states (1648)
        MC_IDLE     = 0
        MC_UP       = 1
        MC_TOP_WAIT = 2
        MC_DOWN     = 3

        % The proposed fix of finding_climb_speed_overflow.md:
        %   int spd = (int)min(aerr * POS_KP, 100.0f);
        % (not in the .ino yet, so it lives here)
        FIX_SPD_CAP = single(100)

        % Serial.availableForWrite() (telPrint, 2963) when the Mega's 64-byte
        % transmit buffer is EMPTY: SERIAL_TX_BUFFER_SIZE - 1 = 63 (Arduino AVR
        % core, HardwareSerial). The twin does not model the buffer filling
        % up (its passes take no time, and a println that waits for room is
        % not modelled either), so it always has this much room: a T line is
        % only skipped when it is longer than 61 characters (+ CR LF).
        SERIAL_TX_ROOM = 63
    end

    % =================================================================
    properties
        P        % every constant, read from the .ino by fw_params()
        opts     % the options given to the constructor

        % ---- the three REV motors: struct Motor (139-170), tables 532-537
        motor    % 1x3 struct array: (1) leftMotor, (2) rightMotor, (3) climbMotor

        % ---- encoders (475) and switches (614-615)
        encRaw    = [0 0 0]   % latest raw count from the plant, per encoder
        encOffset = [0 0 0]   % encCount[id] = encRaw + encOffset (the firmware can zero it)
        topIn     = false     % digitalRead(LIMIT_TOP_PIN) == LOW in this pass
        bottomIn  = false     % digitalRead(LIMIT_BOTTOM_PIN) == LOW in this pass

        nowMs     = 0         % millis() of the pass being run

        % ---- globals of the arms + climb section
        armDriversOn   = false     % (539) EN pins of the three BTS7960
        lastRampMs     = 0         % (540) last 10 ms motor tick
        climbRunDir    = 0         % (605) -1 run UP to TOP, +1 run DOWN to BOTTOM, 0 none
        topSamples     = 0         % (606) 10 ms samples with TOP pressed (uint8)
        bottomSamples  = 0         % (606) same for BOTTOM
        climbOnBottom  = false     % (609) BOTTOM confirmed at the real bottom
        cProgCount     = 0         % (610) climb count at the last real progress
        cProgMs        = 0         % (611) ... and when
        topWasHit      = false     % (599) written, never read
        bottomWasHit   = false     % (600) written, never read
        leftHoldPaused = false     % (765) hifive only
        pwmDuty        = zeros(1, 6)  % (469) soft-PWM duty per channel, uint8

        % global variables a serial command can change
        defaultSpeed       % (353) "speed <n>"
        returnSpeed        % (354) "rspeed <n>"
        rampStep           % (355) % per 10 ms tick
        climbSpeed         % (377) "cspeed <n>"
        climbReturnSpeed   % (378) "crspeed <n>"
        limitsOn           % (369)
        speedSet           % (254) feet speed, only for the "Speed set:" print

        % ---- "u" gesture / return after "d" (1114-1116)
        phase = 0          % ArmPhase
        mark  = 0
        done  = 0

        % ---- mano (right side) and its servos
        rightSide          % struct: phase (SidePhase), mark (uint32)  (1805)
        leftSidePhase = 0  % leftSide.phase: always S_IDLE (the high five is not in the twin)
        manoServos         % 1x3 struct: servoName, pin, rest, up, pos, target (1680-1685)
        ELBOW              % MATLAB index of the elbow in manoServos (MANO_ELBOW + 1)
        D27                % ... of the servo below the shoulder   (MANO_D27 + 1)
        WRIST              % ... of the wrist                       (MANO_WRIST + 1)
        manoSweepAt   = 0  % (1692) last 25 ms sweep step
        manoBackAt    = 0  % (1693) last 60 ms sweep step
        manoRampFrom  = single(0)   % (1735) the ramp: from ...
        manoRampTo    = single(0)   %        ... to
        manoRampRate  = single(0)   %        deg/s
        manoLastAngle = single(0)   %        last angle that counted as progress
        manoTarget    = single(0)   % (1737) the sliding target
        manoRampAt     = 0          % (1736) ramp start time
        manoLastMoveMs = 0          %        time of the last 1 deg of progress
        manoTickAt     = 0          %        last pass that advanced the target
        manoRamping    = false      % (1738)
        manoClimb      = 0          % (1653) MC_IDLE / MC_UP / MC_TOP_WAIT / MC_DOWN
        manoClimbAt    = 0          % (1654)

        % ---- Servo objects (1437-1438, 1595, 1677-1678)
        servo              % struct of the 5 Servo objects: pin, minUs, maxUs, attached, angle, usSet

        % ---- the Climb button's bow (1654-1660; dc737298 lines 1566-1572)
        bowAlone       = false      % (1659) the bow running now is the button's, not a mano's

        % ---- the yuko's speed limit (855-857): three "static" variables
        % inside updatePosition(). Like every static they are set to 0 once,
        % at power-on, and keep their value from one call to the next. Only
        % the climb motor uses them (4fae5dc7 and 19f75294: only on its runs UP).
        rateAt    = 0               % (855) uint32_t: start of the current timing window
        rateCount = 0               % (856) long: the climb's count then
        rateRun   = 0               % (857) long: moveStartCount of the move being timed

        % ---- telemetry for the twin (2943-2997, 19f75294 and newer)
        telStart   = 0              % (2957) uint32_t: millis() of the run's START line
        telAt      = 0              % (2958) uint32_t: millis() of the last sample
        telOn      = false          % (2959) a START line was printed, no END line yet
        telSkipped = 0              % (2960) uint16_t: samples not printed (no room)
        telemetry                   % every "T,..." line: struct array t_ms, text.
                                    % NOT in obj.log: robot_link.py files the T lines
                                    % in static/telemetry.csv only, not in arduino.log

        % ---- serial
        rxQueue            % typed lines not read yet: struct array t_ms, text
        log                % everything printed: struct array t_ms, text (one per println)
        notes              % twin-only remarks (NOT printed by the robot): t_ms, text
        setupDone = false  % setup() has run

        % ---- which firmware this replica runs (fw_versions.m)
        fwId    = ""       % e.g. "2282fbf3"
        hasBow  = true     % true = the 27 Nov "bow" logic, false = the 26 Nov "hold" logic
        speedLimit   = "updown"   % the yuko's speed limit: "none", "up" or "updown" (see the top)
        powerCap     = "capUp"    % the climb's power cap: "none", "cap", "capUp" or "capHold"
        hasTelemetry = true       % true = telemetryService() is in loop() (3029)
    end

    properties (Dependent)
        leftMotor          % obj.motor(1), for reading
        rightMotor         % obj.motor(2)
        climbMotor         % obj.motor(3)
    end

    properties (Access = private)
        txLine = ''        % Serial.print text waiting for the println that ends its line
        muted  = false     % true while setup() runs with logSetup = false
        pinServo           % which Servo object drives pin 26 / 8 / 27
    end

    % =================================================================
    %  PUBLIC INTERFACE
    % =================================================================
    methods
        function obj = AlzonaFirmware(varargin)
            %ALZONAFIRMWARE  Build the firmware at power-on.
            %   fw = AlzonaFirmware()
            %   fw = AlzonaFirmware(opts)            opts is a struct
            %   fw = AlzonaFirmware('name', value, ...)
            %   Options:
            %     fixClimbOverflow  false = bit-exact robot (line 827 wraps to 16 bits)
            %                       true  = the proposed fix: (int)min(aerr*POS_KP, 100)
            %     fwVersion         which pinned firmware (fw_versions.m): "" = the
            %                       default 2282fbf3 (the robot since 27 Nov 14:22),
            %                       e.g. "7057ae73", "0079d570", "70f999cd", "19f75294",
            %                       "4fae5dc7", "dc737298" (27 Nov), "fab7a083" or
            %                       "a028a41b" (26 Nov), or "live" = the .ino in
            %                       alzona-final as it is now
            %     inoFile           read the constants from this .ino file instead
            %     allowOtherIno     false = stop with an error when the .ino is not a
            %                       version the replica models (fw_versions.m).
            %                       true  = run it anyway, with the logic its text
            %                       suggests, and leave a twin note saying so
            %     logSetup          true  = put setup()'s boot text into obj.log
            %     P                 constants already read by fw_params (saves time)
            o = struct('fixClimbOverflow', false, 'fwVersion', "", 'inoFile', '', ...
                'allowOtherIno', false, 'logSetup', true, 'P', []);
            if nargin == 1 && isstruct(varargin{1})
                given = varargin{1};
            elseif nargin == 0
                given = struct();
            else
                given = struct();
                for i = 1:2:numel(varargin)
                    given.(char(varargin{i})) = varargin{i + 1};
                end
            end
            f = fieldnames(given);
            for i = 1:numel(f)
                if ~isfield(o, f{i})
                    error('AlzonaFirmware:badOption', 'Unknown option "%s".', f{i});
                end
                o.(f{i}) = given.(f{i});
            end
            obj.opts = o;
            if ~isempty(o.P)
                obj.P = o.P;
            elseif ~isempty(o.inoFile)
                obj.P = fw_params(o.inoFile);
            else
                obj.P = fw_params(o.fwVersion);      % "" = the pinned default
            end
            obj.checkEnums();
            obj.powerOn();
            obj.chooseLogic();                       % after powerOn: it may leave a twin note
        end

        function act = loopPass(obj, t_ms, sens)
            %LOOPPASS  One pass of loop() (3013-3030) at millis() = t_ms.
            %   sens: encRight, encClimb, topPressed, bottomPressed (see above).
            %   The first call also runs setup() (2999-3011).
            obj.nowMs = t_ms;
            obj.readInputs(sens);
            if ~obj.setupDone
                obj.setup();
            end
            % 1. head.run(): the head is not in the twin
            now = t_ms;                        % uint32_t now = millis();      (3017)
            obj.serialService(now);            % typed commands run here       (3020)
            % feetService(now): the feet are not in the twin                  (3021)
            obj.updateArmMotors();             % every 10 ms: the motor law    (3022)
            obj.armsService(now);              %                               (3023)
            obj.climbService();                %                               (3024)
            obj.manoClimbService(now);         % after climbService()          (3025)
            obj.servosService(now);            % -> sideService(rightSide)     (3026)
            % headShakeService / headService: not in the twin                 (3027-3028)
            if obj.hasTelemetry
                obj.telemetryService(now);     % last in loop() (19f75294 on)  (3029)
            end
            act = obj.outputs();
        end

        function command(obj, t_ms, line)
            %COMMAND  Type a line into the serial port at t_ms (like the
            %   Serial Monitor or the robot's website). The Arduino reads it in
            %   serialService() at the start of the first loop pass at or after
            %   t_ms (2927-2936) and runs it with runLine(). So call command()
            %   BEFORE loopPass(t_ms) to have it run in that pass; if the pass
            %   at t_ms has already run, it runs in the next one. Each line
            %   counts as ended by '\n' (only 31 characters fit in lineBuf).
            %   Several lines can be given separated by newlines.
            parts = regexp(char(line), '\n', 'split');
            if numel(parts) > 1 && isempty(parts{end}), parts(end) = []; end
            for i = 1:numel(parts)
                obj.rxQueue(end + 1) = struct('t_ms', t_ms, 'text', parts{i});
            end
        end

        function T = logTable(obj)
            %LOGTABLE  The printed lines as a table (t_ms, text).
            if isempty(obj.log)
                T = table(zeros(0, 1), strings(0, 1), 'VariableNames', {'t_ms', 'text'});
            else
                T = table([obj.log.t_ms]', string({obj.log.text})', 'VariableNames', {'t_ms', 'text'});
            end
        end

        function L = logLines(obj)
            %LOGLINES  The printed lines as a cell array of text.
            L = {obj.log.text};
        end

        function T = telemetryTable(obj)
            %TELEMETRYTABLE  The "T,..." lines the firmware printed (telemetryService, 2968-2997).
            %   One row per line: t_ms (millis() of the pass), kind ("START",
            %   "DATA" or "END"), text (the exact line), then the fields of
            %   field layout 1 (2946), NaN on START/END rows:
            %     ms           ms since START
            %     armCnt       readCount(rightMotor), encoder counts
            %     armOut       rightMotor.current, %
            %     armGoal10    (long)(rightMotor.posTarget * 10), deg x10
            %     armHoldI10   (int)(rightMotor.holdI * 10), % x10
            %     climbCnt     readCount(climbMotor), encoder counts
            %     climbOut     climbMotor.current, %
            %     climbHoldI10 (int)(climbMotor.holdI * 10), % x10
            %     sw           TOP 1 + BOTTOM 2
            %     phase        rightSide.phase,  mc = manoClimb
            %     elbow, wrist manoServos[MANO_ELBOW].pos, manoServos[MANO_WRIST].pos
            %   layout (START rows: the 1 of "T,START,1"), skipped (END rows).
            %   The same table can be made from the robot's telemetry.csv with
            %   AlzonaFirmware.parseTelemetry(lines).
            if isempty(obj.telemetry)
                T = AlzonaFirmware.parseTelemetry(strings(0, 1), zeros(0, 1));
            else
                T = AlzonaFirmware.parseTelemetry(string({obj.telemetry.text})', [obj.telemetry.t_ms]');
            end
        end

        function spd = positionSpeed(obj, aerr, posMaxSpeed)
            %POSITIONSPEED  Lines 827-828 of updatePosition():
            %     int spd = (int)(aerr * POS_KP);
            %     spd = constrain(spd, POS_MIN_SPEED, m.posMaxSpeed);
            %   On the Mega "int" is 16 bits. avr-gcc converts the float to a
            %   32-bit long (__fixsfsi) and keeps only the low 16 bits, so
            %   100000 becomes -31072 and constrain() gives 5 (POS_MIN_SPEED).
            %   With opts.fixClimbOverflow the fixed line is used instead:
            %     int spd = (int)min(aerr * POS_KP, 100.0f);
            x = single(aerr) * obj.P.POS_KP;
            if obj.opts.fixClimbOverflow
                if x < obj.FIX_SPD_CAP, y = x; else, y = obj.FIX_SPD_CAP; end   % Arduino min()
                spd = castInt(y);
            else
                spd = castInt(x);
            end
            spd = iconstrain(spd, obj.P.POS_MIN_SPEED, posMaxSpeed);
        end

        function m = get.leftMotor(obj),  m = obj.motor(obj.LEFT);  end
        function m = get.rightMotor(obj), m = obj.motor(obj.RIGHT); end
        function m = get.climbMotor(obj), m = obj.motor(obj.CLIMB); end
    end

    % =================================================================
    %  STATIC HELPERS (Arduino library behaviour)
    % =================================================================
    methods (Static)
        function s = printFloat(number, digits)
            %PRINTFLOAT  Serial.print(x, digits): Print::printFloat of the
            %   Arduino AVR core, done in 32-bit float like on the Mega.
            number = single(number);
            if isnan(number), s = 'nan'; return; end
            if isinf(number), s = 'inf'; return; end
            if number > single(4294967040.0) || number < single(-4294967040.0)
                s = 'ovf'; return
            end
            s = '';
            if number < 0                         % -0.0 is not < 0: prints "0.0"
                s = '-';
                number = -number;
            end
            rounding = single(0.5);               % round correctly: 1.999 -> "2.00"
            for i = 1:digits
                rounding = rounding / single(10);
            end
            number = number + rounding;
            intPart = floor(double(number));      % (unsigned long)number
            remainder = number - single(intPart);
            s = [s sprintf('%d', intPart)];
            if digits > 0, s = [s '.']; end
            for i = 1:digits
                remainder = remainder * single(10);
                toPrint = floor(double(remainder));   % (unsigned int)remainder
                s = [s sprintf('%d', toPrint)]; %#ok<AGROW>
                remainder = remainder - single(toPrint);
            end
        end

        function us = servoPulseUs(value, minUs, maxUs)
            %SERVOPULSEUS  The pulse Servo::write(value) sets, in microseconds
            %   (Arduino Servo library, avr/Servo.cpp), for a servo attached
            %   with attach(pin, minUs, maxUs). attach(pin) means 544 / 2400.
            %   Values below 544 are angles: clamped to 0..180, then
            %   map(value, 0, 180, min, max) with whole-number division.
            %   (The library stores it as ticks = 2*(us - 2) and adds the 2 us
            %   TRIM back when it sends it, so the pulse is this value.)
            libMin = 544;  libMax = 2400;                    % MIN/MAX_PULSE_WIDTH (Servo.h)
            if nargin < 2, minUs = libMin; end
            if nargin < 3, maxUs = libMax; end
            % attach() stores (MIN_PULSE_WIDTH - min)/4 in an int8: so the
            % real limits are rounded to steps of 4 us.
            sMin = libMin - fix((libMin - minUs) / 4) * 4;   % SERVO_MIN()
            sMax = libMax - fix((libMax - maxUs) / 4) * 4;   % SERVO_MAX()
            if value < libMin
                value = min(max(value, 0), 180);
                value = fix((value - 0) * (sMax - sMin) / (180 - 0)) + sMin;   % map()
            end
            us = min(max(value, sMin), sMax);                % writeMicroseconds() clamp
        end

        function names = telemetryFields()
            %TELEMETRYFIELDS  The fields of a "T,..." data line, field layout 1 (2946).
            names = {'ms', 'armCnt', 'armOut', 'armGoal10', 'armHoldI10', 'climbCnt', ...
                     'climbOut', 'climbHoldI10', 'sw', 'phase', 'mc', 'elbow', 'wrist'};
        end

        function T = parseTelemetry(lines, t)
            %PARSETELEMETRY  Telemetry lines -> a table (see telemetryTable).
            %   T = AlzonaFirmware.parseTelemetry(lines, t)
            %   lines  the lines as the firmware prints them ("T,START,1",
            %          "T,50,0,...", "T,END,0") or as robot_link.py files them in
            %          static/telemetry.csv after its pc_time column (no "T,")
            %   t      a time for each line (the twin: t_ms of the pass; the
            %          robot: pc_time of telemetry.csv). Optional.
            %   The table: t, kind ("START"/"DATA"/"END"), text, the 13 fields of
            %   telemetryFields() (NaN on START/END), layout (START), skipped (END).
            lines = string(lines(:));
            n = numel(lines);
            if nargin < 2 || isempty(t), t = NaN(n, 1); end
            names = AlzonaFirmware.telemetryFields();
            X = NaN(n, numel(names));
            kind = strings(n, 1);  layout = NaN(n, 1);  skipped = NaN(n, 1);
            for i = 1:n
                s = lines(i);
                if startsWith(s, "T,"), s = extractAfter(s, 2); end
                parts = split(s, ",");
                switch parts(1)
                    case "START"
                        kind(i) = "START";
                        layout(i) = str2double(parts(2));
                    case "END"
                        kind(i) = "END";
                        skipped(i) = str2double(parts(2));
                    otherwise
                        kind(i) = "DATA";
                        v = str2double(parts(:)).';
                        m = min(numel(v), numel(names));
                        X(i, 1:m) = v(1:m);
                end
            end
            T = [table(double(t(:)), kind, lines, 'VariableNames', {'t', 'kind', 'text'}), ...
                 array2table(X, 'VariableNames', names), table(layout, skipped)];
        end
    end

    % =================================================================
    %  POWER-ON, SETUP, INPUTS, OUTPUTS
    % =================================================================
    methods
        function chooseLogic(obj)
            % Which firmware is this? Only versions with a pinned, checked copy
            % run without complaint (fw_versions.m). Anything else is an error,
            % because the MATLAB logic below could be older than the .ino.
            P = obj.P;
            obj.fwId = string(P.fwId);
            if strlength(obj.fwId) > 0
                row = fw_versions(obj.fwId);
            else
                row = [];
            end
            if ~isempty(row) && row.supported
                obj.hasBow       = row.bow;
                obj.speedLimit   = row.speedLimit;
                obj.powerCap     = row.powerCap;
                obj.hasTelemetry = row.telemetry;
                % The table and the text must agree (fw_params reads the text)
                if obj.hasBow ~= P.textHasBow
                    error('AlzonaFirmware:versionTable', ...
                        'fw_versions says %s has bow = %d, but its text says %d.', row.id, row.bow, P.textHasBow);
                end
                if obj.speedLimit ~= P.textSpeedLimit || obj.powerCap ~= P.textPowerCap || ...
                        obj.hasTelemetry ~= P.textTelemetry
                    error('AlzonaFirmware:versionTable', ...
                        ['fw_versions says %s has speedLimit "%s", powerCap "%s", telemetry %d, ', ...
                         'but its text says "%s", "%s", %d.'], row.id, row.speedLimit, row.powerCap, ...
                        row.telemetry, P.textSpeedLimit, P.textPowerCap, P.textTelemetry);
                end
                return
            end
            % Not a version the replica models.
            if strlength(obj.fwId) > 0, what = "version " + obj.fwId; else, what = "an unknown version"; end
            msg = sprintf(['The firmware %s (sha256 %s...) is %s, which the replica does not model. ', ...
                'Use a pinned version (fw_versions.m), or pass allowOtherIno = true to run it anyway.'], ...
                P.file, extractBefore(string(P.sha256), 17), what);
            if ~obj.opts.allowOtherIno
                error('AlzonaFirmware:unknownFirmware', '%s', msg);
            end
            obj.hasBow       = P.textHasBow;         % the best guess from its text
            obj.speedLimit   = P.textSpeedLimit;
            obj.powerCap     = P.textPowerCap;
            obj.hasTelemetry = P.textTelemetry;
            if obj.hasBow, logic = 'bow'; else, logic = 'hold'; end
            obj.twinNote(sprintf(['UNCHECKED FIRMWARE: %s Run with the "%s" logic of the replica, ', ...
                'speed limit "%s", power cap "%s", telemetry %d.'], msg, logic, obj.speedLimit, ...
                obj.powerCap, obj.hasTelemetry));
        end

        function checkEnums(obj)
            % The SidePhase / ArmPhase / MC_ numbers above must match the .ino.
            P = obj.P;
            names = fieldnames(P.SidePhase);
            for i = 1:numel(names)
                if ~isprop(obj, names{i}) || obj.(names{i}) ~= P.SidePhase.(names{i})
                    error('AlzonaFirmware:enum', 'SidePhase %s changed in the .ino.', names{i});
                end
            end
            names = fieldnames(P.ArmPhase);
            for i = 1:numel(names)
                if ~isprop(obj, names{i}) || obj.(names{i}) ~= P.ArmPhase.(names{i})
                    error('AlzonaFirmware:enum', 'ArmPhase %s changed in the .ino.', names{i});
                end
            end
            if P.MC_IDLE ~= obj.MC_IDLE || P.MC_UP ~= obj.MC_UP || ...
                    P.MC_TOP_WAIT ~= obj.MC_TOP_WAIT || P.MC_DOWN ~= obj.MC_DOWN
                error('AlzonaFirmware:enum', 'The MC_ states changed in the .ino.');
            end
        end

        function powerOn(obj)
            % Every global as the compiler sets it before setup() runs.
            P = obj.P;
            rows = {P.motor.left, P.motor.right, P.motor.climb};
            for k = 1:3
                d = rows{k};
                m = struct( ...                       % struct Motor (139-170), in that order
                    'name', d.name, 'letter', d.letter, 'id', d.id, ...
                    'chFwd', d.chFwd, 'chRev', d.chRev, ...
                    'invert', d.invert, 'encInvert', d.encInvert, ...
                    'countsPerDeg', single(d.countsPerDeg), ...
                    'minDeg', single(d.minDeg), 'maxDeg', single(d.maxDeg), ...
                    'current', 0, 'target', 0, ...    % int: output now / where the ramp heads
                    'timed', false, 'endMs', 0, ...
                    'posMode', false, 'posReached', false, ...
                    'posTarget', single(0), 'posMaxSpeed', 0, 'posStartErr', single(0), ...
                    'lastCount', 0, 'lastMoveMs', 0, 'atLimit', false, ...
                    'holdI', single(0), 'maxSinceMs', 0, ...
                    'moveStartCount', 0, 'silentSince', 0, 'moveStartOut', 0);
                if k == 1, obj.motor = m; else, obj.motor(k) = m; end
            end
            obj.encRaw = [0 0 0];  obj.encOffset = [0 0 0];
            obj.defaultSpeed     = P.defaultSpeed;
            obj.returnSpeed      = P.returnSpeed;
            obj.rampStep         = P.rampStep;
            obj.climbSpeed       = P.climbSpeed;
            obj.climbReturnSpeed = P.climbReturnSpeed;
            obj.limitsOn         = P.limitsOn;
            obj.speedSet         = P.speedSet;
            obj.phase = obj.A_IDLE;  obj.mark = 0;  obj.done = 0;
            obj.manoClimb = obj.MC_IDLE;  obj.manoClimbAt = 0;  obj.bowAlone = false;   % (1653-1659)
            obj.rightSide = struct('phase', obj.S_IDLE, 'mark', 0);
            obj.leftSidePhase = obj.S_IDLE;
            obj.ELBOW = P.MANO_ELBOW + 1;
            obj.D27   = P.MANO_D27 + 1;
            obj.WRIST = P.MANO_WRIST + 1;
            for i = 1:numel(P.manoServos)
                s = P.manoServos(i);
                ms = struct('servoName', s.servoName, 'pin', s.pin, 'rest', s.rest, 'up', s.up, ...
                            'pos', 0, 'target', 0);             % pos/target start at 0 (1680)
                if i == 1, obj.manoServos = ms; else, obj.manoServos(i) = ms; end
            end
            names = fieldnames(P.servoObj);
            obj.servo = struct();
            for i = 1:numel(names)
                so = P.servoObj.(names{i});
                obj.servo.(names{i}) = struct('pin', so.pin, 'minUs', so.minUs, 'maxUs', so.maxUs, ...
                    'attached', false, 'angle', NaN, 'usSet', P.SERVO_LIB_DEFAULT_PULSE);
            end
            obj.pinServo = struct('d26', '', 'd8', '', 'd27', '');
            for i = 1:numel(names)
                key = sprintf('d%d', obj.servo.(names{i}).pin);
                if isfield(obj.pinServo, key), obj.pinServo.(key) = names{i}; end
            end
            obj.rateAt = 0;  obj.rateCount = 0;  obj.rateRun = 0;          % statics (855-857)
            obj.telStart = 0;  obj.telAt = 0;  obj.telOn = false;  obj.telSkipped = 0;   % (2957-2960)
            obj.rxQueue   = struct('t_ms', {}, 'text', {});
            obj.log       = struct('t_ms', {}, 'text', {});
            obj.notes     = struct('t_ms', {}, 'text', {});
            obj.telemetry = struct('t_ms', {}, 'text', {});
        end

        function setup(obj)
            % setup() (2999-3011), run once before the first loop().
            P = obj.P;
            obj.setupDone = true;
            obj.muted = ~obj.opts.logSetup;
            % At power-on encCount[] = 0 wherever the motors are (475):
            % "where they are now = 0 deg".
            obj.encOffset = -obj.encRaw;
            obj.serialPrintln('');                                    % Serial.println();  (3001)
            % feetSetup(): the feet are not in the twin                 (3003)
            % armsSetup() (1181-1191)
            obj.enableArmDrivers(false);
            obj.topWasHit = obj.topHit();                             % setupSwitches (617-622)
            obj.bottomWasHit = obj.bottomHit();
            obj.enableArmDrivers(true);                               % (1189)
            obj.serialPrintln('Arms + climb (REV motors): where they are now = 0 deg');
            % servosSetup() (2623-2644)
            if P.LEFT_SERVO_PIN >= 0, obj.servoAttach('leftServo'); end
            obj.servoWrite('leftServo', P.LEFT_REST_ANGLE);
            obj.serialPrint('Left servo at initial: ');
            obj.serialPrintln(sprintf('%d', P.LEFT_REST_ANGLE));
            if P.RIGHT_ELBOW_ON
                obj.servoAttach('rightServo');                        % attach(26, 544, 2400) (2629)
            else
                obj.serialPrintln('! Right elbow (D26) switched OFF - broken servo (RIGHT_ELBOW_ON)');
            end
            obj.servoWrite('rightServo', P.RIGHT_REST_ANGLE);
            obj.serialPrint('Right servo at initial: ');
            obj.serialPrintln(sprintf('%d', P.RIGHT_REST_ANGLE));
            obj.servoAttach('rightElbowServo');                       % (2635)
            if P.RIGHT_WRIST_PIN >= 0, obj.servoAttach('rightWristServo'); end   % (2636)
            obj.manoServosToRest();                                   % (2637)
            obj.serialPrintln('Right elbow (D27) and right wrist (D28) servos at initial');
            if P.WRIST_SERVO_PIN >= 0, obj.servoAttach('wristServo'); end
            obj.servoWrite('wristServo', P.WRIST_REST_ANGLE);
            obj.serialPrint('Wrist servo at initial: ');
            obj.serialPrintln(sprintf('%d', P.WRIST_REST_ANGLE));
            % headSetup(): prints nothing
            obj.serialPrintln('COMBINED 6 ready - feet stopped, arms + climb at start, servos at rest, head at center');
            obj.printSwitches();
            obj.printHelp();
            obj.muted = false;
        end

        function readInputs(obj, sens)
            % The plant's encoder totals and switch states for this pass.
            obj.encRaw(obj.RIGHT) = double(sens.encRight);
            obj.encRaw(obj.CLIMB) = double(sens.encClimb);
            if isfield(sens, 'encLeft'), obj.encRaw(obj.LEFT) = double(sens.encLeft); end
            obj.topIn    = logical(sens.topPressed);
            obj.bottomIn = logical(sens.bottomPressed);
        end

        function act = outputs(obj)
            % What the pins do after this pass.
            act.dutyRight = obj.dutyOf(obj.RIGHT);
            act.dutyClimb = obj.dutyOf(obj.CLIMB);
            act.servoUs = struct('d26', obj.servoUsOf(obj.pinServo.d26), ...
                                 'd8',  obj.servoUsOf(obj.pinServo.d8), ...
                                 'd27', obj.servoUsOf(obj.pinServo.d27));
        end

        function d = dutyOf(obj, k)
            % The soft PWM (499-506) makes the pin HIGH while counter < duty,
            % counter 0..99, so a duty above 100 is just 100 %. + = RPWM (chFwd).
            fwd = min(obj.pwmDuty(obj.motor(k).chFwd + 1), obj.P.PWM_STEPS);
            rev = min(obj.pwmDuty(obj.motor(k).chRev + 1), obj.P.PWM_STEPS);
            d = fwd - rev;
        end

        function us = servoUsOf(obj, name)
            if isempty(name) || ~obj.servo.(name).attached
                us = NaN;                          % no pulses on a pin that is not attached
            else
                us = obj.servo.(name).usSet;
            end
        end

        function t = millis(obj)
            t = obj.nowMs;
        end

        function b = topHit(obj)       % (614) pressed = LOW
            b = obj.topIn;
        end

        function b = bottomHit(obj)    % (615)
            b = obj.bottomIn;
        end
    end

    % =================================================================
    %  SERIAL OUTPUT (what Serial.print / println would send)
    % =================================================================
    methods
        function serialPrint(obj, txt)
            % Serial.print(...): text waits until println ends the line.
            obj.txLine = [obj.txLine char(txt)];
        end

        function serialPrintln(obj, txt)
            % Serial.println(...): one finished line goes into obj.log.
            if nargin > 1, obj.txLine = [obj.txLine char(txt)]; end
            if ~obj.muted
                obj.log(end + 1) = struct('t_ms', obj.nowMs, 'text', obj.txLine);
            end
            obj.txLine = '';
        end

        function twinNote(obj, txt)
            % A remark of the TWIN (not something the robot prints).
            obj.notes(end + 1) = struct('t_ms', obj.nowMs, 'text', char(txt));
        end

        function s = yesNo(~, b)
            if b, s = 'yes'; else, s = 'no'; end
        end
    end

    % =================================================================
    %  MOTORS (531-596)
    % =================================================================
    methods
        function c = readCount(obj, k)
            % long readCount(const Motor &m)  (542-547)
            c = obj.encRaw(k) + obj.encOffset(k);           % encCount[m.id]
            if obj.motor(k).encInvert, c = -c; end
        end

        function a = motorAngle(obj, k)
            % float motorAngle(const Motor &m)  (549-551): count / countsPerDeg
            a = single(obj.readCount(k)) / obj.motor(k).countsPerDeg;
        end

        function setEncCount(obj, k, value)
            % encCount[m.id] = value. The plant keeps its own running total,
            % so the twin remembers the shift between the two.
            obj.encOffset(k) = value - obj.encRaw(k);
        end

        function outputMotor(obj, k, speed)
            % void outputMotor(Motor &m, int speed)  (553-563)
            obj.motor(k).current = speed;
            s = speed;
            if obj.motor(k).invert, s = -speed; end
            fwd = obj.motor(k).chFwd + 1;                    % C channel 0..5 -> MATLAB 1..6
            rev = obj.motor(k).chRev + 1;
            if s > 0
                obj.pwmDuty(rev) = 0;
                obj.pwmDuty(fwd) = mod(s, 256);              % pwmDuty[] is uint8
            else
                obj.pwmDuty(fwd) = 0;
                obj.pwmDuty(rev) = mod(-s, 256);
            end
        end

        function enableArmDrivers(obj, on)
            % (565-570) EN pins of the three drivers
            obj.armDriversOn = on;
        end

        function runMotor(obj, k, speed, durationMs)
            % (573-579) leave angle mode; the output ramps to `speed`
            if ~obj.armDriversOn, obj.enableArmDrivers(true); end
            obj.motor(k).posMode = false;
            obj.motor(k).target  = iconstrain(speed, -100, 100);
            obj.motor(k).timed   = durationMs > 0;
            obj.motor(k).endMs   = u32(obj.millis() + durationMs);
        end

        function stopMotor(obj, k)
            % (581-583) angle mode off, output ramps to 0 at rampStep %/tick
            obj.runMotor(k, 0, 0);
        end

        function rampMotor(obj, k)
            % (590-596) slew current toward target by at most rampStep per tick
            cur = obj.motor(k).current;
            tgt = obj.motor(k).target;
            if cur == tgt, return; end
            diff = tgt - cur;
            if diff >  obj.rampStep, diff =  obj.rampStep; end
            if diff < -obj.rampStep, diff = -obj.rampStep; end
            obj.outputMotor(k, cur + diff);
        end

        % ------------------------------------------------ limit switches
        function climbZeroHere(obj, k)
            % (633-645) the BOTTOM switch is 0 deg
            old = obj.motorAngle(k);
            obj.setEncCount(k, 0);
            if obj.motor(k).posMode
                obj.motor(k).posTarget      = obj.motor(k).posTarget - old;
                obj.motor(k).posStartErr    = abs(obj.motor(k).posTarget);
                obj.motor(k).lastCount      = 0;
                obj.motor(k).moveStartCount = 0;
            end
            obj.cProgCount = 0;
        end

        function endMoveHere(obj, k)
            % (648-652) the motor holds where it is now
            if ~obj.motor(k).posMode, return; end
            obj.motor(k).posTarget  = obj.motorAngle(k);
            obj.motor(k).posReached = true;
        end

        function enforceSwitches(obj, k)
            % (656-706) every 10 ms tick for the climb, after updatePosition
            % and enforceLimits, before rampMotor
            P = obj.P;
            top    = obj.topHit();
            bottom = obj.bottomHit();
            here = obj.motorAngle(k);                                        % (661)
            m = obj.motor(k);
            running   = m.posMode && ~m.posReached;                         % (662)
            goingUp   = m.target < 0 || m.current < 0 || ...
                        (running && m.posTarget < here - P.POS_TOLERANCE);  % (663-664)
            goingDown = m.target > 0 || m.current > 0 || ...
                        (running && m.posTarget > here + P.POS_TOLERANCE);  % (665-666)
            % (671-672) TOP latch: during a run UP a release keeps the count
            if top
                obj.topSamples = min(obj.topSamples + 1, P.SWITCH_SAMPLES_MAX);
            elseif ~(running && goingUp)
                obj.topSamples = 0;
            end
            if bottom                                                        % (673)
                obj.bottomSamples = min(obj.bottomSamples + 1, P.SWITCH_SAMPLES_MAX);
            else
                obj.bottomSamples = 0;
            end
            if ~bottom, obj.climbOnBottom = false; end                       % (674)
            if obj.topSamples == P.SWITCH_SURE                               % (675)
                obj.serialPrintln('! TOP limit switch (D15) - stopped climbing');
                if goingUp
                    obj.endMoveHere(k);
                    if obj.motor(k).posMode                                  % hold just below it
                        obj.motor(k).posTarget = obj.motor(k).posTarget + P.SWITCH_BACKOFF_DEG;
                    end
                end
            end
            if obj.bottomSamples == P.SWITCH_SURE                            % (682)
                obj.serialPrintln('! BOTTOM limit switch (D14) - stopped going down');
                obj.climbOnBottom = goingDown || ~obj.motor(k).posMode || ...
                                    abs(here) < P.CLIMB_BOTTOM_WINDOW_DEG;   % (684) before the zeroing
                obj.climbZeroHere(k);                                        % (685)
                if goingDown
                    obj.endMoveHere(k);
                    if obj.motor(k).posMode                                  % hold just above it
                        obj.motor(k).posTarget = obj.motor(k).posTarget - P.SWITCH_BACKOFF_DEG;
                    end
                end
            end
            if top                                                           % (693-697)
                if obj.motor(k).target < 0, obj.motor(k).target = 0; end
                if obj.motor(k).current < 0, obj.outputMotor(k, 0); end
                if obj.motor(k).holdI < 0 && ~running, obj.motor(k).holdI = single(0); end
            end
            if bottom                                                        % (698-702)
                if obj.motor(k).target > 0, obj.motor(k).target = 0; end
                if obj.motor(k).current > 0, obj.outputMotor(k, 0); end
                if obj.motor(k).holdI > 0, obj.motor(k).holdI = single(0); end
            end
            obj.topWasHit = top;                                             % (704-705)
            obj.bottomWasHit = bottom;
        end

        % ------------------------------------------------ angle control
        function ok = goToAngle(obj, k, deg, spd)
            % bool goToAngle(Motor &m, float deg, int spd)  (710-752)
            P = obj.P;
            deg = single(deg);
            if obj.limitsOn                                                  % (711)
                deg = fconstrain(deg, obj.motor(k).minDeg, obj.motor(k).maxDeg);
            end
            if ~obj.armDriversOn, obj.enableArmDrivers(true); end            % (712)
            if spd < 0                                                       % (713)
                if deg == 0, spd = obj.returnSpeed; else, spd = obj.defaultSpeed; end
            end
            here = obj.motorAngle(k);                                        % (715)
            if k == obj.CLIMB                                                % (721-730)
                if deg < here - P.POS_TOLERANCE && obj.topHit() && obj.topSamples >= P.SWITCH_SURE
                    obj.serialPrintln('! TOP limit switch (D15) is pressed - cannot climb further');
                    ok = false;
                    return
                end
                if deg > here + P.POS_TOLERANCE && obj.bottomHit() && obj.bottomSamples >= P.SWITCH_SURE
                    obj.serialPrintln('! BOTTOM limit switch (D14) is pressed - cannot go down further');
                    ok = false;
                    return
                end
                obj.climbRunDir = 0;                                         % (732)
            end
            obj.motor(k).timed = false;                                      % (733)
            if ~obj.motor(k).posMode, obj.motor(k).holdI = single(0); end    % (734) kept if already in angle mode
            obj.motor(k).posMode     = true;
            obj.motor(k).posReached  = false;
            obj.motor(k).posTarget   = deg;
            obj.motor(k).posMaxSpeed = max(iconstrain(spd, 0, 100), P.POS_MIN_SPEED);   % (738)
            obj.motor(k).posStartErr = abs(deg - here);
            obj.motor(k).lastCount   = obj.readCount(k);
            obj.motor(k).moveStartCount = obj.motor(k).lastCount;
            obj.motor(k).moveStartOut   = obj.motor(k).current;
            obj.motor(k).silentSince    = 0;
            obj.motor(k).lastMoveMs  = obj.millis();
            obj.motor(k).maxSinceMs  = obj.millis();
            if k == obj.CLIMB                                                % (746)
                obj.cProgCount = obj.motor(k).lastCount;
                obj.cProgMs    = obj.motor(k).lastMoveMs;
            end
            obj.serialPrint('> '); obj.serialPrint(obj.motor(k).name);       % (748-750)
            obj.serialPrint(' -> '); obj.serialPrint(AlzonaFirmware.printFloat(deg, 1));
            obj.serialPrint(' deg at up to '); obj.serialPrint(sprintf('%d', obj.motor(k).posMaxSpeed));
            obj.serialPrintln('%');
            ok = true;
        end

        function abortPosition(obj, k, why)
            % (754-760) angle mode off, output 0 at once (no ramp)
            obj.motor(k).posMode = false;
            obj.motor(k).target  = 0;
            obj.outputMotor(k, 0);
            obj.serialPrint('! '); obj.serialPrint(obj.motor(k).name);
            obj.serialPrint(' angle move stopped: '); obj.serialPrintln(why);
        end

        function updatePosition(obj, k)
            % void updatePosition(Motor &m)  (773-936), every 10 ms tick
            P = obj.P;
            if ~obj.motor(k).posMode, return; end                            % (774)
            if obj.leftHoldPaused && k == obj.LEFT                           % (775)
                obj.motor(k).target = 0;
                return
            end
            count = obj.readCount(k);                                        % (777)
            err   = obj.motor(k).posTarget - single(count) / obj.motor(k).countsPerDeg;   % (778)
            aerr  = abs(err);                                                % (779)

            if ~obj.motor(k).posReached && aerr <= P.POS_TOLERANCE           % (781-786)
                obj.motor(k).posReached = true;
                obj.serialPrint('> '); obj.serialPrint(obj.motor(k).name);
                obj.serialPrint(' reached ');
                obj.serialPrint(AlzonaFirmware.printFloat(single(count) / obj.motor(k).countsPerDeg, 1));
                obj.serialPrintln(' deg (holding)');
                % no return: the hold law below runs in this same call
            end

            % ---------------- HOLD: PI with gravity compensation (788-800)
            if obj.motor(k).posReached
                mano = (k == obj.RIGHT) && obj.rightSide.phase ~= obj.S_IDLE;   % (789)
                if mano, cap = P.MANO_HOLD_MAX; else, cap = P.HOLD_MAX_SPEED; end   % (790)
                out = obj.motor(k).holdI;                                    % (791)
                if aerr > P.POS_TOLERANCE                                    % (792)
                    i = fconstrain(obj.motor(k).holdI + err * P.HOLD_KI, -cap, cap);   % (793)
                    out = i + err * P.HOLD_KP;                               % (794)
                    if ~mano || abs(out) < cap                               % (795)
                        obj.motor(k).holdI = i;
                    else
                        out = obj.motor(k).holdI + err * P.HOLD_KP;          % (796) no learning at the cap
                    end
                end
                obj.motor(k).target = iconstrain(castInt(out), -cap, cap);   % (798)
                return
            end

            % ---------------- MOVING toward posTarget (802-935)
            if aerr > obj.motor(k).posStartErr + P.POS_RUNAWAY_DEG           % (802)
                obj.abortPosition(k, 'moving the wrong way. Try LENC / RENC / CENC.');
                return
            end
            now = obj.millis();                                              % (807)
            if count ~= obj.motor(k).lastCount                               % (808-811)
                obj.motor(k).lastCount  = count;
                obj.motor(k).lastMoveMs = now;
            end
            stuck = u32(now - obj.motor(k).lastMoveMs) > P.HOLD_STUCK_MS;    % (812)
            slow  = stuck;                                                   % (813)
            if k == obj.CLIMB                                                % (814-819)
                if err < 0
                    toward = obj.cProgCount - count;
                else
                    toward = count - obj.cProgCount;
                end
                if toward >= P.C_PROGRESS_COUNTS
                    obj.cProgCount = count;
                    obj.cProgMs    = now;
                    if obj.powerCap == "capHold"                             % 7057ae73 line 816:
                        obj.motor(k).maxSinceMs = now;                       % "real progress = not stalled"
                    end
                end
                slow  = u32(now - obj.cProgMs) > P.HOLD_STUCK_MS;
                stuck = slow;
            end
            if aerr < P.HOLD_I_ZONE || slow                                  % (821-825)
                if k == obj.CLIMB
                    e = fconstrain(err, -P.HOLD_I_ZONE, P.HOLD_I_ZONE);     % climb: error clamped
                else
                    e = err;                                                 % arms: NOT clamped
                end
                obj.motor(k).holdI = fconstrain(obj.motor(k).holdI + e * P.HOLD_KI, ...
                                                -P.HOLD_MAX_SPEED, P.HOLD_MAX_SPEED);
            end
            spd = obj.positionSpeed(aerr, obj.motor(k).posMaxSpeed);         % (827-828) 16-bit!
            if err > 0, sspd = spd; else, sspd = -spd; end                   % (829) err == 0 -> -spd
            out = single(sspd) + obj.motor(k).holdI;
            obj.motor(k).target = iconstrain(castInt(out), -P.HOLD_MAX_SPEED, P.HOLD_MAX_SPEED);   % (830)

            % ---------------- the yuko's speed limit (832-884), climb only.
            % 4fae5dc7 / 19f75294 ("up"): only while it runs UP (err < 0);
            % 70f999cd on ("updown"): UP and DOWN.
            if k == obj.CLIMB && (obj.speedLimit == "updown" || (obj.speedLimit == "up" && err < 0))
                obj.climbSpeedLimit(count, err, spd, now);
            end

            % ---------------- the climb's power cap (886-913), 0079d570 on
            fullOut = P.HOLD_MAX_SPEED;                                      % (901) the arms: 60 %
            if k == obj.CLIMB && obj.powerCap ~= "none"
                fullOut = obj.climbPowerCap(err, spd);                       % (902-913)
            end

            % ---------------- the stall guard (915-924)
            % "Full power" = fullOut. From 2282fbf3 on, the climb counts only
            % its push IN the run's direction (919); braking against the run
            % is not "full power". The arms (and the older climb): |current|.
            if k == obj.CLIMB && (obj.powerCap == "capUp" || obj.powerCap == "capHold")
                if err < 0, push = -obj.motor(k).current; else, push = obj.motor(k).current; end   % (919)
            else
                push = abs(obj.motor(k).current);                            % (919); 0079d570 line 909
            end
            if push < fullOut                                                % (920)
                obj.motor(k).maxSinceMs = now;
            end
            if stuck && u32(now - obj.motor(k).maxSinceMs) > P.POS_STALL_MS  % (921-924)
                % 7057ae73 lines 922-931: the climb going UP, off the BOTTOM,
                % that cannot lift at its power cap HOLDS where it is.
                if obj.powerCap == "capHold" && k == obj.CLIMB && err < 0 && ~obj.bottomHit()
                    obj.endMoveHere(k);
                    obj.serialPrintln('! CLIMB: not moving at its power cap - holding here');
                    return
                end
                obj.abortPosition(k, 'not moving even at full power (blocked, or encoder unplugged).');
                return
            end
            m = obj.motor(k);
            if abs(count - m.moveStartCount) <= P.SILENT_COUNT_BAND && ...
                    m.posStartErr >= P.HOLD_I_ZONE && ...
                    abs(m.current - m.moveStartOut) >= P.ENC_SILENT_OUT      % (926-927)
                if m.silentSince == 0                                        % (928)
                    if now ~= 0, obj.motor(k).silentSince = now; else, obj.motor(k).silentSince = 1; end
                end
                if k == obj.CLIMB, silentMs = P.C_ENC_SILENT_MS; else, silentMs = P.ENC_SILENT_MS; end
                if wrap32(now - obj.motor(k).silentSince) >= silentMs        % (930)
                    obj.abortPosition(k, 'no encoder count at all - encoder cable loose, or the arm cannot move.');
                end
            else
                obj.motor(k).silentSince = 0;                                % (934)
            end
        end

        function c = climbMaxCounts(obj)
            % const long C_MAX_COUNTS = (long)(C_MAX_DEG_S * m.countsPerDeg
            %                                  * C_RATE_MS / 1000.0 + 0.5);   (853)
            % The speed limit in encoder counts per C_RATE_MS, worked out in
            % 32-bit float from left to right like on the Mega, then cut to a
            % whole number. At 3:1+4:1+5:1: 20 deg/s -> 9 counts, 28 deg/s -> 12.
            P = obj.P;
            x = P.C_MAX_DEG_S * obj.motor(obj.CLIMB).countsPerDeg;          % float * float
            x = x * single(P.C_RATE_MS);                                     % * uint16_t (made a float)
            x = x / P.C_MAX_COUNTS_DIV;                                      % / 1000.0 (a float on the Mega)
            x = x + P.C_MAX_COUNTS_ADD;                                      % + 0.5 (to round)
            c = wrap32(double(fix(x)));                                      % (long)
        end

        function climbSpeedLimit(obj, count, err, spd, now)
            % The yuko's top speed (850-884). Every C_RATE_MS (100 ms) it
            % looks how far the climb moved. Faster than C_MAX_COUNTS toward
            % the switch -> the push eases off by C_EASE (0.5 %):
            %   UP   (err < 0): holdI goes UP by 0.5 (less lift), but never past
            %        easeTo = min(moveStartOut, 0) + spd, so the output
            %        -spd + holdI never pushes less than the move started with
            %   DOWN (err > 0): holdI goes DOWN by 0.5 (more braking), at most -60
            % The three timing variables are the function's statics (855-857).
            % 4fae5dc7 / 19f75294 (28 deg/s) call this only for runs UP, so
            % there the DOWN branch never runs and the statics stand still
            % during a run DOWN. A dead encoder counts nothing: never eased.
            P = obj.P;
            k = obj.CLIMB;
            m = obj.motor(k);
            maxCounts = obj.climbMaxCounts();                                % (853)
            if obj.rateRun ~= m.moveStartCount || ...
                    wrap32(now - obj.rateAt) > P.C_RATE_RESTART * P.C_RATE_MS   % (858) 4L * C_RATE_MS
                obj.rateRun   = m.moveStartCount;                            % (859) a new move (or a long gap)
                obj.rateAt    = u32(now);                                    % (860)
                obj.rateCount = count;                                       % (861)
            elseif wrap32(now - obj.rateAt) >= P.C_RATE_MS                   % (862)
                if err < 0                                                   % (863) UP (falling count)
                    moved  = obj.rateCount - count;                          % (864)
                    easeTo = single(min(m.moveStartOut, 0)) + single(spd);   % (867) (float)min(...) + spd
                    if moved > maxCounts && m.holdI < easeTo                 % (868)
                        obj.motor(k).holdI  = fmin(m.holdI + P.C_EASE, easeTo);                     % (869)
                        out = single(-spd) + obj.motor(k).holdI;                                    % (870)
                        obj.motor(k).target = iconstrain(castInt(out), -P.HOLD_MAX_SPEED, P.HOLD_MAX_SPEED);   % (871)
                    end
                else                                                         % (873) DOWN (rising count)
                    moved = count - obj.rateCount;                           % (874)
                    if moved > maxCounts                                     % (875)
                        obj.motor(k).holdI  = fmax(m.holdI - P.C_EASE, single(-P.HOLD_MAX_SPEED));  % (876)
                        out = single(spd) + obj.motor(k).holdI;                                     % (877)
                        obj.motor(k).target = iconstrain(castInt(out), -P.HOLD_MAX_SPEED, P.HOLD_MAX_SPEED);   % (878)
                    end
                end
                obj.rateAt    = u32(now);                                    % (881)
                obj.rateCount = count;                                       % (882)
            end
        end

        function fullOut = climbPowerCap(obj, err, spd)
            % The climb's power cap (901-913). A climb run never pushes harder
            % IN its direction than fullOut; pushing AGAINST it (braking) keeps
            % the full +-60 %. holdI is kept inside the cap too.
            %   "cap"     (0079d570 lines 897-907): fullOut = climbSpeed going UP,
            %             climbReturnSpeed going DOWN (5..60); holdI within +-fullOut
            %   "capUp"   (2282fbf3, 903-912): UP may use at least the push the
            %             move started with (upCap); holdI within fullOut - spd
            %   "capHold" (7057ae73 905): the same, but that limit is never below 0
            P = obj.P;
            k = obj.CLIMB;
            m = obj.motor(k);                         % after the speed limit above
            if obj.powerCap == "cap"
                if err < 0, run = obj.climbSpeed; else, run = obj.climbReturnSpeed; end
                fullOut = iconstrain(run, P.POS_MIN_SPEED, P.HOLD_MAX_SPEED);   % 0079d570 line 899
                iCap = single(fullOut);                                      % (float)fullOut
            else
                upCap = fmax(obj.climbSpeed, -fmin(m.moveStartOut, 0));      % (903) int max / min
                if err < 0, run = upCap; else, run = obj.climbReturnSpeed; end
                fullOut = iconstrain(run, P.POS_MIN_SPEED, P.HOLD_MAX_SPEED);   % (904)
                if obj.powerCap == "capHold"
                    iCap = single(fmax(fullOut - spd, 0));                   % 7057ae73 line 905
                else
                    iCap = single(fullOut - spd);                            % (905)
                end
            end
            if err < 0                                                       % (906-908)
                obj.motor(k).holdI  = fmax(m.holdI, -iCap);
                obj.motor(k).target = fmax(m.target, -fullOut);
            else                                                             % (909-912)
                obj.motor(k).holdI  = fmin(m.holdI, iCap);
                obj.motor(k).target = fmin(m.target, fullOut);
            end
        end

        function updateTimed(obj, k)
            % (938-944) never active: runMotor is only called with duration 0
            if obj.motor(k).timed && wrap32(obj.millis() - obj.motor(k).endMs) >= 0
                obj.motor(k).timed  = false;
                obj.motor(k).target = 0;
                obj.serialPrint('> '); obj.serialPrint(obj.motor(k).name);
                obj.serialPrintln(' timed move done');
            end
        end

        function enforceLimits(obj, k)
            % (948-965) soft angle limits
            P = obj.P;
            if ~obj.limitsOn
                obj.motor(k).atLimit = false;
                return
            end
            a = obj.motorAngle(k);
            if obj.motor(k).posMode, margin = P.LIMIT_HOLD_MARGIN; else, margin = single(0); end
            m = obj.motor(k);
            pastMax = a >= m.maxDeg + margin && (m.target > 0 || m.current > 0);
            pastMin = a <= m.minDeg - margin && (m.target < 0 || m.current < 0);
            if pastMax || pastMin
                obj.motor(k).target = 0;
                obj.outputMotor(k, 0);
                if ~obj.motor(k).atLimit
                    obj.serialPrint('! '); obj.serialPrint(obj.motor(k).name);
                    obj.serialPrint(' at limit ('); obj.serialPrint(AlzonaFirmware.printFloat(a, 1));
                    obj.serialPrintln(' deg)');
                end
                obj.motor(k).atLimit = true;
            elseif a > m.minDeg && a < m.maxDeg
                obj.motor(k).atLimit = false;
            end
        end

        function updateArmMotors(obj)
            % (968-981) called every pass, works every RAMP_INTERVAL_MS.
            % It re-bases on the pass that fires and never catches up.
            now = obj.millis();
            if u32(now - obj.lastRampMs) < obj.P.RAMP_INTERVAL_MS, return; end
            obj.lastRampMs = now;
            for k = [obj.LEFT, obj.RIGHT, obj.CLIMB]          % { &leftMotor, &rightMotor, &climbMotor }
                obj.updateTimed(k);
                obj.updatePosition(k);
                obj.enforceLimits(k);
                if k == obj.CLIMB, obj.enforceSwitches(k); end   % limit switches win over everything
                obj.rampMotor(k);
            end
        end

        function setInitialAngle(obj, k)
            % (994-1010) "here is 0 deg". moveStartCount is NOT reset.
            old = obj.motorAngle(k);
            obj.setEncCount(k, 0);
            if obj.motor(k).posMode
                obj.motor(k).posTarget   = obj.motor(k).posTarget - old;
                obj.motor(k).posStartErr = abs(obj.motor(k).posTarget);
                obj.motor(k).lastCount   = 0;
                if k == obj.CLIMB, obj.cProgCount = 0; end
            end
            obj.serialPrint('> '); obj.serialPrint(obj.motor(k).name);
            obj.serialPrint(' was at '); obj.serialPrint(AlzonaFirmware.printFloat(old, 1));
            obj.serialPrintln(' deg, now set as 0 deg (initial angle)');
        end

        function emergencyStop(obj)
            % (1013-1023) all three REV motors off at once (braked)
            for k = [obj.LEFT, obj.RIGHT, obj.CLIMB]
                obj.motor(k).posMode = false;
                obj.motor(k).timed   = false;
                obj.motor(k).target  = 0;
                obj.outputMotor(k, 0);
            end
            obj.enableArmDrivers(true);
            obj.serialPrintln('!!! EMERGENCY STOP: all REV motors off (arms + climb). Send any move command to continue.');
        end

        function b = armDone(obj, k)      % (1025)
            b = ~obj.motor(k).posMode || obj.motor(k).posReached;
        end

        function b = armFailed(obj, k)    % (1026)
            b = ~obj.motor(k).posMode;
        end

        function printMotorStatus(obj, k)
            % (1028-1041)
            m = obj.motor(k);
            obj.serialPrint(m.name);
            obj.serialPrint(': angle '); obj.serialPrint(AlzonaFirmware.printFloat(obj.motorAngle(k), 1));
            obj.serialPrint(' deg  speed '); obj.serialPrint(sprintf('%d', m.current));
            obj.serialPrint(' (target '); obj.serialPrint(sprintf('%d', m.target));
            obj.serialPrint(')  limits '); obj.serialPrint(AlzonaFirmware.printFloat(m.minDeg, 0));
            obj.serialPrint('...'); obj.serialPrint(AlzonaFirmware.printFloat(m.maxDeg, 0));
            if m.posMode
                obj.serialPrint('  goal '); obj.serialPrint(AlzonaFirmware.printFloat(m.posTarget, 1));
                if m.posReached, obj.serialPrint(' (holding)'); else, obj.serialPrint(' (moving)'); end
            end
            obj.serialPrint('  inv ');
            if m.invert, obj.serialPrint('Y'); else, obj.serialPrint('N'); end
            obj.serialPrint('  encInv ');
            if m.encInvert, obj.serialPrintln('Y'); else, obj.serialPrintln('N'); end
        end

        function printArmStatus(obj)
            % (1043-1054)
            obj.serialPrint('Motor drivers: ');
            if obj.armDriversOn, obj.serialPrintln('ENABLED'); else, obj.serialPrintln('DISABLED'); end
            obj.printMotorStatus(obj.LEFT);
            obj.printMotorStatus(obj.RIGHT);
            obj.printMotorStatus(obj.CLIMB);
            obj.serialPrint('Speed '); obj.serialPrint(sprintf('%d', obj.defaultSpeed));
            obj.serialPrint('%, reverse speed '); obj.serialPrint(sprintf('%d', obj.returnSpeed));
            obj.serialPrint('%, climb speed '); obj.serialPrint(sprintf('%d', obj.climbSpeed));
            obj.serialPrint('%, climb return '); obj.serialPrint(sprintf('%d', obj.climbReturnSpeed));
            obj.serialPrint('%, limits ');
            if obj.limitsOn, obj.serialPrintln('ON'); else, obj.serialPrintln('OFF'); end
            obj.printSwitches();
        end

        function printSwitches(obj)
            % (624-629)
            obj.serialPrint('Limit switches: TOP (D15) ');
            if obj.topHit(), obj.serialPrint('PRESSED'); else, obj.serialPrint('open'); end
            obj.serialPrint('   BOTTOM (D14) ');
            if obj.bottomHit(), obj.serialPrintln('PRESSED'); else, obj.serialPrintln('open'); end
        end
    end

    % =================================================================
    %  CLIMB HELPERS (1056-1111)
    % =================================================================
    methods
        function climbHoldHere(obj)
            % (1059-1064) stop and hold where it is - silent if already off
            C = obj.CLIMB;
            if ~obj.motor(C).posMode && obj.motor(C).current == 0 && obj.motor(C).target == 0
                return
            end
            obj.goToAngle(C, obj.motorAngle(C), obj.climbSpeed);
            obj.serialPrintln('CLIMB: holding where it is');
        end

        function ok = climbStartUp(obj)
            % (1069-1074) aim CLIMB_RUN_DEG up (minus = climbing): only TOP ends it
            C = obj.CLIMB;
            ok = obj.goToAngle(C, obj.motorAngle(C) - obj.P.CLIMB_RUN_DEG, obj.climbSpeed);
            if ok, obj.climbRunDir = -1; end
        end

        function ok = climbStartDown(obj)
            % (1075-1080) aim CLIMB_RUN_DEG down: only BOTTOM ends it
            C = obj.CLIMB;
            ok = obj.goToAngle(C, obj.motorAngle(C) + obj.P.CLIMB_RUN_DEG, obj.climbReturnSpeed);
            if ok, obj.climbRunDir = 1; end
        end

        function b = climbRestsOnBottom(obj)
            % (1083-1085)
            b = obj.climbOnBottom && obj.bottomSamples >= obj.P.SWITCH_SURE && ...
                abs(obj.motorAngle(obj.CLIMB)) < obj.P.CLIMB_REST_WINDOW_DEG;
        end

        function climbService(obj)
            % (1090-1111) every pass: says how a run to a switch ended
            C = obj.CLIMB;
            if obj.climbRunDir == 0, return; end
            if ~obj.motor(C).posMode, obj.climbRunDir = 0; return; end   % abort / E-STOP / stop
            if ~obj.motor(C).posReached, return; end                     % still going
            down = obj.climbRunDir > 0;
            if down
                sure = obj.bottomSamples >= obj.P.SWITCH_SURE;
            else
                sure = obj.topSamples >= obj.P.SWITCH_SURE;
            end
            obj.climbRunDir = 0;
            if sure && down
                obj.stopMotor(C);
                obj.setInitialAngle(C);
                obj.serialPrintln('CLIMB DONE - at the BOTTOM switch (D14), motor off');
            elseif sure
                obj.serialPrint('CLIMB DONE - at the TOP switch (D15) at ');
                obj.serialPrint(AlzonaFirmware.printFloat(obj.motorAngle(C), 1));
                obj.serialPrintln(' deg, holding just below it');
            elseif down
                obj.serialPrintln('! CLIMB: no BOTTOM switch (D14) after the full distance - holding here');
            else
                obj.serialPrintln('! CLIMB: no TOP switch (D15) after the full distance - holding here');
            end
        end
    end

    % =================================================================
    %  ARMS: u gesture, d/x/stop/home return (1113-1246)
    % =================================================================
    methods
        function b = armsStopped(obj)        % (1118-1120)
            b = obj.armDone(obj.LEFT) && obj.armDone(obj.RIGHT);
        end

        function a = armStartDeg(obj, k)     % (1122)
            if k == obj.RIGHT, a = obj.P.R_START_DEG; else, a = obj.P.ARM_INITIAL_DEG; end
        end

        function restAtStart(obj, k)         % (1124-1126)
            if obj.armStartDeg(k) == obj.P.ARM_INITIAL_DEG, obj.stopMotor(k); end
        end

        function leftUpRightDown(obj)        % (1128-1131)
            obj.goToAngle(obj.LEFT, obj.P.U_LEFT_DEG, obj.defaultSpeed);
            obj.goToAngle(obj.RIGHT, obj.armStartDeg(obj.RIGHT), obj.returnSpeed);
        end

        function rightUpLeftDown(obj)        % (1133-1136)
            obj.goToAngle(obj.RIGHT, obj.P.U_RIGHT_DEG, obj.defaultSpeed);
            obj.goToAngle(obj.LEFT, obj.armStartDeg(obj.LEFT), obj.returnSpeed);
        end

        function bothToStart(obj)            % (1138-1141)
            obj.goToAngle(obj.LEFT, obj.armStartDeg(obj.LEFT), obj.returnSpeed);
            obj.goToAngle(obj.RIGHT, obj.armStartDeg(obj.RIGHT), obj.returnSpeed);
        end

        function nudge(obj, k, dir)          % (1143-1146)
            if obj.phase ~= obj.A_IDLE || obj.servoBusy()
                obj.serialPrintln('Stop first (d), then nudge');
                return
            end
            obj.goToAngle(k, obj.motorAngle(k) + single(dir) * obj.P.JOG_DEG, obj.defaultSpeed);
        end

        function armsCommand(obj, c)
            % (1148-1179)
            switch c
                case 'a', obj.nudge(obj.LEFT, +1);
                case 'z', obj.nudge(obj.LEFT, -1);
                case 'k', obj.nudge(obj.RIGHT, +1);
                case 'm', obj.nudge(obj.RIGHT, -1);
                case 'p'
                    if obj.phase ~= obj.A_IDLE || obj.servoBusy()
                        obj.serialPrintln('Stop first (d), then send p');
                        return
                    end
                    obj.setInitialAngle(obj.LEFT);
                    obj.setInitialAngle(obj.RIGHT);
                case 'u'
                    % cancelExplain(); cancelServoTest(): nothing to cancel in the twin
                    if obj.phase ~= obj.A_IDLE || obj.servoBusy()
                        obj.serialPrintln('Already moving - send d to stop first');
                        return
                    end
                    obj.done = 0;
                    obj.leftUpRightDown();
                    obj.phase = obj.A_LEFT_UP;
                    obj.serialPrintln('START');
                case 'd'                                 % stop everything (1171-1177)
                    obj.cancelServoMoves();
                    obj.bothToStart();
                    obj.climbHoldHere();                 % the climb holds, it does not drop
                    obj.phase = obj.A_RETURNING;
                    obj.serialPrintln('STOP - arms going back to the start');
            end
        end

        function b = armsGaveUp(obj)         % (1193-1199)
            if ~obj.armFailed(obj.LEFT) && ~obj.armFailed(obj.RIGHT)
                b = false;
                return
            end
            obj.bothToStart();
            obj.phase = obj.A_RETURNING;
            obj.serialPrintln('! Arm move stopped - both arms going back to the start');
            b = true;
        end

        function armsService(obj, now)
            % (1201-1246)
            P = obj.P;
            switch obj.phase
                case obj.A_IDLE
                case obj.A_LEFT_UP
                    if obj.armsGaveUp(), return; end
                    if obj.armsStopped(), obj.mark = now; obj.phase = obj.A_HOLD_LEFT; end
                case obj.A_HOLD_LEFT
                    if u32(now - obj.mark) >= P.HOLD_MS
                        obj.rightUpLeftDown();
                        obj.phase = obj.A_RIGHT_UP;
                    end
                case obj.A_RIGHT_UP
                    if obj.armsGaveUp(), return; end
                    if obj.armsStopped(), obj.mark = now; obj.phase = obj.A_HOLD_RIGHT; end
                case obj.A_HOLD_RIGHT
                    if u32(now - obj.mark) >= P.HOLD_MS
                        obj.done = obj.done + 1;
                        if obj.done < P.REPETITIONS
                            obj.leftUpRightDown();
                            obj.phase = obj.A_LEFT_UP;
                        else
                            obj.bothToStart();
                            obj.phase = obj.A_RETURNING;
                        end
                    end
                case obj.A_RETURNING
                    if obj.armsStopped()
                        obj.restAtStart(obj.LEFT);
                        obj.restAtStart(obj.RIGHT);
                        obj.phase = obj.A_IDLE;
                        obj.serialPrintln('DONE - arms at the start');
                    end
            end
        end
    end

    % =================================================================
    %  SERVOS AND THE MANO (1401-2111, 2591-2655)
    % =================================================================
    methods
        function servoAttach(obj, name)
            % Servo::attach(): from now on the pin gets pulses
            obj.servo.(name).attached = true;
        end

        function servoWrite(obj, name, value)
            % Servo::write(int value)
            s = obj.servo.(name);
            s.angle = value;
            s.usSet = AlzonaFirmware.servoPulseUs(value, s.minUs, s.maxUs);
            obj.servo.(name) = s;
        end

        function servoPose(obj, leftAngle, rightAngle)   % (1445-1448)
            obj.servoWrite('leftServo', leftAngle);
            obj.servoWrite('rightServo', rightAngle);
        end

        function manoServosToRest(obj)
            % (1695-1701) all three at rest at once (no sweep)
            for i = 1:numel(obj.manoServos)
                r = obj.manoServos(i).rest;
                obj.manoServos(i).pos = r;
                obj.manoServos(i).target = r;
                obj.servoWrite(obj.manoServos(i).servoName, r);
            end
        end

        function arrived = manoSweep(obj, now)
            % (1703-1719) one degree per step: every 25 ms toward "up",
            % every 60 ms toward "rest". "arrived" is decided BEFORE the steps.
            P = obj.P;
            arrived = true;
            tickUp   = u32(now - obj.manoSweepAt) >= P.MANO_SWEEP_MS;
            tickBack = u32(now - obj.manoBackAt)  >= P.MANO_SWEEP_BACK_MS;
            if tickUp,   obj.manoSweepAt = now; end
            if tickBack, obj.manoBackAt  = now; end
            for i = 1:numel(obj.manoServos)
                s = obj.manoServos(i);
                if s.pos == s.target, continue; end
                arrived = false;
                if s.target == s.rest, go = tickBack; else, go = tickUp; end
                if go
                    if s.target > s.pos, s.pos = s.pos + 1; else, s.pos = s.pos - 1; end
                    obj.manoServos(i).pos = s.pos;
                    obj.servoWrite(s.servoName, s.pos);
                end
            end
        end

        function manoRampStart(obj, to, rate)
            % (1740-1753) hold where it is while the target slides to `to`
            R = obj.RIGHT;
            obj.goToAngle(R, obj.motorAngle(R), obj.P.MANO_ARM_SPEED);   % angle mode, target = here
            obj.motor(R).posReached = true;            % the hold law tracks the moving target
            obj.manoRampFrom   = obj.motorAngle(R);
            obj.manoRampTo     = single(to);
            obj.manoRampRate   = single(rate);
            obj.manoRampAt     = obj.millis();
            obj.manoLastAngle  = obj.manoRampFrom;
            obj.manoLastMoveMs = obj.manoRampAt;
            obj.manoTarget     = obj.manoRampFrom;
            obj.manoTickAt     = obj.manoRampAt;
            obj.manoRamping    = true;
        end

        function ok = manoRampService(obj, now)
            % (1758-1803) slide the target on. true = ramp over, arm there.
            P = obj.P;
            R = obj.RIGHT;
            if ~obj.manoRamping, ok = true; return; end
            dt = wrap32(now - obj.manoRampAt);                               % (1763-1764) signed
            if dt < 0, dt = 0; end
            tick = wrap32(now - obj.manoTickAt);                             % (1765-1766)
            if tick > 0, obj.manoTickAt = now; else, tick = 0; end
            % encoder-silent guard, referenced to the ramp start (1769-1778)
            m = obj.motor(R);
            if abs(obj.readCount(R) - m.moveStartCount) <= P.MANO_SILENT_COUNT_BAND && ...
                    abs(m.current - m.moveStartOut) >= P.ENC_SILENT_OUT
                if m.silentSince == 0
                    if now ~= 0, obj.motor(R).silentSince = now; else, obj.motor(R).silentSince = 1; end
                elseif wrap32(now - m.silentSince) >= P.ENC_SILENT_MS
                    obj.manoRamping = false;
                    obj.abortPosition(R, 'mano: no encoder count - encoder cable loose?');
                    ok = false;
                    return
                end
            else
                obj.motor(R).silentSince = 0;
            end
            here = obj.motorAngle(R);                                        % (1779)
            dist = obj.manoRampTo - obj.manoRampFrom;                        % (1780)
            adv  = obj.manoRampRate * single(tick) / P.MANO_ADV_DIVISOR;     % (1781)
            if dist > 0                                                      % (1784-1785)
                obj.manoTarget = fmin(fmin(obj.manoTarget + adv, obj.manoRampTo), here + P.MANO_LEAD_DEG);
            else
                obj.manoTarget = fmax(fmax(obj.manoTarget - adv, obj.manoRampTo), here - P.MANO_LEAD_DEG);
            end
            target = obj.manoTarget;                                         % (1786)
            isEnd  = (obj.manoTarget == obj.manoRampTo);                     % (1787) exact float compare
            obj.motor(R).posTarget = target;                                 % (1788)
            if abs(here - obj.manoLastAngle) >= P.MANO_PROGRESS_DEG          % (1790)
                obj.manoLastAngle  = here;
                obj.manoLastMoveMs = now;
            end
            if abs(target - here) > P.MANO_LAG_GAP_DEG && ...
                    wrap32(now - obj.manoLastMoveMs) > P.MANO_LAG_MS         % (1791-1795)
                obj.manoRamping = false;
                obj.abortPosition(R, 'mano: the arm is not moving (blocked, or encoder loose).');
                ok = false;
                return
            end
            rampMs = wrap32(double(fix(abs(dist) / obj.manoRampRate * P.MANO_RAMPMS_FACTOR)));   % (1796)
            if isEnd && (abs(obj.manoRampTo - here) <= single(P.MANO_END_TOL_FACTOR) * P.POS_TOLERANCE || ...
                         dt > rampMs + P.MANO_RAMP_EXTRA_MS)                 % (1797)
                obj.motor(R).posTarget = obj.manoRampTo;
                obj.manoRamping = false;
                ok = true;
                return
            end
            ok = false;
        end

        function printSide(obj, what)
            % (1842-1845) right side only in the twin
            obj.serialPrint('Right arm ');
            obj.serialPrintln(what);
        end

        function bowWho(obj)
            % void bowWho()  (1660): whose bow it is, at the start of its messages.
            % In the older "hold" firmware these lines were whole "MANO: ..."
            % texts; bowAlone is always false there, so the line is the same.
            if obj.bowAlone, obj.serialPrint('CLIMB: '); else, obj.serialPrint('MANO: '); end
        end

        function manoClimbDown(obj, now)
            % (1849-1863)
            obj.manoClimbAt = now;
            if obj.climbStartDown()
                obj.manoClimb = obj.MC_DOWN;
                obj.bowWho(); obj.serialPrintln('climb going down to the BOTTOM switch (D14)');
                return
            end
            if obj.climbRestsOnBottom()
                obj.stopMotor(obj.CLIMB);           % really at the BOTTOM: off, as after "ch"
            else
                obj.climbHoldHere();                % silent (and does nothing) if the climb is off
                obj.serialPrint('! '); obj.bowWho();
                obj.serialPrintln('the climb could not go down (BOTTOM switch D14?) - it holds there');
            end
            obj.manoClimb = obj.MC_IDLE;
        end

        function manoClimbStart(obj)
            % (1865-1873)
            obj.manoClimbAt = obj.millis();
            if obj.climbStartUp()
                obj.manoClimb = obj.MC_UP;
            else                                    % TOP switch pressed already
                obj.manoClimb = obj.MC_TOP_WAIT;
                obj.bowWho(); obj.serialPrintln('climb at the TOP switch already - down in 3 s');
            end
        end

        function manoClimbService(obj, now)
            % (1878-1915) every pass, after climbService. Times are signed.
            % The same bow for a mano and for the Climb button (bowAlone):
            % the button's bow has no arm, so only a mano's bow is ended by
            % its right side going idle.
            P = obj.P;
            if obj.manoClimb == obj.MC_IDLE                 % (1879)
                obj.bowAlone = false;
                return
            end
            if ~obj.bowAlone && obj.rightSide.phase == obj.S_IDLE   % (1880) the mano was stopped
                if obj.climbRunDir < 0, obj.climbHoldHere(); end
                obj.manoClimb = obj.MC_IDLE;
                return
            end
            t = wrap32(now - obj.manoClimbAt);
            switch obj.manoClimb
                case obj.MC_UP
                    if obj.climbRunDir < 0                          % still going up
                        if t < P.MANO_CLIMB_UP_MAX_MS, return; end  % (1889) 35 s; 60 s since 70f999cd
                        obj.climbHoldHere();
                        obj.serialPrint('! '); obj.bowWho();
                        % (1891) "no TOP switch (D15) in 60 s - going down in 3 s";
                        % the text is read from the .ino ("in 35 s" up to 19f75294)
                        obj.serialPrintln(P.MANO_CLIMB_UP_MSG);
                    elseif obj.topSamples >= P.SWITCH_SURE || obj.topHit()
                        obj.bowWho(); obj.serialPrintln('climb at the TOP switch - down in 3 s');
                    else
                        obj.serialPrint('! '); obj.bowWho();
                        obj.serialPrintln('the climb stopped before the TOP switch - down in 3 s');
                    end
                    obj.manoClimb   = obj.MC_TOP_WAIT;
                    obj.manoClimbAt = now;
                case obj.MC_TOP_WAIT
                    if t < P.MANO_CLIMB_TOP_MS, return; end
                    obj.manoClimbDown(now);
                case obj.MC_DOWN
                    if obj.climbRunDir > 0                          % still going down
                        if t < P.MANO_CLIMB_DOWN_MAX_MS, return; end   % (1908) 20 s; 60 s since 70f999cd
                        obj.climbHoldHere();
                        obj.serialPrint('! '); obj.bowWho();
                        % (1910) "no BOTTOM switch (D14) in 60 s - the climb holds there"
                        % (read from the .ino: "in 20 s" up to 19f75294)
                        obj.serialPrintln(P.MANO_CLIMB_DOWN_MSG);
                    end
                    obj.manoClimb = obj.MC_IDLE;
            end
        end

        function startSide(obj)
            % startSide(rightSide)  (1917-1941), from the "mano" command
            % cancelExplain(); cancelServoTest(): nothing to cancel in the twin
            % (dance / talk / wrist are not in the twin: always idle)
            if obj.phase ~= obj.A_IDLE
                obj.serialPrintln('Busy - send d to stop first');
                return
            end
            if obj.rightSide.phase ~= obj.S_IDLE
                obj.serialPrintln('Already doing that');
                return
            end
            if obj.rightSide.phase ~= obj.S_IDLE || obj.leftSidePhase ~= obj.S_IDLE
                obj.serialPrintln('Busy - send d to stop first');
                return
            end
            % (1924) the Climb button's bow may be waiting at the TOP, motor
            % holding (climbRunDir 0): "bow" firmware refuses then too.
            % The "hold" firmware (fab7a083 line 1827) checked climbRunDir only.
            if obj.climbRunDir ~= 0 || (obj.hasBow && obj.manoClimb ~= obj.MC_IDLE)
                obj.serialPrintln('Busy - the climb is moving, send cstop first');
                return
            end
            obj.serialPrintln('MANO: arm up with the elbow - and the climb up to the TOP switch');
            obj.manoRampStart(obj.P.rightSide.upDeg, obj.P.MANO_ARM_UP_DEG_S);
            obj.rightSide.phase = obj.S_ARM_UP;
            obj.bowAlone = false;                        % (1932) this bow is the mano's
            obj.manoClimbStart();
        end

        function sideFailed(obj)
            % sideFailed(rightSide)  (1943-1967)
            R = obj.RIGHT;
            obj.leftHoldPaused = false;
            obj.manoRamping = false;               % the climb carries on with its own part
            if obj.rightSide.phase ~= obj.S_ARM_DOWN && ...
                    obj.motorAngle(R) - obj.armStartDeg(R) > obj.P.POS_TOLERANCE
                obj.goToAngle(R, obj.armStartDeg(R), obj.returnSpeed);
                obj.rightSide.phase = obj.S_ARM_DOWN;
                obj.printSide('move stopped - going back to the start');
                return
            end
            obj.manoServosToRest();
            obj.stopMotor(R);
            if obj.manoClimb ~= obj.MC_IDLE
                obj.rightSide.phase = obj.S_CLIMB_WAIT;   % the climb still comes down
            else
                obj.rightSide.phase = obj.S_IDLE;
            end
            obj.printSide('move stopped - send STATUS, check the motor / encoder');
        end

        function sideService(obj, now)
            % sideService(rightSide, now)  (1969-2111), every pass
            P = obj.P;
            R = obj.RIGHT;  E = obj.ELBOW;  W = obj.WRIST;
            switch obj.rightSide.phase
                case obj.S_IDLE

                case obj.S_ELBOW_UP                   % (1974-1979) dead: nothing sets it
                    if obj.manoSweep(now)
                        obj.goToAngle(R, P.rightSide.upDeg, obj.defaultSpeed);
                        obj.rightSide.phase = obj.S_ARM_UP;
                    end

                case obj.S_ARM_UP                     % (1981-2011)
                    if obj.armFailed(R), obj.sideFailed(); return; end
                    % the elbow bends once the shoulder is past MANO_ELBOW_FROM_DEG
                    if obj.motorAngle(R) - obj.armStartDeg(R) >= P.MANO_ELBOW_FROM_DEG
                        obj.manoServos(E).target = obj.manoServos(E).up;
                    end
                    swept = obj.manoSweep(now);
                    if ~obj.manoRampService(now), return; end              % still rising
                    if obj.manoServos(E).target ~= obj.manoServos(E).up    % ramp over, shoulder never at 40
                        obj.manoServos(E).target = obj.manoServos(E).up;
                        return
                    end
                    if ~swept, return; end                                 % a servo still moving
                    if obj.manoServos(W).target ~= obj.manoServos(W).up    % the wrist starts only now
                        obj.manoServos(W).target = obj.manoServos(W).up;
                        return
                    end
                    obj.rightSide.mark = now;
                    obj.rightSide.phase = obj.S_TOP_PAUSE;                 % (no print on the right side)

                case obj.S_TOP_PAUSE                  % (2013-2019) no guard, no sweep
                    if u32(now - obj.rightSide.mark) >= P.MANO_TOP_PAUSE_MS
                        obj.manoServos(W).target = obj.manoServos(W).rest;   % wrist back first
                        obj.rightSide.phase = obj.S_ELBOW_DOWN;
                        obj.serialPrintln('MANO: wrist back, then the arm down with the elbow');
                    end

                case obj.S_ELBOW_DOWN                 % (2021-2031)
                    if obj.armFailed(R), obj.sideFailed(); return; end
                    if ~obj.manoSweep(now), return; end                    % the wrist going back
                    obj.manoServos(E).target = obj.manoServos(E).rest;
                    obj.manoRampStart(obj.armStartDeg(R), P.MANO_ARM_DOWN_DEG_S);
                    obj.rightSide.phase = obj.S_ARM_DOWN;

                case obj.S_ARM_DOWN                   % (2084-2103), right side
                    if obj.armFailed(R), obj.sideFailed(); return; end
                    obj.manoServos(E).target = obj.manoServos(E).rest;     % straight, if not yet
                    obj.manoServos(W).target = obj.manoServos(W).rest;
                    obj.manoSweep(now);                                    % result not used
                    if obj.manoRamping
                        if ~obj.manoRampService(now), return; end
                    elseif ~obj.motor(R).posReached
                        return                                             % after sideFailed: goToAngle(0)
                    end
                    obj.restAtStart(R);
                    obj.manoServosToRest();
                    obj.printSide('back at the start');
                    if obj.manoClimb ~= obj.MC_IDLE                        % the mano ends with its climb
                        obj.rightSide.phase = obj.S_CLIMB_WAIT;
                        obj.serialPrintln('MANO: arm done - waiting for the climb');
                    else
                        obj.rightSide.phase = obj.S_IDLE;
                    end

                case obj.S_CLIMB_WAIT                 % (2105-2109)
                    if obj.manoClimb ~= obj.MC_IDLE, return; end
                    obj.rightSide.phase = obj.S_IDLE;
                    obj.serialPrintln('MANO DONE - arm and climb back');

                otherwise
                    % S_ARM_SETTLE .. S_SERVO_BACK belong to the high five
                    % (left side), which the twin does not have.
                    obj.twinNote(sprintf('right side in phase %d (high five only) - not modelled', ...
                        obj.rightSide.phase));
            end
        end

        function cancelServoMoves(obj)
            % (2600-2621). cancelServoTest/Explain/Dance/Talk/Wrist/HeadShake
            % have nothing to cancel in the twin (they print only when active).
            obj.leftHoldPaused = false;
            obj.rightSide.phase = obj.S_IDLE;
            obj.leftSidePhase = obj.S_IDLE;
            obj.servoPose(obj.P.LEFT_REST_ANGLE, obj.P.RIGHT_REST_ANGLE);
            obj.servoWrite('wristServo', obj.P.WRIST_REST_ANGLE);
            obj.manoServosToRest();
            % (2613-2620) The Climb button's bow ends too, as a mano's does:
            % a run UP holds where it is, a run DOWN finishes at the BOTTOM
            % switch (motor off). In the "hold" firmware bowAlone is never true.
            if obj.bowAlone && obj.manoClimb ~= obj.MC_IDLE
                if obj.climbRunDir < 0, obj.climbHoldHere(); end
                obj.manoClimb = obj.MC_IDLE;
                obj.bowAlone  = false;
            end
            % NOT touched: the motors, manoRamping, and a MANO's manoClimb
            % (manoClimbService idles it later in the same pass).
        end

        function b = sidesBusy(obj)          % (2591-2593)
            b = obj.rightSide.phase ~= obj.S_IDLE || obj.leftSidePhase ~= obj.S_IDLE;
        end

        function b = servoBusy(obj)          % (2595-2598): dance/talk/wrist are idle in the twin
            b = obj.rightSide.phase ~= obj.S_IDLE || obj.leftSidePhase ~= obj.S_IDLE;
        end

        function servosService(obj, now)
            % (2646-2655). dance/talk/wrist/explain/servotest/sv and the left
            % side (high five) are not in the twin: they would stay idle.
            obj.sideService(now);
        end

        function printHelp(obj)
            % (2668-2692) the text is read from the .ino by fw_params
            for i = 1:numel(obj.P.helpLines)
                obj.serialPrintln(obj.P.helpLines{i});
            end
        end
    end

    % =================================================================
    %  TELEMETRY FOR THE TWIN (2943-2997, 19f75294 and newer)
    % =================================================================
    methods
        function n = availableForWrite(obj)
            % Serial.availableForWrite(): free room in the transmit buffer.
            % The twin's buffer is always empty (SERIAL_TX_ROOM = 63, see the top).
            n = obj.SERIAL_TX_ROOM;
        end

        function ok = telPrint(obj, line, n)
            % bool telPrint(const char *line, int n)  (2962-2966)
            % Prints only when the buffer has room for all of it + CR LF, so
            % loop() never waits. The line goes to obj.telemetry, not obj.log.
            if n <= 0 || obj.availableForWrite() < n + 2                     % (2963)
                ok = false;
                return
            end
            obj.telemetry(end + 1) = struct('t_ms', obj.nowMs, 'text', line);   % Serial.println(line) (2964)
            ok = true;
        end

        function telemetryService(obj, now)
            % void telemetryService(uint32_t now)  (2968-2997), last in loop().
            % While a mano or a bow runs: "T,START,1", then one line every
            % TEL_MS (50 ms; the first one at once), and "T,END,<skipped>"
            % when it is over. A line that does not fit is skipped and counted.
            P = obj.P;
            active = obj.rightSide.phase ~= obj.S_IDLE || obj.manoClimb ~= obj.MC_IDLE;   % (2969)
            bufSize = P.TEL_BUF_SIZE;                                        % char buf[64]; (2970)
            if ~active
                if obj.telOn                                                 % (2972) the run is over
                    [txt, n] = cSnprintf(bufSize, sprintf('T,END,%d', obj.telSkipped));   % (2973)
                    if obj.telPrint(txt, n), obj.telOn = false; end          % (2974) no room: next pass
                end
                return
            end
            if ~obj.telOn                                                    % (2978) a run has begun
                [txt, n] = cSnprintf(bufSize, sprintf('T,START,%d', P.TEL_LAYOUT));   % (2979)
                if ~obj.telPrint(txt, n), return; end                        % (2980)
                obj.telOn      = true;                                       % (2981)
                obj.telSkipped = 0;                                          % (2982)
                obj.telStart   = u32(now);                                   % (2983)
                obj.telAt      = u32(now - P.TEL_MS);                        % (2984) first sample at once
            end
            if wrap32(now - obj.telAt) < P.TEL_MS, return; end               % (2986)
            obj.telAt = u32(now);                                            % (2987)
            R = obj.RIGHT;  C = obj.CLIMB;
            line = sprintf('T,%d,%d,%d,%d,%d,%d,%d,%d,%d,%d,%d,%d,%d', ...   % (2988-2995)
                u32(now - obj.telStart), ...                                 % %lu (unsigned long)(now - telStart)
                obj.readCount(R), obj.motor(R).current, ...                  % %ld readCount, %d current
                wrap32(double(fix(obj.motor(R).posTarget * single(10)))), ...   % %ld (long)(posTarget * 10.0f)
                castInt(obj.motor(R).holdI * single(10)), ...                % %d (int)(holdI * 10.0f)
                obj.readCount(C), obj.motor(C).current, ...
                castInt(obj.motor(C).holdI * single(10)), ...
                double(obj.topHit()) + 2 * double(obj.bottomHit()), ...      % TOP 1 + BOTTOM 2
                obj.rightSide.phase, obj.manoClimb, ...
                obj.manoServos(obj.ELBOW).pos, obj.manoServos(obj.WRIST).pos);
            [txt, n] = cSnprintf(bufSize, line);
            if n >= bufSize || ~obj.telPrint(txt, n)                         % (2996)
                obj.telSkipped = mod(obj.telSkipped + 1, 65536);             % uint16_t
            end
        end
    end

    % =================================================================
    %  SERIAL INPUT (2662-2936)
    % =================================================================
    methods
        function serialService(obj, now)
            % (2927-2936) every line typed up to now is read and run, in order.
            if isempty(obj.rxQueue), return; end
            due = [obj.rxQueue.t_ms] <= now;
            if ~any(due), return; end
            lines = {obj.rxQueue(due).text};
            obj.rxQueue(due) = [];
            maxLen = obj.P.LINE_BUF_SIZE - 1;          % lineBuf[32]: 31 characters fit (2933)
            for i = 1:numel(lines)
                buf = lines{i};
                buf(buf == sprintf('\r')) = [];        % '\r' is skipped (2931)
                if numel(buf) > maxLen, buf = buf(1:maxLen); end
                obj.runLine(buf, now);
            end
        end

        function runLine(obj, cmd, now)
            % (2884-2925)
            while ~isempty(cmd) && cmd(1) == ' ', cmd(1) = []; end
            if isempty(cmd), return; end
            if (cmd(1) == '1' || cmd(1) == '2') && numel(cmd) >= 2 && cmd(2) == ' '   % one wheel (2892)
                v = wrap16(cAtol(cmd(3:end)));
                if cmd(1) == '1', obj.serialPrint('Motor 1: '); else, obj.serialPrint('Motor 2: '); end
                obj.serialPrintln(sprintf('%d', v));
                obj.twinNote('the feet are not in the twin');
                return
            end
            cmd = lower(cmd);                                                 % (2900)
            % The servo shows (dance, talk, wrist, head, hifive, explain,
            % servotest, sv...) are NOT in the twin. When the firmware would
            % refuse them (a mano is running) the twin prints the same refusal.
            % When it would START them, the twin only leaves a note: the robot
            % would then be busy with something the twin does not have, so a
            % run that uses them is not a faithful run (see obj.notes).
            busyAll = obj.servoBusy() || obj.phase ~= obj.A_IDLE;
            switch cmd
                case 'mano'
                    obj.startSide();                                          % (2905)
                    return
                case {'dance', 'talk'}                                        % startDance 1453, startTalk 1545
                    if busyAll, obj.serialPrintln('Busy - send d to stop first');
                    else, obj.notModelled(cmd); end
                    return
                case 'wrist'                                                  % startWrist 1603
                    if obj.sidesBusy(), obj.serialPrintln('Busy - send d to stop first');
                    else, obj.notModelled(cmd); end
                    return
                case 'head'                                                   % startHeadShake 1311-1319
                    obj.serialPrintln('HEAD: looking left and right');        % (1318) unless a shake is running
                    obj.notModelled(cmd);
                    return
                case 'hifive'                                                 % startSide(leftSide) 1917-1923
                    if obj.phase ~= obj.A_IDLE || obj.sidesBusy()
                        obj.serialPrintln('Busy - send d to stop first');
                    else
                        obj.notModelled(cmd);
                    end
                    return
                case 'explain'                                                % startExplain 2198-2202
                    if busyAll, obj.serialPrintln('Busy - send d to stop first');
                    else, obj.notModelled(cmd); end
                    return
                case 'headc'                                                  % (2908-2913)
                    obj.serialPrintln('HEAD: centre, arms untouched');
                    return
            end
            if strncmp(cmd, 'servotest', 9) && (numel(cmd) == 9 || cmd(10) == ' ')   % startServoTest 2332-2336
                if busyAll, obj.serialPrintln('Busy - send d to stop first');
                else, obj.notModelled(cmd); end
                return
            end
            if obj.svLine(cmd), return; end                                   % (2918)
            if obj.climbLine(cmd), return; end                                % (2919)
            if obj.armLine(cmd), return; end                                  % (2920)
            for c = cmd                                                       % (2922-2924)
                if c ~= ' ', obj.handleKey(c, now); end
            end
        end

        function handled = svLine(obj, cmd)
            % (2530-2572) the sv commands are not in the twin, but their
            % refusal during a mano is (svCanStart 2471-2475).
            toks = cTokens(cmd);
            handled = ~isempty(toks) && any(strcmp(toks{1}, {'svrest', 'svmano', 'svhifive', 'sv'}));
            if ~handled, return; end
            isSv = strcmp(toks{1}, 'sv');
            if isSv && numel(toks) >= 2 && ~any(cAtol(toks{2}) == [16 8 27 26 28])   % svServoFor (2439-2446)
                obj.serialPrintln('SV: pin must be 16, 8, 27, 26 or 28');           % (2563)
                return
            end
            % svrest / svmano / svhifive / "sv <pin> <angle>" ask svCanStart()
            if (~isSv || numel(toks) >= 3) && (obj.servoBusy() || obj.phase ~= obj.A_IDLE)
                obj.serialPrintln('Busy - send d to stop first');
                return
            end
            obj.notModelled(cmd);
        end

        function notModelled(obj, cmd)
            % A twin note: the robot would run something the twin does not have.
            obj.twinNote(sprintf('"%s" is not modelled in the twin - ignored', cmd));
        end

        function handled = climbLine(obj, cmd)
            % bool climbLine(char *cmd)  (2802-2882)
            P = obj.P;
            C = obj.CLIMB;
            toks = cTokens(cmd);
            handled = false;
            if isempty(toks) || toks{1}(1) ~= 'c', return; end
            w = toks{1};
            ti = 2;                                          % next strtok() token
            handled = true;
            % (2810-2816) "bow" firmware: "climb" while a bow runs, or while a
            % mano runs at all (its arm may still be coming down), changes nothing.
            if obj.hasBow && strcmp(w, 'climb')
                if obj.manoClimb ~= obj.MC_IDLE && obj.bowAlone
                    obj.serialPrintln('Already doing that');
                    return
                end
                if obj.manoClimb ~= obj.MC_IDLE || obj.rightSide.phase ~= obj.S_IDLE
                    obj.serialPrintln('Busy - the mano is running, wait for it to finish');
                    return
                end
            end
            % (2817-2825) any other climb command takes the climb from the bow
            if any(strcmp(w, {'climb', 'ca', 'ch', 'cs', 'cstop', 'c+', 'c-', 'cset', 'cinv', 'cenc'}))
                if obj.manoClimb ~= obj.MC_IDLE              % the operator has the climb now
                    obj.manoClimb = obj.MC_IDLE;
                    obj.bowAlone  = false;
                    obj.climbHoldHere();                     % its run ends here, even if this command is refused
                end
            end
            switch w
                case 'climb'
                    if obj.hasBow
                        % (2827-2836) the BOW, the same as in the mano, with no
                        % arm: UP to TOP, 3 s, DOWN to BOTTOM, motor off
                        % (manoClimbService). Any [spd] after it is ignored.
                        obj.bowAlone = true;
                        obj.serialPrintln('CLIMB: up to the TOP switch, 3 s, down to the BOTTOM switch');
                        obj.manoClimbStart();
                    else
                        % "hold" firmware (fab7a083 lines 2711-2716): UP until TOP, then hold
                        spd = nextArg(toks, ti, obj.climbSpeed);
                        if obj.goToAngle(C, obj.motorAngle(C) - P.CLIMB_RUN_DEG, wrap16(spd))
                            obj.climbRunDir = -1;
                            obj.serialPrintln('CLIMB');
                        end
                    end
                case 'ca'
                    if ti > numel(toks), obj.serialPrintln('CA <deg> [speed]'); return; end
                    deg = cAtof(toks{ti}) + P.C_TARGET_OFFSET;
                    spd = nextArg(toks, ti + 1, obj.climbSpeed);
                    obj.goToAngle(C, deg, wrap16(spd));
                case 'ch'                                    % DOWN until BOTTOM, then off
                    spd = nextArg(toks, ti, obj.climbReturnSpeed);
                    if obj.goToAngle(C, obj.motorAngle(C) + P.CLIMB_RUN_DEG, wrap16(spd))
                        obj.climbRunDir = 1;
                    elseif obj.climbRestsOnBottom()
                        obj.stopMotor(C);
                    else
                        obj.serialPrintln('! CLIMB: BOTTOM switch (D14) reads pressed away from the bottom - holding, check D14');
                    end
                case {'cs', 'cstop'}
                    m = obj.motor(C);
                    if ~m.posMode && m.current == 0 && m.target == 0
                        obj.serialPrintln('CLIMB: already stopped');
                        return
                    end
                    obj.goToAngle(C, obj.motorAngle(C), obj.climbSpeed);
                    obj.serialPrintln('CLIMB: stopped, holding where it is');
                case 'c+'                                    % down 5 deg
                    obj.goToAngle(C, obj.motorAngle(C) + P.JOG_DEG, obj.climbSpeed);
                case 'c-'                                    % up (climb) 5 deg
                    obj.goToAngle(C, obj.motorAngle(C) - P.JOG_DEG, obj.climbSpeed);
                case 'cset'
                    obj.setInitialAngle(C);
                case 'cinv'
                    obj.stopMotor(C);
                    obj.outputMotor(C, 0);
                    obj.motor(C).invert = ~obj.motor(C).invert;
                    obj.serialPrint('> Climb motor invert = '); obj.serialPrintln(obj.yesNo(obj.motor(C).invert));
                case 'cenc'
                    obj.stopMotor(C);
                    obj.outputMotor(C, 0);
                    obj.motor(C).encInvert = ~obj.motor(C).encInvert;
                    obj.setEncCount(C, -(obj.encRaw(C) + obj.encOffset(C)));   % encCount = -encCount
                    obj.serialPrint('> Climb encoder invert = '); obj.serialPrintln(obj.yesNo(obj.motor(C).encInvert));
                case 'cspeed'
                    obj.climbSpeed = iconstrain(nextArg(toks, ti, obj.climbSpeed), 0, 100);
                    obj.serialPrint('> Climb speed = '); obj.serialPrintln(sprintf('%d', obj.climbSpeed));
                case 'crspeed'
                    obj.climbReturnSpeed = iconstrain(nextArg(toks, ti, obj.climbReturnSpeed), 0, 100);
                    obj.serialPrint('> Climb return speed = '); obj.serialPrintln(sprintf('%d', obj.climbReturnSpeed));
                case 'cstatus'
                    obj.printMotorStatus(C);
                    obj.printSwitches();
                otherwise
                    handled = false;
            end
        end

        function handled = armLine(obj, cmd)
            % bool armLine(char *cmd)  (2779-2799)
            toks = cTokens(cmd);
            handled = false;
            if isempty(toks) || numel(toks{1}) < 2, return; end
            w = toks{1};
            ti = 2;
            handled = true;
            switch w
                case 'speed'
                    obj.defaultSpeed = iconstrain(nextArg(toks, ti, obj.defaultSpeed), 0, 100);
                    obj.serialPrint('> Speed = '); obj.serialPrintln(sprintf('%d', obj.defaultSpeed));
                case 'rspeed'
                    obj.returnSpeed = iconstrain(nextArg(toks, ti, obj.returnSpeed), 0, 100);
                    obj.serialPrint('> Reverse speed = '); obj.serialPrintln(sprintf('%d', obj.returnSpeed));
                case 'status'
                    obj.printArmStatus();
                case {'stop', 'home'}
                    obj.armsCommand('d');
                case 'estop'
                    obj.cancelServoMoves();
                    obj.phase = obj.A_IDLE;
                    obj.emergencyStop();
                case 'set'
                    if obj.phase ~= obj.A_IDLE || obj.servoBusy()
                        obj.serialPrintln('Busy - send d to stop first');
                        return
                    end
                    obj.setInitialAngle(obj.LEFT);
                    obj.setInitialAngle(obj.RIGHT);
                otherwise
                    if w(1) == 'l' && obj.armWordCommand(obj.LEFT, w(2:end), toks, ti), return; end
                    if w(1) == 'r' && obj.armWordCommand(obj.RIGHT, w(2:end), toks, ti), return; end
                    handled = false;
            end
        end

        function handled = armWordCommand(obj, k, sub, toks, ti)
            % bool armWordCommand(Motor &m, const char *sub)  (2734-2777)
            P = obj.P;
            if strcmp(sub, 's')                               % ls / rs: stop + back to 0
                obj.cancelServoMoves();
                obj.phase = obj.A_IDLE;
                obj.serialPrint('> '); obj.serialPrint(obj.motor(k).name);
                obj.serialPrintln(' stop, returning to initial angle');
                obj.goToAngle(k, obj.armStartDeg(k), obj.returnSpeed);
                handled = true;
                return
            end
            handled = any(strcmp(sub, {'a', 'h', 'z', 'set', '+', '-', 'inv', 'enc'}));
            if ~handled, return; end
            if obj.phase ~= obj.A_IDLE || obj.servoBusy()
                obj.serialPrintln('Busy - send d to stop first');
                return
            end
            switch sub
                case 'a'
                    if ti > numel(toks)
                        obj.serialPrint(obj.motor(k).letter); obj.serialPrintln('A <deg> [speed]');
                        return
                    end
                    if obj.motor(k).id == 0, off = P.L_TARGET_OFFSET; else, off = P.R_TARGET_OFFSET; end
                    deg = cAtof(toks{ti}) + off;
                    obj.goToAngle(k, deg, wrap16(nextArg(toks, ti + 1, -1)));
                case 'h'
                    obj.goToAngle(k, obj.armStartDeg(k), wrap16(nextArg(toks, ti, obj.returnSpeed)));
                case {'z', 'set'}
                    obj.setInitialAngle(k);
                case '+'
                    obj.nudge(k, +1);
                case '-'
                    obj.nudge(k, -1);
                case 'inv'
                    obj.stopMotor(k);
                    obj.outputMotor(k, 0);
                    obj.motor(k).invert = ~obj.motor(k).invert;
                    obj.serialPrint('> '); obj.serialPrint(obj.motor(k).name);
                    obj.serialPrint(' motor invert = '); obj.serialPrintln(obj.yesNo(obj.motor(k).invert));
                case 'enc'
                    obj.stopMotor(k);
                    obj.outputMotor(k, 0);
                    obj.motor(k).encInvert = ~obj.motor(k).encInvert;
                    obj.setEncCount(k, -(obj.encRaw(k) + obj.encOffset(k)));
                    obj.serialPrint('> '); obj.serialPrint(obj.motor(k).name);
                    obj.serialPrint(' encoder invert = '); obj.serialPrintln(obj.yesNo(obj.motor(k).encInvert));
            end
        end

        function handleKey(obj, c, ~)
            % void handleKey(char c, uint32_t now)  (2694-2727)
            c = lower(c);
            switch c
                case {'f', 'b', 's', 'l', 'r', '+', '-'}               % FEET
                    obj.feetCommand(c);                              % 's' also cancelDance(): idle
                case {'u', 'd', 'p', 'a', 'z', 'k', 'm'}               % ARMS
                    obj.armsCommand(c);
                case 'w'
                    if obj.phase ~= obj.A_IDLE || obj.servoBusy()
                        obj.serialPrintln('Busy - send d to stop first');
                        return
                    end
                    obj.goToAngle(obj.LEFT, obj.P.W_KEY_ANGLE, obj.defaultSpeed);
                case 'e'
                    obj.nudge(obj.LEFT, +1);
                case 'x'
                    obj.armsCommand('d');
                case {'i', 'o', 'v'}                                   % HEAD
                    obj.twinNote(sprintf('head key "%s" is not modelled in the twin', c));
                case '?'
                    obj.printHelp();
                otherwise
                    obj.serialPrintln('Unknown command');
            end
        end

        function feetCommand(obj, c)
            % (313-323): only the prints (the feet are not in the twin)
            switch c
                case 'f', obj.serialPrintln('Forward');
                case 'b', obj.serialPrintln('Backward');
                case 's', obj.serialPrintln('Stop');
                case 'l', obj.serialPrintln('Spin left');
                case 'r', obj.serialPrintln('Spin right');
                case '+'
                    obj.speedSet = min(255, obj.speedSet + 25);
                    obj.serialPrint('Speed set: '); obj.serialPrintln(sprintf('%d', obj.speedSet));
                case '-'
                    obj.speedSet = max(0, obj.speedSet - 25);
                    obj.serialPrint('Speed set: '); obj.serialPrintln(sprintf('%d', obj.speedSet));
            end
        end
    end
end


% =====================================================================
%  Local helper functions: the C / Arduino arithmetic rules
% =====================================================================

function y = wrap16(x)
% Keep the low 16 bits as a signed AVR "int": 100000 -> -31072.
y = mod(x + 32768, 65536) - 32768;
end

function y = wrap32(x)
% Signed 32-bit "long": (long)(a - b) of two unsigned long times.
y = mod(x + 2^31, 2^32) - 2^31;
end

function y = u32(x)
% "unsigned long" (millis) arithmetic: the difference mod 2^32.
y = mod(x, 2^32);
end

function v = castInt(x)
% (int)x for a float x on the Mega: cut the decimals toward zero, then
% keep the low 16 bits (avr-gcc: __fixsfsi to 32 bits, low half used).
v = wrap16(double(fix(x)));
end

function y = iconstrain(x, lo, hi)
% Arduino constrain() for whole numbers: ((x)<(lo)?(lo):((x)>(hi)?(hi):(x)))
if x < lo, y = lo; elseif x > hi, y = hi; else, y = x; end
end

function y = fconstrain(x, lo, hi)
% constrain() with a float: the result is a float even when a limit is an int.
if x < lo, y = single(lo); elseif x > hi, y = single(hi); else, y = single(x); end
end

function y = fmin(a, b)
% Arduino min(a,b) = ((a)<(b)?(a):(b)): on a tie it returns b.
if a < b, y = a; else, y = b; end
end

function y = fmax(a, b)
% Arduino max(a,b) = ((a)>(b)?(a):(b)): on a tie it returns b.
if a > b, y = a; else, y = b; end
end

function [txt, n] = cSnprintf(bufSize, full)
% snprintf(buf, bufSize, ...): n = how long the whole text is; buf keeps
% at most bufSize - 1 characters of it (+ the 0 at the end).
n = numel(full);
txt = full(1:min(n, bufSize - 1));
end

function toks = cTokens(s)
% strtok(buf, " ,\t") again and again: the words between spaces, commas, tabs.
toks = regexp(s, '[^ ,\t]+', 'match');
end

function v = nextArg(toks, ti, fallback)
% long nextArg(long fallback)  (2729-2732): the next word as a whole number.
if ti <= numel(toks), v = cAtol(toks{ti}); else, v = fallback; end
end

function v = cAtol(s)
% C atol(): leading spaces, a sign, digits; anything else stops it (0 if none).
t = regexp(s, '^\s*[+-]?\d+', 'match', 'once');
if isempty(t), v = 0; else, v = wrap32(str2double(t)); end
end

function v = cAtof(s)
% C atof() on the Mega: the leading number, as a 32-bit float (0 if none).
t = regexp(s, '^\s*[+-]?(\d+\.?\d*|\.\d+)([eE][+-]?\d+)?', 'match', 'once');
if isempty(t), v = single(0); else, v = single(str2double(t)); end
end
