/*  COMBINED 6  -  Arduino MEGA 2560
 *  ==================================================================
 *  COMBINED 4 + the CLIMB motor (from RIGHT REV ARM ONLY + LIMIT SWITCHES).
 *
 *    FEET  (3_feet/wheels)          2 wiper motors on 2 BTS7960 drivers
 *    ARMS  (HumanoidMotorControl)   2 REV UltraPlanetary motors on 2 BTS7960
 *    CLIMB (RIGHT REV ARM ONLY)     1 REV UltraPlanetary motor on 1 BTS7960
 *                                   + 2 limit switches (D15 top, D14 bottom)
 *    SERVO (4_servo/servoArm)       servos, "mano" / "hifive" / ...
 *    HEAD  (5_head/head_1)          1 stepper on TB6600
 *
 *  Nothing blocks. Do not put delay() into loop() - the head stepper will
 *  stutter and lose steps.
 *
 *  ------------------------------------------------------------------
 *  WIRING
 *       B- GREEN
 *       B+ BLACK
 *       A- BLUE
 *       A+ RED
 *
 *    FEET
 *      Driver #1 (Motor 1): RPWM->3  LPWM->5   R_EN->2   L_EN->4
 *      Driver #2 (Motor 2): RPWM->12 LPWM->11  R_EN->17  L_EN->18
 *      Both drivers: VCC->5V, GND->GND.  MEGA GND -> Battery (-)
 *
 *    ARMS - REV UltraPlanetary motors on BTS7960 (IBT-2) drivers
 *      Left driver :  RPWM -> D32   LPWM -> D33   R_EN + L_EN (tied) -> D34
 *      Right driver:  RPWM -> D36   LPWM -> D37   R_EN + L_EN (tied) -> D38
 *      Both drivers: VCC -> 5V, GND -> GND, B+/B- -> 12 V, M+/M- -> motor
 *    ARMS - motor encoders (4-wire cable on the back of each HD Hex motor)
 *      Left encoder :  A -> D20   B -> D21   VCC -> 5V   GND -> GND
 *      Right encoder:  A -> D29   B -> D30   VCC -> 5V   GND -> GND
 *      (D20 / D21 are the I2C pins, so no I2C devices while they're used.)
 *
 *    CLIMB - REV UltraPlanetary motor on a BTS7960
 *      Driver :  RPWM -> D39   LPWM -> D40   R_EN + L_EN (tied) -> D41
 *                VCC -> 5V, GND -> GND, B+/B- -> 12 V, M+/M- -> motor
 *      Encoder:  A -> D43   B -> D42   VCC -> 5V   GND -> GND
 *      Limit switches (normally-open, no resistor needed):
 *        TOP    switch: COM -> D15   NO -> GND   (stops CLIMBING)
 *        BOTTOM switch: COM -> D14   NO -> GND   (stops GOING DOWN)
 *
 *    Timer2 makes the PWM for D32/33/36/37/39/40 and reads the encoders,
 *    so don't use tone() or analogWrite() on D9 / D10.
 *
 *    SERVOS
 *      LEFT  servo signal -> D16      RIGHT servo signal -> D8
 *      LEFT WRIST servo signal -> D26
 *      RIGHT servo below the shoulder -> D27    RIGHT WRIST servo -> D28
 *      Servo + (red) -> 5-6 V supply, servo - (brown/black) -> GND,
 *      and that supply's GND tied to MEGA GND.
 *
 *    HEAD (TB6600, common cathode, 1/8 step: S1 OFF S2 ON S3 OFF)
 *      D24 -> PUL+     D25 -> DIR+     MEGA GND -> PUL-, DIR-
 *
 *  POWER ON WITH BOTH ARMS DOWN, THE CLIMB ARM AT ITS START (0 deg)
 *  AND THE HEAD FACING FORWARD.
 *
 *  ------------------------------------------------------------------
 *  SERIAL MONITOR: 115200 baud, "Newline" (Enter optional)
 *
 *    FEET    f = forward      b = backward     s = stop
 *            l = spin left    r = spin right
 *            + = faster       - = slower
 *            1 150  = motor 1 only at speed 150   (-255..255)
 *            2 -100 = motor 2 only at speed -100
 *
 *    ARMS    u  start the gesture (arms go Up, taking turns)
 *            d  stop: both arms go back Down to the initial angle (0 deg)
 *               (the CLIMB motor stops and HOLDS where it is)
 *            a / z  nudge the LEFT arm up / down 5 deg   (only while stopped)
 *            k / m  nudge the RIGHT arm up / down 5 deg  (also e = left +5,
 *                   l+ / l- / r+ / r-)
 *            w  left arm to 95 deg          x / stop / home  both back to 0 deg
 *            p / set  here = 0 deg (both)   lset / rset  one arm
 *            la <deg> [spd]  left arm to an angle    ra <deg> [spd]  right arm (+20)
 *            lh / rh  arm back to 0 deg     ls / rs  stop, then back to 0 deg
 *            estop    EMERGENCY STOP: ALL REV motors off immediately (braked)
 *            linv / rinv  flip motor direction       lenc / renc  flip encoder
 *            speed <0-100>  SPEED    rspeed <0-100>  REVERSE SPEED
 *            status   angles, speeds, directions, limit switches
 *
 *    CLIMB   climb          the BOW, as in the mano: UP to the TOP switch (D15),
 *                           3 s there, DOWN to the BOTTOM switch (D14), motor off
 *            ca <deg> [spd] climb motor to an angle (C_TARGET_OFFSET added)
 *            ch [spd]       climb motor DOWN until the BOTTOM switch (D14), then
 *                           motor off; that spot becomes 0 deg
 *            cs / cstop     stop and HOLD where it is
 *            c- / c+        5 deg up (climb) / 5 deg down
 *            cset           here = 0 deg (climb motor only)
 *            cinv / cenc    flip motor direction / flip encoder
 *            cspeed <n>     climb speed     crspeed <n>  climb return speed
 *            cstatus        climb motor + limit switches
 *
 *    DANCE   dance  (type the whole word, then Enter)  d or s cancels it.
 *    SERVO   mano / hifive   (d cancels either one)
 *    TALK    talk            (d cancels)
 *    WRIST   wrist           (d cancels)
 *    EXPLAIN explain         (send again within 4 s to keep going)
 *    TEST    servotest [pin]    headc
 *    SV      sv / sv <pin> / sv <pin> <0-180> / svrest / svmano / svhifive
 *    HEAD    head   i / o  nudge left / right   v  save center here
 *
 *    ? = show the commands
 *
 *  Library: AccelStepper, for the head  (Sketch > Include Library > Manage Libraries)
 */

#include <AccelStepper.h>
#include <Servo.h>

/*  Types sit up here, above every function, because the Arduino IDE
 *  pastes its auto-generated prototypes right after the last #include.
 */
enum ArmPhase   { A_IDLE, A_LEFT_UP, A_HOLD_LEFT, A_RIGHT_UP, A_HOLD_RIGHT, A_RETURNING };
enum DancePhase { D_IDLE, D_LEFT, D_RIGHT, D_BOTH, D_SPIN, D_HOME };
enum SidePhase  { S_IDLE, S_ELBOW_UP, S_ARM_UP, S_TOP_PAUSE, S_ELBOW_DOWN, S_ARM_SETTLE, S_SERVO_UP, S_WRIST_TURN, S_WRIST_BACK, S_SERVO_BACK, S_ARM_DOWN, S_CLIMB_WAIT };
enum TalkPhase  { T_IDLE, T_OUT, T_BACK };
enum WristPhase { WR_IDLE, WR_HOLD, WR_BACK };
enum ShakePhase { H_IDLE, H_LEFT, H_MIDDLE, H_RIGHT, H_FRONT, H_CENTER };
enum ExplainPhase { E_IDLE, E_MOVING, E_HOME };

struct ArmServo {      // one servo of the right arm in "mano"
  Servo        *servo;
  int           rest;      // starting angle
  int           up;        // angle while it is up
  unsigned long holdMs;    // how long it stays up
  int           pos;       // angle written now (moves 1 deg at a time toward target)
  int           target;
};

struct SvStep {        // one step of a servo-only command (sv / svmano / svhifive)
  uint8_t  pin;          // servo pin: 16, 8, 27, 26 or 28
  int      angle;        // where it goes (slowly, 1 deg at a time)
  uint16_t waitMs;       // pause after it arrives, before the next step
};

struct Motor {          // one REV motor (from HumanoidMotorControl)
  const char *name;
  char    letter;       // 'L', 'R' or 'C'
  uint8_t id;           // encoder index: 0 = left, 1 = right, 2 = climb
  uint8_t chFwd;        // pwm channel for RPWM
  uint8_t chRev;        // pwm channel for LPWM
  bool    invert;       // flip motor direction
  bool    encInvert;    // flip encoder direction
  float   countsPerDeg;
  float   minDeg, maxDeg;
  int     current;      // -100..100, what is being output now
  int     target;       // -100..100, where the ramp is heading

  // timed move
  bool          timed;
  unsigned long endMs;

  // angle control state
  bool          posMode;
  bool          posReached;
  float         posTarget;
  int           posMaxSpeed;
  float         posStartErr;
  long          lastCount;
  unsigned long lastMoveMs;
  bool          atLimit;
  float         holdI;        // learned holding power (%), mostly fighting gravity
  unsigned long maxSinceMs;   // when the output last dropped below full power
  long          moveStartCount; // encoder count when this angle move began
  unsigned long silentSince;    // output on but no count since the move began, since when (0 = not)
  int           moveStartOut;   // output (m.current) when this angle move began
};

struct ServoSide {     // one side for mano / hifive: REV arm + servo
  Servo        *servo;
  Motor        *arm;
  float         upDeg;     // arm target angle
  int           rest;      // servo angles
  int           action;
  SidePhase     phase;
  uint32_t      mark;
  bool          isRight;
  Servo        *wrist;     // wrist servo on this side, or nullptr if none
};

// Declared here so the Arduino IDE doesn't auto-generate them above 'Motor'
void  outputMotor(Motor &m, int speed);
void  rampMotor(Motor &m);
long  readCount(const Motor &m);
float motorAngle(const Motor &m);
void  runMotor(Motor &m, int speed, unsigned long durationMs);
void  stopMotor(Motor &m);
bool  goToAngle(Motor &m, float deg, int spd);   // false: refused (limit switch pressed)
void  abortPosition(Motor &m, const __FlashStringHelper *why);
void  updatePosition(Motor &m);
void  updateTimed(Motor &m);
void  enforceLimits(Motor &m);
void  enforceSwitches(Motor &m);
void  endMoveHere(Motor &m);
void  printMotorStatus(const Motor &m);
void  zeroMotor(Motor &m);
bool  armDone(const Motor &m);
bool  armFailed(const Motor &m);
void  nudge(Motor &m, int dir);
void  setInitialAngle(Motor &m);
bool  armWordCommand(Motor &m, const char *sub);
float armStartDeg(const Motor &m);
void  restAtStart(Motor &m);

// defined in the SERVOS section, used earlier by the ARMS section
bool servoBusy();
bool sidesBusy();      // a mano or high five is running
void cancelServoMoves();
bool danceRunning();
void cancelExplain();
bool servoTestRunning();
void cancelServoTest();

struct Wheel {
  uint8_t  rpwm, lpwm;
  bool     invert;
  int      cur;        // speed being driven now
  int      pending;    // speed to apply once the reverse pause is over
  bool     waiting;    // true during the reverse pause
  uint32_t resumeAt;
};

// rollover-safe "has this deadline passed?"
bool timeReached(uint32_t now, uint32_t deadline) {
  return (int32_t)(now - deadline) >= 0;
}


/* ==================================================================
 *  1) FEET  -  2 wiper motors, 2 BTS7960
 * ================================================================== */

// Motor 1 pins
const int M1_RPWM = 3;
const int M1_LPWM = 5;
const int M1_REN  = 2;
const int M1_LEN  = 4;

// Motor 2 pins
const int M2_RPWM = 12;
const int M2_LPWM = 11;
const int M2_REN  = 17;
const int M2_LEN  = 18;

// If a wheel spins the wrong way on "f", set it to true
const bool INVERT_M1 = true;
const bool INVERT_M2 = true;

const uint16_t WHEEL_REVERSE_PAUSE_MS = 300;   // stop briefly before changing direction

int speedSet = 150;   // default speed (0-255)

Wheel wheel1 = { M1_RPWM, M1_LPWM, INVERT_M1, 0, 0, false, 0 };
Wheel wheel2 = { M2_RPWM, M2_LPWM, INVERT_M2, 0, 0, false, 0 };

void wheelWrite(Wheel &w, int s) {
  if (s >= 0) {
    analogWrite(w.lpwm, 0);
    analogWrite(w.rpwm, s);
  } else {
    analogWrite(w.rpwm, 0);
    analogWrite(w.lpwm, -s);
  }
  w.cur = s;
}

void setWheel(Wheel &w, int s) {
  s = constrain(s, -255, 255);
  if (w.invert) s = -s;

  if (w.waiting) {                      // mid reverse pause
    if (s == 0) { w.waiting = false; wheelWrite(w, 0); }
    else        w.pending = s;          // applied when the pause ends
    return;
  }

  // Stop briefly before changing direction
  if ((s > 0 && w.cur < 0) || (s < 0 && w.cur > 0)) {
    wheelWrite(w, 0);
    w.pending  = s;
    w.waiting  = true;
    w.resumeAt = millis() + WHEEL_REVERSE_PAUSE_MS;
    return;
  }

  wheelWrite(w, s);
}

void motor1(int s) { setWheel(wheel1, s); }
void motor2(int s) { setWheel(wheel2, s); }
void both(int s1, int s2) { motor1(s1); motor2(s2); }

void feetSetup() {
  pinMode(M1_RPWM, OUTPUT); pinMode(M1_LPWM, OUTPUT);
  pinMode(M1_REN,  OUTPUT); pinMode(M1_LEN,  OUTPUT);
  pinMode(M2_RPWM, OUTPUT); pinMode(M2_LPWM, OUTPUT);
  pinMode(M2_REN,  OUTPUT); pinMode(M2_LEN,  OUTPUT);

  both(0, 0);

  digitalWrite(M1_REN, HIGH); digitalWrite(M1_LEN, HIGH);
  digitalWrite(M2_REN, HIGH); digitalWrite(M2_LEN, HIGH);
}

void feetService(uint32_t now) {
  if (wheel1.waiting && timeReached(now, wheel1.resumeAt)) { wheel1.waiting = false; wheelWrite(wheel1, wheel1.pending); }
  if (wheel2.waiting && timeReached(now, wheel2.resumeAt)) { wheel2.waiting = false; wheelWrite(wheel2, wheel2.pending); }
}

void feetCommand(char c) {
  switch (c) {
    case 'f': both(speedSet, speedSet);   Serial.println(F("Forward"));    break;
    case 'b': both(-speedSet, -speedSet); Serial.println(F("Backward"));   break;
    case 's': both(0, 0);                 Serial.println(F("Stop"));       break;
    case 'l': both(-speedSet, speedSet);  Serial.println(F("Spin left"));  break;
    case 'r': both(speedSet, -speedSet);  Serial.println(F("Spin right")); break;
    case '+': speedSet = min(255, speedSet + 25); Serial.print(F("Speed set: ")); Serial.println(speedSet); break;
    case '-': speedSet = max(0,   speedSet - 25); Serial.print(F("Speed set: ")); Serial.println(speedSet); break;
  }
}


/* ==================================================================
 *  2) ARMS + CLIMB  -  3 REV UltraPlanetary (HD Hex) motors on 3 BTS7960,
 *                      angle from each motor's encoder
 * ================================================================== */

// ==== THE NUMBERS YOU NORMALLY TOUCH ============================
// ARMS: angles in degrees, + = forward / up for both arms.
// 0 deg = where the arm is at power-on (or after p / LZ / RZ / ZERO).
const float ARM_INITIAL_DEG   = 0.0;     // INITIAL angle: mano / hifive / d / u come back here
const float R_START_DEG       = 0.0;     // 0 = hangs straight down, like the left arm
const float MANO_TARGET_DEG   = 120.0;   // TARGET angle of the RIGHT arm in mano (team, 25 Nov 2026; was 115)
// The right arm's gearbox is light (4:1 x 5:1), so at the usual 20 % it shot up
// to 115 deg in under half a second and stopped hard. In the mano it goes up at
// this lower power (team, 24 Nov 2026: "make it slower"); it comes back at
// returnSpeed (5 %) as before.
const int   MANO_ARM_SPEED    = 8;       // % power, right arm going up in mano
// Still too fast at 8 % (team): the arm now follows a target that moves at a
// steady speed, up and down, so it goes slowly and smoothly whatever the load.
const float MANO_ARM_UP_DEG_S   = 30.0;  // ~4 s for 115 deg (team: "a little faster", was 20)
const float MANO_ARM_DOWN_DEG_S = 6.0;   // slow return after the mano (team, 25 Nov 2026; was 10, 15, 30, 20)
const float MANO_ELBOW_FROM_DEG = 40.0;  // mano: the elbow starts bending once the shoulder is this high
const float MANO_LEAD_DEG       = 8.0;   // the moving target is never further ahead of the arm
const unsigned long MANO_LAG_MS = 1500;  // target ahead but no 1 deg of progress this long: blocked
const float HIFIVE_TARGET_DEG = 120.0;   // TARGET angle of the LEFT arm (shoulder) in hifive
const float U_RIGHT_DEG       = 70.0;    // u gesture: right arm target
const float U_LEFT_DEG        = 80.0;    // u gesture: left arm target

