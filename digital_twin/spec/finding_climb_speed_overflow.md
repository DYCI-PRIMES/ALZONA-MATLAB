# Finding 1: the climb's speed setting never takes effect (16-bit overflow)

Found while extracting the firmware spec for the digital twin (2026-11-27),
confirmed in the compiled machine code of wro_puertorico.ino (avr-gcc 7.3.0,
Arduino Mega, `arduino-cli compile`, `avr-objdump -d -S`).

Firmware, `updatePosition()`, line 827-828:

    int spd = (int)(aerr * POS_KP);              // POS_KP = 1.0
    spd = constrain(spd, POS_MIN_SPEED, m.posMaxSpeed);   // 5 .. climbSpeed (35)

A climb run aims 100000 deg away (`CLIMB_RUN_DEG`), so `aerr` is about 100000.
On the Mega `int` is 16 bits. The compiler converts the float with `__fixsfsi`
(32-bit result in r22..r25) and then uses only the low 16 bits (r22:r23):

    100000 = 0x000186A0  ->  low 16 bits 0x86A0 = -31072 (signed)
    constrain(-31072, 5, 35) = 5

So every climb run starts with the MINIMUM push (5 %), not `climbSpeed` (35 %).
It only climbs because the integral `holdI` grows while the climb makes no
progress (the "slow" rule) - changing climbSpeed 20 -> 35 (25 Nov) changed
nothing. Any |aerr| from 98304 to 131071 deg gives the same result; a run
covers a few hundred degrees, so it stays inside that band for the whole run.

The right arm is not affected (its errors are below 150 deg).

Machine code (excerpt, address 0x7c80):
  int spd = (int)(aerr * POS_KP);
    7c80:	c7 01       	movw	r24, r14
    7c82:	b6 01       	movw	r22, r12
    7c84:	0e 94 34 4c 	call	0x9868	; 0x9868 <__fixsfsi>
  spd = constrain(spd, POS_MIN_SPEED, m.posMaxSpeed);
    7c88:	05 e0       	ldi	r16, 0x05	; 5
    7c8a:	10 e0       	ldi	r17, 0x00	; 0
    7c8c:	65 30       	cpi	r22, 0x05	; 5
    7c8e:	71 05       	cpc	r23, r1
    7c90:	44 f0       	brlt	.+16     	; 0x7ca2 <main+0xd76>
    7c92:	d1 01       	movw	r26, r2
    7c94:	93 96       	adiw	r26, 0x23	; 35
    7c96:	0d 91       	ld	r16, X+
    7c98:	1c 91       	ld	r17, X
    7c9a:	60 17       	cp	r22, r16
    7c9c:	71 07       	cpc	r23, r17
    7c9e:	0c f4       	brge	.+2      	; 0x7ca2 <main+0xd76>
    7ca0:	8b 01       	movw	r16, r22
  float out = (err > 0 ? spd : -spd) + m.holdI;

Fix (not applied yet - first record the robot as it is, then let the twin
predict the effect, then deploy and compare):

    int spd = (int)min(aerr * POS_KP, 100.0f);
