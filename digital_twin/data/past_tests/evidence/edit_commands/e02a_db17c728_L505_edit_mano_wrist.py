"""Mano wrist (team, 24 Nov 2026): "move the wrist after the elbow, pin 8".
Order now: arm up -> elbow bends -> THEN the wrist (D8) turns -> 3 s ->
wrist back -> elbow back -> arm down. The (8) RIGHT WRIST button shows the
same wrist movement (rest -> MANO_WRIST_ANGLE). Normal servo range (not
widened). One manoSweep per loop pass, as before. Exact edits; each once."""
import sys
P = r"C:/Users/Robotics/Documents/alzona-final/arduino/wro_puertorico/wro_puertorico.ino"
src = open(P, encoding="utf-8", newline="").read()
EDITS = [
("""const int RIGHT_WRIST_PIN = 8;    // the team, 24 Nov 2026 (was 28)
""",
"""const int RIGHT_WRIST_PIN = 8;    // the team, 24 Nov 2026 (was 28)
// Mano: the right wrist turns AFTER the elbow has bent, from 90 (rest) to
// this, and back before the elbow straightens (team, 24 Nov 2026). Normal
// servo range. The (8) RIGHT WRIST button shows exactly this movement.
const int MANO_WRIST_ANGLE = 130;
"""),
("""  { &rightServo,         RIGHT_REST_ANGLE, MANO_ELBOW_ANGLE,   0 },   // elbow (D8)
  { &rightElbowServo,    90,               90,                 0 },   // below the shoulder (D27)
  { &rightWristServo,    90,               90,                 0 },   // wrist (D28)
""",
"""  { &rightServo,         RIGHT_REST_ANGLE, MANO_ELBOW_ANGLE,   0 },   // elbow (D26)
  { &rightElbowServo,    90,               90,                 0 },   // below the shoulder (D27)
  { &rightWristServo,    90,               MANO_WRIST_ANGLE,   0 },   // wrist (D8)
"""),
("""const uint8_t MANO_ELBOW  = 0;
""",
"""const uint8_t MANO_ELBOW  = 0;
const uint8_t MANO_WRIST  = 2;
"""),
# going up: elbow, THEN wrist
("""        // Arm up: NOW the elbow bends (one manoSweep per pass).
        manoServos[MANO_ELBOW].target = manoServos[MANO_ELBOW].up;
        if (!manoSweep(now)) break;
      } else if (!s.arm->posReached) break;
""",
"""        // Arm up: NOW the elbow bends, THEN the wrist turns (one manoSweep
        // per pass: the wrist's target is set in the pass after the elbow's
        // sweep has arrived).
        manoServos[MANO_ELBOW].target = manoServos[MANO_ELBOW].up;
        if (!manoSweep(now)) break;
        if (manoServos[MANO_WRIST].target != manoServos[MANO_WRIST].up) {
          manoServos[MANO_WRIST].target = manoServos[MANO_WRIST].up;
          break;
        }
      } else if (!s.arm->posReached) break;
"""),
# top pause over: wrist back first
("""        manoServos[MANO_ELBOW].target = manoServos[MANO_ELBOW].rest;   // elbow straight first
        s.phase = S_ELBOW_DOWN;
        Serial.println(F("MANO: elbow back, then the arm"));
""",
"""        manoServos[MANO_WRIST].target = manoServos[MANO_WRIST].rest;   // wrist back first
        s.phase = S_ELBOW_DOWN;
        Serial.println(F("MANO: wrist back, then the elbow, then the arm"));
"""),
# then the elbow, then the arm
("""    case S_ELBOW_DOWN:
      if (armFailed(*s.arm)) { sideFailed(s); break; }
      if (manoSweep(now)) {
        manoRampStart(s, armStartDeg(*s.arm), MANO_ARM_DOWN_DEG_S);
        s.phase = S_ARM_DOWN;
      }
      break;
""",
"""    case S_ELBOW_DOWN:
      if (armFailed(*s.arm)) { sideFailed(s); break; }
      if (!manoSweep(now)) break;
      if (manoServos[MANO_ELBOW].target != manoServos[MANO_ELBOW].rest) {   // wrist back: now the elbow
        manoServos[MANO_ELBOW].target = manoServos[MANO_ELBOW].rest;
        break;
      }
      manoRampStart(s, armStartDeg(*s.arm), MANO_ARM_DOWN_DEG_S);
      s.phase = S_ARM_DOWN;
      break;
"""),
# coming down after a fault: wrist and elbow both go to rest
("""        manoServos[MANO_ELBOW].target = manoServos[MANO_ELBOW].rest;   // straight, if not yet
        manoSweep(now);
""",
"""        manoServos[MANO_ELBOW].target = manoServos[MANO_ELBOW].rest;   // straight, if not yet
        manoServos[MANO_WRIST].target = manoServos[MANO_WRIST].rest;
        manoSweep(now);
"""),
# the (8) button = the mano's wrist movement
("""    s = &rightWristServo; rest = manoServos[2].rest;
""",
"""    s = &rightWristServo; rest = manoServos[MANO_WRIST].rest; off = MANO_WRIST_ANGLE - rest;   // = the mano turn
"""),
# help text
("""  Serial.println(F("SERVO: mano = right arm up, elbow, back + climb to TOP, 3 s, to BOTTOM   hifive = left arm, servo, wrist, back"));
""",
"""  Serial.println(F("SERVO: mano = right arm up, elbow, wrist, back + climb to TOP, 3 s, to BOTTOM   hifive = left arm, servo, wrist, back"));
"""),
]
for old, new in EDITS:
    n = src.count(old)
    if n != 1:
        sys.exit(f"MATCH {n} for: {old[:90]!r}")
    src = src.replace(old, new)
open(P, "w", encoding="utf-8", newline="").write(src)
print("firmware edited:", len(EDITS), "edits")