int  defaultSpeed = 20;    // SPEED: % power going to a target angle      (SPEED <0-100>)
int  returnSpeed  = 5;     // REVERSE SPEED: % power going back to 0 deg  (RSPEED <0-100>)
int  rampStep     = 3;     // % per 10 ms  (0 -> 100 % in ~0.33 s)

const int   REPETITIONS = 8;            // u gesture: left-up + right-up = one repetition
const unsigned long HOLD_MS = 500;      // u gesture: pause each time one arm is up, ms
const float JOG_DEG = 5.0;              // one nudge, from where the arm is now
const float W_KEY_ANGLE = 95.0;         // the "w" key sends the left arm here

// Added to every LA / RA target angle (deg). Home (0 deg) is not affected.
const float L_TARGET_OFFSET = 0;
const float R_TARGET_OFFSET = 20;

// Angle limits (deg).
const float L_MIN_DEG = -90, L_MAX_DEG = 135;
const float R_MIN_DEG = -90, R_MAX_DEG = 150;
bool limitsOn = true;

// Direction settings (found while testing; change only if a side runs backwards)
const bool L_MOTOR_INVERT = true,  L_ENCODER_INVERT = true;
const bool R_MOTOR_INVERT = false, R_ENCODER_INVERT = false;

// CLIMB: angles in degrees, + = down, - = climbing.
// 0 deg = where the climb arm is at power-on (or after cset).
int  climbSpeed       = 35;      // MOST % power climbing UP: climb / yuko / ca / c-   (CSPEED <0-100>)
int  climbReturnSpeed = 30;      // MOST % power going DOWN: ch / yuko / c+ (was 35)  (CRSPEED <0-100>)
// "climb" runs UP until the TOP switch and "ch" DOWN until the BOTTOM switch
// (the team, 24 Nov 2026: one press, all the way). The move is aimed this far
// past where the motor is, so the switch is what ends it. The same distance
// is the soft limit: a backstop if a switch ever fails (the stall and
// no-encoder guards also stop a blocked motor).
// Team, 24 Nov 2026: "the climb should go up even if the bottom limit switch
// is pressed, only stop when the upper limit switch is pressed" - so no soft
// angle limit any more (it had stopped the climb at -1800 after the angle
// drifted). The run is aimed far away; only the switch ends it (the stall and
// no-encoder guards still stop a blocked motor). The angle is set to 0 every
// time the BOTTOM switch is pressed, so it cannot drift.
const float CLIMB_RUN_DEG   = 100000.0;   // far beyond any switch
const float C_TARGET_OFFSET = 20;       // added to every CA target angle
const float C_MIN_DEG = -2 * CLIMB_RUN_DEG, C_MAX_DEG = 2 * CLIMB_RUN_DEG;   // no soft limit in practice
// Starting under load (24 Nov 2026): at 20 % the climb often could not start,
// and the no-encoder guard stopped it after 0.3 s. The climb motor gets 1.5 s
// to show its first counts, and while stuck its push grows by at most
// 0.75 % per 10 ms (up to HOLD_MAX_SPEED), so it pushes only as hard as needed.
const uint16_t C_ENC_SILENT_MS    = 1500;
// A switch counts as pressed after this many 10 ms samples in a row (30 ms):
// one noise spike never ends a run. Power toward it is cut from the 1st one.
const uint8_t  SWITCH_SURE        = 3;
// A move stopped by a switch holds this far off it, where the motor may push
// again; holding ON the switch made it sag and re-press, over and over.
const float    SWITCH_BACKOFF_DEG = 4.0;
// Encoder flipped 24 Nov 2026: the arm went DOWN on "ch" while the encoder
// counted UP, so every move stopped after ~20 deg ("moving the wrong way").
const bool  C_MOTOR_INVERT = false, C_ENCODER_INVERT = false;   // flipped 25 Nov 2026: climb went UP but counted down ("moving the wrong way")

// Limit switches on the climb motor. Pressed = pin pulled to GND (LOW).
// If they seem swapped (the top one stops going down), swap these two numbers.
const uint8_t LIMIT_TOP_PIN    = 15;   // stops CLIMBING   (- direction)
const uint8_t LIMIT_BOTTOM_PIN = 14;   // stops GOING DOWN (+ direction)
// =====================================================================

// ---------------- Pins ----------------
const uint8_t L_RPWM  = 32;
const uint8_t L_LPWM  = 33;
const uint8_t L_EN    = 34;
const uint8_t R_RPWM  = 36;
const uint8_t R_LPWM  = 37;
const uint8_t R_EN    = 38;
const uint8_t C_RPWM  = 39;
const uint8_t C_LPWM  = 40;
const uint8_t C_EN    = 41;

const uint8_t L_ENC_A = 20;
const uint8_t L_ENC_B = 21;
const uint8_t R_ENC_A = 29;
const uint8_t R_ENC_B = 30;
const uint8_t C_ENC_A = 43;
const uint8_t C_ENC_B = 42;

// ---------------- Gearing ----------------
// HD Hex motor encoder: 28 counts per motor-shaft revolution.
// UltraPlanetary cartridge ACTUAL ratios:
//   "3:1" = 84/29   "4:1" = 76/21   "5:1" = 68/13
// Multiply the cartridges you stacked.
const float ENCODER_CPR  = 28.0;
const float L_GEAR_RATIO = (84.0 / 29.0) * (76.0 / 21.0) * (68.0 / 13.0);   // 3:1 + 4:1 + 5:1
const float R_GEAR_RATIO = (76.0 / 21.0) * (68.0 / 13.0);                   // 4:1 + 5:1
const float C_GEAR_RATIO = (84.0 / 29.0) * (76.0 / 21.0) * (68.0 / 13.0);   // 3:1 + 4:1 + 5:1 (team, 27 Nov 2026; 26-27 Nov it was 5:1 + 5:1)

// ---------------- Settings ----------------
const uint8_t  PWM_STEPS        = 100;   // duty resolution (1 step = 1 %)
const uint16_t RAMP_INTERVAL_MS = 10;

// Angle control
const float    POS_KP           = 1.0;   // speed % per degree of error
const int      POS_MIN_SPEED    = 5;     // lowest speed used to creep into position
const float    POS_TOLERANCE    = 1.0;   // deg: "close enough", stop here

// Gravity compensation + holding.
const float    HOLD_KP          = 2.0;   // speed % per degree of sag while holding
const float    HOLD_KI          = 0.05;  // added % per degree, every 10 ms, while off target
const float    HOLD_I_ZONE      = 15.0;  // deg: build up power only this close to target...
const uint16_t HOLD_STUCK_MS    = 300;   // ...or when the arm hasn't moved for this long
const int      HOLD_MAX_SPEED   = 60;    // most power ever used to lift / hold
const float    POS_RUNAWAY_DEG  = 20.0;  // deg: abort if error grows by this much
const uint16_t POS_STALL_MS     = 1500;  // abort if stuck this long even at HOLD_MAX_SPEED
const int      ENC_SILENT_OUT   = 20;    // % output that always turns a healthy arm
const uint16_t ENC_SILENT_MS    = 300;   // that long at >= ENC_SILENT_OUT with no count: abort

// ---------------- Software PWM (Timer2) ----------------
// Channel order: 0 = L_RPWM, 1 = L_LPWM, 2 = R_RPWM, 3 = R_LPWM, 4 = C_RPWM, 5 = C_LPWM
const uint8_t PWM_CHANNELS = 6;
const uint8_t pwmPinNumbers[PWM_CHANNELS] = { L_RPWM, L_LPWM, R_RPWM, R_LPWM, C_RPWM, C_LPWM };

volatile uint8_t *pwmPort[PWM_CHANNELS];
uint8_t           pwmMask[PWM_CHANNELS];
volatile uint8_t  pwmDuty[PWM_CHANNELS] = { 0, 0, 0, 0, 0, 0 };
volatile uint8_t  pwmCounter = 0;

// ---------------- Encoders ----------------
const uint8_t ENCODERS = 3;
const int8_t QUAD_TABLE[16] = { 0, -1, 1, 0, 1, 0, 0, -1, -1, 0, 0, 1, 0, 1, -1, 0 };
volatile long    encCount[ENCODERS] = { 0, 0, 0 };
uint8_t          encState[ENCODERS] = { 0, 0, 0 };

const uint8_t encPinNumbers[ENCODERS][2] = { { L_ENC_A, L_ENC_B }, { R_ENC_A, R_ENC_B }, { C_ENC_A, C_ENC_B } };
volatile uint8_t *encInReg[ENCODERS][2];
uint8_t           encMask[ENCODERS][2];

inline uint8_t readEncoderState(uint8_t m) {
  return ((*encInReg[m][0] & encMask[m][0]) ? 2 : 0) |
         ((*encInReg[m][1] & encMask[m][1]) ? 1 : 0);
}

void setupEncoders() {
  for (uint8_t m = 0; m < ENCODERS; m++) {
    for (uint8_t ch = 0; ch < 2; ch++) {
      uint8_t pin = encPinNumbers[m][ch];
      pinMode(pin, INPUT_PULLUP);
      encInReg[m][ch] = portInputRegister(digitalPinToPort(pin));
      encMask[m][ch]  = digitalPinToBitMask(pin);
    }
    encState[m] = readEncoderState(m);
  }
}

ISR(TIMER2_COMPA_vect) {
  uint8_t c = pwmCounter;
  for (uint8_t i = 0; i < PWM_CHANNELS; i++) {
    if (c < pwmDuty[i]) *pwmPort[i] |= pwmMask[i];
    else                *pwmPort[i] &= ~pwmMask[i];
  }
  if (++c >= PWM_STEPS) c = 0;
  pwmCounter = c;

  for (uint8_t m = 0; m < ENCODERS; m++) {
    uint8_t s = readEncoderState(m);
    encCount[m] += QUAD_TABLE[(encState[m] << 2) | s];
    encState[m] = s;
  }
}

void setupSoftPwm() {
  for (uint8_t i = 0; i < PWM_CHANNELS; i++) {
    pinMode(pwmPinNumbers[i], OUTPUT);
    digitalWrite(pwmPinNumbers[i], LOW);
    uint8_t port = digitalPinToPort(pwmPinNumbers[i]);
    pwmPort[i] = portOutputRegister(port);
    pwmMask[i] = digitalPinToBitMask(pwmPinNumbers[i]);
  }
  cli();
  TCCR2A = _BV(WGM21);   // CTC mode
  TCCR2B = _BV(CS21);    // prescaler 8 -> 2 MHz
  OCR2A  = 99;           // 2 MHz / 100 = 20 kHz tick -> 200 Hz PWM
  TIMSK2 = _BV(OCIE2A);
  sei();
}

// ---------------- Motors ----------------
Motor leftMotor  = { "Left",  'L', 0, 0, 1, L_MOTOR_INVERT, L_ENCODER_INVERT, ENCODER_CPR * L_GEAR_RATIO / 360.0, L_MIN_DEG, L_MAX_DEG,
                     0, 0, false, 0, false, false, 0, 0, 0, 0, 0, false, 0, 0, 0, 0, 0 };
Motor rightMotor = { "Right", 'R', 1, 2, 3, R_MOTOR_INVERT, R_ENCODER_INVERT, ENCODER_CPR * R_GEAR_RATIO / 360.0, R_MIN_DEG, R_MAX_DEG,
                     0, 0, false, 0, false, false, 0, 0, 0, 0, 0, false, 0, 0, 0, 0, 0 };
Motor climbMotor = { "Climb", 'C', 2, 4, 5, C_MOTOR_INVERT, C_ENCODER_INVERT, ENCODER_CPR * C_GEAR_RATIO / 360.0, C_MIN_DEG, C_MAX_DEG,
                     0, 0, false, 0, false, false, 0, 0, 0, 0, 0, false, 0, 0, 0, 0, 0 };

bool          armDriversOn = false;
unsigned long lastRampMs   = 0;

long readCount(const Motor &m) {
  noInterrupts();
  long c = encCount[m.id];
  interrupts();
  return m.encInvert ? -c : c;
}

float motorAngle(const Motor &m) {
  return readCount(m) / m.countsPerDeg;
}

void outputMotor(Motor &m, int speed) {
  m.current = speed;
  int s = m.invert ? -speed : speed;
  if (s > 0) {
    pwmDuty[m.chRev] = 0;
    pwmDuty[m.chFwd] = s;
  } else {
    pwmDuty[m.chFwd] = 0;
    pwmDuty[m.chRev] = -s;
  }
}

void enableArmDrivers(bool on) {
  digitalWrite(L_EN, on ? HIGH : LOW);
  digitalWrite(R_EN, on ? HIGH : LOW);
  digitalWrite(C_EN, on ? HIGH : LOW);
  armDriversOn = on;
}

// Run one motor at a speed (-100..100). durationMs = 0 means "keep going".
void runMotor(Motor &m, int speed, unsigned long durationMs) {
  if (!armDriversOn) enableArmDrivers(true);
  m.posMode = false;
  m.target  = constrain(speed, -100, 100);
  m.timed   = durationMs > 0;
  m.endMs   = millis() + durationMs;
}

void stopMotor(Motor &m) {
  runMotor(m, 0, 0);
}

void stopArms() {
  stopMotor(leftMotor);
  stopMotor(rightMotor);
}

void rampMotor(Motor &m) {
  if (m.current == m.target) return;
  int diff = m.target - m.current;
  if (diff >  rampStep) diff =  rampStep;
  if (diff < -rampStep) diff = -rampStep;
  outputMotor(m, m.current + diff);
}

// ---------------- Limit switches (climb motor) ----------------
bool topWasHit    = false;
bool bottomWasHit = false;

// "climb" / "ch" running to a switch: -1 = up to TOP, +1 = down to BOTTOM,
// 0 = none. Set after the move starts; any other climb move clears it in
// goToAngle(), and STOP / E-STOP / an abort end it (see climbService()).
int8_t climbRunDir = 0;
uint8_t topSamples = 0, bottomSamples = 0;   // 10 ms samples pressed in a row
// D14 was confirmed at the real bottom (going down, at rest, or near 0 deg) -
// not a switch that sticks or shorts while the climb holds far up.
bool climbOnBottom = false;
long          cProgCount = 0;   // climb: encoder count at the last real progress
unsigned long cProgMs     = 0;   // ...and when
const long    C_PROGRESS_COUNTS = 13;   // ~3 deg (3:1+4:1+5:1 climb) per HOLD_STUCK_MS = "getting somewhere"

bool topHit()    { return digitalRead(LIMIT_TOP_PIN)    == LOW; }
bool bottomHit() { return digitalRead(LIMIT_BOTTOM_PIN) == LOW; }

void setupSwitches() {
  pinMode(LIMIT_TOP_PIN,    INPUT_PULLUP);
  pinMode(LIMIT_BOTTOM_PIN, INPUT_PULLUP);
  topWasHit    = topHit();
  bottomWasHit = bottomHit();
}

void printSwitches() {
  Serial.print(F("Limit switches: TOP (D15) "));
  Serial.print(topHit() ? F("PRESSED") : F("open"));
  Serial.print(F("   BOTTOM (D14) "));
  Serial.println(bottomHit() ? F("PRESSED") : F("open"));
}

// The BOTTOM switch is 0 deg: the encoder count is set to 0 here, quietly, with
// a running move's target and counters shifted the same way (as cset does).
void climbZeroHere(Motor &m) {
  float old = motorAngle(m);
  noInterrupts();
  encCount[m.id] = 0;
  interrupts();
  if (m.posMode) {
    m.posTarget     -= old;
    m.posStartErr    = fabs(m.posTarget);
    m.lastCount      = 0;
    m.moveStartCount = 0;
  }
  cProgCount = 0;
}

// End the current move here: the motor holds where it is now.
void endMoveHere(Motor &m) {
  if (!m.posMode) return;
  m.posTarget  = motorAngle(m);
  m.posReached = true;
}

