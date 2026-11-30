cd /c/Users/Robotics/Documents/alzona-final/arduino/wro_puertorico && cp wro_puertorico.ino /c/Users/Robotics/Desktop/climb-switch-backup/wro_puertorico_before_elbow_from40.ino && /c/Users/Robotics/Documents/alzona-final/gsp-env/Scripts/python.exe - <<'EOF'
p='wro_puertorico.ino'
d=open(p,'rb').read().decode('utf-8'); nl='\r\n' if '\r\n' in d else '\n'; s=d.replace('\r\n','\n')
reps=[
('''        manoServos[MANO_ELBOW].target = manoServos[MANO_ELBOW].up;
        bool swept = manoSweep(now);
        if (!manoRampService(s, now)) break;                        // the arm is still rising
        if (!swept) break;                                          // the elbow is still bending''',
'''        // Not from the very bottom: the bending forearm hit the body at ~25 deg
        // of shoulder and blocked the arm (direct trace, 25 Nov 2026). It
        // starts bending once the shoulder is past MANO_ELBOW_FROM_DEG.
        if (motorAngle(*s.arm) - armStartDeg(*s.arm) >= MANO_ELBOW_FROM_DEG)
          manoServos[MANO_ELBOW].target = manoServos[MANO_ELBOW].up;
        bool swept = manoSweep(now);
        if (!manoRampService(s, now)) break;                        // the arm is still rising
        if (manoServos[MANO_ELBOW].target != manoServos[MANO_ELBOW].up) {   // ramp over, shoulder up
          manoServos[MANO_ELBOW].target = manoServos[MANO_ELBOW].up;
          break;
        }
        if (!swept) break;                                          // the elbow is still bending'''),
('''const float MANO_LEAD_DEG       = 8.0;''',
 '''const float MANO_ELBOW_FROM_DEG = 40.0;  // mano: the elbow starts bending once the shoulder is this high
const float MANO_LEAD_DEG       = 8.0;'''),
]
for o,n in reps:
    assert s.count(o)==1,o[:50]; s=s.replace(o,n)
open(p,'wb').write(s.replace('\n',nl).encode('utf-8')); print('edited')
EOF
"/c/Program Files/Arduino IDE/resources/app/lib/backend/resources/arduino-cli.exe" compile --fqbn arduino:avr:mega --libraries C:/Users/Robotics/AppData/Local/Arduino15/libraries . 2>&1 | grep -E "error|Sketch uses"