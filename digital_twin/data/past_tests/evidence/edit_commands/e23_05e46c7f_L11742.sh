cd /c/Users/Robotics/Documents/alzona-final/arduino/wro_puertorico && cp wro_puertorico.ino /c/Users/Robotics/Desktop/climb-switch-backup/wro_puertorico_before_mirrored_return.ino && /c/Users/Robotics/Documents/alzona-final/gsp-env/Scripts/python.exe - <<'EOF'
p='wro_puertorico.ino'
d=open(p,'rb').read().decode('utf-8'); nl='\r\n' if '\r\n' in d else '\n'; s=d.replace('\r\n','\n')
reps=[
('''    case S_ELBOW_DOWN:
      if (armFailed(*s.arm)) { sideFailed(s); break; }
      if (!manoSweep(now)) break;
      if (manoServos[MANO_ELBOW].target != manoServos[MANO_ELBOW].rest) {   // wrist back: now the elbow
        manoServos[MANO_ELBOW].target = manoServos[MANO_ELBOW].rest;
        break;
      }
      manoRampStart(s, armStartDeg(*s.arm), MANO_ARM_DOWN_DEG_S);
      s.phase = S_ARM_DOWN;
      break;''',
'''    case S_ELBOW_DOWN:
      if (armFailed(*s.arm)) { sideFailed(s); break; }
      if (!manoSweep(now)) break;                                   // the wrist going back
      // Wrist back: the arm comes down NOW and the elbow straightens WHILE it
      // does (S_ARM_DOWN sweeps it) - the rise in reverse, so the arm keeps
      // the shape it went up in. Straightening first, then lowering a
      // straight arm, got it stuck at ~68 deg (team, 25 Nov 2026).
      manoServos[MANO_ELBOW].target = manoServos[MANO_ELBOW].rest;
      manoRampStart(s, armStartDeg(*s.arm), MANO_ARM_DOWN_DEG_S);
      s.phase = S_ARM_DOWN;
      break;'''),
('''        Serial.println(F("MANO: wrist back, then the elbow, then the arm"));''',
 '''        Serial.println(F("MANO: wrist back, then the arm down with the elbow"));'''),
]
for o,n in reps:
    assert s.count(o)==1,o[:50]; s=s.replace(o,n)
open(p,'wb').write(s.replace('\n',nl).encode('utf-8')); print('edited')
EOF
"/c/Program Files/Arduino IDE/resources/app/lib/backend/resources/arduino-cli.exe" compile --fqbn arduino:avr:mega --libraries C:/Users/Robotics/AppData/Local/Arduino15/libraries . 2>&1 | grep -E "error|Sketch uses"