// Runs every 10 ms for the climb motor, after updatePosition(): never lets
// it push further into a pressed switch.
void enforceSwitches(Motor &m) {
  bool top    = topHit();
  bool bottom = bottomHit();

  // Which way the move is going (before the power toward a switch is cut below).
  float here = motorAngle(m);
  bool running   = m.posMode && !m.posReached;
  bool goingUp   = m.target < 0 || m.current < 0 ||
                   (running && m.posTarget < here - POS_TOLERANCE);
  bool goingDown = m.target > 0 || m.current > 0 ||
                   (running && m.posTarget > here + POS_TOLERANCE);

  // Pressed samples. During a run UP, a short release does not reset the TOP
  // count: once the power is cut, a hanging load pulls the arm off the switch
  // within 10-20 ms, and the run must still end.
  topSamples    = top    ? (topSamples    < 255 ? topSamples    + 1 : 255)
                         : ((running && goingUp) ? topSamples : 0);
  bottomSamples = bottom ? (bottomSamples < 255 ? bottomSamples + 1 : 255) : 0;
  if (!bottom) climbOnBottom = false;
  if (topSamples == SWITCH_SURE) {
    Serial.println(F("! TOP limit switch (D15) - stopped climbing"));
    if (goingUp) {
      endMoveHere(m);
      if (m.posMode) m.posTarget += SWITCH_BACKOFF_DEG;     // hold just below it
    }
  }
  if (bottomSamples == SWITCH_SURE) {
    Serial.println(F("! BOTTOM limit switch (D14) - stopped going down"));
    climbOnBottom = goingDown || !m.posMode || fabs(here) < 30.0;   // before the zeroing
    climbZeroHere(m);                                     // the bottom is 0 deg, always
    if (goingDown) {
      endMoveHere(m);
      if (m.posMode) m.posTarget -= SWITCH_BACKOFF_DEG;     // hold just above it
    }
  }

  // While pressed: no power toward that switch (climb = -, down = +).
  if (top) {
    if (m.target  < 0) m.target = 0;
    if (m.current < 0) outputMotor(m, 0);
    if (m.holdI < 0 && !running) m.holdI = 0;   // keep the learned lift until the run has ended
  }
  if (bottom) {
    if (m.target  > 0) m.target = 0;
    if (m.current > 0) outputMotor(m, 0);
    if (m.holdI   > 0) m.holdI  = 0;
  }

  topWasHit    = top;
  bottomWasHit = bottom;
}

// ---------------- Angle control ----------------
// spd < 0 means "not given": REVERSE SPEED when going to 0 deg, else SPEED.
bool goToAngle(Motor &m, float deg, int spd) {
  if (limitsOn) deg = constrain(deg, m.minDeg, m.maxDeg);
  if (!armDriversOn) enableArmDrivers(true);
  if (spd < 0) spd = (deg == 0) ? returnSpeed : defaultSpeed;

  float here = motorAngle(m);

  // Climb motor: refuse to start a move straight into a switch that is SURELY
  // pressed (SWITCH_SURE samples in a row), so one noisy read never refuses a
  // move. A press not yet sure already gets no power toward it in
  // enforceSwitches(), which also ends the move once the press is sure.
  if (&m == &climbMotor) {
    if (deg < here - POS_TOLERANCE && topHit() && topSamples >= SWITCH_SURE) {
      Serial.println(F("! TOP limit switch (D15) is pressed - cannot climb further"));
      return false;
    }
    if (deg > here + POS_TOLERANCE && bottomHit() && bottomSamples >= SWITCH_SURE) {
      Serial.println(F("! BOTTOM limit switch (D14) is pressed - cannot go down further"));
      return false;
    }
  }

  if (&m == &climbMotor) climbRunDir = 0;   // accepted: a new climb move ends a run to a switch
  m.timed       = false;
  if (!m.posMode) m.holdI = 0;
  m.posMode     = true;
  m.posReached  = false;
  m.posTarget   = deg;
  m.posMaxSpeed = max(constrain(spd, 0, 100), POS_MIN_SPEED);
  m.posStartErr = fabs(deg - here);
  m.lastCount   = readCount(m);
  m.moveStartCount = m.lastCount;
  m.moveStartOut = m.current;
  m.silentSince = 0;
  m.lastMoveMs  = millis();
  m.maxSinceMs  = millis();
  if (&m == &climbMotor) { cProgCount = m.lastCount; cProgMs = m.lastMoveMs; }

  Serial.print(F("> ")); Serial.print(m.name);
  Serial.print(F(" -> ")); Serial.print(deg, 1);
  Serial.print(F(" deg at up to ")); Serial.print(m.posMaxSpeed); Serial.println('%');
  return true;
}

void abortPosition(Motor &m, const __FlashStringHelper *why) {
  m.posMode = false;
  m.target  = 0;
  outputMotor(m, 0);
  Serial.print(F("! ")); Serial.print(m.name);
  Serial.print(F(" angle move stopped: ")); Serial.println(why);
}

// While the left elbow moves in the high five, the left shoulder rests on
// the driver's brake (see COMBINED 4).
const bool HIFIVE_BRAKE_FOR_ELBOW = true;
bool leftHoldPaused = false;

// Mano: a visitor takes the offered hand. While the right arm is in a mano the
// hold law pushes at most MANO_HOLD_MAX and learns no holding power while it is
// at that cap, so a hand that was held and then let go does not whip up.
const int MANO_HOLD_MAX = 35;      // %: about 2x what STATUS shows holding at the top
extern ServoSide rightSide;

void updatePosition(Motor &m) {
  if (!m.posMode) return;
  if (leftHoldPaused && &m == &leftMotor) { m.target = 0; return; }   // braked, not lost

  long  count = readCount(m);
  float err   = m.posTarget - count / m.countsPerDeg;
  float aerr  = fabs(err);

  if (!m.posReached && aerr <= POS_TOLERANCE) {
    m.posReached = true;
    Serial.print(F("> ")); Serial.print(m.name);
    Serial.print(F(" reached ")); Serial.print(count / m.countsPerDeg, 1);
    Serial.println(F(" deg (holding)"));
  }

  if (m.posReached) {
    bool  mano = (&m == &rightMotor) && rightSide.phase != S_IDLE;
    int   cap  = mano ? MANO_HOLD_MAX : HOLD_MAX_SPEED;
    float out  = m.holdI;
    if (aerr > POS_TOLERANCE) {
      float i = constrain(m.holdI + err * HOLD_KI, -cap, cap);
      out = i + err * HOLD_KP;
      if (!mano || fabs(out) < cap) m.holdI = i;      // no learning while at the cap
      else out = m.holdI + err * HOLD_KP;
    }
    m.target = constrain((int)out, -cap, cap);
    return;
  }

  if (aerr > m.posStartErr + POS_RUNAWAY_DEG) {
    abortPosition(m, F("moving the wrong way. Try LENC / RENC / CENC."));
    return;
  }

  unsigned long now = millis();
  if (count != m.lastCount) {
    m.lastCount  = count;
    m.lastMoveMs = now;
  }
  bool stuck = now - m.lastMoveMs > HOLD_STUCK_MS;   // no count at all (stall guard below)
  bool slow  = stuck;
  if (&m == &climbMotor) {        // a +/-1 count jitter or sliding back is not progress
    long toward = (err < 0) ? cProgCount - count : count - cProgCount;
    if (toward >= C_PROGRESS_COUNTS) { cProgCount = count; cProgMs = now; m.maxSinceMs = now; }   // real progress = not stalled
    slow  = now - cProgMs > HOLD_STUCK_MS;
    stuck = slow;                 // the stall guard below too: jitter at a blocked climb is not moving
  }

  if (aerr < HOLD_I_ZONE || slow) {
    // The climb motor aims far past its switch: grow its push gently.
    float e = (&m == &climbMotor) ? constrain(err, -HOLD_I_ZONE, HOLD_I_ZONE) : err;
    m.holdI = constrain(m.holdI + e * HOLD_KI, -HOLD_MAX_SPEED, HOLD_MAX_SPEED);
  }

  int spd = (int)(aerr * POS_KP);
  spd = constrain(spd, POS_MIN_SPEED, m.posMaxSpeed);
  float out = (err > 0 ? spd : -spd) + m.holdI;
  m.target = constrain((int)out, -HOLD_MAX_SPEED, HOLD_MAX_SPEED);

  // The yuko's top speed (team, 27 Nov 2026: "not too fast in the yuko").
  // The new 5:1 x 5:1 climb motor bowed about twice as fast as the old one
  // (26 Nov: ~430 deg up in 8 s, down in 7 s; the old motor took 14-23 s up),
  // and climbSpeed never limited it (line 827). Getting going is unchanged: the
  // push still grows to HOLD_MAX_SPEED while the climb is not moving (above).
  // Once it moves UP, it is timed every C_RATE_MS: faster than C_MAX_DEG_S
  // toward the switch -> the push eases off by C_EASE. The limit is in
  // degrees, turned into encoder counts with the climb's gear ratio, so it
  // holds for 3:1+4:1+5:1 (12 counts per 100 ms) and 5:1+5:1 (6). Small
  // steps: at 5:1+5:1 the motor gains ~13 deg/s per 1 % of push, and a bigger
  // step stopped it dead mid-bow, needing a new breakaway at up to 60 %
  // (review + model, 27 Nov). Never below the push the move started with
  // (moveStartOut), so a climb that starts from a raised hold cannot sag.
  // Going DOWN (team, 27 Nov: "more slower the yuko") the same limit holds:
  // faster than C_MAX_DEG_S toward the BOTTOM -> C_EASE more braking against
  // gravity (only ever more lift, so it cannot drop the robot). Every climb
  // move: the yuko, climb, ch, c+ / c-, ca. MANO_CLIMB_UP/DOWN_MAX_MS are 60 s
  // for this. A dead encoder counts nothing, so this never eases it.
  if (&m == &climbMotor) {
    const uint16_t C_RATE_MS    = 100;  // the climb's speed is checked this often
    const float    C_MAX_DEG_S  = 20.0; // the yuko's top speed, up and down, degrees of the climb motor's output per second (was 28)
    const long     C_MAX_COUNTS = (long)(C_MAX_DEG_S * m.countsPerDeg * C_RATE_MS / 1000.0 + 0.5);   // counts per C_RATE_MS
    const float    C_EASE       = 0.5;  // % less push each time it was faster than that
    static uint32_t rateAt    = 0;      // start of the current timing window
    static long     rateCount = 0;      // count then
    static long     rateRun   = 0;      // moveStartCount of the move being timed
    if (rateRun != m.moveStartCount || (long)(now - rateAt) > 4L * C_RATE_MS) {
      rateRun = m.moveStartCount;       // a new move (or a long gap): start timing again
      rateAt = now;
      rateCount = count;
    } else if ((long)(now - rateAt) >= (long)C_RATE_MS) {
      if (err < 0) {                    // UP (falling count)
        long moved = rateCount - count;
        // Most holdI may be while still pushing at least as hard as at the start:
        // out = -spd + holdI <= min(moveStartOut, 0).
        float easeTo = (float)min(m.moveStartOut, 0) + spd;
        if (moved > C_MAX_COUNTS && m.holdI < easeTo) {
          m.holdI = min(m.holdI + C_EASE, easeTo);
          out = -spd + m.holdI;
          m.target = constrain((int)out, -HOLD_MAX_SPEED, HOLD_MAX_SPEED);
        }
      } else {                          // DOWN (rising count): brake a little more
        long moved = count - rateCount;
        if (moved > C_MAX_COUNTS) {
          m.holdI = max(m.holdI - C_EASE, (float)-HOLD_MAX_SPEED);
          out = spd + m.holdI;
          m.target = constrain((int)out, -HOLD_MAX_SPEED, HOLD_MAX_SPEED);
        }
      }
      rateAt = now;
      rateCount = count;
    }
  }

  // The climb's POWER CAP (team, 27 Nov 2026: "the motor is too fast, make
  // the power low"). A climb run never pushes harder in its direction than
  // climbSpeed going UP (err < 0) or climbReturnSpeed going DOWN - until now
  // its push grew to HOLD_MAX_SPEED (60 %) whenever the encoder showed no
  // progress, and with a silent encoder (27 Nov) that is every run: it shot
  // up. The speed limit above needs the encoder; this does not. Pushing
  // AGAINST the run (braking) keeps the full +-60 %, and holding at a switch
  // (posReached, above) keeps 60 %, so a raised robot cannot sag. holdI is
  // kept inside the cap (no wound-up push for the hold that follows), and
  // the stall guard's "full power" is the cap. cspeed / crspeed set the caps
  // at runtime (clamped 5..60).
  // (review, 27 Nov) A run UP is never capped below the lift it started with
  // (moveStartOut): from a raised hold that needs more than climbSpeed, the
  // cap must not let it sag. holdI stays within the cap MINUS spd, because the
  // output is +-spd + holdI - so a speed-limit ease changes the push at once.
  int fullOut = HOLD_MAX_SPEED;
  if (&m == &climbMotor) {
    int upCap = max(climbSpeed, -min(m.moveStartOut, 0));
    fullOut = constrain((err < 0) ? upCap : climbReturnSpeed, POS_MIN_SPEED, HOLD_MAX_SPEED);
    float iCap = (float)max(fullOut - spd, 0);   // never forces holdI to push against the run
    if (err < 0) {
      m.holdI  = max(m.holdI, -iCap);
      m.target = max(m.target, -fullOut);
    } else {
      m.holdI  = min(m.holdI, iCap);
      m.target = min(m.target, fullOut);
    }
  }

  // "Full power" for the stall guard = pushing IN the run's direction. For the
  // climb, braking against the run (allowed up to 60 %) is not counted - else a
  // run down that brakes >= climbReturnSpeed would abort mid-way and drop the
  // robot (review, 27 Nov). The arms: |current| as before.
  int push = (&m == &climbMotor) ? ((err < 0) ? -m.current : m.current) : abs(m.current);
  if (push < fullOut) m.maxSinceMs = now;
  if (stuck && now - m.maxSinceMs > POS_STALL_MS) {
    // The climb going UP, off the BOTTOM, that cannot lift at its power cap:
    // HOLD where it is (the hold may use up to 60 %) instead of cutting the
    // power with the body raised (review, 27 Nov). A climb run down that
    // stalls, or one up from the BOTTOM, still aborts as before; so do the
    // arms. The bow (manoClimbService) sees the run end and comes down.
    if (&m == &climbMotor && err < 0 && !bottomHit()) {
      endMoveHere(m);
      Serial.println(F("! CLIMB: not moving at its power cap - holding here"));
      return;
    }
    abortPosition(m, F("not moving even at full power (blocked, or encoder unplugged)."));
    return;
  }

  if (labs(count - m.moveStartCount) <= 1 && m.posStartErr >= HOLD_I_ZONE
      && abs(m.current - m.moveStartOut) >= ENC_SILENT_OUT) {
    if (!m.silentSince) m.silentSince = now ? now : 1;
    unsigned long silentMs = (&m == &climbMotor) ? C_ENC_SILENT_MS : ENC_SILENT_MS;
    if ((long)(now - m.silentSince) >= (long)silentMs) {
      abortPosition(m, F("no encoder count at all - encoder cable loose, or the arm cannot move."));
    }
  } else {
    m.silentSince = 0;
  }
}

void updateTimed(Motor &m) {
  if (m.timed && (long)(millis() - m.endMs) >= 0) {
    m.timed  = false;
    m.target = 0;
    Serial.print(F("> ")); Serial.print(m.name); Serial.println(F(" timed move done"));
  }
}

const float LIMIT_HOLD_MARGIN = 3.0;   // deg

void enforceLimits(Motor &m) {
  if (!limitsOn) { m.atLimit = false; return; }
  float a = motorAngle(m);
  float margin = m.posMode ? LIMIT_HOLD_MARGIN : 0;
  bool pastMax = a >= m.maxDeg + margin && (m.target > 0 || m.current > 0);
  bool pastMin = a <= m.minDeg - margin && (m.target < 0 || m.current < 0);
  if (pastMax || pastMin) {
    m.target = 0;
    outputMotor(m, 0);
    if (!m.atLimit) {
      Serial.print(F("! ")); Serial.print(m.name);
      Serial.print(F(" at limit (")); Serial.print(a, 1); Serial.println(F(" deg)"));
    }
    m.atLimit = true;
  } else if (a > m.minDeg && a < m.maxDeg) {
    m.atLimit = false;
  }
}

// Called every pass of loop(); does the work every RAMP_INTERVAL_MS.
void updateArmMotors() {
  unsigned long now = millis();
  if (now - lastRampMs < RAMP_INTERVAL_MS) return;
  lastRampMs = now;

  Motor *motors[3] = { &leftMotor, &rightMotor, &climbMotor };
  for (Motor *m : motors) {
    updateTimed(*m);
    updatePosition(*m);
    enforceLimits(*m);
    if (m == &climbMotor) enforceSwitches(*m);   // limit switches win over everything
    rampMotor(*m);
  }
}

void zeroMotor(Motor &m) {
  m.posMode = false;
  m.timed   = false;
  m.target  = 0;
  outputMotor(m, 0);
  noInterrupts();
  encCount[m.id] = 0;
  interrupts();
  Serial.print(F("> ")); Serial.print(m.name); Serial.println(F(" angle set to 0"));
}

void setInitialAngle(Motor &m) {
  float oldAngle = motorAngle(m);
  noInterrupts();
  encCount[m.id] = 0;
  interrupts();

  if (m.posMode) {
    m.posTarget  -= oldAngle;
    m.posStartErr = fabs(m.posTarget);
    m.lastCount   = 0;
    if (&m == &climbMotor) cProgCount = 0;
  }

  Serial.print(F("> ")); Serial.print(m.name);
  Serial.print(F(" was at ")); Serial.print(oldAngle, 1);
  Serial.println(F(" deg, now set as 0 deg (initial angle)"));
}

