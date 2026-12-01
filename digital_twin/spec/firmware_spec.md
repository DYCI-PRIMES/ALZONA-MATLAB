# ALZONA arm twin - firmware spec

Extracted from `wro_puertorico.ino` (sha256 `fab7a0835b999555...`) on 2026-11-27 by two independent readers + a reconciler (workflow wf_446c5092-8b8). Line numbers refer to that version.

## Constants

| name | value | unit | line | meaning |
|---|---|---|---|---|
| ARM_INITIAL_DEG | 0.0 | deg | 334 | restAtStart(m) calls stopMotor only when armStartDeg(m)==ARM_INITIAL_DEG (1037). For the right arm this is always true, since R_START_DEG is also 0. |
| R_START_DEG | 0.0 | deg | 335 | armStartDeg(rightMotor) (1034). Used as the elbow-start reference (1892), the down-ramp goal (1931) and the sideFailed test/return goal (1859-1860). |
| MANO_TARGET_DEG | 120.0 | deg | 336 | rightSide.upDeg (1711). Goal of the up ramp (startSide 1833). |
| MANO_ARM_SPEED | 8 | % duty | 341 | spd passed to goToAngle in manoRampStart (1648), so posMaxSpeed=8. It has NO effect on the output: posReached is forced true (1649), so only the hold law runs, and posMaxSpeed is read only in the moving branch (828). It appears only in the print '> Right -> X deg at up to 8%'. |
| MANO_ARM_UP_DEG_S | 30.0 | deg/s | 344 | Speed at which the up-ramp target slides (1833). 0 to 120 deg takes 4000 ms, so rampMs=4000. The comment '~4 s for 115 deg' is stale. |
| MANO_ARM_DOWN_DEG_S | 6.0 | deg/s | 345 | Speed at which the down-ramp target slides (1931). About 120 to 0 deg takes about 20000 ms (rampMs = /0-from//6*1000). |
| MANO_ELBOW_FROM_DEG | 40.0 | deg | 346 | In S_ARM_UP the elbow target is latched to 120 once motorAngle(right)-0 >= 40 (1892-1893). With the quantisation that means right count >= 59 (40.07 deg; 58 counts = 39.39 deg). |
| MANO_LEAD_DEG | 8.0 | deg | 347 | The ramp target is clamped to <= here+8 going up and >= here-8 going down (1690-1691). It can be pulled BACK when the arm lags. |
| MANO_LAG_MS | 1500 | ms | 348 | Ramp lag guard: abort when /manoTarget-here/ > 3.0 deg AND (long)(now-manoLastMoveMs) > 1500 (1697). |
| defaultSpeed | 20 (global int, set by 'speed <n>' at 2679) | % duty | 353 | goToAngle default when spd<0 and deg!=0 (713). Not used by the right mano. |
| returnSpeed | 5 (global int, set by 'rspeed <n>' at 2680, accepted during a mano) | % duty | 354 | posMaxSpeed of the right arm's return in sideFailed (1860), d/x/stop/home bothToStart (1052) and ls/rs (2633). posMaxSpeed = max(clamp(returnSpeed,0,100),5). |
| rampStep | 3 (global int, never changed) | % per 10 ms motor tick | 355 | Slew limit of m.current toward m.target in rampMotor (590-596). |
| JOG_DEG | 5.0 | deg | 359 | Used by c+/c- and the k/m nudges. Not used by the mano. |
| R_TARGET_OFFSET | 20 | deg | 364 | Added only to 'ra <deg>' targets (2644). Not used by the mano. |
| R_MIN_DEG / R_MAX_DEG | -90 / 150 | deg | 368 | Right-arm soft limits. goToAngle constrains deg to them (711); enforceLimits uses them (864-865). |
| limitsOn | true (never changed anywhere) | bool | 369 | Enables the clamp in goToAngle (711) and enforceLimits (861). |
| R_MOTOR_INVERT / R_ENCODER_INVERT | false / false | bool | 373 | Right arm: + output drives RPWM D36 (pwm ch 2), and the count is not negated. + angle = up/forward (332). |
| climbSpeed | 35 (global int, set by 'cspeed' at 2750) | % duty | 377 | posMaxSpeed for climbStartUp (983), climbHoldHere (974), cs, c+ and c-. |
| climbReturnSpeed | 35 (global int, set by 'crspeed' at 2753) | % duty | 378 | posMaxSpeed for climbStartDown (989) and ch. |
| CLIMB_RUN_DEG | 100000.0 | deg (climb) | 390 | A run aims at here-100000 (up, 983) or here+100000 (down, 989), so only a switch, a guard or a timeout ends it. aerr ~1e5 at the start of a run triggers the int16 issue at 827 (see open questions). |
| C_TARGET_OFFSET | 20 | deg | 391 | Used by 'ca' only (2720). |
| C_MIN_DEG / C_MAX_DEG | -200000 / +200000 (= -/+2*CLIMB_RUN_DEG) | deg | 392 | Climb soft limits. In practice there is none. |
| C_ENC_SILENT_MS | 1500 (uint16) | ms | 397 | Encoder-silent abort time for the climb in updatePosition's moving branch (841). |
| SWITCH_SURE | 3 (uint8) | 10 ms samples | 400 | A switch event fires when its counter == 3 (675, 682). The 'sure' state is counter >= 3 (722, 726, 996, 1008, 1796). |
| SWITCH_BACKOFF_DEG | 4.0 | deg (climb) | 403 | After a TOP event: posTarget += 4, i.e. 4 deg below the top (679). After a BOTTOM event with goingDown: posTarget -= 4 (688). For runs DOWN, climbService turns the motor off in the same pass (1010-1013), so no back-off hold happens there. |
| C_MOTOR_INVERT / C_ENCODER_INVERT | false / false | bool | 406 | Climb: + output drives RPWM D39 (pwm ch 4). Climb sign: + = DOWN, - = CLIMBING (375). The comments (404-406) describe flips, but the live values are false/false. |
| LIMIT_TOP_PIN / LIMIT_BOTTOM_PIN | 15 / 14 | pin | 410 | INPUT_PULLUP (618-619); pressed = LOW (614-615); normally-open switches to GND (41-42). TOP stops - (climbing) motion and BOTTOM stops + (down) motion. Lines 410-411. |
| Right BTS7960 pins | R_RPWM 36 = pwm ch 2 = chFwd; R_LPWM 37 = ch 3 = chRev; R_EN 38 (R_EN+L_EN tied) | pin | 418 | Lines 418-420, 465, 534. EN is held HIGH from armsSetup (1101) on and never cleared again. |
| Climb BTS7960 pins | C_RPWM 39 = ch 4 = chFwd; C_LPWM 40 = ch 5 = chRev; C_EN 41 | pin | 421 | Lines 421-423, 465, 536. |
| R_ENC_A / R_ENC_B | 29 / 30 (encoder id 1) | pin | 427 | Polled in the Timer2 ISR (508-512). |
| C_ENC_A / C_ENC_B | 43 / 42 (encoder id 2) | pin | 429 | Polled in the Timer2 ISR. |
| ENCODER_CPR | 28.0 | counts per motor-shaft rev (x4 decode) | 437 | HD Hex encoder. |
| R_GEAR_RATIO | (76/21)*(68/13) = 5168/273 = 18.930403 | ratio | 439 | Right shoulder, UltraPlanetary 4:1 + 5:1 (actual ratios). |
| C_GEAR_RATIO | (68/13)^2 = 4624/169 = 27.360947 | ratio | 440 | Climb 5:1 + 5:1 (26 Nov 2026). |
| rightMotor.countsPerDeg (derived) | 28*18.930403/360 = 1.4723647 (single); 1 count = 0.679180 deg | counts/deg | 534 | motorAngle = readCount/countsPerDeg (549-551). The arm angle is quantised to 0.679 deg. |
| climbMotor.countsPerDeg (derived) | 28*27.360947/360 = 2.1280736; 1 count = 0.469909 deg | counts/deg | 536 | Climb angle conversion. |
| PWM_STEPS | 100 | steps | 443 | Software PWM resolution: 1 step = 1 %. The counter runs 0..99 (505). |
| Timer2 soft PWM | TCCR2A=CTC, TCCR2B prescaler 8 (2 MHz), OCR2A=99 -> ISR 20 kHz; PWM period 100 ticks = 5 ms = 200 Hz | Hz | 524 | Lines 524-527. The team's '20 kHz' is the ISR tick; the motor PWM carrier is 200 Hz with 1 % steps. The same ISR decodes all 3 encoders at 20 kHz. |
| QUAD_TABLE | {0,-1,1,0, 1,0,0,-1, -1,0,0,1, 0,1,-1,0}; index = 4*prev + new, state = 2*A + B | counts | 474 | x4 decode. 00->10->11->01->00 (A leads B) gives +1 per edge; a 2-bit jump counts 0. |
| RAMP_INTERVAL_MS | 10 (uint16) | ms | 444 | updateArmMotors does its work when millis()-lastRampMs >= 10, then sets lastRampMs = that millis() (882-883). |
| POS_KP | 1.0 | % per deg | 447 | Moving branch: spd = (int)(aerr*POS_KP) (827). |
| POS_MIN_SPEED | 5 | % duty | 448 | Lower clamp of spd (828) and floor of posMaxSpeed (738). |
| POS_TOLERANCE | 1.0 | deg | 449 | Reached when aerr <= 1 (781). Hold law has no P/I update when aerr <= 1 (792). Direction band of +/-1 in enforceSwitches (664, 666) and goToAngle (722, 726). sideFailed test '> 1' (1859). 2*POS_TOLERANCE = 2 deg = mano ramp end window (1703). |
| HOLD_KP | 2.0 | % per deg | 452 | Hold-law P gain (794, 796). |
| HOLD_KI | 0.05 | % per deg per updatePosition call (10 ms tick); not scaled by dt | 453 | Integral gain in hold (793) and moving (824) branches. |
| HOLD_I_ZONE | 15.0 | deg | 454 | Moving branch integrates only when aerr<15 or slow (821). Climb error clamp +/-15, so at most 0.75 %/tick (823). Encoder-silent guard in updatePosition needs posStartErr >= 15 (838). |
| HOLD_STUCK_MS | 300 (uint16) | ms | 455 | Arm: stuck = no count change for > 300 ms (812). Climb: slow = stuck = no 13-count progress toward the target for > 300 ms (817-818). |
| HOLD_MAX_SPEED | 60 | % duty | 456 | holdI clamp in the moving branch (824). Target clamp in the moving branch (830). Hold cap when not in a mano (790). Stall-guard level /current/ >= 60 (832). |
| POS_RUNAWAY_DEG | 20.0 | deg | 457 | Moving branch aborts when aerr > posStartErr + 20 (802). |
| POS_STALL_MS | 1500 (uint16) | ms | 458 | Moving branch aborts when stuck and /current/ has been >= 60 for > 1500 ms (832-835). |
| ENC_SILENT_OUT | 20 | % duty | 459 | Encoder-silent guards arm when /current - moveStartOut/ >= 20 (839, 1675). |
| ENC_SILENT_MS | 300 (uint16) | ms | 460 | Silent abort time for the arms in updatePosition (841) and in manoRampService (1677). |
| C_PROGRESS_COUNTS | 13 (= 6.109 deg climb) | counts | 612 | Climb 'progress' = >= 13 counts toward the target since cProgCount (815-816). Otherwise it is slow/stuck after 300 ms. 13 counts per 300 ms = 43.3 counts/s = 20.4 deg/s of climb output. |
| MANO_HOLD_MAX | 35 | % duty | 770 | Hold-law cap and integrator clamp for rightMotor while rightSide.phase != S_IDLE (789-790). In a mano, holdI is not updated while /out/ >= 35 (795-796). The moving branch is not capped by it (830, +/-60). |
| LIMIT_HOLD_MARGIN | 3.0 | deg | 858 | enforceLimits margin while posMode (863). Right arm: cut at a >= 153 with + drive or a <= -93 with - drive. |
| climbOnBottom / climbRestsOnBottom window (literal) | 30.0 | deg | 684 | climbOnBottom = goingDown // !posMode // /here/ < 30 (684). climbRestsOnBottom also needs /angle/ < 30 (996). |
| MANO_TOP_PAUSE_MS | 3000 | ms | 1553 | S_TOP_PAUSE duration (1916). |
| MANO_CLIMB_TOP_MS | 3000 | ms | 1557 | MC_TOP_WAIT duration before the climb goes down (1806). |
| MANO_CLIMB_UP_MAX_MS | 35000 | ms | 1558 | MC_UP timeout counted from manoClimbStart: climbHoldHere, then MC_TOP_WAIT (1793-1795). The comment says up takes 14-23 s. |
| MANO_CLIMB_DOWN_MAX_MS | 20000 | ms | 1559 | MC_DOWN timeout: climbHoldHere, then MC_IDLE (1812-1816). The comment says down takes 6-8 s. |
| MC_IDLE / MC_UP / MC_TOP_WAIT / MC_DOWN | 0 / 1 / 2 / 3 | enum (uint8 manoClimb, 1565; uint32 manoClimbAt, 1566) | 1560 | Mano-climb states. |
| RIGHT_SERVO_PIN | 26 | pin | 1327 | Servo rightServo = the RIGHT ELBOW of the mano = manoServos[0] (1588). |
| RIGHT_ELBOW_ON | true | bool | 1331 | rightServo is attached (2523). |
| RIGHT_SERVO_MIN_US / max | 544 / 2400 (2400 is a literal at 2523) | us | 1338 | rightServo.attach(26,544,2400). write(a), with a < 544 taken as an angle and clamped to 0..180, sends 544 + floor(a*1856/180) us: 0->544, 40->956, 90->1472, 120->1781, 150->2090 us. D27 and D8 use attach(pin) (2529-2530), whose defaults are the same 544/2400. |
| RIGHT_REST_ANGLE | 40 (~956 us) | servo write deg (0-180) | 1339 | Elbow rest = manoServos[0].rest = rightSide.rest. Also written by servoPose in cancelServoMoves (2512). |
| RIGHT_ACTION_ANGLE | 10 | servo deg | 1340 | rightSide.action. Dance only; unused by the mano. |
| MANO_ELBOW_ANGLE | 120 (~1781 us) | servo deg | 1575 | Elbow 'up' = manoServos[0].up. |
| RIGHT_ELBOW_PIN | 27 | pin | 1576 | Servo rightElbowServo, which is NOT the elbow: it is the servo 'below the shoulder' ('RIGHT UPPER ARM', 2217) = manoServos[1], rest 90, up 90, so the mano never moves it. |
| RIGHT_WRIST_PIN | 8 | pin | 1577 | Servo rightWristServo = manoServos[2]. |
| MANO_WRIST_ANGLE | 150 (~2090 us) | servo deg | 1581 | Wrist 'up'. Wrist rest = 90 (~1472 us) (1590). |
| manoServos[] table | [0] &rightServo D26 rest 40 up 120; [1] &rightElbowServo D27 rest 90 up 90; [2] &rightWristServo D8 rest 90 up 150; holdMs 0 (unused) | servo deg | 1586 | pos/target start at 0 and are set to rest by manoServosToRest() in servosSetup (2531). Lines 1586-1591. |
| MANO_SERVOS / MANO_ELBOW / MANO_WRIST / MANO_D27 | 3 / 0 / 2 / 1 | index | 1592 | Lines 1592-1594; MANO_D27 is at 2020. |
| MANO_SWEEP_MS | 25 (uint8) | ms per 1 servo deg | 1596 | Step period of any mano servo whose target != rest (1611, 1619). Elbow 40->120 = 80 steps, 79*25 = 1975 ms after the first step. Wrist 90->150 = 60 steps, 1475 ms after the first step. |
| MANO_SWEEP_BACK_MS | 60 (uint8) | ms per 1 servo deg | 1597 | Step period of any mano servo whose target == rest (1612, 1619). This applies to the wrist as well as the elbow: wrist 150->90 = 60 steps (the first is immediate in S_ELBOW_DOWN, the last at +3540 ms); elbow 120->40 = 80 steps (the first 60 ms after the last wrist step, the last at +4800 ms). |
| manoRampService literals | progress step 1.0 deg (1696); lag gap 3.0 deg (1697); end window 2*POS_TOLERANCE = 2.0 deg (1703); end timeout rampMs+3000 ms (1703); rampMs = (long)(|dist|/rate*1000) (1702); adv = rate*tick/1000 (1687) | deg / ms | 1696 | On the right arm, 1.0 deg of progress needs 2 encoder counts (1.358 deg). |
| WRIST_REST_ANGLE / WRIST_ACTION_ANGLE | 90 / 0 | servo deg | 1503 | Left wrist (D28). Relevant only because svhifive (2320-2321) drives pin 26 (now the right ELBOW) to 0 and then 90, and cancelServoMoves writes D28=90. |
| LINE_TIMEOUT_MS | 100 | ms | 2556 | A serial line without '\n' is executed 100 ms after its last character (2815). |

## Motor control law

FILE C:/Users/Robotics/Documents/alzona-final/arduino/wro_puertorico/wro_puertorico.ino (2853 lines; wc -l reports 2852 because the last line has no newline). AVR types: int = int16, long = int32, unsigned long/uint32_t = uint32 (ms), float = double = single. Every (int)x cast truncates toward zero, which is MATLAB fix(). Do all float maths in single() so that exact compares (manoTarget == manoRampTo, aerr <= 1) behave the same.

=== A. PERSISTENT STATE (keep between steps; power-on value in brackets) ===
Per motor M (struct 139-170). R = rightMotor (534), C = climbMotor (536).
  current:int16 [0]: the last value passed to outputMotor, BEFORE the invert.
  target:int16 [0], timed:bool [false], endMs:uint32 [0], posMode [false], posReached [false],
  posTarget:single [0], posMaxSpeed:int16 [0], posStartErr:single [0], lastCount:int32 [0],
  lastMoveMs:uint32 [0], atLimit [false], holdI:single [0], maxSinceMs:uint32 [0],
  moveStartCount:int32 [0], silentSince:uint32 [0; 0 = not armed], moveStartOut:int16 [0],
  encCount[id]:int32 [0].
Fixed per motor:
  R: id 1, chFwd 2 (D36), chRev 3 (D37), invert false, encInvert false, countsPerDeg 1.4723647, minDeg -90, maxDeg 150.
  C: id 2, chFwd 4 (D39), chRev 5 (D40), invert false, encInvert false, countsPerDeg 2.1280736, minDeg -2e5, maxDeg +2e5.
Globals:
  lastRampMs:uint32 [0] (540); climbRunDir:int8 [0] (605); topSamples, bottomSamples:uint8 [0] (606);
  climbOnBottom [false] (609); cProgCount:int32 [0], cProgMs:uint32 [0] (610-611);
  armDriversOn: true from armsSetup (1101) on, never cleared again;
  pwmDuty[6]:uint8 [0], pwmCounter [0] (469-470);
  topWasHit/bottomWasHit: written, never read.
Inputs: top = (digitalRead(15) == LOW), bottom = (digitalRead(14) == LOW) (614-615). They are read raw, with no debounce except the sample counters below.

=== B. SIGNALS ===
readCount(M) = M.encInvert ? -encCount[id] : encCount[id] (542-547).
motorAngle(M) = single(readCount(M)) / M.countsPerDeg (549-551). Right: 0.679180 deg/count. Climb: 0.469909 deg/count.
Encoder ISR (499-513, 20 kHz, polled, not on pin-change): s = 2*A + B; encCount += QUAD_TABLE[4*prev + s]; prev = s.
Signs: right arm + = up/forward (332). Climb + = DOWN, - = CLIMBING (375).

=== C. SCHEDULING: one loop() pass (2837-2853), in this order, no delays ===
1. head.run()
2. now = millis() (one value for the services in this pass)
3. serialService(now) (2807-2816): commands run here (mano -> startSide, d, estop, climb commands...). Functions called from here stamp their own millis() (>= now), which is why manoRampService and manoClimbService use signed differences.
4. feetService(now)
5. updateArmMotors() (880-893):
     t = millis(); if (uint32)(t - lastRampMs) < 10: return; lastRampMs = t;
     for M in [leftMotor, rightMotor, climbMotor]:
        updateTimed(M); updatePosition(M); enforceLimits(M);
        if M == climb: enforceSwitches(M);
        rampMotor(M)
6. armsService(now) (1113-1158)
7. climbService() (1002-1023)
8. manoClimbService(now) (1782-1819)
9. servosService(now) (2540-2549): dance, talk, wrist, explain, servotest, sv, sideService(rightSide, now), sideService(leftSide, now)
10. headShakeService(now); headService()

Rates:
- The motor law runs on a 10 ms tick in millis units. It re-bases to the pass that fires and never catches up. millis() itself steps 1.024 ms with a +2 jump about every 42 ms, so a tick is occasionally 11 millis units.
- Steps 6-9 run on EVERY loop pass. The pass length is not in the code: normally well under 1 ms, longer while Serial.print blocks on the full 64-byte TX buffer at 115200 baud.
- On a tick pass the motor law runs BEFORE sideService. updatePosition therefore uses the posTarget that manoRampService wrote on an earlier pass, and reads rightSide.phase as it was after the previous pass.

TWIN STEP:
- Use a base step that divides 10, 25 and 60 ms: 1 ms is best, 5 ms is acceptable. Run steps 6-9 every base step and step 5 on every 10 ms boundary, in the order above.
- A pure 10 ms step is NOT 1:1. manoSweep's (now - manoSweepAt >= 25) would fire every 30 ms: elbow up 2.4 s instead of ~2.0 s, wrist up 1.8 s instead of ~1.5 s. The 60 ms back sweep and every other timer would be exact.

=== D. updateTimed(M) (850-856) ===
if M.timed && int32(millis() - M.endMs) >= 0: timed = false; target = 0; print '> <name> timed move done'.
Never active: runMotor is only called by stopMotor, with duration 0 (582), so timed stays false.

=== E. updatePosition(M), every 10 ms tick (773-848) ===
if ~M.posMode: return                                                          % 774
(775: left motor only: if leftHoldPaused, target = 0 and return. hifive only.)
count = readCount(M); err = single(M.posTarget - single(count)/M.countsPerDeg); aerr = abs(err)   % 777-779
if ~M.posReached && aerr <= 1.0:                                               % 781-786
    M.posReached = true; print '> <name> reached <count/cpd, 1 dp> deg (holding)'
    (No return: the HOLD branch below runs in this same call.)

HOLD BRANCH (788-800):
if M.posReached:
    mano = (M is R) && rightSide.phase ~= S_IDLE                               % 789
    cap = mano ? 35 : 60                                                       % 790
    out = M.holdI                                                              % 791
    if aerr > 1.0:                                                             % 792
        i = min(max(M.holdI + err*0.05, -cap), cap)                            % 793
        out = i + err*2.0                                                      % 794
        if ~mano || abs(out) < cap: M.holdI = i                                % 795
        else: out = M.holdI + err*2.0      % OLD holdI: no learning at the cap   796
    M.target = min(max(fix(out), -cap), cap); return                           % 798-799
    No runaway, stall or encoder-silent guard exists in hold mode.
    If holdI was above 35 in magnitude when a mano began, out = holdI (when aerr <= 1) is clipped to +/-35 by the target clamp; the next learning step clamps holdI into +/-35.

MOVING BRANCH (802-847):
if aerr > M.posStartErr + 20: abortPosition(M, 'moving the wrong way. Try LENC / RENC / CENC.'); return   % 802-805
t = millis()                                                                   % 807
if count ~= M.lastCount: M.lastCount = count; M.lastMoveMs = t                 % 808-811
stuck = (t - M.lastMoveMs) > 300; slow = stuck                                 % 812-813
if M is C:                                                                     % 814-819
    toward = (err < 0) ? (cProgCount - count) : (count - cProgCount)
    if toward >= 13: cProgCount = count; cProgMs = t
    slow = (t - cProgMs) > 300; stuck = slow
if aerr < 15 || slow:                                                          % 821-825
    e = (M is C) ? min(max(err, -15), 15) : err      % the ARM's err is NOT clamped
    M.holdI = min(max(M.holdI + e*0.05, -60), 60)
spd = (int)(aerr*1.0)                                                          % 827
    Right arm: fix(aerr).
    Climb runs: aerr ~1e5 overflows int16. Most likely spd = int16-wrap(fix(aerr)) = mod(fix(aerr)+32768, 65536) - 32768; see open question 1.
spd = min(max(spd, 5), M.posMaxSpeed)                                          % 828 (constrain: low first)
out = (err > 0 ? spd : -spd) + M.holdI       % err == 0 gives -spd               829
M.target = min(max(fix(out), -60), 60)                                         % 830
if abs(M.current) < 60: M.maxSinceMs = t                                       % 832
    (M.current is the output left by the previous tick's rampMotor, or by a direct outputMotor since.)
if stuck && (t - M.maxSinceMs) > 1500: abortPosition(M, 'not moving even at full power (blocked, or encoder unplugged).'); return   % 833-836
if abs(count - M.moveStartCount) <= 1 && M.posStartErr >= 15 && abs(M.current - M.moveStartOut) >= 20:   % 838-839
    if M.silentSince == 0: M.silentSince = (t ~= 0 ? t : 1)
    lim = (M is C) ? 1500 : 300
    if int32(t - M.silentSince) >= lim: abortPosition(M, 'no encoder count at all - encoder cable loose, or the arm cannot move.')
else: M.silentSince = 0                                                        % 846

=== F. enforceLimits(M), after updatePosition (860-877) ===
(limitsOn is always true.)
a = motorAngle(M); margin = M.posMode ? 3.0 : 0
pastMax = a >= M.maxDeg + margin && (M.target > 0 || M.current > 0)
pastMin = a <= M.minDeg - margin && (M.target < 0 || M.current < 0)
if pastMax || pastMin:
    M.target = 0; outputMotor(M, 0)      (instant)
    if ~M.atLimit: print '! <name> at limit (<a,1dp> deg)'
    M.atLimit = true
    posMode is NOT cleared, so the next tick re-commands.
elseif a > M.minDeg && a < M.maxDeg: M.atLimit = false
Right arm in posMode: cut at a >= 153 or a <= -93. The climb limits are never reached.

=== G. enforceSwitches(C), climb only, after enforceLimits, before rampMotor (656-706) ===
top = topHit(); bottom = bottomHit(); here = motorAngle(C)
running   = C.posMode && ~C.posReached
goingUp   = C.target < 0 || C.current < 0 || (running && C.posTarget < here - 1.0)
goingDown = C.target > 0 || C.current > 0 || (running && C.posTarget > here + 1.0)
    (target = this tick's updatePosition value; current = the previous tick's output. Both flags can be true at once.)
topSamples    = top ? min(topSamples+1, 255) : ((running && goingUp) ? topSamples : 0)   % TOP latch: a release during a run up keeps the count
bottomSamples = bottom ? min(bottomSamples+1, 255) : 0
if ~bottom: climbOnBottom = false
if topSamples == 3:                                         % fires once per press
    print '! TOP limit switch (D15) - stopped climbing'
    if goingUp: endMoveHere(C); if C.posMode: C.posTarget += 4.0
if bottomSamples == 3:
    print '! BOTTOM limit switch (D14) - stopped going down'
    climbOnBottom = goingDown || ~C.posMode || abs(here) < 30.0     % here is from BEFORE the zeroing
    climbZeroHere(C)                                                % always, whatever the direction
    if goingDown: endMoveHere(C); if C.posMode: C.posTarget -= 4.0  % about -4, since the angle is now about 0
if top:     if C.target < 0: C.target = 0;  if C.current < 0: outputMotor(C, 0);  if C.holdI < 0 && ~running: C.holdI = 0   % 'running' is from the top of this call
if bottom:  if C.target > 0: C.target = 0;  if C.current > 0: outputMotor(C, 0);  if C.holdI > 0: C.holdI = 0
topWasHit = top; bottomWasHit = bottom
Power toward a pressed switch is cut from the FIRST raw sample. The move ends on the 3rd.

endMoveHere(M) (648-652): if ~posMode: return; posTarget = motorAngle(M) (fresh read); posReached = true.
climbZeroHere(M) (633-645): old = motorAngle(M); encCount = 0; if posMode: posTarget -= old; posStartErr = abs(posTarget); lastCount = 0; moveStartCount = 0. Then cProgCount = 0 always. cProgMs, lastMoveMs and silentSince are unchanged. No print.

=== H. rampMotor(M), last in the tick (590-596) ===
if M.current == M.target: return
d = min(max(M.target - M.current, -3), 3); outputMotor(M, M.current + d)

=== I. outputMotor(M, speed) (553-563) and the PWM ===
M.current = speed; s = M.invert ? -speed : speed
if s > 0: pwmDuty[chRev] = 0; pwmDuty[chFwd] = s
else:     pwmDuty[chFwd] = 0; pwmDuty[chRev] = -s
There is no clamp; |speed| <= 100 by construction.
Software PWM (499-506): every 50 us, pin = (pwmCounter < duty); pwmCounter = (pwmCounter + 1) mod 100. So the pin is HIGH for duty*50 us of every 5 ms (200 Hz). The other input stays LOW. EN is HIGH, so the PWM off-time and duty 0 are a low-side brake (slow decay).
Twin modelling (not in the code): Vmotor ~ sign(s)*|s|/100*Vbatt in drive-brake mode, Vbatt = 12 V (line 30).
Direct outputMotor calls that bypass the ramp: abortPosition, enforceLimits, enforceSwitches, emergencyStop, cinv/cenc/rinv/renc.

=== J. goToAngle(M, deg, spd) -> bool (710-752) ===
deg = min(max(deg, M.minDeg), M.maxDeg)                                       % 711
if ~armDriversOn: enable (never needed after setup)
if spd < 0: spd = (deg == 0) ? returnSpeed : defaultSpeed
here = motorAngle(M)
if M is C:
    if deg < here - 1.0 && topHit() && topSamples >= 3:    print '! TOP limit switch (D15) is pressed - cannot climb further'; return false
    if deg > here + 1.0 && bottomHit() && bottomSamples >= 3: print '! BOTTOM limit switch (D14) is pressed - cannot go down further'; return false
    climbRunDir = 0                       % any accepted climb move ends a run
M.timed = false
if ~M.posMode: M.holdI = 0                % holdI is KEPT if already in angle mode (734)
M.posMode = true; M.posReached = false; M.posTarget = deg
M.posMaxSpeed = max(min(max(spd, 0), 100), 5)
M.posStartErr = abs(deg - here)
M.lastCount = readCount(M); M.moveStartCount = M.lastCount; M.moveStartOut = M.current; M.silentSince = 0
M.lastMoveMs = millis(); M.maxSinceMs = millis()
if M is C: cProgCount = M.lastCount; cProgMs = M.lastMoveMs
print '> <name> -> <deg,1dp> deg at up to <posMaxSpeed>%'; return true
current, target and atLimit are NOT touched, so the output continues from the present ramp value.

=== K. Stop functions ===
abortPosition(M, why) (754-760): posMode = false; target = 0; outputMotor(M, 0) (instant); print '! <name> angle move stopped: <why>'. holdI is NOT cleared, but the next goToAngle clears it because posMode is then false.
runMotor(M, speed, dur) (573-579): enable if needed; posMode = false; target = clamp(speed, -100, 100); timed = dur > 0; endMs = millis() + dur.
stopMotor(M) = runMotor(M, 0, 0) (581-583): leaves angle mode, and the output RAMPS to 0 at 3 %/tick. holdI is untouched.
restAtStart(M) (1036-1038): stopMotor(M) if armStartDeg(M) == 0, which is always true for the right arm.
setInitialAngle(M) (906-922): old = motorAngle; encCount = 0; if posMode: posTarget -= old; posStartErr = abs(posTarget); lastCount = 0; if climb, cProgCount = 0. moveStartCount is NOT reset. Prints '> <name> was at <old> deg, now set as 0 deg (initial angle)'.
emergencyStop() (925-935): for L, R, C: posMode = false; timed = false; target = 0; outputMotor(0). Drivers enabled (= braked). Prints '!!! EMERGENCY STOP ...'.
armDone(M) = ~posMode || posReached; armFailed(M) = ~posMode (937-938).

=== L. EFFECTIVE RIGHT-ARM LAW DURING A MANO ===
manoRampStart forces posReached = true, so during the up ramp, the wrist wait, S_TOP_PAUSE, S_ELBOW_DOWN and the down ramp only the HOLD branch runs, with cap 35:
  per tick: err = posTarget - angle; target% = clamp(fix(holdI + err*0.05 + 2*err), -35, 35), with no learning at the cap; then the 3 %/tick slew; duty = |current|.
posTarget is slid by manoRampService every loop pass.
The MOVING branch (POS_KP, posMaxSpeed, runaway/stall/silent guards, +/-60 clamp, unclamped arm integrator) runs for the right arm only after sideFailed (goToAngle(0, returnSpeed)), d/x/stop/home (bothToStart) or rs.

## Mano state machine (right side)

RIGHT-SIDE MANO: sideService(rightSide, now), called every loop pass (2547), after the motor tick of that pass.

=== STATE (persists) ===
- rightSide.phase. SidePhase enum (118): S_IDLE=0, S_ELBOW_UP=1, S_ARM_UP=2, S_TOP_PAUSE=3, S_ELBOW_DOWN=4, S_ARM_SETTLE=5, S_SERVO_UP=6, S_WRIST_TURN=7, S_WRIST_BACK=8, S_SERVO_BACK=9, S_ARM_DOWN=10, S_CLIMB_WAIT=11.
- rightSide.mark: uint32.
- manoServos[k].pos / .target: int. Set to rest at setup (2531).
- manoSweepAt, manoBackAt: uint32 [0] (1598-1599).
- Ramp globals (1641-1644): manoRampFrom, manoRampTo, manoRampRate, manoLastAngle, manoTarget (single, 0); manoRampAt, manoLastMoveMs, manoTickAt (uint32, 0); manoRamping [false].
- The physical servos receive the last write().

rightSide (1711): servo = &rightServo (D26), arm = &rightMotor, upDeg = 120, rest = 40, action = 10 (unused), isRight = true, wrist = nullptr (unused).
manoServos (1586-1591):
  [0] ELBOW rightServo D26, rest 40, up 120
  [1] rightElbowServo D27 'below the shoulder', rest 90, up 90: never moves
  [2] WRIST rightWristServo D8, rest 90, up 150
Phases used by the right side: S_IDLE, S_ARM_UP, S_TOP_PAUSE, S_ELBOW_DOWN, S_ARM_DOWN, S_CLIMB_WAIT. S_ELBOW_UP (1876-1881) is never assigned (dead). S_ARM_SETTLE..S_SERVO_BACK are hifive only.
Servo write: 544 + floor(a*1856/180) us (40 -> 956, 90 -> 1472, 120 -> 1781, 150 -> 2090). The physical servo motion is not in the code.

=== manoServosToRest() (1601-1607) ===
For k = 0..2: pos = target = rest; write(rest). An instant command; no sweep.

=== manoSweep(now) -> bool (1609-1625); uint32 maths ===
arrived = true
tickUp   = (now - manoSweepAt) >= 25; tickBack = (now - manoBackAt) >= 60
if tickUp: manoSweepAt = now;  if tickBack: manoBackAt = now       % stamps re-arm even when nothing moves
for k = 0..2:
    if pos == target: continue
    arrived = false
    if (target == rest ? tickBack : tickUp): pos += sign(target - pos); write(pos)   % 1 deg per step
return arrived
Notes:
- arrived is decided BEFORE the steps: the call that makes the last step returns false; the NEXT call returns true.
- All moving servos step on the same tick.
- It is called once per pass in S_ARM_UP (1894), S_ELBOW_DOWN (1925) and S_ARM_DOWN (1991), and never in S_TOP_PAUSE or S_CLIMB_WAIT. The stamps are therefore stale after the pause, and the first wrist-back step is immediate.
manoFollowArm (1630-1637) is never called (dead).

=== manoRampStart(s, to, rate) (1646-1659) ===
goToAngle(R, motorAngle(R), 8)
    Prints '> Right -> <here> deg at up to 8%'. holdI = 0 only if posMode was false.
    posTarget = here, posStartErr = 0, moveStartCount = count, moveStartOut = current, silentSince = 0.
R.posReached = true                  % hold law only; no 'reached' print
manoRampFrom = motorAngle(R); manoRampTo = to; manoRampRate = rate; manoRampAt = millis()
manoLastAngle = manoRampFrom; manoLastMoveMs = manoRampAt; manoTarget = manoRampFrom; manoTickAt = manoRampAt; manoRamping = true

=== manoRampService(s, now) -> bool (1664-1709) ===
if ~manoRamping: return true
dt = int32(now - manoRampAt); if dt < 0: dt = 0
tick = int32(now - manoTickAt); if tick > 0: manoTickAt = now; else tick = 0
% encoder-silent guard (1675-1684)
if abs(readCount(R) - R.moveStartCount) <= 1 && abs(R.current - R.moveStartOut) >= 20:
    if R.silentSince == 0: R.silentSince = (now ~= 0 ? now : 1)
    elseif int32(now - R.silentSince) >= 300: manoRamping = false; abortPosition(R, 'mano: no encoder count - encoder cable loose?'); return false
else: R.silentSince = 0
here = motorAngle(R); dist = manoRampTo - manoRampFrom; adv = manoRampRate*single(tick)/1000
if dist > 0: manoTarget = min(min(manoTarget + adv, manoRampTo), here + 8)    % can move BACK if the arm lags
else:        manoTarget = max(max(manoTarget - adv, manoRampTo), here - 8)
target = manoTarget; end = (manoTarget == manoRampTo)    % exact single compare, recomputed every pass
R.posTarget = target
if abs(here - manoLastAngle) >= 1.0: manoLastAngle = here; manoLastMoveMs = now
if abs(target - here) > 3.0 && int32(now - manoLastMoveMs) > 1500: manoRamping = false; abortPosition(R, 'mano: the arm is not moving (blocked, or encoder loose).'); return false
rampMs = int32(fix(abs(dist)/manoRampRate*1000))
if end && (abs(manoRampTo - here) <= 2.0 || dt > rampMs + 3000): R.posTarget = manoRampTo; manoRamping = false; return true
return false
Consequences:
- Time lost while the arm is held back is not caught up.
- The timeout can end the ramp only while end is true, i.e. here >= 112 going up, or here <= 8 going down from above.
- An abort returns false; the caller breaks, and armFailed fires on the NEXT pass.

=== startSide(rightSide), from runLine 'mano' (2785) inside serialService (1821-1843) ===
cancelExplain(); cancelServoTest()      % always, even if refused. May run svAllToRest -> manoServosToRest.
Refusals, in this order:
  dancePhase ~= D_IDLE || talkPhase ~= T_IDLE || wristPhase ~= WR_IDLE || u-gesture phase ~= A_IDLE  -> 'Busy - send d to stop first'
  rightSide.phase ~= S_IDLE  -> 'Already doing that'
  rightSide or leftSide phase ~= S_IDLE  -> 'Busy - send d to stop first'
  climbRunDir ~= 0  -> 'Busy - the climb is moving, send cstop first'
print 'MANO: arm up with the elbow - and the climb up to the TOP switch'
manoRampStart(s, 120, 30); s.phase = S_ARM_UP; manoClimbStart()
The servos are NOT re-homed here, and the climb position is not checked. s.mark is not set.
The first S_ARM_UP pass runs later in the SAME loop pass (servosService comes after serialService). There dt and tick are <= 0 and are treated as 0.

=== S_ARM_UP, every pass (1883-1913) ===
if ~R.posMode: sideFailed(s); break
if motorAngle(R) - 0 >= 40: manoServos[0].target = 120     % latched; nothing resets it in this phase
swept = manoSweep(now)                                     % evaluated BEFORE the target changes below
if ~manoRampService(s, now): break                         % still rising, or aborted this pass
if manoServos[0].target ~= 120: manoServos[0].target = 120; break    % ramp over, shoulder never passed 40
if ~swept: break                                           % some mano servo still moving
if manoServos[2].target ~= 150: manoServos[2].target = 150; break    % the wrist starts only now
s.mark = now; s.phase = S_TOP_PAUSE                        % no print for the right side
- Elbow: steps +1 on each tickUp (every 25 ms) once the shoulder count is >= 59.
- Wrist: starts only after the ramp has ended AND all servos have arrived; 90 -> 150 at 25 ms/deg.
- After the ramp the arm holds posTarget = 120 (hold law, cap 35, no guards).

=== S_TOP_PAUSE (1915-1921) ===
No armFailed check, no manoSweep, no ramp. The arm holds at 120.
if (uint32)(now - s.mark) >= 3000: manoServos[2].target = 90; s.phase = S_ELBOW_DOWN; print 'MANO: wrist back, then the arm down with the elbow'

=== S_ELBOW_DOWN (1923-1933) ===
if ~R.posMode: sideFailed(s); break
if ~manoSweep(now): break        % wrist 150 -> 90 at 60 ms/deg (target == rest); first step immediate (stale stamp), last at +3540 ms; the elbow is still at 120
manoServos[0].target = 40
manoRampStart(s, 0, 6)           % posMode is already true, so holdI is KEPT; posTarget jumps from 120 to the measured angle; prints '> Right -> <here> deg at up to 8%'
s.phase = S_ARM_DOWN

=== S_ARM_DOWN, right side (1986-2005) ===
if ~R.posMode: sideFailed(s); break
manoServos[0].target = 40; manoServos[2].target = 90      % every pass
manoSweep(now)                                            % result ignored. Elbow 120 -> 40 at 60 ms/deg: first step 60 ms after the last wrist step, done in ~4.8 s while the ramp takes ~20 s.
if manoRamping: if ~manoRampService(s, now): break
else: if ~R.posReached: break        % path after sideFailed: plain goToAngle(0, returnSpeed)
restAtStart(R) (= stopMotor: posMode off, output ramps to 0 at 3 %/tick, the arm then hangs braked)
manoServosToRest()                   % snaps any servo that has not arrived
print 'Right arm back at the start'
if manoClimb ~= MC_IDLE: s.phase = S_CLIMB_WAIT; print 'MANO: arm done - waiting for the climb'
else: s.phase = S_IDLE               % no 'MANO DONE' print on this path

=== S_CLIMB_WAIT (2007-2011) ===
The arm is off. The mano is still Busy (servoBusy/sidesBusy).
if manoClimb ~= MC_IDLE: break; s.phase = S_IDLE; print 'MANO DONE - arm and climb back'

=== sideFailed(rightSide) (1845-1869) ===
Called from S_ARM_UP, S_ELBOW_DOWN or S_ARM_DOWN when posMode is false.
leftHoldPaused = false; manoRamping = false        % the climb is NOT touched; it carries on
if s.phase ~= S_ARM_DOWN && motorAngle(R) - 0 > 1.0:
    goToAngle(R, 0, returnSpeed)
        Prints '> Right -> 0.0 deg at up to 5%'. Moving branch, posMaxSpeed max(returnSpeed,5).
        holdI = 0 because posMode was false after the abort.
        All moving guards are active. The encoder-silent guard needs posStartErr >= 15.
    s.phase = S_ARM_DOWN; print 'Right arm move stopped - going back to the start'; return
    The servos are not reset here. S_ARM_DOWN sweeps the elbow and wrist back at 60 ms/deg and waits for posReached (aerr <= 1 at 0 deg). On that tick the hold branch runs once with cap 35, then the same pass does stopMotor.
manoServosToRest(); stopMotor(R)
s.phase = (manoClimb ~= MC_IDLE) ? S_CLIMB_WAIT : S_IDLE
print 'Right arm move stopped - send STATUS, check the motor / encoder'
A failure in S_ARM_DOWN (the down-ramp lag/silent guard, or the return move's runaway/stall/silent abort) takes this second branch: the arm is left unpowered (braked) wherever it is, and the servos snap to rest. The same happens in S_ARM_UP if the angle is <= 1 deg.

=== HOLD CAP ===
While rightSide.phase ~= S_IDLE (any phase, including S_ARM_DOWN after sideFailed), updatePosition caps the right-arm HOLD at +/-35 and freezes holdI learning at the cap (789-796). The moving branch stays clamped at +/-60 (830).

=== GUARDS DURING A MANO ===
- During the ramps: only manoRampService's encoder-silent guard (300 ms, referenced to the ramp-start count; it disarms for good once the count has moved > 1) and its lag guard (1500 ms).
- While waiting for the wrist, in S_TOP_PAUSE and in S_ELBOW_DOWN: NO guard. Hold mode never aborts.
- enforceLimits only zeroes the output (>= 153 deg with + drive).

=== NOMINAL TIMELINE (arm starting at 0, climb in parallel) ===
- t = 0: up ramp, target 30 deg/s, lead <= 8 deg. The ramp target hits 40 at 1.33 s; the elbow starts when the measured count is >= 59 and takes 1.975 s after its first step.
- Ramp end: when the target is 120 and the arm is >= 118 deg (about 4 s plus settling; timeout at 7 s if the arm is >= 112).
- Wrist up: 60 steps at 25 ms, about 1.5 s, after the ramp end and once all servos have arrived.
- S_TOP_PAUSE: 3 s.
- Wrist back: about 3.54 s.
- Down ramp: about 20 s at 6 deg/s. It ends when the arm is <= 2 deg, or at 23 s if the arm is <= 8 deg. The elbow straightens in its first ~4.8 s.
- Then stopMotor, servos to rest, and S_CLIMB_WAIT until manoClimb == MC_IDLE.
- Total for the arm: about 32 s plus settling.

## Mano climb state machine

=== STATE (persists) ===
- climbRunDir: int8 (605). -1 = run UP to TOP, +1 = run DOWN to BOTTOM, 0 = none.
- topSamples, bottomSamples (606); climbOnBottom (609); cProgCount, cProgMs (610-611).
- manoClimb: uint8 [MC_IDLE] (1565); manoClimbAt: uint32 [0] (1566).
- The climbMotor struct (control_law A).

Power-on (57-58): the climb is assumed at its start, on BOTTOM. On the 3rd tick bottomSamples == 3 prints '! BOTTOM limit switch (D14) - stopped going down', sets climbOnBottom = true (because posMode is false) and zeroes the count.

=== HELPERS ===
climbStartUp() (981-986):
    if ~goToAngle(C, motorAngle(C) - 100000, climbSpeed): return false
    climbRunDir = -1; return true
    It is refused only when deg < here-1 && topHit() && topSamples >= 3. Prints '> Climb -> <deg> deg at up to 35%'.
climbStartDown() (987-992):
    if ~goToAngle(C, motorAngle(C) + 100000, climbReturnSpeed): return false
    climbRunDir = +1; return true
    It is refused only when BOTTOM is pressed now AND bottomSamples >= 3.
climbHoldHere() (971-976):
    if ~C.posMode && C.current == 0 && C.target == 0: return    % silent: the motor stays OFF, no hold
    goToAngle(C, motorAngle(C), climbSpeed)     % sets climbRunDir = 0; keeps holdI if it was in posMode; posStartErr = 0
    print 'CLIMB: holding where it is'
    On the next tick it is 'reached' if |err| <= 1, and the hold law then runs with cap 60 (the mano cap applies to the right arm only). Otherwise it is a moving-branch move with posStartErr 0, so the runaway guard is at 20 deg.
climbRestsOnBottom() (995-997) = climbOnBottom && bottomSamples >= 3 && abs(motorAngle(C)) < 30.

=== climbService(), every loop pass after armsService (1002-1023) ===
if climbRunDir == 0: return
if ~C.posMode: climbRunDir = 0; return          % abort, E-STOP or stopMotor ended the run
if ~C.posReached: return                         % still running. posReached comes only from enforceSwitches' endMoveHere (aerr <= 1 is unreachable at 1e5 deg).
down = climbRunDir > 0; sure = (down ? bottomSamples : topSamples) >= 3; climbRunDir = 0
if sure && down:
    stopMotor(C); setInitialAngle(C)   (prints '> Climb was at ~0.0 deg, now set as 0 deg (initial angle)')
    print 'CLIMB DONE - at the BOTTOM switch (D14), motor off'
    This overrides the -4 deg back-off set by enforceSwitches in the same pass; the motor rests on D14.
elseif sure:
    print 'CLIMB DONE - at the TOP switch (D15) at <deg,1dp> deg, holding just below it'
    It keeps holding posTarget = (angle at the event) + 4, with the hold law at cap 60.
elseif down: print '! CLIMB: no BOTTOM switch (D14) after the full distance - holding here'
else:        print '! CLIMB: no TOP switch (D15) after the full distance - holding here'

=== manoClimbStart() (1771-1779) ===
Called by startSide after manoRampStart and s.phase = S_ARM_UP.
manoClimbAt = millis()
if climbStartUp(): manoClimb = MC_UP
else: manoClimb = MC_TOP_WAIT; print 'MANO: climb at the TOP switch already - down in 3 s'
    goToAngle has already printed the TOP refusal. The climb is not commanded; it keeps whatever it was doing (hold or off).

=== manoClimbService(now), every pass after climbService (1782-1819); t = int32(now - manoClimbAt) ===
if manoClimb == MC_IDLE: return
if rightSide.phase == S_IDLE:                % the mano was cancelled (d/x/stop/home/estop/ls/rs)
    if climbRunDir < 0: climbHoldHere()      % a run UP still going is held
    manoClimb = MC_IDLE; return              % a run DOWN still going is left to run (ls/rs only; d has already held it)
switch manoClimb:
 MC_UP:
    if climbRunDir < 0:                      % still going up
        if t < 35000: return
        climbHoldHere(); print '! MANO: no TOP switch (D15) in 35 s - going down in 3 s'
    elseif topSamples >= 3 || topHit(): print 'MANO: climb at the TOP switch - down in 3 s'
    else: print '! MANO: the climb stopped before the TOP switch - down in 3 s'
        (After an abort the motor is OFF for the whole wait.)
    manoClimb = MC_TOP_WAIT; manoClimbAt = now; return
 MC_TOP_WAIT:
    if t < 3000: return; manoClimbDown(now); return
 MC_DOWN:
    if climbRunDir > 0:                      % still going down
        if t < 20000: return
        climbHoldHere(); print '! MANO: no BOTTOM switch (D14) in 20 s - the climb holds there'
    manoClimb = MC_IDLE; return
    (climbRunDir == 0 means the run has ended: at BOTTOM with the motor off and zeroed, or by an abort with the motor OFF and not held.)

=== manoClimbDown(now) (1755-1769) ===
manoClimbAt = now
if climbStartDown(): manoClimb = MC_DOWN; print 'MANO: climb going down to the BOTTOM switch (D14)'; return
if climbRestsOnBottom(): stopMotor(C)
else: climbHoldHere(); print '! MANO: the climb could not go down (BOTTOM switch D14?) - it holds there'
manoClimb = MC_IDLE

=== CLIMB CONTROL DURING A RUN (moving branch, control_law E) ===
- err = about -1e5 (up) or +1e5 (down).
- spd = clamp(int16(fix(aerr)), 5, 35). This is probably 5 while aerr >= 98304, i.e. for the first 1696 deg of travel; see open question 1.
- out = -/+spd + holdI; target clamped to +/-60; then enforceSwitches; then the 3 %/tick ramp.
- holdI changes only while 'slow' (fewer than 13 counts = 6.11 deg toward the target in the last 300 ms, i.e. slower than about 20.4 deg/s of climb output): by -/+0.75 %/tick (e clamped to 15), capped at +/-60. It never shrinks during the run. In effect the push grows until the climb exceeds about 20 deg/s.
- holdI starts at 0 if the climb was off, or is KEPT if it was holding. The down run after the top hold starts with the top-hold holdI.
- Stall abort: slow and |current| >= 60 for > 1500 ms.
- Encoder-silent abort: <= 1 count from moveStartCount, |current - moveStartOut| >= 20, for 1500 ms.
- Runaway abort: aerr > posStartErr + 20, i.e. 20 deg the wrong way.

=== WHAT ENDS EACH RUN ===
RUN UP:
- TOP event: topSamples reaches exactly 3, latched during the run so presses need not be consecutive, with goingUp. endMoveHere + posTarget += 4, posReached. In the same pass climbService prints 'CLIMB DONE ... TOP ...' and manoClimbService goes to MC_TOP_WAIT, holding 4 deg below the switch. While the switch stays pressed after the run, target < 0 is cut and holdI < 0 is zeroed every tick.
- The 35 s mano timeout: hold, then MC_TOP_WAIT.
- An abort (stall/runaway/silent): motor OFF, then MC_TOP_WAIT with the motor off.
- A BOTTOM event while goingDown is also true (only if holdI > spd made target > 0): 'no TOP switch after the full distance', then MC_TOP_WAIT.
- Any accepted climb goToAngle or climb command; d/x/stop/home (held); E-STOP (off); ls/rs (held via manoClimbService).
- A BOTTOM event while going up (bounce leaving the switch) zeroes the encoder and shifts posTarget, but does not end the run.
RUN DOWN:
- BOTTOM event: bottomSamples == 3, no latch, with goingDown. climbZeroHere + endMoveHere + posTarget -= 4. In the same pass climbService does stopMotor + setInitialAngle (off, 0 deg); manoClimbService goes to MC_IDLE; and sideService, if in S_CLIMB_WAIT, goes to S_IDLE with 'MANO DONE - arm and climb back'.
- The 20 s timeout: hold, then MC_IDLE.
- An abort: motor off, MC_IDLE.
- A TOP event while goingUp (possible if the kept holdI makes the start of the down run push up): 'no BOTTOM switch after the full distance', holding near the top, then MC_IDLE.
- d/x/stop/home: held mid-way.
- E-STOP: off.
- ls/rs: the run continues to BOTTOM with no mano timeout.
- Climb commands: held.

=== CANCEL PATHS ===
- rightSide.phase -> S_IDLE (cancelServoMoves from d/x/stop/home/estop/ls/rs): manoClimbService holds a run UP if one is still going, then MC_IDLE.
- 'd' had already called climbHoldHere unconditionally (1086), so any run, up or down, is stopped and held.
- E-STOP turns posMode off. climbService clears climbRunDir; then MC_IDLE with the climb OFF (no hold).
- Climb commands climb/ca/ch/cs/cstop/c+/c-/cset/cinv/cenc (2702-2708): if manoClimb ~= MC_IDLE, manoClimb = MC_IDLE and climbHoldHere() runs, then the command itself. The arm part continues, and S_CLIMB_WAIT then ends with 'MANO DONE' although the climb is not back. cspeed, crspeed and cstatus do not end the mano climb.
- sideFailed does NOT stop the climb; the side waits in S_CLIMB_WAIT.

## Other interactions

cancelServoMoves() (2502-2515):
- leftHoldPaused = false; cancelServoTest; cancelExplain; cancelDance; cancelTalk; cancelWrist; cancelHeadShake.
- rightSide.phase = leftSide.phase = S_IDLE.
- servoPose(90, 40): D16 = 90 and D26 = 40, instant. wristServo D28 = 90. manoServosToRest(): D26 = 40, D27 = 90, D8 = 90, instant.
- It does NOT touch the motors, does NOT clear manoRamping (stale but harmless: manoRampStart re-initialises it and sideFailed clears it), and does NOT clear manoClimb (manoClimbService idles it later in the same loop pass).

d / x / stop / home:
- Paths: handleKey 'd' (2597-2599), 'x' (2607), armLine 'stop'/'home' (2682) -> armsCommand('d') (1083-1089).
- Sequence: cancelServoMoves(); bothToStart() (goToAngle(left, 0, returnSpeed) and goToAngle(right, 0, returnSpeed)); climbHoldHere(); phase = A_RETURNING; print 'STOP - arms going back to the start'.
- The right arm uses the moving branch, with holdI KEPT because it was in posMode. With the cap off (phase idle), out = -5 + holdI can at first stay above zero.
- Later, armsService A_RETURNING (1149-1156): when both arms are armDone, restAtStart (stopMotor) both; phase = A_IDLE; print 'DONE - arms at the start'.
- A new 'mano' is refused while A_RETURNING ('Busy').
- runLine (2802-2804) runs any unrecognised line character by character, so a stray 'd' or 'x' inside a line also stops the mano. A line like 'hello' would also spin the feet ('l').

estop (2683): cancelServoMoves(); phase = A_IDLE; emergencyStop(). All 3 REV motors: posMode off, output 0 instantly, drivers enabled (braked).

ls / rs (armWordCommand 's', 2629-2635; no busy check):
- cancelServoMoves(); phase = A_IDLE; print '> <name> stop, returning to initial angle'; goToAngle(that motor, 0, returnSpeed).
- Nothing calls restAtStart afterwards, so that arm keeps holding at 0 in posMode.
- 'ls' during a mano leaves the RIGHT arm in posMode, holding the last ramp posTarget indefinitely with cap 60.
- The climb: a run UP is held by manoClimbService; a run DOWN continues to BOTTOM; a TOP_WAIT hold stays holding.

BUSY CHECKS while rightSide.phase ~= S_IDLE (including S_CLIMB_WAIT):
- Refused by servoBusy()/sidesBusy() (2493-2500), or by the u-phase/servoBusy checks, with 'Busy - send d to stop first' or similar:
  u, p, set, w, the nudges a/z/k/m/e, la/ra/lh/rh/lz/rz/lset/rset/l+/l-/r+/r-/linv/rinv/lenc/renc, dance, talk, wrist, explain, servotest, sv moves/svrest/svmano/svhifive, hifive.
- 'mano' again -> 'Already doing that'.
- Accepted during a mano:
  - speed and rspeed (rspeed changes returnSpeed, which sideFailed and d use);
  - cspeed and crspeed (they apply to the next climb goToAngle);
  - status, cstatus;
  - head (blocked only by dance or a running head shake), i, o, v, headc (headc calls cancelExplain only);
  - the feet f/b/s/l/r/+/-/'1 n'/'2 n';
  - the climb commands (they end the mano climb; see climb_state_machine).
- Nothing else writes rightMotor, climbMotor, manoServos or the right-side phase (grep of all writers: 587 stopArms is never called; 1042/1046 is the u gesture, refused during a mano).

SERVO-STATE CARRY-OVER INTO THE NEXT MANO (startSide never re-homes the servos):
- svmano (SV_MANO 2314-2317) still uses the pre-24-Nov map. Pin 8 is now the right WRIST (svServoFor 2345). It goes to 120, waits 3 s, then goes to 40; svSyncMano then sets wrist pos = target = 40. svMoved = false, so cancelServoTest at the mano start does not reset it. The next mano sweeps the wrist 40 -> 150 (2.75 s), then back to 90.
- svhifive (2318-2323) drives pin 26 (now the right ELBOW) to WRIST_ACTION_ANGLE 0 (544 us) and then to WRIST_REST_ANGLE 90, so elbow pos = target = 90. The next mano holds the elbow at 90 until the shoulder reaches 40, then sweeps 90 -> 120.
- 'sv <pin> <angle>' sets svMoved = true, so startSide's cancelServoTest -> svAllToRest re-homes all servos (instant).
- explain (moves D16, D26, D27; explainServo 2044-2046), servotest and sv keep manoServos pos/target in sync: explainSyncRest 2094-2097, servoTestSyncMano 2227-2231, svSyncMano 2358-2362, svAllToRest 2364-2371.
- talk and dance write rightServo (D26) directly and end at 40; they do not update manoServos.

SETUP (2823-2835):
- armsSetup: EN low, switches, encoders (all counts 0, so the power-on pose = 0 deg), Timer2 soft PWM, EN high.
- servosSetup: D16 attach + 90; D26 attach(26,544,2400) + 40; D27 attach; D8 attach; manoServosToRest; D28 attach + 90.
- The left motor shares updateArmMotors and is processed first in each tick. leftHoldPaused affects only the left motor (hifive); sideFailed and cancelServoMoves clear it.

## Open questions

- 1. LIKELY BUG, the biggest twin risk (line 827): `int spd = (int)(aerr * POS_KP);` with aerr ~1e5 in every climb run (CLIMB_RUN_DEG 390). On AVR, int is 16 bits and the out-of-range float->int conversion is undefined behaviour in C++. avr-gcc most likely converts through the 32-bit __fixsfsi and keeps the low 16 bits: (int)100000.0 = -31072, and constrain(...,5,35) (828) = 5. The climb push would then be -/+5 + holdI for the first ~1696 deg of travel (98304 <= aerr < 131072), jumping to 35 only for 65536 <= aerr < 98304. Not verified; check with a compiled listing, or log cstatus during a run. The twin should offer 'int16 wrap' and 'saturate' modes. No effect on the right arm (aerr << 32768). Both readers agree.
- 2. MANO_ARM_SPEED (341) has no effect on motion. manoRampStart forces posReached = true (1649), so only the hold law runs (cap 35), and posMaxSpeed is never read. It appears only in the print. Both readers agree.
- 3. Hold mode has no runaway, stall or encoder-silent guard (788-800). After the up ramp ends (the wrist wait, all of S_TOP_PAUSE (which has no armFailed check, 1915-1921) and the wrist-back part of S_ELBOW_DOWN, about 8 s), a blocked arm or lost encoder goes undetected; the arm just pushes at up to +/-35 %.
- 4. The two encoder-silent guards differ. manoRampService (1675-1684) has no posStartErr >= 15 condition and is referenced to moveStartCount/moveStartOut from manoRampStart. Once the count has moved > 1 it never re-arms, so a later encoder loss is caught only by the 1.5 s lag guard (1697). For the down ramp, moveStartOut is the top-hold output, so the guard means |current - topHoldOut| >= 20. Reader A said it 'only stamps silentSince on its first detection pass'; that is behaviourally the same as updatePosition (0 >= 300 is false either way).
- 5. The lag guard's '1 deg of progress' (1696) needs 2 encoder counts (1.358 deg) on the right arm (0.679 deg/count). The twin must quantise the angle to whole counts.
- 6. The ramp ends on an exact single-precision equality, manoTarget == manoRampTo (1693). It works because the Arduino min/max macros return manoRampTo itself. The twin must keep the same clamp order, min(min(t+adv,to),here+8) and max(max(t-adv,to),here-8), in single.
- 7. The ramp timeout (dt > rampMs + 3000, 1703) applies only while end is true. Going up that needs here >= 112, so the up ramp can end, and the wrist can turn, with the arm up to 8 deg short. Reader A said 2-3 deg short; the code allows up to 8. The lead clamp can pull the target back and flip end to false again (1690-1693).
- 8. sideFailed (1859-1867): a failure while already in S_ARM_DOWN (the down-ramp lag guard, e.g. a visitor holding the hand for 1.5 s, or the return move aborting) does not retry. The servos snap to rest, and stopMotor leaves the arm unpowered (braked) at whatever height it is. The same happens in S_ARM_UP if the angle is <= 1 deg.
- 9. 'd'/'x'/'stop'/'home' call climbHoldHere() unconditionally (1086), so a mano climb run DOWN is held mid-way, not finished. The comments at 1561-1564 and 1786 ('a run down finishes at the BOTTOM') hold only for ls/rs. Both readers agree.
- 10. There is no back-off at BOTTOM for runs. climbService (1010-1013) calls stopMotor + setInitialAngle in the same loop pass in which enforceSwitches set posTarget -= 4 (686-689), so the motor goes off resting on D14. At TOP, the +4 deg back-off hold does happen (cap 60).
- 11. TOP latch (671-672): during a run up, a release does not reset topSamples, so 3 non-consecutive pressed samples (noise) end the run. The comment at 398-399 says '3 samples in a row'. BOTTOM has no latch. The event uses == 3 (675, 682), so it fires once per press.
- 12. A BOTTOM event (685) zeroes the climb encoder on every fresh press, in any state, even far from the bottom (a spurious D14 while holding up high). Only climbOnBottom is guarded by the 30 deg window, and it is computed before the zeroing.
- 13. climbHoldHere (973) returns silently when the climb is already off. manoClimbDown's refusal branch (1765-1766) then prints '... it holds there' while the motor is off. After an abort in MC_UP, the climb is unpowered for the whole 3 s MC_TOP_WAIT and then starts down with holdI = 0, contrary to the comment 'never let a hanging climb go' (1765).
- 14. Reader B's scenario, confirmed possible from the code: climbStartDown keeps the top-hold holdI (734). If holdI < -spd (e.g. -30 with spd 5), the start of the down run commands out < 0, i.e. pushes UP; goingUp is true (663) and the TOP latch is active. A TOP press then ends the DOWN run via endMoveHere (677-679): climbService prints 'no BOTTOM switch after the full distance - holding here' (1018-1019), and MC_DOWN goes to MC_IDLE with the climb near the top. Whether it happens depends on the dynamics (holdI recovers at 0.75 %/tick once 'slow'). The mirror case at the start of a run up from the bottom is rarer: holdI > 0 is zeroed while bottom is pressed (701).
- 15. In the moving branch the arm's error is NOT clamped before integration (823-824). When stuck/slow with err ~ -100 deg, holdI changes by 5 %/tick and saturates at +/-60 in ~0.12 s. This matters for the sideFailed return, d and rs. d/rs/bothToStart keep the learned holdI (734), so out = -returnSpeed + holdI starts near the gravity-balance value.
- 16. Timing is not fully defined by the code. updateArmMotors re-bases on each firing (882-883) with no catch-up; millis() has 1.024 ms granularity with +2 jumps; Serial prints can stretch a loop pass. HOLD_KI is per call, not per second. The twin needs a base step dividing 10/25/60 ms (1 or 5 ms). A 10 ms step makes the 25 ms sweep run every 30 ms.
- 17. The integer casts truncate toward zero: (int)out at 798/830 and spd at 827. Use fix(), not round(). current/target are int16; posTarget/holdI are single.
- 18. C_MOTOR_INVERT/C_ENCODER_INVERT (404-406): the comments describe flips on 24/25 Nov, but both values are false. Take false/false as live. The physical direction of + output (D39 high = climb goes down?) and the gravity direction on the climb cannot be confirmed from the code.
- 19. Stale comments and prints: header 47-50 (old servo pins); 1317-1320 (says the left elbow/wrist are not attached, but D16 and D28 are attached at 2518/2534); 2532 prints 'right wrist (D28)' but it is D8; 344 '~4 s for 115 deg' (now 120); the help at 2579-2580 says explain/headc use D8, but explainServo (2044-2046) uses D26 (the right elbow); 1596-1597 'elbow back slower', but the back rate also applies to the wrist; 1926-1929 'the rise in reverse', but the elbow straightens in 4.8 s of a 20 s descent, where it bent over ~2 s of a 4 s rise. Naming trap: rightElbowServo is the D27 servo below the shoulder; the elbow is rightServo on D26.
- 20. Elbow direction: comment 1332 says 'Lower angles bend it to the front', while the mano goes 40 -> 120 and the comments at 1886-1891 call that 'bending'. The physical meaning of 120 cannot be settled from the code. (30 Nov 2026: the team's phone video of a real mano, Video_20261130_151010_675.mp4, shows 40 -> 120 bending the forearm forward/up, the human way, so the hand comes to the visor; the twin now uses elbowBendSign +1 and elbowPlane_deg -20 in plant/plant_params.m. Why comment 1332 says the opposite, and how many degrees 120 really bends, are still open. 1 Dec 2026: the twin now models D26 as a standard 180-deg hobby servo, 544-2400 us = 180 deg, so 40 -> 120 bends 80.0 deg, inside the video's 75-105 deg; which servo replaced the D26 that broke on 24 Nov is not known, so this stays an ESTIMATE. The video's upper arm is ~92 deg, while the robot's own log of 1 Dec 2026 prints "> Right -> 120.9 deg" when the arm starts down (the angle it is at) in 4 of the 5 manos of that day that reached the top (10:18:33, 10:32:07, 10:49:14, 14:21:41; 14:45:39 printed 119.5; the other 6 of the 11 stopped early), so the encoder reaches the 120 deg target: the twin's plant now turns the firmware's angle into the real arm angle with plant_params R.armAngleScale = 0.76 (ESTIMATE, 92 / 120.9; modelled as a rigid extra reduction after the gearbox. The cause is NOT known: the real gearbox may not be the 18.93:1 of R_GEAR_RATIO, line 439, or there is an extra stage after it, or slip/contact between the motor and the arm), and the firmware's own numbers stay. Which firmware the robot ran on 30 Nov is not known. On 1 Dec the log prints no firmware hash and no upload record exists after 27 Nov 14:22 (fw/fw_versions.m); the team says the robot ran this PC's wro_puertorico.ino, 7057ae73 and then 6e83347e from 10:47, and later versions that afternoon (fd455f35 since 17:13). The team also says the climb (head bow) was NOT CONNECTED on purpose for the 30 Nov video and the 1 Dec manos, so the log's "no encoder count at all" for the climb is not a fault.)
- 21. Servo physics are not in the code. D26 gets 544 + a*1856/180 us. With the team's REV Smart Robot Servo (500-2500 us = 270 deg, 1500 us centre) that is about 1.392 physical deg per commanded deg: rest 956 us ~ -73.4 deg from centre, 120 -> 1781 us ~ +37.9 deg, a stroke of ~111 deg (derived). (1 Dec 2026: the twin keeps that REV model for D8 and D27 but models D26 as a 180-deg hobby servo, stroke 80.0 deg, after the team video of 30 Nov 2026; ESTIMATE.) The Servo library's TRIM_DURATION/tick rounding shifts pulses by ~2 us. The models, ranges and speeds of the D8 wrist and D27 servos are unknown.
- 22. svmano/svhifive (2314-2323) use the pre-24-Nov pin map and leave manoServos pos/target off rest: wrist 40 after svmano, elbow 90 after svhifive. svMoved = false, so startSide's cancelServoTest does not re-home them, and the next mano starts from these values.
- 23. Dead or unused code: manoFollowArm (1630-1637), S_ELBOW_UP (1876-1881), ArmServo.holdMs, rightSide.action, topWasHit/bottomWasHit (written only), stopArms (585, never called), updateTimed (timed is never true).
- 24. 'ls' during a mano (2629-2635) cancels the mano but sends only the LEFT arm home. The right arm keeps holding the last ramp target in posMode indefinitely, with cap 60. Intended?
- 25. If the climb finishes before the arm, S_ARM_DOWN goes straight to S_IDLE without the 'MANO DONE' print (2002-2003). If a climb command ended the mano climb, S_CLIMB_WAIT prints 'MANO DONE - arm and climb back' although the climb is not back.
- 26. holdI carry-over: manoRampStart -> goToAngle resets holdI only if posMode was false (734). After rh/ra/rs/ls/k/m the right arm stays in posMode, so the next mano starts with that holdI (up to +/-60). The target clamp limits it to +/-35, and the first learning step clamps holdI. After 'd' -> A_RETURNING -> stopMotor, posMode is false and holdI restarts at 0. The down ramp always keeps the top-hold holdI.
- 27. Reader disagreements, checked against the code: (a) File length: A said 2853, B said 2852. The file has 2853 lines, the last with no newline. (b) updateTimed: A wrote 'now >= endMs'; the code is int32(millis()-endMs) >= 0 (851). It never fires; B is right that runMotor is only called through stopMotor. (c) Sweep durations: both said 3.6 s (wrist back), 2.0 s (elbow up) and 4.8 s (elbow back). Exactly, N steps take (N-1)*period after the first step, plus one pass for 'arrived': wrist back 3.54 s (first step immediate), elbow up 1.975 s after its first step, wrist up 1.475 s, elbow back 4.8 s counted from the last wrist step (its first step comes 60 ms after it). (d) climbHoldHere: A said it is 'reached on the next tick'; that is true only if the climb moved <= 1 deg in the meantime, otherwise it runs the moving branch with posStartErr 0. (e) Up-ramp timeout shortfall: see item 7. (f) Twin step: B said a 1 ms step is adequate; A gave no step. Both are compatible with item 16. All other fields agreed and were confirmed.
