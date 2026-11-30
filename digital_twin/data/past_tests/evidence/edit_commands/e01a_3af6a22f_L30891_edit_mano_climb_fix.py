"""Review fixes for the mano climb (workflow wf_9d0f7a64-de2, 24 Nov 2026):
- goToAngle refuses a climb move only on a CONFIRMED switch press (SWITCH_SURE
  samples), not one raw read: one noise spike no longer skips the climb or
  turns the motor off at the top (enforceSwitches still cuts power toward any
  raw press every 10 ms, and ends the move when the count is sure).
- manoClimbDown lets the motor go off only on a confirmed BOTTOM; else it holds.
- ls / rs ending the mano hold a climb run still going UP (like d).
- An operator climb command during the mano first holds the mano's run, so a
  refused command never leaves it running untracked; a refused "ch" at the
  confirmed BOTTOM turns the motor off, as a finished "ch" does.
- Climb stall guard uses the progress test (+/-1 count jitter at a blocked
  climb no longer keeps the 60 % push going).
- Mano ramp encoder-silence guard: 10 % -> ENC_SILENT_OUT (20 %, "always turns
  a healthy arm"): the first mano after power-up was aborted after 0.4 s.
- A mano does not take over a climb run the operator started.
Exact edits; each must match once."""
import sys
P = r"C:/Users/Robotics/Documents/alzona-final/arduino/wro_puertorico/wro_puertorico.ino"
src = open(P, encoding="utf-8", newline="").read()
EDITS = [
# goToAngle: confirmed presses only
("""  // Climb motor: refuse to start a move straight into a pressed switch.
  if (&m == &climbMotor) {
    if (deg < here - POS_TOLERANCE && topHit()) {
      Serial.println(F("! TOP limit switch (D15) is pressed - cannot climb further"));
      return false;
    }
    if (deg > here + POS_TOLERANCE && bottomHit()) {
""",
"""  // Climb motor: refuse to start a move straight into a switch that is SURELY
  // pressed (SWITCH_SURE samples in a row), so one noisy read never refuses a
  // move. A press not yet sure already gets no power toward it in
  // enforceSwitches(), which also ends the move once the press is sure.
  if (&m == &climbMotor) {
    if (deg < here - POS_TOLERANCE && topHit() && topSamples >= SWITCH_SURE) {
      Serial.println(F("! TOP limit switch (D15) is pressed - cannot climb further"));
      return false;
    }
    if (deg > here + POS_TOLERANCE && bottomHit() && bottomSamples >= SWITCH_SURE) {
"""),
# climb stall guard: progress-based
("""    if (toward >= C_PROGRESS_COUNTS) { cProgCount = count; cProgMs = now; }
    slow = now - cProgMs > HOLD_STUCK_MS;
  }
""",
"""    if (toward >= C_PROGRESS_COUNTS) { cProgCount = count; cProgMs = now; }
    slow  = now - cProgMs > HOLD_STUCK_MS;
    stuck = slow;                 // the stall guard below too: jitter at a blocked climb is not moving
  }
"""),
# mano ramp encoder guard threshold
("  if (labs(readCount(a) - a.moveStartCount) <= 1 && abs(a.current - a.moveStartOut) >= 10) {\n",
 "  if (labs(readCount(a) - a.moveStartCount) <= 1 && abs(a.current - a.moveStartOut) >= ENC_SILENT_OUT) {\n"),
# comment on the cancel paths
("""// Any climb command from the website or serial ends it (the operator has the
// climb then); so does anything that ends the mano (STOP, E-STOP, ls / rs).
""",
"""// Any climb command from the website or serial ends it (the operator has the
// climb then). Anything that ends the mano ends it too: STOP and ls / rs leave
// the climb holding where it is (a run down finishes at the BOTTOM), E-STOP
// cuts it.
"""),
# manoClimbDown: motor off only on a confirmed BOTTOM
("""void manoClimbDown(uint32_t now) {
  manoClimbAt = now;
  if (climbStartDown()) {
    manoClimb = MC_DOWN;
    Serial.println(F("MANO: climb going down to the BOTTOM switch (D14)"));
  } else {
    stopMotor(climbMotor);
    manoClimb = MC_IDLE;
  }
}
""",
"""void manoClimbDown(uint32_t now) {
  manoClimbAt = now;
  if (climbStartDown()) {
    manoClimb = MC_DOWN;
    Serial.println(F("MANO: climb going down to the BOTTOM switch (D14)"));
    return;
  }
  if (bottomSamples >= SWITCH_SURE) {
    stopMotor(climbMotor);              // really at the BOTTOM: off, as at the end of "ch"
  } else {
    climbHoldHere();                    // never let a hanging climb go
    Serial.println(F("! MANO: the climb could not go down - it holds there"));
  }
  manoClimb = MC_IDLE;
}
"""),
# cancel: hold a run still going up
("""  if (rightSide.phase == S_IDLE) { manoClimb = MC_IDLE; return; }   // the mano was stopped
""",
"""  if (rightSide.phase == S_IDLE) {      // the mano was stopped (d / x / stop / estop / ls / rs)
    if (climbRunDir < 0) climbHoldHere();   // ls / rs leave its run UP going: hold it, as d does
    manoClimb = MC_IDLE;                // (a run DOWN finishes at the BOTTOM switch, motor off)
    return;
  }
"""),
# a mano does not take over the operator's climb run
("""  if (rightSide.phase != S_IDLE || leftSide.phase != S_IDLE) { Serial.println(F("Busy - send d to stop first")); return; }
""",
"""  if (rightSide.phase != S_IDLE || leftSide.phase != S_IDLE) { Serial.println(F("Busy - send d to stop first")); return; }
  if (s.isRight && climbRunDir != 0) { Serial.println(F("Busy - the climb is moving, send cstop first")); return; }
"""),
# operator climb commands: hold the mano's run first
("""    manoClimb = MC_IDLE;               // the operator has the climb now: the mano leaves it alone
  }
""",
"""    if (manoClimb != MC_IDLE) {        // the operator has the climb now: the mano leaves it alone
      manoClimb = MC_IDLE;
      climbHoldHere();                 // its run ends here, even if this command is refused
    }
  }
"""),
("""    if (goToAngle(m, motorAngle(m) + CLIMB_RUN_DEG, nextArg(climbReturnSpeed))) climbRunDir = 1;
""",
"""    if (goToAngle(m, motorAngle(m) + CLIMB_RUN_DEG, nextArg(climbReturnSpeed))) climbRunDir = 1;
    else stopMotor(m);                 // refused = surely at the BOTTOM: off, as after a finished ch
"""),
]
for old, new in EDITS:
    n = src.count(old)
    if n != 1:
        sys.exit(f"MATCH {n} for: {old[:90]!r}")
    src = src.replace(old, new)
open(P, "w", encoding="utf-8", newline="").write(src)
print("firmware edited:", len(EDITS), "edits")