// EMERGENCY STOP: all three REV motors off immediately (braked).
void emergencyStop() {
  Motor *motors[3] = { &leftMotor, &rightMotor, &climbMotor };
  for (Motor *m : motors) {
    m->posMode = false;
    m->timed   = false;
    m->target  = 0;
    outputMotor(*m, 0);
  }
  enableArmDrivers(true);
  Serial.println(F("!!! EMERGENCY STOP: all REV motors off (arms + climb). Send any move command to continue."));
}

bool armDone(const Motor &m)   { return !m.posMode || m.posReached; }
bool armFailed(const Motor &m) { return !m.posMode; }

void printMotorStatus(const Motor &m) {
  Serial.print(m.name);
  Serial.print(F(": angle "));   Serial.print(motorAngle(m), 1);
  Serial.print(F(" deg  speed ")); Serial.print(m.current);
  Serial.print(F(" (target "));  Serial.print(m.target);
  Serial.print(F(")  limits "));  Serial.print(m.minDeg, 0);
  Serial.print(F("..."));         Serial.print(m.maxDeg, 0);
  if (m.posMode) {
    Serial.print(F("  goal "));   Serial.print(m.posTarget, 1);
    Serial.print(m.posReached ? F(" (holding)") : F(" (moving)"));
  }
  Serial.print(F("  inv "));      Serial.print(m.invert ? F("Y") : F("N"));
  Serial.print(F("  encInv "));   Serial.println(m.encInvert ? F("Y") : F("N"));
}

void printArmStatus() {
  Serial.print(F("Motor drivers: ")); Serial.println(armDriversOn ? F("ENABLED") : F("DISABLED"));
  printMotorStatus(leftMotor);
  printMotorStatus(rightMotor);
  printMotorStatus(climbMotor);
  Serial.print(F("Speed ")); Serial.print(defaultSpeed);
  Serial.print(F("%, reverse speed ")); Serial.print(returnSpeed);
  Serial.print(F("%, climb speed ")); Serial.print(climbSpeed);
  Serial.print(F("%, climb return ")); Serial.print(climbReturnSpeed);
  Serial.print(F("%, limits ")); Serial.println(limitsOn ? F("ON") : F("OFF"));
  printSwitches();
}

// ---- climb helpers ---------------------------------------------------
// d / x / stop / home: the climb motor does NOT go home (the robot may be
// hanging on it) - it stops and holds where it is.
void climbHoldHere() {
  Motor &m = climbMotor;
  if (!m.posMode && m.current == 0 && m.target == 0) return;   // already off
  goToAngle(m, motorAngle(m), climbSpeed);
  Serial.println(F("CLIMB: holding where it is"));
}

// The bow (manoClimbService - a mano's, or the Climb button's) runs UP until
// the TOP switch, then holds, and "ch" runs DOWN until the BOTTOM switch,
// motor off. False when a pressed switch refuses it (already there).
bool climbStartUp() {
  Motor &m = climbMotor;
  if (!goToAngle(m, motorAngle(m) - CLIMB_RUN_DEG, climbSpeed)) return false;
  climbRunDir = -1;
  return true;
}
bool climbStartDown() {
  Motor &m = climbMotor;
  if (!goToAngle(m, motorAngle(m) + CLIMB_RUN_DEG, climbReturnSpeed)) return false;
  climbRunDir = 1;
  return true;
}

// The climb really rests on the BOTTOM switch (and has not climbed away since).
bool climbRestsOnBottom() {
  return climbOnBottom && bottomSamples >= SWITCH_SURE && fabs(motorAngle(climbMotor)) < 30.0;
}

// Ends "climb" / "ch" (climbRunDir). The switch it runs to stops the motor in
// enforceSwitches(); this says so, and after "ch" turns the motor off and makes
// the bottom 0 deg. STOP, E-STOP or an abort turn posMode off: run over.
void climbService() {
  Motor &m = climbMotor;
  if (!climbRunDir) return;
  if (!m.posMode) { climbRunDir = 0; return; }
  if (!m.posReached) return;             // still going: enforceSwitches() ends it at the switch
  bool down = climbRunDir > 0;
  bool sure = (down ? bottomSamples : topSamples) >= SWITCH_SURE;
  climbRunDir = 0;
  if (sure && down) {
    stopMotor(m);
    setInitialAngle(m);
    Serial.println(F("CLIMB DONE - at the BOTTOM switch (D14), motor off"));
  } else if (sure) {
    Serial.print(F("CLIMB DONE - at the TOP switch (D15) at "));
    Serial.print(motorAngle(m), 1);
    Serial.println(F(" deg, holding just below it"));
  } else if (down) {
    Serial.println(F("! CLIMB: no BOTTOM switch (D14) after the full distance - holding here"));
  } else {
    Serial.println(F("! CLIMB: no TOP switch (D15) after the full distance - holding here"));
  }
}

// ---- u gesture (alternating arms) ------------------------------------
ArmPhase      phase = A_IDLE;
unsigned long mark  = 0;
int           done  = 0;

bool armsStopped() {
  return armDone(leftMotor) && armDone(rightMotor);
}

float armStartDeg(const Motor &m) { return (&m == &rightMotor) ? R_START_DEG : ARM_INITIAL_DEG; }

void restAtStart(Motor &m) {
  if (armStartDeg(m) == ARM_INITIAL_DEG) stopMotor(m);
}

void leftUpRightDown() {
  goToAngle(leftMotor,  U_LEFT_DEG,                defaultSpeed);
  goToAngle(rightMotor, armStartDeg(rightMotor),   returnSpeed);
}

void rightUpLeftDown() {
  goToAngle(rightMotor, U_RIGHT_DEG,               defaultSpeed);
  goToAngle(leftMotor,  armStartDeg(leftMotor),    returnSpeed);
}

void bothToStart() {
  goToAngle(leftMotor,  armStartDeg(leftMotor),    returnSpeed);
  goToAngle(rightMotor, armStartDeg(rightMotor),   returnSpeed);
}

void nudge(Motor &m, int dir) {
  if (phase != A_IDLE || servoBusy()) { Serial.println(F("Stop first (d), then nudge")); return; }
  goToAngle(m, motorAngle(m) + dir * JOG_DEG, defaultSpeed);
}

void armsCommand(char c) {
  switch (c) {
    case 'a': nudge(leftMotor,  +1); break;
    case 'z': nudge(leftMotor,  -1); break;
    case 'k': nudge(rightMotor, +1); break;
    case 'm': nudge(rightMotor, -1); break;

    case 'p':
      if (phase != A_IDLE || servoBusy()) { Serial.println(F("Stop first (d), then send p")); break; }
      setInitialAngle(leftMotor);
      setInitialAngle(rightMotor);
      break;

    case 'u':
      cancelExplain();
      cancelServoTest();
      if (phase != A_IDLE || servoBusy()) { Serial.println(F("Already moving - send d to stop first")); break; }
      done = 0;
      leftUpRightDown();
      phase = A_LEFT_UP;
      Serial.println(F("START"));
      break;

    case 'd':                       // stop everything; arms back to the initial angle
      cancelServoMoves();
      bothToStart();
      climbHoldHere();              // the climb motor holds, it does not drop
      phase = A_RETURNING;
      Serial.println(F("STOP - arms going back to the start"));
      break;
  }
}

void armsSetup() {
  pinMode(L_EN, OUTPUT);
  pinMode(R_EN, OUTPUT);
  pinMode(C_EN, OUTPUT);
  enableArmDrivers(false);
  setupSwitches();
  setupEncoders();   // before setupSoftPwm(): the timer interrupt reads the encoders
  setupSoftPwm();
  enableArmDrivers(true);
  Serial.println(F("Arms + climb (REV motors): where they are now = 0 deg"));
}

bool armsGaveUp() {
  if (!armFailed(leftMotor) && !armFailed(rightMotor)) return false;
  bothToStart();
  phase = A_RETURNING;
  Serial.println(F("! Arm move stopped - both arms going back to the start"));
  return true;
}

void armsService(uint32_t now) {
  switch (phase) {

    case A_IDLE:
      break;

    case A_LEFT_UP:
      if (armsGaveUp()) break;
      if (armsStopped()) { mark = now; phase = A_HOLD_LEFT; }
      break;

    case A_HOLD_LEFT:
      if (now - mark >= HOLD_MS) {
        rightUpLeftDown();
        phase = A_RIGHT_UP;
      }
      break;

    case A_RIGHT_UP:
      if (armsGaveUp()) break;
      if (armsStopped()) { mark = now; phase = A_HOLD_RIGHT; }
      break;

    case A_HOLD_RIGHT:
      if (now - mark >= HOLD_MS) {
        done++;
        if (done < REPETITIONS) {
          leftUpRightDown();
          phase = A_LEFT_UP;
        } else {
          bothToStart();
          phase = A_RETURNING;
        }
      }
      break;

    case A_RETURNING:
      if (armsStopped()) {
        restAtStart(leftMotor);
        restAtStart(rightMotor);
        phase = A_IDLE;
        Serial.println(F("DONE - arms at the start"));
      }
      break;
  }
}


/* ==================================================================
 *  3) HEAD  -  one stepper on a TB6600 (5_head/head_1)
 * ================================================================== */

const float HEAD_SPEED_RPS  = 0.2;
const float HEAD_ACCEL_RPS2 = 0.8;

const float HEAD_LEFT_DEG   = 20.7;
const float HEAD_RIGHT_DEG  = 20.7;

const float HEAD_JOG_DEG    = 1.0;

const bool  HEAD_INVERT_DIR = false;

const uint8_t HEAD_PUL = 24, HEAD_DIR = 25;

const int  HEAD_MICROSTEP     = 8;
const long HEAD_STEPS_PER_REV = 200L * HEAD_MICROSTEP;   // 1600

long headStepsFor(float degrees) {
  return lround(HEAD_STEPS_PER_REV * degrees / 360.0);
}

AccelStepper head(AccelStepper::DRIVER, HEAD_PUL, HEAD_DIR);

bool headWasMoving = false;

float headDeg() {
  return head.currentPosition() * 360.0 / HEAD_STEPS_PER_REV;
}

void headTo(float deg) {
  if (deg >  HEAD_LEFT_DEG)  deg =  HEAD_LEFT_DEG;
  if (deg < -HEAD_RIGHT_DEG) deg = -HEAD_RIGHT_DEG;
  head.moveTo(headStepsFor(deg));
}

void headSetup() {
  head.setPinsInverted(HEAD_INVERT_DIR, false, false);
  head.setMinPulseWidth(5);
  head.setMaxSpeed(HEAD_STEPS_PER_REV * HEAD_SPEED_RPS);
  head.setAcceleration(HEAD_STEPS_PER_REV * HEAD_ACCEL_RPS2);
  head.setCurrentPosition(0);
}

const int           HEAD_SHAKE_TIMES = 4;
const unsigned long HEAD_SHAKE_PAUSE = 1000;
const float         HEAD_SHAKE_SPEED_RPS  = 0.05;
const float         HEAD_SHAKE_ACCEL_RPS2 = 0.08;

void headSpeed(float rps, float rps2) {
  head.setMaxSpeed(HEAD_STEPS_PER_REV * rps);
  head.setAcceleration(HEAD_STEPS_PER_REV * rps2);
}

ShakePhase shakePhase = H_IDLE;
int        shakeDone  = 0;
uint32_t   shakeMark  = 0;
bool       shakeAt    = false;

bool headShaking() { return shakePhase != H_IDLE; }

void startHeadShake() {
  if (danceRunning() || headShaking()) { Serial.println(F("HEAD: busy - send d to stop first")); return; }
  shakeDone  = 0;
  shakeAt    = false;
  headSpeed(HEAD_SHAKE_SPEED_RPS, HEAD_SHAKE_ACCEL_RPS2);
  headTo(HEAD_LEFT_DEG);
  shakePhase = H_LEFT;
  Serial.println(F("HEAD: looking left and right"));
}

void cancelHeadShake() {
  if (!headShaking()) return;
  headSpeed(HEAD_SPEED_RPS, HEAD_ACCEL_RPS2);
  headTo(0);
  shakePhase = H_IDLE;
  Serial.println(F("HEAD: shake cancelled - back to center"));
}

void headShakeService(uint32_t now) {
  if (shakePhase == H_IDLE || head.distanceToGo() != 0) return;

  if (!shakeAt) { shakeAt = true; shakeMark = now; return; }
  if (shakePhase != H_CENTER && now - shakeMark < HEAD_SHAKE_PAUSE) return;
  shakeAt = false;

  switch (shakePhase) {
    case H_LEFT:
      headTo(0);
      shakePhase = H_MIDDLE;
      break;

    case H_MIDDLE:
      headTo(-HEAD_RIGHT_DEG);
      shakePhase = H_RIGHT;
      break;

    case H_RIGHT:                       // right -> back to the FRONT before the next left
      headTo(0);                        // (team, 25 Nov 2026: front, left, front, right, front)
      shakePhase = H_FRONT;
      break;

    case H_FRONT:                       // at the front after looking right: one round done
      shakeDone++;
      if (shakeDone < HEAD_SHAKE_TIMES) { headTo(HEAD_LEFT_DEG);  shakePhase = H_LEFT; }
      else                              { shakePhase = H_CENTER; }   // already at the front
      break;

    case H_CENTER:
      headSpeed(HEAD_SPEED_RPS, HEAD_ACCEL_RPS2);
      shakePhase = H_IDLE;
      Serial.println(F("HEAD: done, at center"));
      break;

    case H_IDLE:
      break;
  }
}

void headCommand(char c) {
  if (danceRunning()) { Serial.println(F("HEAD: busy dancing - send d to stop first")); return; }
  if (headShaking())  { Serial.println(F("HEAD: busy - send d to stop first")); return; }

  switch (c) {
    case 'i':
      head.moveTo(head.targetPosition() + headStepsFor(HEAD_JOG_DEG));
      break;

    case 'o':
      head.moveTo(head.targetPosition() - headStepsFor(HEAD_JOG_DEG));
      break;

    case 'v':
      if (head.distanceToGo() != 0) { Serial.println(F("HEAD: wait until it stops, then send v")); break; }
      head.setCurrentPosition(0);
      Serial.println(F("HEAD: center saved here (0 deg)"));
      break;
  }
}

void headService() {
  bool moving = head.distanceToGo() != 0;
  if (headWasMoving && !moving && !danceRunning() && !headShaking()) {
    Serial.print(F("HEAD at "));
    Serial.print(headDeg(), 1);
    Serial.println(F(" deg   (+ = left)"));
  }
  headWasMoving = moving;
}


/* ==================================================================
 *  4) SERVOS  -  "dance", "mano" (right), "hifive" (left)
 * ================================================================== */

// Team, 24 Nov 2026: RIGHT elbow (the mano's elbow, rightServo) on D26, RIGHT
// wrist (rightWristServo) on D8. The LEFT elbow (leftServo: high five, dance)
// and the LEFT wrist (wristServo) are not attached (-1) until the team says
// where they are - their moves then simply do nothing. D16 and D28 are free.
// Two servos can't share one pin.
// Original wiring: left elbow D16, right elbow D8, left wrist D26, right wrist D28.
const int LEFT_SERVO_PIN     = 16;   // left elbow (team, 24 Nov 2026)
const int LEFT_REST_ANGLE    = 90;
const int LEFT_ACTION_ANGLE  = 150;

const int RIGHT_SERVO_PIN    = 26;
// The right elbow servo spun non-stop on 24 Nov 2026 (signal switched off
// for a while). Back ON at the team's request, now in the NORMAL range. If it
// spins non-stop again, it is broken: unplug it and set this to false.
const bool RIGHT_ELBOW_ON    = true;
// Right elbow (D26). Lower angles bend it to the front. The servo's NORMAL
// pulse range (544-2400 us). A widened range (344 us, and 230 / 116 us in
// tests) pushed the old servo past its own end on every mano and wore it out:
// it ended up spinning non-stop (team, 24 Nov 2026: "use the normal range").
// Never go below 544 us. For more bend, move the horn one tooth (~15 deg)
// forward on the servo, not a shorter pulse.
const int RIGHT_SERVO_MIN_US = 544;   // the library's normal 0 deg
const int RIGHT_REST_ANGLE   = 40;    // rest (~956 us) - team, 25 Nov 2026
const int RIGHT_ACTION_ANGLE = 10;    // dance: forward of straight

const unsigned long SERVO_MOVE_MS = 500;

const int           DANCE_REPETITIONS = 4;
const unsigned long DANCE_POSE_MS    = SERVO_MOVE_MS + HOLD_MS;
const unsigned long DANCE_SPIN_MS    = 3000;
const int           DANCE_SPIN_SPEED = 150;

Servo leftServo;
Servo rightServo;

// ---- dance -----------------------------------------------------------
DancePhase dancePhase = D_IDLE;
uint32_t   danceMark  = 0;
int        danceDone  = 0;

void servoPose(int leftAngle, int rightAngle) {
  leftServo.write(leftAngle);
  rightServo.write(rightAngle);
}

