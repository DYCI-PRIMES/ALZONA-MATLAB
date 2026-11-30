cp "C:/Users/Robotics/Documents/alzona-final/arduino/wro_puertorico/wro_puertorico.ino" "C:/Users/Robotics/Desktop/climb-switch-backup/wro_puertorico_v14_before_normal_range.ino" && cp "C:/Users/Robotics/Documents/alzona-final/arduino/servo_check/servo_check.ino" "C:/Users/Robotics/Desktop/climb-switch-backup/servo_check_before_normal_range.ino" && cat > "C:/Users/Robotics/AppData/Local/Temp/claude/dc308e83ea14fccc/db17c728-f6ee-4b7f-a468-ce072b2b0842/scratchpad/check/edit_normal_range.py" <<'PYEOF'
"""Right elbow (D26) back to the servo's NORMAL pulse range (team, 24 Nov 2026:
"use the normal range") after the widened range (344 us) wore out the elbow
servo - it now spins non-stop. Same straight rest pulse (~956 us = 40 on the
normal scale), the mano bend ends at 544 us (0), ~20 deg less than before:
move the horn one tooth on the new servo for that. Exact edits; each once."""
import sys
P = r"C:/Users/Robotics/Documents/alzona-final/arduino/wro_puertorico/wro_puertorico.ino"
Q = r"C:/Users/Robotics/Documents/alzona-final/arduino/servo_check/servo_check.ino"
EDITS = {P: [
("""// Right elbow (D26). Lower angles bend it to the front. Team, 24 Nov 2026:
// straight as before, but the mano bends 20 deg further. The servo already
// reached the end of the normal range (0 deg = 544 us), so the pulse range is
// widened to start at RIGHT_SERVO_MIN_US: 0 deg is now ~20 deg further forward.
// 230 us (+30 deg) made the servo jerk and 116 us (+40) stopped it moving at
// all - past what it understands - so back to 344 us (+20 deg), the last
// clean setting (team, 24 Nov 2026).
// More bend needs the horn moved one tooth (~15 deg), not a shorter pulse.
// The same straight pulse (~956 us) is angle 54 on this scale.
const int RIGHT_SERVO_MIN_US = 344;   // library default 544
const int RIGHT_REST_ANGLE   = 54;    // straight (= 40 on the library's scale)
const int RIGHT_ACTION_ANGLE = 27;    // dance: forward of straight (= 10 on the library's scale)
""",
"""// Right elbow (D26). Lower angles bend it to the front. The servo's NORMAL
// pulse range (544-2400 us). A widened range (344 us, and 230 / 116 us in
// tests) pushed the old servo past its own end on every mano and wore it out:
// it ended up spinning non-stop (team, 24 Nov 2026: "use the normal range").
// Never go below 544 us. For more bend, move the horn one tooth (~15 deg)
// forward on the servo, not a shorter pulse.
const int RIGHT_SERVO_MIN_US = 544;   // the library's normal 0 deg
const int RIGHT_REST_ANGLE   = 40;    // straight (~956 us, as before)
const int RIGHT_ACTION_ANGLE = 10;    // dance: forward of straight
"""),
("""const int           TALK_ANGLE       = 31;    // right elbow, forward of straight (= 15 on the library's scale)
""",
"""const int           TALK_ANGLE       = 15;    // right elbow, forward of straight
"""),
("""const int   MANO_ELBOW_ANGLE = 0;     // mano: 344 us, ~20 deg past the library's 0
""",
"""const int   MANO_ELBOW_ANGLE = 0;     // mano: 544 us, the end of the normal range
"""),
("""  rightServo.attach(RIGHT_SERVO_PIN, RIGHT_SERVO_MIN_US, 2400);   // widened range, see RIGHT_SERVO_MIN_US
""",
"""  rightServo.attach(RIGHT_SERVO_PIN, RIGHT_SERVO_MIN_US, 2400);   // normal range, see RIGHT_SERVO_MIN_US
"""),
], Q: [
(""" *    e            RIGHT ELBOW (D26): the mano bend, 54 -> 0 -> 54, as on the robot
""",
""" *    e            RIGHT ELBOW (D26): the mano bend, 40 -> 0 -> 40, as on the robot
"""),
("""  { 26, "RIGHT ELBOW",     344, 54, true  },   // the robot's 344..2400 us range, 54 = straight
""",
"""  { 26, "RIGHT ELBOW",     544, 40, true  },   // normal 544..2400 us range, 40 = straight
"""),
("""  Serial.println(F("s = status   e = elbow D26 (54->0->54)   w = wrist D8 (90->130->90)   u = upper arm D27"));
""",
"""  Serial.println(F("s = status   e = elbow D26 (40->0->40)   w = wrist D8 (90->130->90)   u = upper arm D27"));
"""),
]}
out = {}
for path, edits in EDITS.items():
    src = open(path, encoding="utf-8", newline="").read()
    for old, new in edits:
        n = src.count(old)
        if n != 1:
            sys.exit(f"{path}: MATCH {n} for: {old[:80]!r}")
        src = src.replace(old, new)
    out[path] = src
for path, src in out.items():
    open(path, "w", encoding="utf-8", newline="").write(src)
    print("edited", path)
PYEOF
python -I "C:/Users/Robotics/AppData/Local/Temp/claude/dc308e83ea14fccc/db17c728-f6ee-4b7f-a468-ce072b2b0842/scratchpad/check/edit_normal_range.py"; grep -n "344\|minUs, 2400\|p <pin> <us>\|constrain(atoi(sp + 1), v->minUs" "C:/Users/Robotics/Documents/alzona-final/arduino/servo_check/servo_check.ino" | head