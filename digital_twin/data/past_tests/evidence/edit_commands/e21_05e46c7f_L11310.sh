cd /c/Users/Robotics/Documents/alzona-final/arduino/wro_puertorico && cp wro_puertorico.ino /c/Users/Robotics/Desktop/climb-switch-backup/wro_puertorico_before_elbow_during_rise_v2.ino && /c/Users/Robotics/Documents/alzona-final/gsp-env/Scripts/python.exe - <<'EOF'
p='wro_puertorico.ino'
d=open(p,'rb').read().decode('utf-8'); nl='\r\n' if '\r\n' in d else '\n'; s=d.replace('\r\n','\n')
reps=[
('''        // The arm goes up FIRST; only then the elbow (D26) bends to its mano
        // angle, at the (26) button's pace (MANO_SWEEP_MS per degree), and
        // after that the wrist turns (team, 25 Nov 2026).
        if (!manoRampService(s, now)) break;                        // the arm is still rising
        manoServos[MANO_ELBOW].target = manoServos[MANO_ELBOW].up;
        if (!manoSweep(now)) break;                                 // the elbow is still bending''',
'''        // The elbow (D26) bends WHILE the arm rises, at the (26) button's
        // pace (MANO_SWEEP_MS per degree); the wrist waits until the arm is
        // up and the elbow has arrived (team, 25 Nov 2026).
        manoServos[MANO_ELBOW].target = manoServos[MANO_ELBOW].up;
        bool swept = manoSweep(now);
        if (!manoRampService(s, now)) break;                        // the arm is still rising
        if (!swept) break;                                          // the elbow is still bending'''),
('''    Serial.println(F("MANO: arm up, then the elbow - and the climb up to the TOP switch"));''',
 '''    Serial.println(F("MANO: arm up with the elbow - and the climb up to the TOP switch"));'''),
]
for o,n in reps:
    assert s.count(o)==1,o[:50]; s=s.replace(o,n)
open(p,'wb').write(s.replace('\n',nl).encode('utf-8')); print('edited')
EOF
grep -n "^const int RIGHT_REST_ANGLE\|MANO_ELBOW_ANGLE = \|MANO_TARGET_DEG   =\|MANO_ARM_DOWN_DEG_S =\|MANO_SWEEP_BACK_MS =" wro_puertorico.ino; "/c/Program Files/Arduino IDE/resources/app/lib/backend/resources/arduino-cli.exe" compile --fqbn arduino:avr:mega --libraries C:/Users/Robotics/AppData/Local/Arduino15/libraries . 2>&1 | grep -E "error|Sketch uses"