void startDance(uint32_t now) {
  cancelExplain();
  cancelServoTest();
  if (servoBusy() || phase != A_IDLE || headShaking()) { Serial.println(F("Busy - send d to stop first")); return; }
  danceDone = 0;
  servoPose(LEFT_ACTION_ANGLE, RIGHT_REST_ANGLE);
  headTo(-HEAD_RIGHT_DEG);
  danceMark  = now;
  dancePhase = D_LEFT;
  Serial.println(F("DANCE"));
}

void cancelDance() {
  if (dancePhase == D_IDLE) return;
  if (dancePhase == D_SPIN) both(0, 0);
  servoPose(LEFT_REST_ANGLE, RIGHT_REST_ANGLE);
  headTo(0);
  dancePhase = D_IDLE;
  Serial.println(F("DANCE cancelled"));
}

void danceService(uint32_t now) {
  switch (dancePhase) {
    case D_IDLE:
      break;

    case D_LEFT:
      if (now - danceMark >= DANCE_POSE_MS) {
        servoPose(LEFT_REST_ANGLE, RIGHT_ACTION_ANGLE);
        headTo(HEAD_LEFT_DEG);
        danceMark  = now;
        dancePhase = D_RIGHT;
      }
      break;

    case D_RIGHT:
      if (now - danceMark >= DANCE_POSE_MS) {
        danceDone++;
        danceMark = now;
        if (danceDone < DANCE_REPETITIONS) {
          servoPose(LEFT_ACTION_ANGLE, RIGHT_REST_ANGLE);
          headTo(-HEAD_RIGHT_DEG);
          dancePhase = D_LEFT;
        } else {
          servoPose(LEFT_ACTION_ANGLE, RIGHT_ACTION_ANGLE);
          dancePhase = D_BOTH;
        }
      }
      break;

    case D_BOTH:
      if (now - danceMark >= SERVO_MOVE_MS) {
        both(-DANCE_SPIN_SPEED, DANCE_SPIN_SPEED);
        headTo(0);
        danceMark  = now;
        dancePhase = D_SPIN;
        Serial.println(F("DANCE: spinning left"));
      }
      break;

    case D_SPIN:
      if (now - danceMark >= DANCE_SPIN_MS) {
        both(0, 0);
        servoPose(LEFT_REST_ANGLE, RIGHT_REST_ANGLE);
        danceMark  = now;
        dancePhase = D_HOME;
        Serial.println(F("DANCE: servos going back to rest"));
      }
      break;

    case D_HOME:
      if (now - danceMark >= SERVO_MOVE_MS) {
        dancePhase = D_IDLE;
        Serial.println(F("DANCE DONE"));
      }
      break;
  }
}

// ---- talk ------------------------------------------------------------
const bool          TALK_USE_RIGHT   = true;
const int           TALK_ANGLE       = 15;    // right elbow, forward of straight
const int           TALK_REPETITIONS = 4;
const unsigned long TALK_MOVE_MS     = 400;

TalkPhase talkPhase = T_IDLE;
uint32_t  talkMark  = 0;
int       talkDone  = 0;

Servo &talkServo() { return TALK_USE_RIGHT ? rightServo : leftServo; }
int    talkRest()  { return TALK_USE_RIGHT ? RIGHT_REST_ANGLE : LEFT_REST_ANGLE; }

void startTalk(uint32_t now) {
  cancelExplain();
  cancelServoTest();
  if (servoBusy() || phase != A_IDLE) { Serial.println(F("Busy - send d to stop first")); return; }
  talkDone = 0;
  talkServo().write(TALK_ANGLE);
  talkMark  = now;
  talkPhase = T_OUT;
  Serial.println(F("TALK"));
}

void cancelTalk() {
  if (talkPhase == T_IDLE) return;
  talkServo().write(talkRest());
  talkPhase = T_IDLE;
  Serial.println(F("TALK cancelled"));
}

void talkService(uint32_t now) {
  switch (talkPhase) {
    case T_IDLE:
      break;

    case T_OUT:
      if (now - talkMark >= TALK_MOVE_MS) {
        talkServo().write(talkRest());
        talkMark  = now;
        talkPhase = T_BACK;
      }
      break;

    case T_BACK:
      if (now - talkMark >= TALK_MOVE_MS) {
        talkDone++;
        if (talkDone < TALK_REPETITIONS) {
          talkServo().write(TALK_ANGLE);
          talkMark  = now;
          talkPhase = T_OUT;
        } else {
          talkPhase = T_IDLE;
          Serial.println(F("TALK DONE"));
        }
      }
      break;
  }
}

// ---- wrist (left arm) ------------------------------------------------
const int           WRIST_SERVO_PIN    = 28;   // left wrist (team, 24 Nov 2026)
const int           WRIST_REST_ANGLE   = 90;
const int           WRIST_ACTION_ANGLE = 0;
const unsigned long WRIST_HOLD_MS      = 3000;

Servo      wristServo;
WristPhase wristPhase = WR_IDLE;
uint32_t   wristMark  = 0;

void startWrist(uint32_t now) {
  cancelExplain();
  cancelServoTest();
  if (wristPhase != WR_IDLE) { Serial.println(F("Already doing that")); return; }
  if (sidesBusy()) { Serial.println(F("Busy - send d to stop first")); return; }
  wristServo.write(WRIST_ACTION_ANGLE);
  wristMark  = now;
  wristPhase = WR_HOLD;
  Serial.println(F("WRIST turning clockwise"));
}

void cancelWrist() {
  if (wristPhase == WR_IDLE) return;
  wristServo.write(WRIST_REST_ANGLE);
  wristPhase = WR_IDLE;
  Serial.println(F("WRIST cancelled"));
}

void wristService(uint32_t now) {
  switch (wristPhase) {
    case WR_IDLE:
      break;

    case WR_HOLD:
      if (now - wristMark >= SERVO_MOVE_MS + WRIST_HOLD_MS) {
        wristServo.write(WRIST_REST_ANGLE);
        wristMark  = now;
        wristPhase = WR_BACK;
        Serial.println(F("WRIST going back"));
      }
      break;

    case WR_BACK:
      if (now - wristMark >= SERVO_MOVE_MS) {
        wristPhase = WR_IDLE;
        Serial.println(F("WRIST DONE"));
      }
      break;
  }
}

// ---- mano / hifive ---------------------------------------------------
const unsigned long MANO_TOP_PAUSE_MS    = 3000;
// The mano's CLIMB (team, 24 Nov 2026): it runs beside the arm, on its own -
// UP until the TOP switch (D15), 3 s there, then DOWN until the BOTTOM switch
// (D14), motor off. The mano is over when the arm AND the climb are back.
const unsigned long MANO_CLIMB_TOP_MS      = 3000;    // at the top, then down
const unsigned long MANO_CLIMB_UP_MAX_MS   = 60000;   // no TOP switch by then (the slowed yuko takes ~20-30 s): hold, then down
const unsigned long MANO_CLIMB_DOWN_MAX_MS = 60000;   // no BOTTOM switch by then (the slowed yuko takes ~20-30 s): hold there
const uint8_t MC_IDLE = 0, MC_UP = 1, MC_TOP_WAIT = 2, MC_DOWN = 3;
// Any other climb command from the website or serial ends it (the operator has
// the climb then); "climb" itself is refused while a mano runs. Anything that
// ends the mano ends it too: STOP and ls / rs leave the climb holding where it
// is (a run down finishes at the BOTTOM), E-STOP cuts it.
uint8_t             manoClimb            = MC_IDLE;
uint32_t            manoClimbAt          = 0;
// The Climb button ("climb") runs this same bow on its own, with no arm (team,
// 27 Nov 2026: "make the climb same as the mano"). bowAlone = the bow running
// now is the button's, not a mano's. STOP / E-STOP / ls / rs end it
// (cancelServoMoves), any other climb command takes it over (climbLine).
bool                bowAlone             = false;
void bowWho() { Serial.print(bowAlone ? F("CLIMB: ") : F("MANO: ")); }
const unsigned long HIFIVE_SERVO_BACK_MS = 2000;
const unsigned long HIFIVE_SETTLE_MS      = 800;
const uint8_t       HIFIVE_ELBOW_STEP_MS  = 15;
const uint8_t       HIFIVE_ELBOW_BACK_MS  = 25;
const unsigned long HIFIVE_PAUSE_MS       = 500;
const unsigned long HIFIVE_WRIST_MOVE_MS  = 600;
const float         HIFIVE_HEIGHT_TOL     = 4.0;
const unsigned long HIFIVE_HEIGHT_WAIT_MS = 3000;
const int   MANO_ELBOW_ANGLE = 120;   // mano: rest 40 -> 120 (team, 25 Nov 2026)
const int RIGHT_ELBOW_PIN = 27;
const int RIGHT_WRIST_PIN = 8;    // the team, 24 Nov 2026 (was 28)
// Mano: the right wrist turns AFTER the elbow has bent, from 90 (rest) to
// this, and back before the elbow straightens (team, 24 Nov 2026). Normal
// servo range. The (8) RIGHT WRIST button shows exactly this movement.
const int MANO_WRIST_ANGLE = 150;   // team, 26 Nov 2026: +20 (was 130, briefly 120)

Servo rightElbowServo;
Servo rightWristServo;

ArmServo manoServos[] = {
  //  servo              rest              up                  stays up (ms)
  { &rightServo,         RIGHT_REST_ANGLE, MANO_ELBOW_ANGLE,   0 },   // elbow (D26)
  { &rightElbowServo,    90,               90,                 0 },   // below the shoulder (D27)
  { &rightWristServo,    90,               MANO_WRIST_ANGLE,   0 },   // wrist (D8)
};
const uint8_t MANO_SERVOS = sizeof(manoServos) / sizeof(manoServos[0]);
const uint8_t MANO_ELBOW  = 0;
const uint8_t MANO_WRIST  = 2;

const uint8_t MANO_SWEEP_MS      = 25;   // = the (26) button's timing (team, 24 Nov 2026; was 15)
const uint8_t MANO_SWEEP_BACK_MS = 60;   // elbow back slower (team, 25 Nov 2026; was 40, 25)
uint32_t      manoSweepAt   = 0;
uint32_t      manoBackAt    = 0;

void manoServosToRest() {
  for (uint8_t i = 0; i < MANO_SERVOS; i++) {
    ArmServo &m = manoServos[i];
    m.pos = m.target = m.rest;
    m.servo->write(m.rest);
  }
}

bool manoSweep(uint32_t now) {
  bool arrived = true;
  bool tickUp   = now - manoSweepAt >= MANO_SWEEP_MS;
  bool tickBack = now - manoBackAt  >= MANO_SWEEP_BACK_MS;
  if (tickUp)   manoSweepAt = now;
  if (tickBack) manoBackAt  = now;
  for (uint8_t i = 0; i < MANO_SERVOS; i++) {
    ArmServo &m = manoServos[i];
    if (m.pos == m.target) continue;
    arrived = false;
    if (m.target == m.rest ? tickBack : tickUp) {
      m.pos += (m.target > m.pos) ? 1 : -1;
      m.servo->write(m.pos);
    }
  }
  return arrived;
}

// Mano: the elbow moves WITH the arm (team, 24 Nov 2026). Its angle goes from
// rest to "up" in step with the arm's angle from its start to the mano height,
// and back again on the way down; manoSweep() keeps each step smooth.
void manoFollowArm(ServoSide &s, uint32_t now) {
  float start = armStartDeg(*s.arm);
  float k = (motorAngle(*s.arm) - start) / (s.upDeg - start);
  k = constrain(k, 0.0, 1.0);
  ArmServo &e = manoServos[MANO_ELBOW];
  e.target = e.rest + (int)lround((e.up - e.rest) * k);
  manoSweep(now);
}

// The mano arm moves on a RAMP: it holds where it is (the hold law, PI with
// gravity compensation) while the target slides toward `to` at `rate` deg/s.
float    manoRampFrom = 0, manoRampTo = 0, manoRampRate = 0, manoLastAngle = 0;
uint32_t manoRampAt   = 0, manoLastMoveMs = 0, manoTickAt = 0;
float    manoTarget   = 0;
bool     manoRamping  = false;

void manoRampStart(ServoSide &s, float to, float rate) {
  Motor &a = *s.arm;
  goToAngle(a, motorAngle(a), MANO_ARM_SPEED);   // angle mode, target = here
  a.posReached = true;                            // the hold law tracks the moving target
  manoRampFrom = motorAngle(a);
  manoRampTo   = to;
  manoRampRate = rate;
  manoRampAt   = millis();
  manoLastAngle  = manoRampFrom;
  manoLastMoveMs = manoRampAt;
  manoTarget   = manoRampFrom;
  manoTickAt   = manoRampAt;
  manoRamping  = true;
}

// Slides the target on. True once the ramp is over and the arm is there. If the
// arm stays far behind (blocked, encoder lost) the move is aborted, so the side
// fails (armFailed) and goes home.
bool manoRampService(ServoSide &s, uint32_t now) {
  if (!manoRamping) return true;
  Motor &a = *s.arm;
  // Signed: the ramp can start later in the same loop pass than `now` was read
  // (unsigned, that wrapped to ~4e9 and the arm shot up at full hold power).
  long dt = (long)(now - manoRampAt);
  if (dt < 0) dt = 0;
  long tick = (long)(now - manoTickAt);
  if (tick > 0) manoTickAt = now; else tick = 0;
  // v7's guard, which the hold law does not have: no encoder count since the
  // ramp began although the power has grown - encoder cable loose.
  if (labs(readCount(a) - a.moveStartCount) <= 1 && abs(a.current - a.moveStartOut) >= ENC_SILENT_OUT) {
    if (!a.silentSince) a.silentSince = now ? now : 1;
    else if ((long)(now - a.silentSince) >= (long)ENC_SILENT_MS) {
      manoRamping = false;
      abortPosition(a, F("mano: no encoder count - encoder cable loose?"));
      return false;
    }
  } else {
    a.silentSince = 0;
  }
  float here = motorAngle(a);
  float dist = manoRampTo - manoRampFrom;
  float adv  = manoRampRate * tick / 1000.0;
  // The target moves on at `rate`, never more than MANO_LEAD_DEG ahead of the
  // arm; time lost while the hand was held is not caught up afterwards.
  if (dist > 0) manoTarget = min(min(manoTarget + adv, manoRampTo), here + MANO_LEAD_DEG);
  else          manoTarget = max(max(manoTarget - adv, manoRampTo), here - MANO_LEAD_DEG);
  float target = manoTarget;
  bool  end    = (manoTarget == manoRampTo);
  a.posTarget = target;
  // Blocked: the target is ahead, but the arm has not moved 1 deg for MANO_LAG_MS.
  if (fabs(here - manoLastAngle) >= 1.0) { manoLastAngle = here; manoLastMoveMs = now; }
  if (fabs(target - here) > 3.0 && (long)(now - manoLastMoveMs) > (long)MANO_LAG_MS) {
    manoRamping = false;
    abortPosition(a, F("mano: the arm is not moving (blocked, or encoder loose)."));
    return false;
  }
  long rampMs = (long)(fabs(dist) / manoRampRate * 1000.0);
  if (end && (fabs(manoRampTo - here) <= 2 * POS_TOLERANCE || dt > rampMs + 3000)) {
    a.posTarget = manoRampTo;
    manoRamping = false;
    return true;
  }
  return false;
}

ServoSide rightSide = { &rightServo, &rightMotor, MANO_TARGET_DEG,   RIGHT_REST_ANGLE, RIGHT_ACTION_ANGLE, S_IDLE, 0, true,  nullptr     };
const int HIFIVE_SERVO_ANGLE = 150;
ServoSide leftSide  = { &leftServo,  &leftMotor,  HIFIVE_TARGET_DEG, LEFT_REST_ANGLE,  HIFIVE_SERVO_ANGLE, S_IDLE, 0, false, &wristServo };

int      hifiveElbowPos    = LEFT_REST_ANGLE;
uint32_t hifiveElbowStepAt = 0;
uint32_t hifiveSagSince    = 0;

bool hifiveElbowSweep(ServoSide &s, int target, uint8_t stepMs, uint32_t now) {
  if (hifiveElbowPos == target) return true;
  if (now - hifiveElbowStepAt < stepMs) return false;
  hifiveElbowStepAt = now;
  hifiveElbowPos += (target > hifiveElbowPos) ? 1 : -1;
  s.servo->write(hifiveElbowPos);
  return hifiveElbowPos == target;
}

bool hifiveHeightOk(ServoSide &s, uint32_t now) {
  float a = motorAngle(*s.arm);
  if (fabs(s.arm->posTarget - a) <= HIFIVE_HEIGHT_TOL) {
    if (hifiveSagSince) Serial.println(F("HIFIVE: shoulder back at its height"));
    hifiveSagSince = 0;
    return true;
  }
  if (!hifiveSagSince) {
    hifiveSagSince = now ? now : 1;
    Serial.print(F("! HIFIVE: shoulder sagging (")); Serial.print(a, 1);
    Serial.println(F(" deg) - waiting for it to hold its height"));
    return false;
  }
  if (now - hifiveSagSince < HIFIVE_HEIGHT_WAIT_MS) return false;
  Serial.print(F("! HIFIVE: shoulder still at ")); Serial.print(a, 1);
  Serial.println(F(" deg - carrying on"));
  hifiveSagSince = 0;
  return true;
}

