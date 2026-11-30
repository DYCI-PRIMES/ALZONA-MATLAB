cd /c/Users/Robotics/Documents/alzona-final/arduino/wro_puertorico && cp wro_puertorico.ino /c/Users/Robotics/Desktop/climb-switch-backup/wro_puertorico_before_climb35_svpins.ino && /c/Users/Robotics/Documents/alzona-final/gsp-env/Scripts/python.exe - <<'EOF'
p='wro_puertorico.ino'
d=open(p,'rb').read().decode('utf-8'); nl='\r\n' if '\r\n' in d else '\n'; s=d.replace('\r\n','\n')
reps=[
('''int  climbSpeed       = 20;''','''int  climbSpeed       = 35;'''),
('''int  climbReturnSpeed = 20;''','''int  climbReturnSpeed = 35;'''),
('''Servo *svServoFor(int pin) {
  switch (pin) {
    case 16: return &leftServo;
    case 8:  return &rightServo;
    case 27: return &rightElbowServo;
    case 28: return &rightWristServo;
    case 26: return &wristServo;
  }
  return nullptr;
}

int svRestFor(int pin) {
  switch (pin) {
    case 16: return LEFT_REST_ANGLE;
    case 8:  return RIGHT_REST_ANGLE;
    case 27: return manoServos[MANO_D27].rest;
    case 28: return manoServos[2].rest;
    default: return WRIST_REST_ANGLE;
  }
}''','''// By the CURRENT pin of each servo (the team moved them on 24 Nov 2026:
// right elbow D26, right wrist D8, left wrist D28) - the old fixed table sent
// "sv 26" to the left wrist.
Servo *svServoFor(int pin) {
  if (pin == LEFT_SERVO_PIN)  return &leftServo;
  if (pin == RIGHT_SERVO_PIN) return &rightServo;
  if (pin == RIGHT_ELBOW_PIN) return &rightElbowServo;
  if (pin == RIGHT_WRIST_PIN) return &rightWristServo;
  if (pin == WRIST_SERVO_PIN) return &wristServo;
  return nullptr;
}

int svRestFor(int pin) {
  if (pin == LEFT_SERVO_PIN)  return LEFT_REST_ANGLE;
  if (pin == RIGHT_SERVO_PIN) return RIGHT_REST_ANGLE;
  if (pin == RIGHT_ELBOW_PIN) return manoServos[MANO_D27].rest;
  if (pin == RIGHT_WRIST_PIN) return manoServos[MANO_WRIST].rest;
  return WRIST_REST_ANGLE;
}'''),
]
for o,n in reps:
    assert s.count(o)==1,o[:50]; s=s.replace(o,n)
open(p,'wb').write(s.replace('\n',nl).encode('utf-8')); print('edited')
EOF
grep -n "climbSpeed       = \|climbReturnSpeed = " wro_puertorico.ino; "/c/Program Files/Arduino IDE/resources/app/lib/backend/resources/arduino-cli.exe" compile --fqbn arduino:avr:mega --libraries C:/Users/Robotics/AppData/Local/Arduino15/libraries . 2>&1 | grep -E "error|Sketch uses"