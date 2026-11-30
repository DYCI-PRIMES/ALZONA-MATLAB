"""Fixes from the second check (wf_6de12833-10d, 24 Nov 2026):
1. A spoken "stop" after an E-STOP sends the wheels only ("s d" would power
   both REV arms home) - swapped under robot_link's lock.
2. A face greeting is dropped while the E-STOP is held, and releasing the
   hold from the console counts as a stop for the 60 s quiet window
   ("Hold here" = climb_stop does not release the hold).
3. Firmware: the climb motor is turned off at a refused down run only when it
   really rests on the BOTTOM switch (a D14 stuck/shorted far up: hold).
Exact edits; each must match once. Keeps each file's line endings."""
import sys
BASE = r"C:/Users/Robotics/Documents/alzona-final/"
FILES = {
"robot_link.py": [
("""_last_estop_at = 0.0
_last_operator_at = 0.0
""",
"""_last_estop_at = 0.0
_last_operator_at = 0.0
# When a console command ended an emergency-stop hold: counted as a stop by
# stopped_since(), so nothing automatic starts the moment the hold ends.
_last_release_at = 0.0
_NO_RELEASE = ("climb_stop",)      # "Hold here" stops the climb: not a release
"""),
("""    global _last_gesture_at, _last_stop_at, _last_estop_at, _last_operator_at
    if operator and name not in STOPS and name not in _AUTOMATIC:
        _last_operator_at = time.time()
""",
"""    global _last_gesture_at, _last_stop_at, _last_estop_at, _last_operator_at
    global _last_release_at
    if (operator and name not in STOPS and name not in _AUTOMATIC
            and name not in _NO_RELEASE):
        t = time.time()
        if estop_held():                # read before _last_operator_at moves
            _last_release_at = t
        _last_operator_at = t
"""),
("""        if name in STOPS:
            if name != "wheels_stop":       # wheels only: the head may carry on
""",
"""        if name in STOPS:
            # A visitor's spoken stop after an EMERGENCY stop: the wheels only.
            # "s d" would run 'd' and power both REV arms home, undoing the
            # E-STOP. Under the lock: an estop written a moment ago counts.
            if name == "stop" and not operator and estop_held():
                name, wire = "wheels_stop", COMMANDS["wheels_stop"]
            if name != "wheels_stop":       # wheels only: the head may carry on
"""),
("""def stopped_since(t):
    \"\"\"True if STOP or the emergency stop was pressed at or after time t.\"\"\"
    return _last_stop_at >= t
""",
"""def stopped_since(t):
    \"\"\"True if STOP or the emergency stop was pressed, or an emergency-stop
    hold was released from the console, at or after time t.\"\"\"
    return _last_stop_at >= t or _last_release_at >= t
"""),
],
"main.py": [
("""        return robot_link.send("stop")
    # After an EMERGENCY stop""",
"""        # After an EMERGENCY stop robot_link sends the wheels only (a
        # visitor's stop, operator=False): "s d" would power the arms home.
        return robot_link.send("stop", operator=False)
    # After an EMERGENCY stop"""),
],
"face_greet.py": [
("""            if (self._stopped_since(self._pending_since)
                    or self._stopped_since(now - STOP_QUIET_S)):
                self._greeted = True
                self._pending_since = None
                self.status = "off: STOP pressed - greeting dropped"
                return None
""",
"""            held = self._estop_held()
            if (held or self._stopped_since(self._pending_since)
                    or self._stopped_since(now - STOP_QUIET_S)):
                self._greeted = True              # dropped for this visitor
                self._pending_since = None
                self.status = ("off: emergency stop - greeting dropped" if held
                               else "off: STOP pressed - greeting dropped")
                return None
"""),
("""            if self._estop_held():
                self.status = "off: emergency stop"
                return None
            if self._is_busy():
""",
"""            if self._is_busy():
"""),
],
"test_voice_drive.py": [
("""    def send(self, name):
        if name in ("wheels_stop", "stop"):
            self.driving = None
        self.log.append(("send", name, time.time()))
        return True
""",
"""    def send(self, name, operator=True):
        if name in ("wheels_stop", "stop"):
            self.driving = None
        self.log.append(("send", name, time.time(), operator))
        return True
"""),
("""check("stop: sent the full stop", link.log[n - 1][:2], ("send", "stop"))
""",
"""check("stop: sent the full stop", link.log[n - 1][:2], ("send", "stop"))
check("stop: as a visitor (operator=False)", link.log[n - 1][3], False)
"""),
],
"test_face_greet.py": [
("""print()
print("all passed" if not failures else f"{failures} FAILED")""",
"""# An E-STOP hold: a visitor who arrives long after the press is dropped, and
# releasing the hold from the console does not start their mano.
g, clock, st, asked, said = make(estop=True)
clock.t += 90
check("held: visitor during the hold - nothing", g.update(True, 50.0), None)
check("held: dropped", g.status, "off: emergency stop - greeting dropped")
st["estop"] = False                               # the console released it
clock.t += 1
check("released: the same visitor is not greeted", g.update(True, 50.0), None)
check("released: nothing asked", asked, [])

print()
print("all passed" if not failures else f"{failures} FAILED")"""),
],
"arduino/wro_puertorico/wro_puertorico.ino": [
("""uint8_t topSamples = 0, bottomSamples = 0;   // 10 ms samples pressed in a row
""",
"""uint8_t topSamples = 0, bottomSamples = 0;   // 10 ms samples pressed in a row
// D14 was confirmed at the real bottom (going down, at rest, or near 0 deg) -
// not a switch that sticks or shorts while the climb holds far up.
bool climbOnBottom = false;
"""),
("""  bottomSamples = bottom ? (bottomSamples < 255 ? bottomSamples + 1 : 255) : 0;
""",
"""  bottomSamples = bottom ? (bottomSamples < 255 ? bottomSamples + 1 : 255) : 0;
  if (!bottom) climbOnBottom = false;
"""),
("""    climbZeroHere(m);                                     // the bottom is 0 deg, always
""",
"""    climbOnBottom = goingDown || !m.posMode || fabs(here) < 30.0;   // before the zeroing
    climbZeroHere(m);                                     // the bottom is 0 deg, always
"""),
("""// Ends "climb" / "ch" (climbRunDir).""",
"""// The climb really rests on the BOTTOM switch (and has not climbed away since).
bool climbRestsOnBottom() {
  return climbOnBottom && bottomSamples >= SWITCH_SURE && fabs(motorAngle(climbMotor)) < 30.0;
}

// Ends "climb" / "ch" (climbRunDir)."""),
("""  if (bottomSamples >= SWITCH_SURE) {
    stopMotor(climbMotor);              // really at the BOTTOM: off, as at the end of "ch"
  } else {
    climbHoldHere();                    // never let a hanging climb go
    Serial.println(F("! MANO: the climb could not go down - it holds there"));
  }
""",
"""  if (climbRestsOnBottom()) {
    stopMotor(climbMotor);              // really at the BOTTOM: off, as at the end of "ch"
  } else {
    climbHoldHere();                    // never let a hanging climb go
    Serial.println(F("! MANO: the climb could not go down (BOTTOM switch D14?) - it holds there"));
  }
"""),
("""    else stopMotor(m);                 // refused = surely at the BOTTOM: off, as after a finished ch
""",
"""    else if (climbRestsOnBottom()) stopMotor(m);   // at the BOTTOM: off, as after a finished ch
    else Serial.println(F("! CLIMB: BOTTOM switch (D14) reads pressed away from the bottom - holding, check D14"));
"""),
],
}
out = {}
for fname, edits in FILES.items():
    src = open(BASE + fname, encoding="utf-8", newline="").read()
    crlf = "\r\n" in src
    for old, new in edits:
        if crlf:
            old, new = old.replace("\n", "\r\n"), new.replace("\n", "\r\n")
        n = src.count(old)
        if n != 1:
            sys.exit(f"{fname}: MATCH {n} for: {old[:90]!r}")
        src = src.replace(old, new)
    out[fname] = src
for fname, src in out.items():
    open(BASE + fname, "w", encoding="utf-8", newline="").write(src)
    print("edited", fname)
