cd "C:/Users/Robotics/Documents/alzona-final" && cp arduino/wro_puertorico/wro_puertorico.ino "C:/Users/Robotics/Desktop/climb-switch-backup/wro_puertorico_v15_before_left_pins.ino" && cp dycinovus/src/Robot.jsx "C:/Users/Robotics/Desktop/climb-switch-backup/Robot.jsx.before_left_pins" && cat > "C:/Users/Robotics/AppData/Local/Temp/claude/dc308e83ea14fccc/db17c728-f6ee-4b7f-a468-ce072b2b0842/scratchpad/check/edit_left_pins.py" <<'PYEOF'
"""Team, 24 Nov 2026: "28 is wrist in left and 16 for elbow left". And the
broken right elbow servo (D26) "won't stop moving": its signal is switched
off (not attached) until the new servo is fitted - RIGHT_ELBOW_ON = true then.
Exact edits; each once."""
import sys
A = r"C:/Users/Robotics/Documents/alzona-final/"
EDITS = {
"arduino/wro_puertorico/wro_puertorico.ino": [
("const int LEFT_SERVO_PIN     = -1;   // left elbow: not attached (was 8, at first 16)\n",
 "const int LEFT_SERVO_PIN     = 16;   // left elbow (team, 24 Nov 2026)\n"),
("const int           WRIST_SERVO_PIN    = -1;   // left wrist: not attached - D26 is the right elbow now (was 26)\n",
 "const int           WRIST_SERVO_PIN    = 28;   // left wrist (team, 24 Nov 2026)\n"),
("const int RIGHT_SERVO_PIN    = 26;\n",
 "const int RIGHT_SERVO_PIN    = 26;\n"
 "// The right elbow servo broke (24 Nov 2026: it spins non-stop). Its signal\n"
 "// stays OFF until the new servo is fitted - then set this to true.\n"
 "const bool RIGHT_ELBOW_ON    = false;\n"),
("  rightServo.attach(RIGHT_SERVO_PIN, RIGHT_SERVO_MIN_US, 2400);   // normal range, see RIGHT_SERVO_MIN_US\n",
 "  if (RIGHT_ELBOW_ON) rightServo.attach(RIGHT_SERVO_PIN, RIGHT_SERVO_MIN_US, 2400);   // normal range\n"
 "  else Serial.println(F(\"! Right elbow (D26) switched OFF - broken servo (RIGHT_ELBOW_ON)\"));\n"),
("""  } else if (pin == RIGHT_SERVO_PIN) {
    s = &rightServo;""",
"""  } else if (pin == RIGHT_SERVO_PIN && !RIGHT_ELBOW_ON) {
    Serial.println(F("SERVOTEST D26: the right elbow is switched OFF (broken servo) - set RIGHT_ELBOW_ON"));
    return;
  } else if (pin == RIGHT_SERVO_PIN) {
    s = &rightServo;"""),
],
"dycinovus/src/Robot.jsx": [
("  { cmd: 'servo_28', label: '(28) NOT SET' },\n", "  { cmd: 'servo_28', label: '(28) LEFT WRIST' },\n"),
("  { cmd: 'servo_16', label: '(16) NOT SET' },\n", "  { cmd: 'servo_16', label: '(16) LEFT ELBOW' },\n"),
],
}
out = {}
for rel, edits in EDITS.items():
    src = open(A + rel, encoding="utf-8", newline="").read()
    crlf = "\r\n" in src
    for old, new in edits:
        if crlf: old, new = old.replace("\n", "\r\n"), new.replace("\n", "\r\n")
        n = src.count(old)
        if n != 1: sys.exit(f"{rel}: MATCH {n} for {old[:70]!r}")
        src = src.replace(old, new)
    out[rel] = src
for rel, src in out.items():
    open(A + rel, "w", encoding="utf-8", newline="").write(src)
    print("edited", rel)
PYEOF
python -I "C:/Users/Robotics/AppData/Local/Temp/claude/dc308e83ea14fccc/db17c728-f6ee-4b7f-a468-ce072b2b0842/scratchpad/check/edit_left_pins.py"; sed -n 20,32p dycinovus/src/Robot.jsx