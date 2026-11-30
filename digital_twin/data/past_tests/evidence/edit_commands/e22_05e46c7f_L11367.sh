cd /c/Users/Robotics/Documents/alzona-final/arduino/wro_puertorico && cp wro_puertorico.ino /c/Users/Robotics/Desktop/climb-switch-backup/wro_puertorico_before_head_front_slower_arm.ino && /c/Users/Robotics/Documents/alzona-final/gsp-env/Scripts/python.exe - <<'EOF'
p='wro_puertorico.ino'
d=open(p,'rb').read().decode('utf-8'); nl='\r\n' if '\r\n' in d else '\n'; s=d.replace('\r\n','\n')
reps=[
('''enum ShakePhase { H_IDLE, H_LEFT, H_MIDDLE, H_RIGHT, H_CENTER };''',
 '''enum ShakePhase { H_IDLE, H_LEFT, H_MIDDLE, H_RIGHT, H_FRONT, H_CENTER };'''),
('''    case H_RIGHT:
      shakeDone++;
      if (shakeDone < HEAD_SHAKE_TIMES) { headTo(HEAD_LEFT_DEG);  shakePhase = H_LEFT; }
      else                              { headTo(0);              shakePhase = H_CENTER; }
      break;''',
'''    case H_RIGHT:                       // right -> back to the FRONT before the next left
      headTo(0);                        // (team, 25 Nov 2026: front, left, front, right, front)
      shakePhase = H_FRONT;
      break;

    case H_FRONT:                       // at the front after looking right: one round done
      shakeDone++;
      if (shakeDone < HEAD_SHAKE_TIMES) { headTo(HEAD_LEFT_DEG);  shakePhase = H_LEFT; }
      else                              { shakePhase = H_CENTER; }   // already at the front
      break;'''),
('''const float MANO_ARM_DOWN_DEG_S = 10.0;  // slower return (team, 25 Nov 2026; was 15, 30, 20)''',
 '''const float MANO_ARM_DOWN_DEG_S = 6.0;   // slow return after the mano (team, 25 Nov 2026; was 10, 15, 30, 20)'''),
]
for o,n in reps:
    assert s.count(o)==1,o[:50]; s=s.replace(o,n)
open(p,'wb').write(s.replace('\n',nl).encode('utf-8')); print('edited')
EOF
grep -n "H_CENTER\|H_FRONT" wro_puertorico.ino | head; "/c/Program Files/Arduino IDE/resources/app/lib/backend/resources/arduino-cli.exe" compile --fqbn arduino:avr:mega --libraries C:/Users/Robotics/AppData/Local/Arduino15/libraries . 2>&1 | grep -E "error|warning: enumeration|Sketch uses"