cd "C:/Users/Robotics/Documents/alzona-final/arduino/wro_puertorico" && cp wro_puertorico.ino "C:/Users/Robotics/Desktop/climb-switch-backup/wro_puertorico_v16_elbow_off.ino" && PYTHONUTF8=1 python - <<'EOF'
p = "wro_puertorico.ino"
s = open(p, encoding="utf-8", newline="").read()
old = """// The right elbow servo broke (24 Nov 2026: it spins non-stop). Its signal
// stays OFF until the new servo is fitted - then set this to true.
const bool RIGHT_ELBOW_ON    = false;
"""
new = """// The right elbow servo spun non-stop on 24 Nov 2026 (signal switched off
// for a while). Back ON at the team's request, now in the NORMAL range. If it
// spins non-stop again, it is broken: unplug it and set this to false.
const bool RIGHT_ELBOW_ON    = true;
"""
assert s.count(old) == 1
open(p, "w", encoding="utf-8", newline="").write(s.replace(old, new))
print("ok")
EOF