void printSide(ServoSide &s, const __FlashStringHelper *what) {
  Serial.print(s.isRight ? F("Right arm ") : F("Left arm "));
  Serial.println(what);
}

// Down to the BOTTOM switch now. Refused only when the BOTTOM switch is
// pressed (already there): then the motor goes off, as after "ch".
void manoClimbDown(uint32_t now) {
  manoClimbAt = now;
  if (climbStartDown()) {
    manoClimb = MC_DOWN;
    bowWho(); Serial.println(F("climb going down to the BOTTOM switch (D14)"));
    return;
  }
  if (climbRestsOnBottom()) {
    stopMotor(climbMotor);              // really at the BOTTOM: off, as at the end of "ch"
  } else {
    climbHoldHere();                    // never let a hanging climb go
    Serial.print(F("! ")); bowWho(); Serial.println(F("the climb could not go down (BOTTOM switch D14?) - it holds there"));
  }
  manoClimb = MC_IDLE;
}

void manoClimbStart() {
  manoClimbAt = millis();
  if (climbStartUp()) {
    manoClimb = MC_UP;
  } else {                                      // TOP switch pressed already
    manoClimb = MC_TOP_WAIT;
    bowWho(); Serial.println(F("climb at the TOP switch already - down in 3 s"));
  }
}

// Times are signed: manoClimbAt can be stamped later in a loop pass than `now`.
// The same bow for a mano and for the Climb button (bowAlone): the button's
// bow has no arm, so only the mano's is ended by its right side going idle.
void manoClimbService(uint32_t now) {
  if (manoClimb == MC_IDLE) { bowAlone = false; return; }
  if (!bowAlone && rightSide.phase == S_IDLE) {   // the mano was stopped (d / x / stop / estop / ls / rs)
    if (climbRunDir < 0) climbHoldHere();   // ls / rs leave its run UP going: hold it, as d does
    manoClimb = MC_IDLE;                // (a run DOWN finishes at the BOTTOM switch, motor off)
    return;
  }
  long t = (long)(now - manoClimbAt);
  switch (manoClimb) {
    case MC_UP:
      if (climbRunDir < 0) {                                         // still going up
        if (t < (long)MANO_CLIMB_UP_MAX_MS) return;
        climbHoldHere();
        Serial.print(F("! ")); bowWho(); Serial.println(F("no TOP switch (D15) in 60 s - going down in 3 s"));
      } else if (topSamples >= SWITCH_SURE || topHit()) {
        bowWho(); Serial.println(F("climb at the TOP switch - down in 3 s"));
      } else {
        Serial.print(F("! ")); bowWho(); Serial.println(F("the climb stopped before the TOP switch - down in 3 s"));
      }
      manoClimb   = MC_TOP_WAIT;
      manoClimbAt = now;
      return;

    case MC_TOP_WAIT:
      if (t < (long)MANO_CLIMB_TOP_MS) return;
      manoClimbDown(now);
      return;

    case MC_DOWN:
      if (climbRunDir > 0) {                                         // still going down
        if (t < (long)MANO_CLIMB_DOWN_MAX_MS) return;
        climbHoldHere();
        Serial.print(F("! ")); bowWho(); Serial.println(F("no BOTTOM switch (D14) in 60 s - the climb holds there"));
      }
      manoClimb = MC_IDLE;
      return;
  }
}

void startSide(ServoSide &s) {
  cancelExplain();
  cancelServoTest();
  if (dancePhase != D_IDLE || talkPhase != T_IDLE || wristPhase != WR_IDLE || phase != A_IDLE) { Serial.println(F("Busy - send d to stop first")); return; }
  if (s.phase != S_IDLE) { Serial.println(F("Already doing that")); return; }
  if (rightSide.phase != S_IDLE || leftSide.phase != S_IDLE) { Serial.println(F("Busy - send d to stop first")); return; }
  // (manoClimb: the Climb button's bow may be waiting at the TOP, motor holding)
  if (s.isRight && (climbRunDir != 0 || manoClimb != MC_IDLE)) { Serial.println(F("Busy - the climb is moving, send cstop first")); return; }
  if (s.isRight) {
    // Mano (team, 24 Nov 2026): the arm goes up slowly, THEN the elbow bends
    // (like the high five). The climb runs beside it, on its own: up to the
    // TOP switch, 3 s, down to the BOTTOM switch (manoClimbService).
    Serial.println(F("MANO: arm up with the elbow - and the climb up to the TOP switch"));
    manoRampStart(s, s.upDeg, MANO_ARM_UP_DEG_S);
    s.phase = S_ARM_UP;
    bowAlone = false;                   // this bow is the mano's
    manoClimbStart();
  } else {
    hifiveElbowPos = s.rest;
    hifiveSagSince = 0;
    goToAngle(*s.arm, s.upDeg, defaultSpeed);
    s.phase = S_ARM_UP;
    Serial.println(F("HIFIVE: left arm first"));
  }
}

void sideFailed(ServoSide &s) {
  leftHoldPaused = false;
  if (s.isRight) {                      // the elbow straightens on the way home
    manoRamping = false;
    // The climb carries on with its own part - up to the TOP switch, 3 s,
    // down to the BOTTOM switch - even when the arm fails (team, 25 Nov
    // 2026: "the mano and climb should work together"). It has its own
    // stall / encoder guards and switches; the mano stays Busy (S_CLIMB_WAIT)
    // until it is back down.
  } else {
    s.servo->write(s.rest);
    hifiveElbowPos = s.rest;
    s.wrist->write(WRIST_REST_ANGLE);
  }
  if (s.phase != S_ARM_DOWN && motorAngle(*s.arm) - armStartDeg(*s.arm) > POS_TOLERANCE) {
    goToAngle(*s.arm, armStartDeg(*s.arm), returnSpeed);
    s.phase = S_ARM_DOWN;
    printSide(s, F("move stopped - going back to the start"));
    return;
  }
  if (s.isRight) manoServosToRest();
  stopMotor(*s.arm);
  s.phase = (s.isRight && manoClimb != MC_IDLE) ? S_CLIMB_WAIT : S_IDLE;   // the climb still comes down
  printSide(s, F("move stopped - send STATUS, check the motor / encoder"));
}

void sideService(ServoSide &s, uint32_t now) {
  switch (s.phase) {
    case S_IDLE:
      break;

    case S_ELBOW_UP:
      if (manoSweep(now)) {
        goToAngle(*s.arm, s.upDeg, defaultSpeed);
        s.phase = S_ARM_UP;
      }
      break;

    case S_ARM_UP:
      if (armFailed(*s.arm)) { sideFailed(s); break; }
      if (s.isRight) {
        // The elbow (D26) bends WHILE the arm rises, at the (26) button's
        // pace (MANO_SWEEP_MS per degree); the wrist waits until the arm is
        // up and the elbow has arrived (team, 25 Nov 2026).
        // Not from the very bottom: the bending forearm hit the body at ~25 deg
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
        if (!swept) break;                                          // the elbow is still bending
        if (manoServos[MANO_WRIST].target != manoServos[MANO_WRIST].up) {
          manoServos[MANO_WRIST].target = manoServos[MANO_WRIST].up;
          break;
        }
      } else if (!s.arm->posReached) break;
      s.mark = now;
      if (s.isRight) {
        s.phase = S_TOP_PAUSE;
      } else {
        s.phase = S_ARM_SETTLE;
        Serial.println(F("HIFIVE: shoulder up - holding its height"));
      }
      break;

    case S_TOP_PAUSE:
      if (now - s.mark >= MANO_TOP_PAUSE_MS) {
        manoServos[MANO_WRIST].target = manoServos[MANO_WRIST].rest;   // wrist back first
        s.phase = S_ELBOW_DOWN;
        Serial.println(F("MANO: wrist back, then the arm down with the elbow"));
      }
      break;

    case S_ELBOW_DOWN:
      if (armFailed(*s.arm)) { sideFailed(s); break; }
      if (!manoSweep(now)) break;                                   // the wrist going back
      // Wrist back: the arm comes down NOW and the elbow straightens WHILE it
      // does (S_ARM_DOWN sweeps it) - the rise in reverse, so the arm keeps
      // the shape it went up in. Straightening first, then lowering a
      // straight arm, got it stuck at ~68 deg (team, 25 Nov 2026).
      manoServos[MANO_ELBOW].target = manoServos[MANO_ELBOW].rest;
      manoRampStart(s, armStartDeg(*s.arm), MANO_ARM_DOWN_DEG_S);
      s.phase = S_ARM_DOWN;
      break;

    case S_ARM_SETTLE:
      if (armFailed(*s.arm)) { sideFailed(s); break; }
      if (now - s.mark < HIFIVE_SETTLE_MS || !hifiveHeightOk(s, now)) break;
      hifiveElbowStepAt = now;
      s.mark  = now;
      s.phase = S_SERVO_UP;
      Serial.print(F("Left servo to action: "));
      Serial.println(s.action);
      break;

    case S_SERVO_UP:
      if (armFailed(*s.arm)) { sideFailed(s); break; }
      leftHoldPaused = HIFIVE_BRAKE_FOR_ELBOW;
      if (!hifiveElbowSweep(s, s.action, HIFIVE_ELBOW_STEP_MS, now)) { s.mark = now; break; }
      leftHoldPaused = false;
      if (now - s.mark < HIFIVE_PAUSE_MS || !hifiveHeightOk(s, now)) break;
      s.wrist->write(WRIST_ACTION_ANGLE);
      s.mark  = now;
      s.phase = S_WRIST_TURN;
      Serial.println(F("Wrist turning clockwise - high five!"));
      break;

    case S_WRIST_TURN:
      if (armFailed(*s.arm)) { sideFailed(s); break; }
      if (now - s.mark < HIFIVE_WRIST_MOVE_MS + WRIST_HOLD_MS) break;
      s.wrist->write(WRIST_REST_ANGLE);
      s.mark  = now;
      s.phase = S_WRIST_BACK;
      Serial.println(F("Wrist going back"));
      break;

    case S_WRIST_BACK:
      if (armFailed(*s.arm)) { sideFailed(s); break; }
      if (now - s.mark < HIFIVE_WRIST_MOVE_MS + HIFIVE_PAUSE_MS || !hifiveHeightOk(s, now)) break;
      hifiveElbowStepAt = now;
      s.mark  = now;
      s.phase = S_SERVO_BACK;
      Serial.print(F("Left servo back to initial: "));
      Serial.println(s.rest);
      break;

    case S_SERVO_BACK:
      if (armFailed(*s.arm)) { sideFailed(s); break; }
      leftHoldPaused = HIFIVE_BRAKE_FOR_ELBOW;
      if (!hifiveElbowSweep(s, s.rest, HIFIVE_ELBOW_BACK_MS, now)) { s.mark = now; break; }
      leftHoldPaused = false;
      if (now - s.mark < HIFIVE_SERVO_BACK_MS) break;
      goToAngle(*s.arm, armStartDeg(*s.arm), returnSpeed);
      s.phase = S_ARM_DOWN;
      break;

    case S_ARM_DOWN:
      if (armFailed(*s.arm)) { sideFailed(s); break; }
      if (s.isRight) {
        manoServos[MANO_ELBOW].target = manoServos[MANO_ELBOW].rest;   // straight, if not yet
        manoServos[MANO_WRIST].target = manoServos[MANO_WRIST].rest;
        manoSweep(now);
        if (manoRamping) { if (!manoRampService(s, now)) break; }
        else if (!s.arm->posReached) break;
      } else if (!s.arm->posReached) break;
      restAtStart(*s.arm);
      if (s.isRight) manoServosToRest();
      else { s.servo->write(s.rest); s.wrist->write(WRIST_REST_ANGLE); }
      printSide(s, F("back at the start"));
      if (s.isRight && manoClimb != MC_IDLE) {                    // the mano ends with its climb
        s.phase = S_CLIMB_WAIT;
        Serial.println(F("MANO: arm done - waiting for the climb"));
      } else {
        s.phase = S_IDLE;
      }
      break;

    case S_CLIMB_WAIT:                                            // mano: arm home, the climb still going
      if (manoClimb != MC_IDLE) break;
      s.phase = S_IDLE;
      Serial.println(F("MANO DONE - arm and climb back"));
      break;
  }
}

// ---- explain ---------------------------------------------------------
const unsigned long EXPLAIN_HOLD_MS  = 4000;
const unsigned long EXPLAIN_MOVE_MS  = 2000;
const unsigned long EXPLAIN_PAUSE_MS = 5000;
const uint8_t EX_OUT = 0, EX_BACK = 1, EX_PAUSE = 2;
const uint8_t       MANO_D27        = 1;

const int8_t EXPLAIN_POSES[][3] = {
  { 25, 12,  8 },
  { 12, 25, -8 },
  { 22, 22, 10 },
  { 28, 10, -6 },
  { 10, 28,  6 },
};
const uint8_t EXPLAIN_POSE_COUNT = sizeof(EXPLAIN_POSES) / sizeof(EXPLAIN_POSES[0]);

ExplainPhase explainPhase  = E_IDLE;
uint32_t     explainUntil  = 0;
uint32_t     explainMoveAt = 0;
uint8_t      explainPose   = 0;
uint8_t      explainStage  = EX_OUT;
int          explainFrom[3];
int          explainTo[3];
int          explainNow[3];

bool explainRunning() { return explainPhase != E_IDLE; }

int d27Rest() { return manoServos[MANO_D27].rest; }

Servo* explainServo(uint8_t i) {
  return i == 0 ? &leftServo : (i == 1 ? &rightServo : &rightElbowServo);
}
int explainRest(uint8_t i) {
  return i == 0 ? LEFT_REST_ANGLE : (i == 1 ? RIGHT_REST_ANGLE : d27Rest());
}
const int8_t EXPLAIN_DIR[3] = {
  (LEFT_ACTION_ANGLE  >= LEFT_REST_ANGLE)  ? 1 : -1,
  (MANO_ELBOW_ANGLE   >= RIGHT_REST_ANGLE) ? 1 : -1,
  1,
};
int explainDir(uint8_t i) { return EXPLAIN_DIR[i]; }

void explainSwingTo(const int target[3], uint32_t now) {
  for (uint8_t i = 0; i < 3; i++) {
    explainFrom[i] = explainNow[i];
    explainTo[i]   = target[i];
  }
  explainMoveAt = now;
}

void explainSwingToPose(uint32_t now) {
  int target[3];
  for (uint8_t i = 0; i < 3; i++) {
    target[i] = explainRest(i) + explainDir(i) * EXPLAIN_POSES[explainPose][i];
  }
  explainPose = (explainPose + 1) % EXPLAIN_POSE_COUNT;
  explainSwingTo(target, now);
}

void explainSwingHome(uint32_t now) {
  int target[3];
  for (uint8_t i = 0; i < 3; i++) target[i] = explainRest(i);
  explainSwingTo(target, now);
}

bool explainSwing(uint32_t now) {
  unsigned long t = now - explainMoveAt;
  float k = (t >= EXPLAIN_MOVE_MS) ? 1.0 : (float)t / EXPLAIN_MOVE_MS;
  float ease = (1.0 - cos(k * PI)) / 2.0;
  for (uint8_t i = 0; i < 3; i++) {
    int a = explainFrom[i] + (int)lround((explainTo[i] - explainFrom[i]) * ease);
    if (a != explainNow[i]) {
      explainNow[i] = a;
      explainServo(i)->write(a);
    }
  }
  return t >= EXPLAIN_MOVE_MS;
}

void explainSyncRest() {
  manoServos[MANO_ELBOW].pos = manoServos[MANO_ELBOW].target = RIGHT_REST_ANGLE;
  manoServos[MANO_D27].pos   = manoServos[MANO_D27].target   = d27Rest();
}

void startExplain(uint32_t now) {
  if (dancePhase != D_IDLE || talkPhase != T_IDLE || wristPhase != WR_IDLE
      || rightSide.phase != S_IDLE || leftSide.phase != S_IDLE || phase != A_IDLE
      || servoTestRunning()) {
    Serial.println(F("Busy - send d to stop first"));
    return;
  }
  cancelServoTest();
  explainUntil = now + EXPLAIN_HOLD_MS;
  if (explainPhase == E_MOVING) return;
  if (explainPhase == E_HOME) {
    explainPhase = E_MOVING;
    explainStage = EX_BACK;
    Serial.println(F("EXPLAIN"));
    return;
  }
  for (uint8_t i = 0; i < 3; i++) explainNow[i] = explainRest(i);
  explainPose  = 0;
  explainPhase = E_MOVING;
  explainStage = EX_OUT;
  explainSwingToPose(now);
  Serial.println(F("EXPLAIN"));
}

