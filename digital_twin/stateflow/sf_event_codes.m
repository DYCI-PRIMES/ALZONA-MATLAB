function T = sf_event_codes(P)
%SF_EVENT_CODES  The event codes of the Stateflow controller: one per line the firmware prints.
%   T = sf_event_codes(P)   P = fw_params(...) of the firmware (the two bow
%                           time-out lines are read from it)
%
%   The Stateflow chart (alzona_controller.slx) cannot print text. Where the
%   firmware calls Serial.println(), the chart puts an EVENT CODE on its
%   output "eventCodes" (and up to two numbers the line shows on eventV1,
%   eventV2). This table is the ONE list of the codes:
%     * build_alzona_controller.m gives the chart one constant EV_<name> per row
%     * sf_compare_case.m turns every line the replica (AlzonaFirmware)
%       printed back into a code with the regular expression "pattern",
%       so both can be compared pass by pass.
%
%   Columns of T:
%     name     the constant's name without "EV_"
%     code     its number. kind "motor": code + 1/2/3 for the Left/Right/Climb
%              motor; kind "who": code for "MANO: ...", code + 1 for "CLIMB: ..."
%     kind     "plain", "motor" or "who"
%     nVals    how many numbers of the line the chart reports (0, 1 or 2)
%     pattern  the line as the replica prints it (regular expression; the
%              motor / who part and the numbers are the groups ( ))

