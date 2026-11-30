cd "C:/Users/Robotics/Documents/alzona-final" && PYTHONUTF8=1 python - <<'EOF'
import sys
A = "C:/Users/Robotics/Documents/alzona-final/"
edits = {
"dycinovus/src/Robot.jsx": [(
"""// <pin>"). The labels must match the sketch's pins: RIGHT_SERVO_PIN 26 (the
// mano's elbow), RIGHT_WRIST_PIN 8, RIGHT_ELBOW_PIN 27. Pins 16 and 28 are not
// used by the sketch now (the left elbow and wrist are not set): their buttons
// move whatever servo is plugged in there, to find it.
""",
"""// <pin>"). The labels must match the sketch's pins: RIGHT_SERVO_PIN 26 (the
// mano's elbow), RIGHT_WRIST_PIN 8, RIGHT_ELBOW_PIN 27, LEFT_SERVO_PIN 16 (left
// elbow) and WRIST_SERVO_PIN 28 (left wrist) - team, 24 Nov 2026.
""")],
"arduino/wro_puertorico/wro_puertorico.ino": [(
"wrist = left wrist (D26)", "wrist = left wrist (D28)")],
}
for rel, es in edits.items():
    s = open(A + rel, encoding="utf-8", newline="").read()
    crlf = "\r\n" in s
    for old, new in es:
        if crlf: old, new = old.replace("\n", "\r\n"), new.replace("\n", "\r\n")
        n = s.count(old)
        if n != 1: sys.exit(f"{rel}: MATCH {n} {old[:50]!r}")
        s = s.replace(old, new)
    open(A + rel, "w", encoding="utf-8", newline="").write(s)
    print("edited", rel)
EOF
cd dycinovus && npx eslint src/Robot.jsx 2>&1 | tail -3