void explainService(uint32_t now) {
  switch (explainPhase) {
    case E_IDLE:
      break;

    case E_MOVING:
      if (timeReached(now, explainUntil)) {
        if (explainStage == EX_PAUSE) {
          explainPhase = E_IDLE;
          explainSyncRest();
          Serial.println(F("EXPLAIN DONE"));
        } else {
          if (explainStage == EX_OUT) explainSwingHome(now);
          explainPhase = E_HOME;
        }
        break;
      }
      switch (explainStage) {
        case EX_OUT:
          if (explainSwing(now)) {
            explainSwingHome(now);
            explainStage = EX_BACK;
          }
          break;
        case EX_BACK:
          if (explainSwing(now)) {
            explainSyncRest();
            explainMoveAt = now;
            explainStage  = EX_PAUSE;
          }
          break;
        case EX_PAUSE:
          if (now - explainMoveAt >= EXPLAIN_PAUSE_MS) {
            explainSwingToPose(now);
            explainStage = EX_OUT;
          }
          break;
      }
      break;

    case E_HOME:
      if (explainSwing(now)) {
        explainPhase = E_IDLE;
        explainSyncRest();
        Serial.println(F("EXPLAIN DONE"));
      }
      break;
  }
}

void cancelExplain() {
  if (explainPhase == E_IDLE) return;
  explainPhase = E_IDLE;
  for (uint8_t i = 0; i < 3; i++) {
    explainNow[i] = explainRest(i);
    explainServo(i)->write(explainNow[i]);
  }
  explainSyncRest();
  Serial.println(F("EXPLAIN cancelled"));
}

// ---- servotest -------------------------------------------------------
const uint8_t       SERVOTEST_STEP_MS = 25;
const unsigned long SERVOTEST_HOLD_MS = 600;
const uint8_t       SERVOTEST_SWINGS  = 1;   // team, 24 Nov 2026: one out-and-back (was 2)

Servo   *testServo     = nullptr;
uint8_t  testPin       = 0;
int      testRest      = 0;
int      testFar       = 0;
int      testPos       = 0;
int      testTarget    = 0;
uint8_t  testLegs      = 0;
uint32_t testStepAt    = 0;
uint32_t testHoldUntil = 0;
bool     testHolding   = false;

bool svRunning();
bool servoTestRunning() { return testServo != nullptr || svRunning(); }

// The servo buttons on the robot screen (team, 24 Nov 2026), e.g. "(28) RIGHT
// ELBOW": "servotest <pin>" takes the PIN the servo is plugged into and moves
// the servo the program has on that pin. On a servo pin the program does not
// use now, a spare servo object drives it (to find where a servo is plugged
// in), and is detached again afterwards. Labels: servoRole().
Servo   spareServo;
bool    spareOn  = false;
uint8_t sparePin = 0;

const __FlashStringHelper *servoRole(int pin) {
  if (pin == LEFT_SERVO_PIN)  return F("LEFT ELBOW");
  if (pin == RIGHT_SERVO_PIN) return F("RIGHT ELBOW");
  if (pin == WRIST_SERVO_PIN) return F("LEFT WRIST");
  if (pin == RIGHT_WRIST_PIN) return F("RIGHT WRIST");
  if (pin == RIGHT_ELBOW_PIN) return F("RIGHT UPPER ARM");
  return F("NOT SET");
}

// After detach the pin is driven LOW: a detach in the middle of a pulse would
// otherwise leave it HIGH for good.
void spareOff() {
  if (spareOn) { spareServo.detach(); digitalWrite(sparePin, LOW); spareOn = false; }
}

void servoTestSyncMano() {
  for (uint8_t i = 0; i < MANO_SERVOS; i++) {
    if (manoServos[i].servo == testServo) manoServos[i].pos = manoServos[i].target = testRest;
  }
}

void startServoTest(int pin, uint32_t now) {
  if (servoTestRunning() || explainRunning() || dancePhase != D_IDLE || talkPhase != T_IDLE
      || wristPhase != WR_IDLE || rightSide.phase != S_IDLE || leftSide.phase != S_IDLE
      || phase != A_IDLE) {
    Serial.println(F("Busy - send d to stop first"));
    return;
  }
  Servo *s = nullptr;
  int rest = 90, off = 20;
  if (pin == LEFT_SERVO_PIN) {
    s = &leftServo;       rest = LEFT_REST_ANGLE;  off = LEFT_ACTION_ANGLE - LEFT_REST_ANGLE;
  } else if (pin == RIGHT_SERVO_PIN && !RIGHT_ELBOW_ON) {
    Serial.println(F("SERVOTEST D26: the right elbow is switched OFF (broken servo) - set RIGHT_ELBOW_ON"));
    return;
  } else if (pin == RIGHT_SERVO_PIN) {
    s = &rightServo;      rest = RIGHT_REST_ANGLE; off = MANO_ELBOW_ANGLE - RIGHT_REST_ANGLE;   // = the mano bend
  } else if (pin == RIGHT_ELBOW_PIN) {
    s = &rightElbowServo; rest = manoServos[MANO_D27].rest;
  } else if (pin == RIGHT_WRIST_PIN) {
    s = &rightWristServo; rest = manoServos[MANO_WRIST].rest; off = MANO_WRIST_ANGLE - rest;   // = the mano turn
  } else if (pin == WRIST_SERVO_PIN) {
    s = &wristServo;      rest = WRIST_REST_ANGLE; off = (WRIST_ACTION_ANGLE >= WRIST_REST_ANGLE) ? 40 : -40;
  } else if (pin == 8 || pin == 16 || pin == 26 || pin == 27 || pin == 28) {
    spareServo.attach(pin);                 // a servo pin nobody uses now
    sparePin = pin;
    spareOn = true;
    s = &spareServo;
  } else {
    Serial.println(F("SERVOTEST: pin must be 8, 16, 26, 27 or 28"));
    return;
  }
  testServo   = s;
  testPin     = pin;
  testRest    = rest;
  testFar     = rest + off;
  testPos     = rest;
  testTarget  = testFar;
  testLegs    = 0;
  testHolding = false;
  testStepAt  = now;
  testServo->write(testPos);
  Serial.print(F("SERVOTEST D")); Serial.print(pin);
  Serial.print(F(" (")); Serial.print(servoRole(pin));
  Serial.print(F("): ")); Serial.print(rest);
  Serial.print(F(" -> ")); Serial.print(testFar);
  Serial.println(SERVOTEST_SWINGS == 1 ? F(" -> back, once") : F(" -> back, twice"));
}

void servoTestService(uint32_t now) {
  if (!testServo) return;
  if (testHolding) {
    if (!timeReached(now, testHoldUntil)) return;
    testHolding = false;
    if (testLegs >= 2 * SERVOTEST_SWINGS) {
      servoTestSyncMano();
      Serial.print(F("SERVOTEST D")); Serial.print(testPin); Serial.println(F(" DONE"));
      testServo = nullptr;
      spareOff();
      return;
    }
    testTarget = (testTarget == testFar) ? testRest : testFar;
  }
  if (now - testStepAt < SERVOTEST_STEP_MS) return;
  testStepAt = now;
  if (testPos != testTarget) {
    testPos += (testTarget > testPos) ? 1 : -1;
    testServo->write(testPos);
  }
  if (testPos == testTarget) {
    testLegs++;
    testHolding   = true;
    testHoldUntil = now + SERVOTEST_HOLD_MS;
    Serial.print(F("SERVOTEST D")); Serial.print(testPin);
    Serial.print(F(" at ")); Serial.println(testPos);
  }
}

// ---- sv: servos only -------------------------------------------------
const uint8_t SV_STEP_MS = 15;
const uint8_t SV_PINS[]  = { 16, 8, 27, 26, 28 };

const SvStep SV_MANO[] = {
  { 8,  MANO_ELBOW_ANGLE,   (uint16_t)MANO_TOP_PAUSE_MS },
  { 8,  RIGHT_REST_ANGLE,   0 },
};
const SvStep SV_HIFIVE[] = {
  { 16, HIFIVE_SERVO_ANGLE, (uint16_t)HIFIVE_PAUSE_MS },
  { 26, WRIST_ACTION_ANGLE, (uint16_t)WRIST_HOLD_MS },
  { 26, WRIST_REST_ANGLE,   (uint16_t)HIFIVE_PAUSE_MS },
  { 16, LEFT_REST_ANGLE,    0 },
};

SvStep        svOne;
const SvStep *svSeq       = nullptr;
uint8_t       svCount     = 0;
uint8_t       svIdx       = 0;
Servo        *svServo     = nullptr;
int           svPos       = 0;
uint32_t      svStepAt    = 0;
uint32_t      svWaitUntil = 0;
bool          svWaiting   = false;
bool          svMoved     = false;

bool svRunning() { return svSeq != nullptr; }

// By the CURRENT pin of each servo (the team moved them on 24 Nov 2026:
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
}

void svSyncMano(Servo *s, int a) {
  for (uint8_t i = 0; i < MANO_SERVOS; i++) {
    if (manoServos[i].servo == s) manoServos[i].pos = manoServos[i].target = a;
  }
}

void svAllToRest() {
  svSeq   = nullptr;
  svMoved = false;
  leftServo.write(LEFT_REST_ANGLE);
  wristServo.write(WRIST_REST_ANGLE);
  manoServosToRest();
  hifiveElbowPos = LEFT_REST_ANGLE;
}

bool svCanStart() {
  if (testServo || explainRunning() || servoBusy() || phase != A_IDLE) {
    Serial.println(F("Busy - send d to stop first"));
    return false;
  }
  return true;
}

void svBeginStep(uint32_t now) {
  const SvStep &st = svSeq[svIdx];
  svServo   = svServoFor(st.pin);
  svPos     = svServo->read();
  svStepAt  = now;
  svWaiting = false;
  Serial.print(F("SV D")); Serial.print(st.pin);
  Serial.print(F(": ")); Serial.print(svPos);
  Serial.print(F(" -> ")); Serial.println(st.angle);
}

void svStart(const SvStep *seq, uint8_t count, bool staysThere, uint32_t now) {
  svSeq   = seq;
  svCount = count;
  svIdx   = 0;
  svMoved = staysThere;
  svBeginStep(now);
}

void svService(uint32_t now) {
  if (!svRunning()) return;
  const SvStep &st = svSeq[svIdx];
  if (svWaiting) {
    if (!timeReached(now, svWaitUntil)) return;
    if (++svIdx >= svCount) {
      svSeq = nullptr;
      Serial.println(F("SV DONE (arm motors not moved)"));
      return;
    }
    svBeginStep(now);
    return;
  }
  if (now - svStepAt < SV_STEP_MS) return;
  svStepAt = now;
  if (svPos != st.angle) {
    svPos += (st.angle > svPos) ? 1 : -1;
    svServo->write(svPos);
  }
  if (svPos == st.angle) {
    svSyncMano(svServo, svPos);
    svWaiting   = true;
    svWaitUntil = now + st.waitMs;
  }
}

void svPrintOne(uint8_t pin) {
  Serial.print(F("SV D")); Serial.print(pin);
  Serial.print(F(" at ")); Serial.print(svServoFor(pin)->read());
  Serial.print(F("  (rest ")); Serial.print(svRestFor(pin)); Serial.println(')');
}

bool svLine(char *cmd, uint32_t now) {
  char buf[32];
  strncpy(buf, cmd, sizeof(buf) - 1);
  buf[sizeof(buf) - 1] = '\0';
  char *w = strtok(buf, " ,\t");
  if (!w) return false;

  if (!strcmp(w, "svrest")) {
    if (!svCanStart()) return true;
    svAllToRest();
    Serial.println(F("SV: all arm servos at rest (arm motors not moved)"));
    return true;
  }
  if (!strcmp(w, "svmano")) {
    if (!svCanStart()) return true;
    Serial.println(F("SVMANO: elbow servo only, the right arm motor stays still"));
    svStart(SV_MANO, sizeof(SV_MANO) / sizeof(SV_MANO[0]), false, now);
    return true;
  }
  if (!strcmp(w, "svhifive")) {
    if (!svCanStart()) return true;
    Serial.println(F("SVHIFIVE: elbow + wrist servos only, the left arm motor stays still"));
    svStart(SV_HIFIVE, sizeof(SV_HIFIVE) / sizeof(SV_HIFIVE[0]), false, now);
    return true;
  }
  if (strcmp(w, "sv")) return false;

  char *p = strtok(NULL, " ,\t");
  if (!p) {
    for (uint8_t pin : SV_PINS) svPrintOne(pin);
    return true;
  }
  int pin = atoi(p);
  if (!svServoFor(pin)) { Serial.println(F("SV: pin must be 16, 8, 27, 26 or 28")); return true; }
  char *a = strtok(NULL, " ,\t");
  if (!a) { svPrintOne(pin); return true; }
  if (!svCanStart()) return true;
  svOne.pin    = pin;
  svOne.angle  = constrain(atoi(a), 0, 180);
  svOne.waitMs = 0;
  svStart(&svOne, 1, true, now);
  return true;
}

void cancelServoTest() {
  if (svRunning() || svMoved) {
    svAllToRest();
    Serial.println(F("SV: servos back to rest"));
  }
  if (!testServo) return;
  testServo->write(testRest);
  servoTestSyncMano();
  testServo = nullptr;
  spareOff();
  Serial.println(F("SERVOTEST cancelled"));
}

bool danceRunning() {
  return dancePhase != D_IDLE;
}

bool sidesBusy() {
  return rightSide.phase != S_IDLE || leftSide.phase != S_IDLE;
}

bool servoBusy() {
  return dancePhase != D_IDLE || talkPhase != T_IDLE || wristPhase != WR_IDLE
      || rightSide.phase != S_IDLE || leftSide.phase != S_IDLE;
}

void cancelServoMoves() {
  leftHoldPaused = false;
  cancelServoTest();
  cancelExplain();
  cancelDance();
  cancelTalk();
  cancelWrist();
  cancelHeadShake();
  rightSide.phase = S_IDLE;
  leftSide.phase  = S_IDLE;
  servoPose(LEFT_REST_ANGLE, RIGHT_REST_ANGLE);
  wristServo.write(WRIST_REST_ANGLE);
  manoServosToRest();
  // The Climb button's bow ends too, as a mano's does (manoClimbService): a run
  // UP holds where it is (d holds it anyway; E-STOP cuts it right after this),
  // a run DOWN finishes at the BOTTOM switch, motor off.
  if (bowAlone && manoClimb != MC_IDLE) {
    if (climbRunDir < 0) climbHoldHere();
    manoClimb = MC_IDLE;
    bowAlone  = false;
  }
}

void servosSetup() {
  if (LEFT_SERVO_PIN >= 0) leftServo.attach(LEFT_SERVO_PIN);
  leftServo.write(LEFT_REST_ANGLE);
  Serial.print(F("Left servo at initial: "));
  Serial.println(LEFT_REST_ANGLE);

  if (RIGHT_ELBOW_ON) rightServo.attach(RIGHT_SERVO_PIN, RIGHT_SERVO_MIN_US, 2400);   // normal range
  else Serial.println(F("! Right elbow (D26) switched OFF - broken servo (RIGHT_ELBOW_ON)"));
  rightServo.write(RIGHT_REST_ANGLE);
  Serial.print(F("Right servo at initial: "));
  Serial.println(RIGHT_REST_ANGLE);

  rightElbowServo.attach(RIGHT_ELBOW_PIN);
  if (RIGHT_WRIST_PIN >= 0) rightWristServo.attach(RIGHT_WRIST_PIN);
  manoServosToRest();
  Serial.println(F("Right elbow (D27) and right wrist (D28) servos at initial"));

  if (WRIST_SERVO_PIN >= 0) wristServo.attach(WRIST_SERVO_PIN);
  wristServo.write(WRIST_REST_ANGLE);
  Serial.print(F("Wrist servo at initial: "));
  Serial.println(WRIST_REST_ANGLE);
}

void servosService(uint32_t now) {
  danceService(now);
  talkService(now);
  wristService(now);
  explainService(now);
  servoTestService(now);
  svService(now);
  sideService(rightSide, now);
  sideService(leftSide, now);
}


/* ==================================================================
 *  SERIAL
 * ================================================================== */

const uint16_t LINE_TIMEOUT_MS = 100;

char     lineBuf[32];
uint8_t  lineLen  = 0;
uint32_t lastChar = 0;