esc = @(s) regexptranslate('escape', char(s));
M = '(Left|Right|Climb)';
W = '(MANO|CLIMB)';
rows = {
  % name                  code  kind     nVals  pattern
  'SETUP'                 1     'plain'  0      '' % setup()'s boot text, all lines of the first pass
  'GOTO'                  10    'motor'  2      ['^> ' M ' -> (\S+) deg at up to (-?\d+)%$']
  'REACHED'               20    'motor'  1      ['^> ' M ' reached (\S+) deg \(holding\)$']
  'ABORT_RUNAWAY'         30    'motor'  0      ['^! ' M ' angle move stopped: moving the wrong way\. Try LENC / RENC / CENC\.$']
  'ABORT_STALL'           40    'motor'  0      ['^! ' M ' angle move stopped: not moving even at full power \(blocked, or encoder unplugged\)\.$']
  'ABORT_SILENT'          50    'motor'  0      ['^! ' M ' angle move stopped: no encoder count at all - encoder cable loose, or the arm cannot move\.$']
  'ABORT_MANO_SILENT'     60    'motor'  0      ['^! ' M ' angle move stopped: mano: no encoder count - encoder cable loose\?$']
  'ABORT_MANO_LAG'        70    'motor'  0      ['^! ' M ' angle move stopped: mano: the arm is not moving \(blocked, or encoder loose\)\.$']
  'AT_LIMIT'              80    'motor'  1      ['^! ' M ' at limit \((\S+) deg\)$']
  'SET_ZERO'              90    'motor'  1      ['^> ' M ' was at (\S+) deg, now set as 0 deg \(initial angle\)$']
  'TOP_STOP'              101   'plain'  0      '^! TOP limit switch \(D15\) - stopped climbing$'
  'BOTTOM_STOP'           102   'plain'  0      '^! BOTTOM limit switch \(D14\) - stopped going down$'
  'TOP_REFUSE'            103   'plain'  0      '^! TOP limit switch \(D15\) is pressed - cannot climb further$'
  'BOTTOM_REFUSE'         104   'plain'  0      '^! BOTTOM limit switch \(D14\) is pressed - cannot go down further$'
  'CLIMB_HOLD'            105   'plain'  0      '^CLIMB: holding where it is$'
  'CLIMB_DONE_BOTTOM'     106   'plain'  0      '^CLIMB DONE - at the BOTTOM switch \(D14\), motor off$'
  'CLIMB_DONE_TOP'        107   'plain'  1      '^CLIMB DONE - at the TOP switch \(D15\) at (\S+) deg, holding just below it$'
  'CLIMB_NO_BOTTOM'       108   'plain'  0      '^! CLIMB: no BOTTOM switch \(D14\) after the full distance - holding here$'
  'CLIMB_NO_TOP'          109   'plain'  0      '^! CLIMB: no TOP switch \(D15\) after the full distance - holding here$'
  'ESTOP'                 110   'plain'  0      '^!!! EMERGENCY STOP: all REV motors off \(arms \+ climb\)\. Send any move command to continue\.$'
  'CLIMB_STOPPED_HOLD'    111   'plain'  0      '^CLIMB: stopped, holding where it is$'
  'CLIMB_ALREADY_STOPPED' 112   'plain'  0      '^CLIMB: already stopped$'
  'CH_BOTTOM_AWAY'        113   'plain'  0      '^! CLIMB: BOTTOM switch \(D14\) reads pressed away from the bottom - holding, check D14$'
  'MANO_START'            201   'plain'  0      '^MANO: arm up with the elbow - and the climb up to the TOP switch$'
  'BUSY_D'                202   'plain'  0      '^Busy - send d to stop first$'
  'ALREADY'               203   'plain'  0      '^Already doing that$'
  'BUSY_CLIMB'            204   'plain'  0      '^Busy - the climb is moving, send cstop first$'
  'BUSY_MANO'             205   'plain'  0      '^Busy - the mano is running, wait for it to finish$'
  'CLIMB_BOW_START'       206   'plain'  0      '^CLIMB: up to the TOP switch, 3 s, down to the BOTTOM switch$'
  'BOW_GOING_DOWN'        220   'who'    0      ['^' W ': climb going down to the BOTTOM switch \(D14\)$']
  'BOW_CANNOT_DOWN'       222   'who'    0      ['^! ' W ': the climb could not go down \(BOTTOM switch D14\?\) - it holds there$']
  'BOW_TOP_ALREADY'       224   'who'    0      ['^' W ': climb at the TOP switch already - down in 3 s$']
  'BOW_NO_TOP'            226   'who'    0      ['^! ' W ': ' esc(P.MANO_CLIMB_UP_MSG) '$']
  'BOW_AT_TOP'            228   'who'    0      ['^' W ': climb at the TOP switch - down in 3 s$']
  'BOW_STOPPED_EARLY'     230   'who'    0      ['^! ' W ': the climb stopped before the TOP switch - down in 3 s$']
  'BOW_NO_BOTTOM'         232   'who'    0      ['^! ' W ': ' esc(P.MANO_CLIMB_DOWN_MSG) '$']
  'MANO_WRIST_BACK'       240   'plain'  0      '^MANO: wrist back, then the arm down with the elbow$'
  'SIDE_FAIL_BACK'        241   'plain'  0      '^Right arm move stopped - going back to the start$'
  'SIDE_FAIL_STOP'        242   'plain'  0      '^Right arm move stopped - send STATUS, check the motor / encoder$'
  'SIDE_BACK_AT_START'    243   'plain'  0      '^Right arm back at the start$'
  'MANO_ARM_DONE_WAIT'    244   'plain'  0      '^MANO: arm done - waiting for the climb$'
  'MANO_DONE'             245   'plain'  0      '^MANO DONE - arm and climb back$'
  'STOP'                  250   'plain'  0      '^STOP - arms going back to the start$'
  'ARMS_DONE'             251   'plain'  0      '^DONE - arms at the start$'
  'RS_STOP'               253   'plain'  0      '^> Right stop, returning to initial angle$'
  'UNKNOWN'               999   'plain'  0      '' % a line no pattern knows (the chart never sends it)
};
T = cell2table(rows, 'VariableNames', {'name', 'code', 'kind', 'nVals', 'pattern'});
T.name = string(T.name);
T.kind = string(T.kind);
T.pattern = string(T.pattern);
end