void printHelp() {
  Serial.println(F("FEET : f = fwd  b = back  s = stop  l = left  r = right  +/- speed | '1 150' or '2 -100'"));
  Serial.println(F("ARMS : u = start  d = stop (arms back to start, climb holds)"));
  Serial.println(F("       nudge: a / z = LEFT up / down    k / m = RIGHT up / down"));
  Serial.println(F("       p = save the current position as the start (0 deg)"));
  Serial.println(F("       la / ra <deg> [spd]   w = left to 95   e / l+ / l- / r+ / r- = +/-5 deg"));
  Serial.println(F("       lset / rset / set = here is 0 deg   lh / rh = to 0   ls / rs = stop + back to 0"));
  Serial.println(F("       x / stop / home = both back to 0   estop = ALL REV motors off now"));
  Serial.println(F("       linv / rinv / lenc / renc   speed <n>   rspeed <n>   status"));
  Serial.println(F("CLIMB: climb = the BOW: UP to the TOP switch (D15), 3 s, DOWN to the BOTTOM switch (D14), off"));
  Serial.println(F("       ca <deg> [spd]   ch [spd] = DOWN until the BOTTOM switch (D14), then off"));
  Serial.println(F("       cs / cstop = hold here   c- / c+ = up / down 5 deg   cset = here is 0"));
  Serial.println(F("       cinv / cenc   cspeed <n>   crspeed <n>   cstatus"));
  Serial.println(F("DANCE: dance = servos swing x4, both up, spin left, servos down (d or s cancels)"));
  Serial.println(F("SERVO: mano = right arm up, elbow, wrist, back + climb to TOP, 3 s, to BOTTOM   hifive = left arm, servo, wrist, back"));
  Serial.println(F("TALK : talk = servo 90 -> 180 -> 90, x4 (d cancels)"));
  Serial.println(F("WRIST: wrist = left wrist (D28) 90 deg clockwise, hold 3 s, back (d cancels)"));
  Serial.println(F("EXPLN: explain = D16+D8+D27 gestures (send again within 4 s to keep going; d cancels)"));
  Serial.println(F("       headc = head to centre + D16/D8/D27 to rest, arm motors untouched"));
  Serial.println(F("TEST : servotest [16|8|27|26|28] = that one servo out and back, twice (default 16)"));
  Serial.println(F("SV   : sv = all angles   sv <pin> = one angle   sv <pin> <0-180> = move there"));
  Serial.println(F("       svrest = all to rest   svmano = D8 part of mano   svhifive = D16 + D26 part"));
  Serial.println(F("HEAD : head = left / middle / right x4   i / o = nudge left / right   v = save center here"));
  Serial.println(F("? = help"));
}

void handleKey(char c, uint32_t now) {
  c = tolower(c);

  switch (c) {
    case 'f': case 'b': case 's': case 'l': case 'r': case '+': case '-':   // FEET
      feetCommand(c);
      if (c == 's') cancelDance();
      break;

    case 'u': case 'd': case 'p':                                           // ARMS
    case 'a': case 'z': case 'k': case 'm':
      armsCommand(c);
      break;

    case 'w':
      if (phase != A_IDLE || servoBusy()) { Serial.println(F("Busy - send d to stop first")); break; }
      goToAngle(leftMotor, W_KEY_ANGLE, defaultSpeed);
      break;
    case 'e': nudge(leftMotor, +1); break;
    case 'x': armsCommand('d'); break;

    case 'i': case 'o': case 'v':                                           // HEAD
      headCommand(c);
      break;

    case '?':
      printHelp();
      break;

    default:
      Serial.println(F("Unknown command"));
      break;
  }
}

long nextArg(long fallback) {
  char *tok = strtok(NULL, " ,\t");
  return tok ? atol(tok) : fallback;
}

bool armWordCommand(Motor &m, const char *sub) {
  if (!strcmp(sub, "s")) {
    cancelServoMoves();
    phase = A_IDLE;
    Serial.print(F("> ")); Serial.print(m.name); Serial.println(F(" stop, returning to initial angle"));
    goToAngle(m, armStartDeg(m), returnSpeed);
    return true;
  }
  bool known = !strcmp(sub, "a") || !strcmp(sub, "h") || !strcmp(sub, "z") || !strcmp(sub, "set") ||
               !strcmp(sub, "+") || !strcmp(sub, "-") || !strcmp(sub, "inv") || !strcmp(sub, "enc");
  if (!known) return false;
  if (phase != A_IDLE || servoBusy()) { Serial.println(F("Busy - send d to stop first")); return true; }

  if (!strcmp(sub, "a")) {
    char *tok = strtok(NULL, " ,\t");
    if (!tok) { Serial.print(m.letter); Serial.println(F("A <deg> [speed]")); return true; }
    float deg = atof(tok) + ((m.id == 0) ? L_TARGET_OFFSET : R_TARGET_OFFSET);
    goToAngle(m, deg, nextArg(-1));
  } else if (!strcmp(sub, "h")) {
    goToAngle(m, armStartDeg(m), nextArg(returnSpeed));
  } else if (!strcmp(sub, "z") || !strcmp(sub, "set")) {
    setInitialAngle(m);
  } else if (!strcmp(sub, "+")) {
    nudge(m, +1);
  } else if (!strcmp(sub, "-")) {
    nudge(m, -1);
  } else if (!strcmp(sub, "inv")) {
    stopMotor(m);
    outputMotor(m, 0);
    m.invert = !m.invert;
    Serial.print(F("> ")); Serial.print(m.name);
    Serial.print(F(" motor invert = ")); Serial.println(m.invert ? F("yes") : F("no"));
  } else {                                   // enc
    stopMotor(m);
    outputMotor(m, 0);
    m.encInvert = !m.encInvert;
    noInterrupts();
    encCount[m.id] = -encCount[m.id];
    interrupts();
    Serial.print(F("> ")); Serial.print(m.name);
    Serial.print(F(" encoder invert = ")); Serial.println(m.encInvert ? F("yes") : F("no"));
  }
  return true;
}

bool armLine(char *cmd) {
  char buf[sizeof(lineBuf)];
  strcpy(buf, cmd);
  char *w = strtok(buf, " ,\t");
  if (!w || strlen(w) < 2) return false;

  if (!strcmp(w, "speed"))  { defaultSpeed = constrain(nextArg(defaultSpeed), 0, 100); Serial.print(F("> Speed = "));         Serial.println(defaultSpeed); return true; }
  if (!strcmp(w, "rspeed")) { returnSpeed  = constrain(nextArg(returnSpeed),  0, 100); Serial.print(F("> Reverse speed = ")); Serial.println(returnSpeed);  return true; }
  if (!strcmp(w, "status")) { printArmStatus(); return true; }
  if (!strcmp(w, "stop") || !strcmp(w, "home")) { armsCommand('d'); return true; }
  if (!strcmp(w, "estop"))  { cancelServoMoves(); phase = A_IDLE; emergencyStop(); return true; }
  if (!strcmp(w, "set")) {
    if (phase != A_IDLE || servoBusy()) { Serial.println(F("Busy - send d to stop first")); return true; }
    setInitialAngle(leftMotor);
    setInitialAngle(rightMotor);
    return true;
  }
  if (w[0] == 'l' && armWordCommand(leftMotor,  w + 1)) return true;
  if (w[0] == 'r' && armWordCommand(rightMotor, w + 1)) return true;
  return false;
}

// Climb motor commands (all start with 'c'). False if the line isn't one.
bool climbLine(char *cmd) {
  char buf[sizeof(lineBuf)];
  strcpy(buf, cmd);
  char *w = strtok(buf, " ,\t");
  if (!w || w[0] != 'c') return false;
  Motor &m = climbMotor;
  // "climb" while a bow runs, or while a mano runs at all (its arm may still be
  // coming down after its bow), changes nothing.
  if (!strcmp(w, "climb")) {
    if (manoClimb != MC_IDLE && bowAlone) { Serial.println(F("Already doing that")); return true; }
    if (manoClimb != MC_IDLE || rightSide.phase != S_IDLE) {
      Serial.println(F("Busy - the mano is running, wait for it to finish"));
      return true;
    }
  }
  if (!strcmp(w, "climb") || !strcmp(w, "ca") || !strcmp(w, "ch") || !strcmp(w, "cs")
      || !strcmp(w, "cstop") || !strcmp(w, "c+") || !strcmp(w, "c-") || !strcmp(w, "cset")
      || !strcmp(w, "cinv") || !strcmp(w, "cenc")) {
    if (manoClimb != MC_IDLE) {        // the operator has the climb now: the bow leaves it alone
      manoClimb = MC_IDLE;
      bowAlone  = false;
      climbHoldHere();                 // its run ends here, even if this command is refused
    }
  }

  if (!strcmp(w, "climb")) {
    // The BOW, the same as in the mano (team, 27 Nov 2026: "make the climb
    // same as the mano"): UP until the TOP switch (D15), 3 s there, then DOWN
    // until the BOTTOM switch (D14), motor off - manoClimbService, with no
    // arm (bowAlone), at climbSpeed up and climbReturnSpeed down like the mano.
    // Until then "climb" went up and HELD at the top (backup
    // Desktop\climb-switch-backup\wro_puertorico_before_climb_bow.ino).
    bowAlone = true;
    Serial.println(F("CLIMB: up to the TOP switch, 3 s, down to the BOTTOM switch"));
    manoClimbStart();
  } else if (!strcmp(w, "ca")) {
    char *tok = strtok(NULL, " ,\t");
    if (!tok) { Serial.println(F("CA <deg> [speed]")); return true; }
    goToAngle(m, atof(tok) + C_TARGET_OFFSET, nextArg(climbSpeed));
  } else if (!strcmp(w, "ch")) {
    // DOWN until the BOTTOM switch (D14), then motor off (climbService).
    if (goToAngle(m, motorAngle(m) + CLIMB_RUN_DEG, nextArg(climbReturnSpeed))) climbRunDir = 1;
    else if (climbRestsOnBottom()) stopMotor(m);   // at the BOTTOM: off, as after a finished ch
    else Serial.println(F("! CLIMB: BOTTOM switch (D14) reads pressed away from the bottom - holding, check D14"));
  } else if (!strcmp(w, "cs") || !strcmp(w, "cstop")) {
    if (!m.posMode && m.current == 0 && m.target == 0) { Serial.println(F("CLIMB: already stopped")); return true; }
    goToAngle(m, motorAngle(m), climbSpeed);
    Serial.println(F("CLIMB: stopped, holding where it is"));
  } else if (!strcmp(w, "c+")) {
    goToAngle(m, motorAngle(m) + JOG_DEG, climbSpeed);   // down 5 deg
  } else if (!strcmp(w, "c-")) {
    goToAngle(m, motorAngle(m) - JOG_DEG, climbSpeed);   // up (climb) 5 deg
  } else if (!strcmp(w, "cset")) {
    setInitialAngle(m);
  } else if (!strcmp(w, "cinv")) {
    stopMotor(m);
    outputMotor(m, 0);
    m.invert = !m.invert;
    Serial.print(F("> Climb motor invert = ")); Serial.println(m.invert ? F("yes") : F("no"));
  } else if (!strcmp(w, "cenc")) {
    stopMotor(m);
    outputMotor(m, 0);
    m.encInvert = !m.encInvert;
    noInterrupts();
    encCount[m.id] = -encCount[m.id];
    interrupts();
    Serial.print(F("> Climb encoder invert = ")); Serial.println(m.encInvert ? F("yes") : F("no"));
  } else if (!strcmp(w, "cspeed")) {
    climbSpeed = constrain(nextArg(climbSpeed), 0, 100);
    Serial.print(F("> Climb speed = ")); Serial.println(climbSpeed);
  } else if (!strcmp(w, "crspeed")) {
    climbReturnSpeed = constrain(nextArg(climbReturnSpeed), 0, 100);
    Serial.print(F("> Climb return speed = ")); Serial.println(climbReturnSpeed);
  } else if (!strcmp(w, "cstatus")) {
    printMotorStatus(m);
    printSwitches();
  } else {
    return false;
  }
  return true;
}

void runLine(uint32_t now) {
  lineBuf[lineLen] = '\0';
  char *cmd = lineBuf;
  while (*cmd == ' ') cmd++;
  lineLen = 0;
  if (*cmd == '\0') return;

  // "1 150" / "2 -100": one wheel only
  if ((cmd[0] == '1' || cmd[0] == '2') && cmd[1] == ' ') {
    int v = atoi(cmd + 2);
    if (cmd[0] == '1') { motor1(v); Serial.print(F("Motor 1: ")); }
    else               { motor2(v); Serial.print(F("Motor 2: ")); }
    Serial.println(v);
    return;
  }

  for (char *p = cmd; *p; p++) *p = tolower(*p);
  if (strcmp(cmd, "dance")  == 0) { startDance(now);        return; }
  if (strcmp(cmd, "talk")   == 0) { startTalk(now);         return; }
  if (strcmp(cmd, "wrist")  == 0) { startWrist(now);        return; }
  if (strcmp(cmd, "head")   == 0) { startHeadShake();       return; }
  if (strcmp(cmd, "mano")   == 0) { startSide(rightSide);   return; }
  if (strcmp(cmd, "hifive") == 0) { startSide(leftSide);    return; }
  if (strcmp(cmd, "explain") == 0) { startExplain(now);     return; }
  if (strcmp(cmd, "headc") == 0) {
    cancelHeadShake();
    cancelExplain();
    Serial.println(F("HEAD: centre, arms untouched"));
    return;
  }
  if (strncmp(cmd, "servotest", 9) == 0 && (cmd[9] == '\0' || cmd[9] == ' ')) {
    startServoTest(cmd[9] ? atoi(cmd + 10) : 16, now);
    return;
  }
  if (svLine(cmd, now)) return;           // sv 16 120, svrest, svmano, svhifive
  if (climbLine(cmd))   return;           // climb, ca, ch, cs, c+, c-, cset ...
  if (armLine(cmd))     return;           // la 45, speed 30, status ...

  for (; *cmd; cmd++) {
    if (*cmd != ' ') handleKey(*cmd, now);
  }
}

void serialService(uint32_t now) {
  while (Serial.available()) {
    char c = Serial.read();
    lastChar = now;
    if (c == '\r') continue;
    if (c == '\n') { runLine(now); continue; }
    if (lineLen < sizeof(lineBuf) - 1) lineBuf[lineLen++] = c;
  }
  if (lineLen > 0 && now - lastChar >= LINE_TIMEOUT_MS) runLine(now);
}


/* ==================================================================
 *  SETUP / LOOP
 * ================================================================== */

// ---- telemetry for the MATLAB digital twin ---------------------------------
// While a mano or a bow runs (27 Nov 2026), one short line every TEL_MS:
//   T,START,1                      when it begins (1 = this field layout)
//   T,ms,armCnt,armOut,armGoal10,armHoldI10,climbCnt,climbOut,climbHoldI10,sw,phase,mc,elbow,wrist
//   T,END,skipped                  when it ends
// ms = since START; armCnt / climbCnt = encoder counts (readCount, with the
// invert flags); armOut / climbOut = m.current (%); armGoal10 = right arm
// posTarget x10 (deg); HoldI10 = holdI x10 (%); sw = TOP 1 + BOTTOM 2;
// phase = rightSide.phase; mc = manoClimb; elbow / wrist = mano servo angles.
// Integers only (no float printing). A line is printed only when the serial
// buffer has room for all of it, so it never blocks loop() or head.run();
// otherwise that sample is skipped and counted. robot_link.py files every
// "T," line in static/telemetry.csv only (not arduino.log, not "said").
const uint16_t TEL_MS     = 50;
uint32_t       telStart   = 0;
uint32_t       telAt      = 0;
bool           telOn      = false;
uint16_t       telSkipped = 0;

bool telPrint(const char *line, int n) {
  if (n <= 0 || Serial.availableForWrite() < n + 2) return false;   // + CR LF
  Serial.println(line);
  return true;
}

void telemetryService(uint32_t now) {
  bool active = rightSide.phase != S_IDLE || manoClimb != MC_IDLE;
  char buf[64];
  if (!active) {
    if (telOn) {                                   // the run is over: one closing line
      int n = snprintf(buf, sizeof(buf), "T,END,%u", telSkipped);
      if (telPrint(buf, n)) telOn = false;         // no room: try again next pass
    }
    return;
  }
  if (!telOn) {                                    // a run has begun
    int n = snprintf(buf, sizeof(buf), "T,START,1");
    if (!telPrint(buf, n)) return;
    telOn = true;
    telSkipped = 0;
    telStart = now;
    telAt = now - TEL_MS;                          // first sample at once
  }
  if ((long)(now - telAt) < (long)TEL_MS) return;
  telAt = now;
  int n = snprintf(buf, sizeof(buf), "T,%lu,%ld,%d,%ld,%d,%ld,%d,%d,%d,%d,%d,%d,%d",
                   (unsigned long)(now - telStart),
                   readCount(rightMotor), rightMotor.current,
                   (long)(rightMotor.posTarget * 10.0f), (int)(rightMotor.holdI * 10.0f),
                   readCount(climbMotor), climbMotor.current, (int)(climbMotor.holdI * 10.0f),
                   (topHit() ? 1 : 0) + (bottomHit() ? 2 : 0),
                   (int)rightSide.phase, (int)manoClimb,
                   manoServos[MANO_ELBOW].pos, manoServos[MANO_WRIST].pos);
  if (n >= (int)sizeof(buf) || !telPrint(buf, n)) telSkipped++;
}

void setup() {
  Serial.begin(115200);
  Serial.println();

  feetSetup();
  armsSetup();
  servosSetup();
  headSetup();

  Serial.println(F("COMBINED 6 ready - feet stopped, arms + climb at start, servos at rest, head at center"));
  printSwitches();
  printHelp();
}

void loop() {
  // 1. head stepper first, every single pass - this is the time-critical part
  head.run();

  uint32_t now = millis();

  // 2. schedulers - none of them block
  serialService(now);
  feetService(now);
  updateArmMotors();          // REV arms + climb: angle control, holding, limit switches
  armsService(now);
  climbService();
  manoClimbService(now);      // after climbService(): it sees a run that has just ended
  servosService(now);
  headShakeService(now);
  headService();
  telemetryService(now);    // twin telemetry, only during a mano / bow, never blocks
}