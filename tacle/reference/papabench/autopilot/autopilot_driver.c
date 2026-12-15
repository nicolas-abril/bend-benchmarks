/* Origin: written for nicolas-abril/bend-benchmarks from TACLeBench's PapaBench
   autopilot (tacle/tacle-bench @ c6a0d73e47, bench/parallel/PapaBench:
   sw/airborne/autopilot/{mainloop,main,estimator,pid,nav,infrared,gps_ubx,
   link_fbw,spi,modem,adc,uart,if_calib}.c and their headers, sw/var/include/
   {airframe,radio,flight_plan,messages,ubx_protocol,inflight_calib}.h,
   sw/airborne/fly_by_wire/link_autopilot.h, sw/include/{std,math}.h and
   sw/lib/c/math.c), copied into one file. Register bit numbers are those of
   arch/include/avr/arch/iom128.h.
   Changed (each changed line is marked "changed"):
   - one file: the headers' declarations are merged, the .c files follow in
     dependency order, and the hardware registers of the ATmega128 are plain
     variables (PapaBench's README: "they may be simply considered as simple
     memory accesses"); <stdint.h> gives the AVR widths (sw/include/inttypes.h
     makes int32_t a long, 64 bits on the host);
   - double is float: every floating constant has an f suffix and pp_sin,
     pp_atan2, pp_sqrt take and return float (avr-gcc's double is 32 bits, so
     this is the arithmetic of the target);
   - pp_sqrt's body is under "#if 0" upstream (the function returns nothing, so
     its result is undefined); the driver compiles that body (5 Newton steps
     from frexpf/ldexp), with its unterminated _Pragma string closed;
   - the C99 "inline" functions of main.c are "static inline" (plain "inline"
     emits no definition);
   - mainloop.c's main is split into ap_init (the initialisation and the wait
     for 30 timer periods) and ap_loop (one pass of the main loop);
   - link_fbw.c's SIG_OUTPUT_COMPARE1A reads the received byte from spi_rx: on
     the AVR, SPDR is two registers (a write sends, a read gives the byte
     shifted in), which one plain variable cannot be;
   - the GPS is UBX (gps_ubx.c, -DUBX), as PapaBench's AADL model says.
   The simulation at the end (written for this repository) drives the program
   on the host: every tick is one Timer2 overflow (61 Hz) and runs, in order,
   one sweep of the ADC interrupt (IR sensors), one UBX message through the
   GPS UART interrupt (a 4 Hz sequence POSUTM, STATUS, VELNED of a fixed
   trajectory), one pass of the main loop, the SPI exchange with the
   fly-by-wire processor if link_fbw_send started one (a fixed pilot script of
   radio channels), and 80 bits of the modem clock interrupt (4800 baud). It
   prints the tick count, a hash of every bit the modem sends (the telemetry)
   and a hash of every byte sent to the fly-by-wire processor
   (h = h * 31 + x, 32 bits). Build: cc -O2 autopilot_driver.c; run: ./a.out TICKS.
   Licence: GPL-2.0-or-later, as PapaBench is:

   Copyright (C) 2003 Pascal Brisset, Antoine Drouin
   Copyright (C) 2007 IRIT - UPS <casse@irit.fr> (sw/lib/c/math.c)

   This file is part of paparazzi.

   paparazzi is free software; you can redistribute it and/or modify
   it under the terms of the GNU General Public License as published by
   the Free Software Foundation; either version 2, or (at your option)
   any later version.

   paparazzi is distributed in the hope that it will be useful,
   but WITHOUT ANY WARRANTY; without even the implied warranty of
   MERCHANTABILITY or FITNESS FOR A PARTICULAR PURPOSE.  See the
   GNU General Public License for more details.

   You should have received a copy of the GNU General Public License
   along with paparazzi; see the file COPYING.  If not, write to
   the Free Software Foundation, 59 Temple Place - Suite 330,
   Boston, MA 02111-1307, USA.
*/

#pragma STDC FP_CONTRACT OFF
#include <stdio.h>
#include <stdlib.h>
#include <stdint.h> /* changed: AVR integer widths */
#include <math.h>   /* changed: frexpf and ldexp for pp_sqrt */

/* ---- the ATmega128 registers, plain variables (changed) ---- */
static volatile uint8_t TCCR1A, TCCR1B, TCCR2, TCNT1L, TIFR, OCR0, TCCR0;
static volatile uint8_t DDRB, DDRD, DDRE, PORTB, PORTD, PORTE, PORTF, DDRF;
static volatile uint8_t EICRB, EIMSK, EIFR, ADMUX, ACSR, ADCSR;
static volatile uint8_t SPCR, SPSR, SPDR, TIMSK;
static volatile uint8_t UBRR1H, UBRR1L, UCSR1A, UCSR1B, UCSR1C, UDR1;
static volatile uint16_t TCNT1, OCR1A, ADCW;
#define _BV(bit) (1 << (bit))
#define _SFR_BYTE(sfr) (sfr)
#define bit_is_set(sfr, bit) (_SFR_BYTE(sfr) & _BV(bit))
#define bit_is_clear(sfr, bit) (!(_SFR_BYTE(sfr) & _BV(bit)))
#define ISC41 1
#define INT4 4
#define INTF0 0
#define OCIE1A 4
#define TOV2 6
#define OCF1A 4
#define COM00 4
#define WGM01 3
#define CS00 0
#define SPIF 7
#define SPIE 7
#define SPE 6
#define MSTR 4
#define SPR0 0
#define UCSZ1 2
#define UCSZ0 1
#define RXCIE 7
#define RXEN 4
#define TXEN 3
#define ACD 7
#define ADEN 7
#define ADSC 6
#define ADIE 3
#define REFS0 6
#define SIGNAL(signame) void signame (void)
#define SIG_INTERRUPT4 __vector_5
#define SIG_OUTPUT_COMPARE1A __vector_12
#define SIG_SPI __vector_17
#define SIG_ADC __vector_21
#define SIG_UART1_RECV __vector_30
#define UBX 1 /* changed: -DUBX */

/* ---- sw/include/std.h ---- */
#ifndef FALSE
#define FALSE 0
#endif
#ifndef TRUE
#define TRUE (!FALSE)
#endif

typedef uint8_t bool_t; // Boolean values

#ifndef cbi
#define cbi(sfr, bit) (_SFR_BYTE(sfr) &= ~_BV(bit))
#endif
#ifndef sbi
#define sbi(sfr, bit) (_SFR_BYTE(sfr) |= _BV(bit))
#endif

/* ---- sw/include/math.h ---- */
#undef M_PI /* changed: the host math.h has one */
#define M_PI 3.141592653589793238462643f /* changed: f */
#define HALFPI 1.57079632679489661923f /* changed: f */
#define sin(x)    (pp_sin(x))
#define atan2(x,y)  (pp_atan2(x,y))
#define sqrt(x)   (pp_sqrt(x))
#define cos(x)    (pp_sin(x+HALFPI))  /*cosinus [ radians ]*/
#define fabs(x)   (pp_fabs(x))
#define pp_fabs(x)  ((x)< 0.f ? -(x) : (x))  /*floating absolute value*/ /* changed: f */
#define Max(x,y)  (pp_Max(x,y))
#define pp_Max(x,y) ((x) >= (y) ? (x) : (y))
#define Min(x,y)  (pp_Min(x,y))
#define pp_Min(x,y) ((x) <= (y) ? (x) : (y))

extern float pp_sin( float x ); /* changed: float */
extern float pp_sqrt( float x ); /* changed: float */
extern float pp_atan2( float x, float y ); /* changed: float */

/* ---- sw/var/include/airframe.h ---- */
#define AIRFRAME_NAME "Twinstar trois"
#define CTL_BRD_V1_2_1 1
#define ADC_CHANNEL_IR1 1
#define ADC_CHANNEL_IR2 2
#define IR_ROLL_NEUTRAL_DEFAULT -915
#define IR_PITCH_NEUTRAL_DEFAULT 110
#define IR_DEFAULT_CONTRAST 200
#define IR_RAD_OF_IR_CONTRAST 0.75f /* changed: f */
#define IR_RollOfIrs(x1,x2) (-1*(x1)+ -1*(x2))
#define IR_PitchOfIrs(x1,x2) (-1*(x1)+ 1*(x2))
#define IR_RAD_OF_IR_MAX_VAL 0.0045
#define IR_RAD_OF_IR_MIN_VAL 0.00075
#define ROLL_PGAIN 10000.f /* changed: f */
#define PITCH_OF_ROLL 0.0f /* changed: f */
#define PITCH_PGAIN 15000.f /* changed: f */
#define MAX_ROLL 0.35f /* changed: f */
#define MAX_PITCH 0.35f /* changed: f */
#define MIN_PITCH -0.35f /* changed: f */
#define CLIMB_PITCH_PGAIN -0.1f /* changed: f */
#define CLIMB_PITCH_IGAIN 0.025f /* changed: f */
#define CLIMB_PGAIN -0.03f /* changed: f */
#define CLIMB_IGAIN 0.1f /* changed: f */
#define CLIMB_MAX 1.f /* changed: f */
#define CLIMB_LEVEL_GAZ 0.31f /* changed: f */
#define CLIMB_PITCH_OF_VZ_PGAIN 0.05f /* changed: f */
#define CLIMB_GAZ_OF_CLIMB 0.2f /* changed: f */
#define COURSE_PGAIN -0.2f /* changed: f */
#define ALTITUDE_PGAIN -0.025f /* changed: f */
#define NAV_PITCH 0.f /* changed: f */
#define LOW_BATTERY 93
#define NOMINAL_AIRSPEED 10.f /* changed: f */
#define CARROT 5.f /* changed: f */

/* ---- sw/var/include/radio.h (the channel numbers) ---- */
#define RADIO_CTL_NB 9
#define RADIO_CTL_D 0
#define RADIO_THROTTLE RADIO_CTL_D
#define RADIO_CTL_C 1
#define RADIO_ROLL RADIO_CTL_C
#define RADIO_CTL_B 2
#define RADIO_PITCH RADIO_CTL_B
#define RADIO_CTL_A 3
#define RADIO_YAW RADIO_CTL_A
#define RADIO_CTL_G 4
#define RADIO_MODE RADIO_CTL_G
#define RADIO_CTL_E 5
#define RADIO_GAIN1 RADIO_CTL_E
#define RADIO_CTL_F 6
#define RADIO_GAIN2 RADIO_CTL_F
#define RADIO_CTL_H 7
#define RADIO_LLS RADIO_CTL_H
#define RADIO_CTL_I 8
#define RADIO_CALIB RADIO_CTL_I

/* ---- sw/airborne/fly_by_wire/link_autopilot.h ---- */
#define CLOCK   16

typedef int16_t pprz_t; // type of commands

#define MAX_PPRZ (600 * CLOCK)
#define MIN_PPRZ -MAX_PPRZ

struct inter_mcu_msg {
  int16_t channels[ RADIO_CTL_NB ];
  uint8_t ppm_cpt;
  uint8_t status;
  uint8_t nb_err;
  uint8_t vsupply; /* 1e-1 V */
};

// Status bits from FBW to AUTOPILOT
#define STATUS_RADIO_OK 0
#define RADIO_REALLY_LOST 1
#define AVERAGED_CHANNELS_SENT 2
#define MASK_FBW_CHANGED 0x3

// Statut bits from AUTOPILOT to FBW
#define STATUS_AUTO_OK  0

#define FRAME_LENGTH (sizeof(struct inter_mcu_msg)+1)

#define TRESHOLD_MANUAL_PPRZ (MIN_PPRZ / 2)

/* ---- sw/airborne/autopilot/autopilot.h ---- */
#define TRESHOLD1 TRESHOLD_MANUAL_PPRZ
#define TRESHOLD2 200 * CLOCK

#define  PPRZ_MODE_MANUAL   0
#define  PPRZ_MODE_AUTO1    1
#define  PPRZ_MODE_AUTO2    2
#define  PPRZ_MODE_HOME     3
#define  PPRZ_MODE_NB       4

#define PPRZ_MODE_OF_PULSE(pprz, mega8_status) \
  (pprz > TRESHOLD2 ? PPRZ_MODE_AUTO2 : \
        (pprz > TRESHOLD1 ? PPRZ_MODE_AUTO1 : PPRZ_MODE_MANUAL))

#define VERTICAL_MODE_MANUAL      0
#define VERTICAL_MODE_AUTO_GAZ    1
#define VERTICAL_MODE_AUTO_CLIMB  2
#define VERTICAL_MODE_AUTO_ALT    3
#define VERTICAL_MODE_NB          4

#define LATERAL_MODE_MANUAL    0
#define LATERAL_MODE_ROLL_RATE 1
#define LATERAL_MODE_ROLL      2
#define LATERAL_MODE_COURSE    3
#define LATERAL_MODE_NB        4

#define IR_ESTIM_MODE_OFF        0
#define IR_ESTIM_MODE_ON         1

#define IR_ESTIM_MODE_OF_PULSE(pprz) (pprz < TRESHOLD2 ? IR_ESTIM_MODE_OFF:  \
                                                          IR_ESTIM_MODE_ON)

#define STICK_PUSHED(pprz) (pprz < TRESHOLD1 || pprz > TRESHOLD2)

#define TRIM_PPRZ(pprz) (pprz <  MIN_PPRZ ? MIN_PPRZ :  \
                         (pprz >  MAX_PPRZ ? MAX_PPRZ : \
                                   pprz))

#define TRIM_UPPRZ(pprz) (pprz <  0 ? 0 :  \
                          (pprz >  MAX_PPRZ ? MAX_PPRZ : \
                                    pprz))

#define FLOAT_OF_PPRZ(pprz, center, travel) ((float)pprz / (float)MAX_PPRZ * travel + center)

#define GAZ_THRESHOLD_TAKEOFF (pprz_t)(MAX_PPRZ * 0.9f) /* changed: f */

#define ModeUpdate(_mode, _value) { \
  uint8_t new_mode = _value; \
  if (_mode != new_mode) { _mode = new_mode; return TRUE; } \
  return FALSE; \
}

#define CheckEvent(_event) (_event ? _event = FALSE, TRUE : FALSE)

/* ---- sw/airborne/autopilot/if_calib.h ---- */
#define IF_CALIB_MODE_NONE      0
#define IF_CALIB_MODE_DOWN      1
#define IF_CALIB_MODE_UP        2

#define IF_CALIB_MODE_OF_PULSE(pprz) (pprz < TRESHOLD1 ? IF_CALIB_MODE_UP : \
              (pprz < TRESHOLD2 ? IF_CALIB_MODE_NONE :   \
                                   IF_CALIB_MODE_DOWN))

/* ---- sw/airborne/autopilot/adc.h ---- */
#define NB_ADC 8
#define AV_NB_SAMPLE 0x20

struct adc_buf {
  uint16_t sum;
  uint16_t values[ AV_NB_SAMPLE ];
  uint8_t  head;
};

/* ---- sw/airborne/autopilot/nav.h ---- */
struct point {
  float x;
  float y;
  float a;
};

/* ---- sw/airborne/autopilot/ubx.h ---- */
#define GPS_FIX_VALID(gps_mode) (gps_mode == 3)

/* ---- sw/airborne/autopilot/spi.h ---- */
#define SPI_SS0_PIN  0
#define SPI_SS0_PORT PORTB
#define SPI_SS0_DDR  DDRB
#define SPI_IT0_PIN  1
#define SPI_IT0_PORT PORTD
#define SPI_IT0_DDR  DDRD

#define SPI_SS1_PIN  7
#define SPI_SS1_PORT PORTE
#define SPI_SS1_DDR  DDRE
#define SPI_IT1_PIN  6
#define SPI_IT1_PORT PORTE
#define SPI_IT1_DDR  DDRE

#define SPI_SCK_PIN  1
#define SPI_MOSI_PIN 2
#define SPI_MISO_PIN 3
#define SPI_PORT PORTB
#define SPI_DDR  DDRB

#define SPI_NONE 0
#define SPI_SLAVE0 1
#define SPI_SLAVE1 2

#define SPI_START(_SPCR_VAL) { \
  uint8_t foo; \
  SPCR = _SPCR_VAL; \
  if (bit_is_set(SPSR, SPIF)) \
  SPCR |= _BV(SPIE); \
}

#define SPI_SELECT_SLAVE0() { \
  spi_cur_slave = SPI_SLAVE0; \
  cbi( SPI_SS0_PORT, SPI_SS0_PIN );\
}

#define SPI_UNSELECT_SLAVE0() { \
  spi_cur_slave = SPI_NONE; \
  sbi( SPI_SS0_PORT, SPI_SS0_PIN );\
}

#define SPI_SELECT_SLAVE1() { \
  spi_cur_slave = SPI_SLAVE1; \
  cbi( SPI_SS1_PORT, SPI_SS1_PIN );\
}

#define SPI_UNSELECT_SLAVE1() { \
  spi_cur_slave = SPI_NONE; \
  sbi( SPI_SS1_PORT, SPI_SS1_PIN );\
}

#define SPI_SEND(data) { \
  SPDR = data; \
}

#define SPI_STOP() { \
 cbi(SPCR,SPIE); \
 cbi(SPCR, SPE); \
}

/* ---- sw/airborne/autopilot/modem.h ---- */
#define TX_BUF_SIZE     255

#define ModemStartMessage(id) \
  { MODEM_PUT_1_BYTE(STX); MODEM_PUT_1_BYTE(id); ck_a = id; ck_b = id; }

#define ModemEndMessage() \
  { MODEM_PUT_1_BYTE(ck_a); MODEM_PUT_1_BYTE(ck_b); MODEM_CHECK_RUNNING(); }

#define MODEM_TX_PORT   PORTD
#define MODEM_TX_DDR  DDRD
#define MODEM_TX_EN     7
#define MODEM_TX_DATA   6

#define MODEM_CLK_DDR   DDRE
#define MODEM_CLK_PORT  PORTE
#define MODEM_CLK       4
#define MODEM_CLK_INT   INT4
#define MODEM_CLK_INT_REG EICRB
#define MODEM_CLK_INT_CFG _BV(ISC41)
#define MODEM_CLK_INT_SIG SIG_INTERRUPT4
#define MODEM_OSC_DDR   DDRB
#define MODEM_OSC_PORT  PORTB
#define MODEM_OSC       4

#define MODEM_CHECK_FREE_SPACE(_space) (tx_head>=tx_tail? _space < (TX_BUF_SIZE - (tx_head - tx_tail)) : _space < (tx_tail - tx_head))

#define MODEM_PUT_1_BYTE(_byte) { \
  tx_buf[tx_head] = _byte; \
  tx_head++; \
  if (tx_head >= TX_BUF_SIZE) tx_head = 0; \
}

#define MODEM_PUT_1_BYTE_BY_ADDR(_byte) { \
  tx_buf[tx_head] = *(_byte); \
  ck_a += *(_byte); \
  ck_b += ck_a; \
  tx_head++; \
  if (tx_head >= TX_BUF_SIZE) tx_head = 0; \
}

#define MODEM_PUT_2_BYTE_BY_ADDR(_byte) { \
  MODEM_PUT_1_BYTE_BY_ADDR(_byte); \
  MODEM_PUT_1_BYTE_BY_ADDR(_byte+1); \
}

#define MODEM_PUT_4_BYTE_BY_ADDR(_byte) { \
  MODEM_PUT_1_BYTE_BY_ADDR(_byte); \
  MODEM_PUT_1_BYTE_BY_ADDR(_byte+1); \
  MODEM_PUT_1_BYTE_BY_ADDR(_byte+2); \
  MODEM_PUT_1_BYTE_BY_ADDR(_byte+3); \
}

#define MODEM_LOAD_NEXT_BYTE() { \
  tx_byte = tx_buf[tx_tail]; \
  tx_byte_idx = 0; \
  tx_tail++; \
  if( tx_tail >= TX_BUF_SIZE ) \
    tx_tail = 0; \
}

#define MODEM_CHECK_RUNNING() { \
  if (!(EIMSK & _BV(MODEM_CLK_INT))) { \
    MODEM_LOAD_NEXT_BYTE() \
    sbi(EIFR, INTF0); \
    sbi(EIMSK, MODEM_CLK_INT); \
  } \
}

/* ---- sw/airborne/autopilot/downlink.h and sw/var/include/messages.h (the messages sent) ---- */
#define STX  0x05
#define ETX  0x06

#define DL_BOOT 1
#define DL_CALIB_START 2
#define DL_CALIB_CONTRAST 3
#define DL_TAKEOFF 4
#define DL_RAD_OF_IR 5
#define DL_ATTITUDE 6
#define DL_ADC 7
#define DL_GPS 8
#define DL_NAVIGATION_REF 9
#define DL_NAVIGATION 10
#define DL_PPRZ_MODE 11
#define DL_BAT 12
#define DL_DEBUG 13
#define DL_CLIMB_PID 14
#define DL_SETTINGS 17
#define DL_DESIRED 18

#define DOWNLINK_SEND_BOOT(version){ \
  if (MODEM_CHECK_FREE_SPACE(6)) {\
    ModemStartMessage(DL_BOOT) \
    MODEM_PUT_2_BYTE_BY_ADDR((uint8_t*)(version)); \
    ModemEndMessage() \
  } \
  else \
    modem_nb_ovrn++; \
}

#define DOWNLINK_SEND_CALIB_START(){ \
  if (MODEM_CHECK_FREE_SPACE(4)) {\
    ModemStartMessage(DL_CALIB_START) \
    ModemEndMessage() \
  } \
  else \
    modem_nb_ovrn++; \
}

#define DOWNLINK_SEND_CALIB_CONTRAST(adc){ \
  if (MODEM_CHECK_FREE_SPACE(6)) {\
    ModemStartMessage(DL_CALIB_CONTRAST) \
    MODEM_PUT_2_BYTE_BY_ADDR((uint8_t*)(adc)); \
    ModemEndMessage() \
  } \
  else \
    modem_nb_ovrn++; \
}

#define DOWNLINK_SEND_TAKEOFF(cpu_time){ \
  if (MODEM_CHECK_FREE_SPACE(6)) {\
    ModemStartMessage(DL_TAKEOFF) \
    MODEM_PUT_2_BYTE_BY_ADDR((uint8_t*)(cpu_time)); \
    ModemEndMessage() \
  } \
  else \
    modem_nb_ovrn++; \
}

#define DOWNLINK_SEND_RAD_OF_IR(ir, rad, rad_of_ir, ir_roll_ntrl, ir_pitch_ntrl){ \
  if (MODEM_CHECK_FREE_SPACE(20)) {\
    ModemStartMessage(DL_RAD_OF_IR) \
    MODEM_PUT_4_BYTE_BY_ADDR((uint8_t*)(ir)); \
    MODEM_PUT_4_BYTE_BY_ADDR((uint8_t*)(rad)); \
    MODEM_PUT_4_BYTE_BY_ADDR((uint8_t*)(rad_of_ir)); \
    MODEM_PUT_2_BYTE_BY_ADDR((uint8_t*)(ir_roll_ntrl)); \
    MODEM_PUT_2_BYTE_BY_ADDR((uint8_t*)(ir_pitch_ntrl)); \
    ModemEndMessage() \
  } \
  else \
    modem_nb_ovrn++; \
}

#define DOWNLINK_SEND_ATTITUDE(phi, psi, theta){ \
  if (MODEM_CHECK_FREE_SPACE(16)) {\
    ModemStartMessage(DL_ATTITUDE) \
    MODEM_PUT_4_BYTE_BY_ADDR((uint8_t*)(phi)); \
    MODEM_PUT_4_BYTE_BY_ADDR((uint8_t*)(psi)); \
    MODEM_PUT_4_BYTE_BY_ADDR((uint8_t*)(theta)); \
    ModemEndMessage() \
  } \
  else \
    modem_nb_ovrn++; \
}

#define DOWNLINK_SEND_ADC(roll, pitch){ \
  if (MODEM_CHECK_FREE_SPACE(8)) {\
    ModemStartMessage(DL_ADC) \
    MODEM_PUT_2_BYTE_BY_ADDR((uint8_t*)(roll)); \
    MODEM_PUT_2_BYTE_BY_ADDR((uint8_t*)(pitch)); \
    ModemEndMessage() \
  } \
  else \
    modem_nb_ovrn++; \
}

#define DOWNLINK_SEND_GPS(mode, east, north, course, alt, speed, climb, tow){ \
  if (MODEM_CHECK_FREE_SPACE(33)) {\
    ModemStartMessage(DL_GPS) \
    MODEM_PUT_1_BYTE_BY_ADDR((uint8_t*)(mode)); \
    MODEM_PUT_4_BYTE_BY_ADDR((uint8_t*)(east)); \
    MODEM_PUT_4_BYTE_BY_ADDR((uint8_t*)(north)); \
    MODEM_PUT_4_BYTE_BY_ADDR((uint8_t*)(course)); \
    MODEM_PUT_4_BYTE_BY_ADDR((uint8_t*)(alt)); \
    MODEM_PUT_4_BYTE_BY_ADDR((uint8_t*)(speed)); \
    MODEM_PUT_4_BYTE_BY_ADDR((uint8_t*)(climb)); \
    MODEM_PUT_4_BYTE_BY_ADDR((uint8_t*)(tow)); \
    ModemEndMessage() \
  } \
  else \
    modem_nb_ovrn++; \
}

#define DOWNLINK_SEND_NAVIGATION_REF(utm_east, utm_north){ \
  if (MODEM_CHECK_FREE_SPACE(12)) {\
    ModemStartMessage(DL_NAVIGATION_REF) \
    MODEM_PUT_4_BYTE_BY_ADDR((uint8_t*)(utm_east)); \
    MODEM_PUT_4_BYTE_BY_ADDR((uint8_t*)(utm_north)); \
    ModemEndMessage() \
  } \
  else \
    modem_nb_ovrn++; \
}

#define DOWNLINK_SEND_NAVIGATION(cur_block, cur_stage, pos_x, pos_y, desired_course, dist2_wp, course_pgain, dist2_home){ \
  if (MODEM_CHECK_FREE_SPACE(30)) {\
    ModemStartMessage(DL_NAVIGATION) \
    MODEM_PUT_1_BYTE_BY_ADDR((uint8_t*)(cur_block)); \
    MODEM_PUT_1_BYTE_BY_ADDR((uint8_t*)(cur_stage)); \
    MODEM_PUT_4_BYTE_BY_ADDR((uint8_t*)(pos_x)); \
    MODEM_PUT_4_BYTE_BY_ADDR((uint8_t*)(pos_y)); \
    MODEM_PUT_4_BYTE_BY_ADDR((uint8_t*)(desired_course)); \
    MODEM_PUT_4_BYTE_BY_ADDR((uint8_t*)(dist2_wp)); \
    MODEM_PUT_4_BYTE_BY_ADDR((uint8_t*)(course_pgain)); \
    MODEM_PUT_4_BYTE_BY_ADDR((uint8_t*)(dist2_home)); \
    ModemEndMessage() \
  } \
  else \
    modem_nb_ovrn++; \
}

#define DOWNLINK_SEND_PPRZ_MODE(ap_mode, ap_altitude, if_calib_mode, mcu1_status, lls_calib){ \
  if (MODEM_CHECK_FREE_SPACE(9)) {\
    ModemStartMessage(DL_PPRZ_MODE) \
    MODEM_PUT_1_BYTE_BY_ADDR((uint8_t*)(ap_mode)); \
    MODEM_PUT_1_BYTE_BY_ADDR((uint8_t*)(ap_altitude)); \
    MODEM_PUT_1_BYTE_BY_ADDR((uint8_t*)(if_calib_mode)); \
    MODEM_PUT_1_BYTE_BY_ADDR((uint8_t*)(mcu1_status)); \
    MODEM_PUT_1_BYTE_BY_ADDR((uint8_t*)(lls_calib)); \
    ModemEndMessage() \
  } \
  else \
    modem_nb_ovrn++; \
}

#define DOWNLINK_SEND_BAT(voltage, flight_time, low_battery, block_time, stage_time){ \
  if (MODEM_CHECK_FREE_SPACE(12)) {\
    ModemStartMessage(DL_BAT) \
    MODEM_PUT_1_BYTE_BY_ADDR((uint8_t*)(voltage)); \
    MODEM_PUT_2_BYTE_BY_ADDR((uint8_t*)(flight_time)); \
    MODEM_PUT_1_BYTE_BY_ADDR((uint8_t*)(low_battery)); \
    MODEM_PUT_2_BYTE_BY_ADDR((uint8_t*)(block_time)); \
    MODEM_PUT_2_BYTE_BY_ADDR((uint8_t*)(stage_time)); \
    ModemEndMessage() \
  } \
  else \
    modem_nb_ovrn++; \
}

#define DOWNLINK_SEND_DEBUG(i2c_nb_err, i2c_mcu1_nb_err, modem_nb_err, gps_nb_err, ppm_rate){ \
  if (MODEM_CHECK_FREE_SPACE(9)) {\
    ModemStartMessage(DL_DEBUG) \
    MODEM_PUT_1_BYTE_BY_ADDR((uint8_t*)(i2c_nb_err)); \
    MODEM_PUT_1_BYTE_BY_ADDR((uint8_t*)(i2c_mcu1_nb_err)); \
    MODEM_PUT_1_BYTE_BY_ADDR((uint8_t*)(modem_nb_err)); \
    MODEM_PUT_1_BYTE_BY_ADDR((uint8_t*)(gps_nb_err)); \
    MODEM_PUT_1_BYTE_BY_ADDR((uint8_t*)(ppm_rate)); \
    ModemEndMessage() \
  } \
  else \
    modem_nb_ovrn++; \
}

#define DOWNLINK_SEND_CLIMB_PID(gaz, climb, sum_err, p_gain){ \
  if (MODEM_CHECK_FREE_SPACE(18)) {\
    ModemStartMessage(DL_CLIMB_PID) \
    MODEM_PUT_2_BYTE_BY_ADDR((uint8_t*)(gaz)); \
    MODEM_PUT_4_BYTE_BY_ADDR((uint8_t*)(climb)); \
    MODEM_PUT_4_BYTE_BY_ADDR((uint8_t*)(sum_err)); \
    MODEM_PUT_4_BYTE_BY_ADDR((uint8_t*)(p_gain)); \
    ModemEndMessage() \
  } \
  else \
    modem_nb_ovrn++; \
}

#define DOWNLINK_SEND_SETTINGS(mode, slider_1_val, slider_2_val){ \
  if (MODEM_CHECK_FREE_SPACE(13)) {\
    ModemStartMessage(DL_SETTINGS) \
    MODEM_PUT_1_BYTE_BY_ADDR((uint8_t*)(mode)); \
    MODEM_PUT_4_BYTE_BY_ADDR((uint8_t*)(slider_1_val)); \
    MODEM_PUT_4_BYTE_BY_ADDR((uint8_t*)(slider_2_val)); \
    ModemEndMessage() \
  } \
  else \
    modem_nb_ovrn++; \
}

#define DOWNLINK_SEND_DESIRED(roll, pitch, desired_x, desired_y, desired_altitude){ \
  if (MODEM_CHECK_FREE_SPACE(24)) {\
    ModemStartMessage(DL_DESIRED) \
    MODEM_PUT_4_BYTE_BY_ADDR((uint8_t*)(roll)); \
    MODEM_PUT_4_BYTE_BY_ADDR((uint8_t*)(pitch)); \
    MODEM_PUT_4_BYTE_BY_ADDR((uint8_t*)(desired_x)); \
    MODEM_PUT_4_BYTE_BY_ADDR((uint8_t*)(desired_y)); \
    MODEM_PUT_4_BYTE_BY_ADDR((uint8_t*)(desired_altitude)); \
    ModemEndMessage() \
  } \
  else \
    modem_nb_ovrn++; \
}

/* ---- sw/var/include/flight_plan.h (the constants) ---- */
#define FLIGHT_PLAN_NAME "EMAV 2004, 8 shape"
#define NAV_UTM_EAST0 605530
#define NAV_UTM_NORTH0 5797350
#define QFU 270.0f /* changed: f */
#define WP_HOME 0
#define WAYPOINTS { \
 {0.0, 0.0, 200},\
 {0.0, 0.0, 200},\
 {115.0, -75.0, 200},\
 {156.7, -41.7, 200},\
 {115.0, 0.0, 200},\
 {0.0, -75.0, 200},\
 {-51.7, -36.7, 200},\
};
#define NB_WAYPOINT 7
#define GROUND_ALT 125.f /* changed: f */
#define SECURITY_ALT 150.f /* changed: f */
#define MAX_DIST_FROM_HOME 500.f /* changed: f */

/* ---- the globals (sw/airborne/autopilot/*.h declarations) ---- */
extern uint8_t pprz_mode, vertical_mode, lateral_mode, ir_estim_mode, inflight_calib_mode;
extern bool_t auto_pitch, launch, rc_event_1, rc_event_2;
extern uint8_t fatal_error_nb, vsupply;
extern float slider_1_val, slider_2_val;
extern struct inter_mcu_msg from_fbw, to_fbw;
extern volatile uint8_t link_fbw_receive_complete, link_fbw_receive_valid, link_fbw_nb_err;
extern uint8_t link_fbw_fbw_nb_err;
extern volatile uint8_t spi_cur_slave;
extern uint8_t spi_nb_ovrn, modem_nb_ovrn, tx_head, tx_buf[ TX_BUF_SIZE ], tx_byte, tx_byte_idx;
extern volatile uint8_t tx_tail;
extern uint8_t ck_a, ck_b;
void link_fbw_on_spi_it( void );
void inflight_calib( bool_t mode_changed );

/* ================= sw/lib/c/math.c ================= */
float pp_atan2( float x, float y ) /* changed: float */
{
  float coeff_1 = M_PI / 4; /* changed: float */
  float coeff_2 = 3 * coeff_1; /* changed: float */
  float abs_y = fabs( y ) + 1e-10f; /* changed: float, f */
  float angle, r; /* changed: float */
  if ( x > 0 ) {
    r = ( x - abs_y ) / ( x + abs_y );
    angle = coeff_1 - coeff_1 * r;
  } else {
    r = ( x + abs_y ) / ( abs_y - x );
    angle = coeff_2 - coeff_1 * r;
  }
  if ( y < 0 )
    return ( -angle );
  else
    return angle;
}

float pp_sin( float x ) /* changed: float */
{
  float xi, y, q, q2; /* changed: float */
  int sign;

  xi = x;
  sign = 1;
  _Pragma( "loopbound min 0 max 0" )
  while ( xi < -1.57079632679489661923f ) xi += 6.28318530717958647692f; /* changed: f */
  _Pragma( "loopbound min 0 max 0" )
  while ( xi > 4.71238898038468985769f ) xi -= 6.28318530717958647692f; /* changed: f */
  if ( xi > 1.57079632679489661923f ) { /* changed: f */
    xi -= 3.141592653589793238462643f; /* changed: f */
    sign = -1;
  }
  q = xi / 1.57079632679f; /* changed: f */
  q2 = q * q;
  y = ( ( ( ( .00015148419f  * q2 /* changed: f */
              - .00467376557f ) * q2 /* changed: f */
            + .07968967928f ) * q2 /* changed: f */
          - .64596371106f ) * q2 /* changed: f */
        + 1.57079631847f ) * q; /* changed: f */
  return ( sign < 0 ? -y : y );
}

#define SQRT_PRECISION 5
float pp_sqrt( float n ) /* changed: float */
{
  /* changed: the "#if 0" body below is compiled */
  float x, m;
  int i, e;

  /* compute the approximation */
  m = frexpf( n, &e );
  x = ldexp( m, e / 2 );

  /* perform the computation */
  _Pragma( "loopbound min 5 max 5" ) /* changed: closing quote */
           for ( i = 0; i < SQRT_PRECISION; i++ )
           x = ( x + n / x ) / 2;
           return x;
  /* changed: "#endif" removed */
}

/* ================= sw/airborne/autopilot/timer.h ================= */
static inline void timer_init( void )
{

  /* Timer0: Modem clock is started in modem.h in ctc mode*/

  /* Timer1 @ Clk/1: System clock, ppm and servos */
  TCCR1A    = 0x00;
  TCCR1B    = 0x01;

  /* Timer2 @ Clk/1024: Periodic clock */
  TCCR2   = 0x05;
}

static inline bool_t
timer_periodic( void )
{
  if ( !bit_is_set( TIFR, TOV2 ) )
    return FALSE;

  TIFR = 1 << TOV2;
  return TRUE;
}

/* ================= sw/airborne/autopilot/modem.c ================= */
uint8_t modem_nb_ovrn;

uint8_t           tx_head;
volatile uint8_t  tx_tail;
uint8_t           tx_buf[ TX_BUF_SIZE ];

uint8_t    tx_byte;
uint8_t    tx_byte_idx;

uint8_t ck_a, ck_b;

void modem_init( void )
{
  /*
     on >= V1.2 boards, 4MHz modem clock is generated
     by one PWM module.
  */
  #if defined CTL_BRD_V1_2 || defined CTL_BRD_V1_2_1
  MODEM_OSC_DDR |= _BV( MODEM_OSC );
  OCR0 = 1; /* 4MhZ */
  TCCR0 = _BV( WGM01 ) | _BV( COM00 ) | _BV( CS00 );
  #endif

  /* setup TX_EN and TX_DATA pin as output */
  MODEM_TX_DDR |= _BV( MODEM_TX_EN ) | _BV( MODEM_TX_DATA );
  /* data idles hight */
  sbi( MODEM_TX_PORT, MODEM_TX_DATA );
  /* enable transmitter */
  cbi( MODEM_TX_PORT, MODEM_TX_EN );
  /* set interrupt on failing edge of clock */
  MODEM_CLK_INT_REG |=  MODEM_CLK_INT_CFG;
}

SIGNAL( MODEM_CLK_INT_SIG )
{
  /*  start bit         */
  if ( tx_byte_idx == 0 )
    cbi( MODEM_TX_PORT, MODEM_TX_DATA );
  /* 8 data bits        */
  else
    if ( tx_byte_idx < 9 ) {
      if ( tx_byte & 0x01 )
        sbi( MODEM_TX_PORT, MODEM_TX_DATA );
      else
        cbi( MODEM_TX_PORT, MODEM_TX_DATA );
      tx_byte >>= 1;
    }
    /* stop_bit           */
    else
      sbi( MODEM_TX_PORT, MODEM_TX_DATA );
  tx_byte_idx++;
  /* next byte          */
  if ( tx_byte_idx >= 10 ) {
    /*  if we have nothing left to transmit */
    if ( tx_head == tx_tail ) {
      /* disable clock interrupt            */
      cbi( EIMSK, MODEM_CLK_INT );
    } else {
      /* else load next byte                  */
      MODEM_LOAD_NEXT_BYTE();
    }
  }
}

/* ================= sw/airborne/autopilot/adc.c ================= */
#define VOLTAGE_TIME  0x07
#define ANALOG_PORT PORTF
#define ANALOG_PORT_DIR DDRF

#if defined CTL_BRD_V1_2 || defined CTL_BRD_V1_2_1
#define ANALOG_VREF _BV(REFS0)
#endif

uint16_t    adc_samples[ NB_ADC ];

static struct adc_buf *buffers[ NB_ADC ];

void adc_buf_channel( uint8_t adc_channel, struct adc_buf *s )
{
  buffers[ adc_channel ] = s;
}

void
adc_init( void )
{
  uint8_t i;
  /* Ensure that our port is for input with no pull-ups */
  ANALOG_PORT   = 0x00;
  ANALOG_PORT_DIR = 0x00;

  /* Select our external voltage ref, which is tied to Vcc */
  ADMUX   = ANALOG_VREF;

  /* Turn off the analog comparator */
  sbi( ACSR, ACD );

  /* Select out clock, turn on the ADC interrupt and start conversion */
  ADCSR   = 0
            | VOLTAGE_TIME
            | ( 1 << ADEN )
            | ( 1 << ADIE )
            | ( 1 << ADSC );

  /* Init to 0 (usefull ?) */
  _Pragma( "loopbound min 8 max 8" )
  for ( i = 0; i < NB_ADC; i++ )
    buffers[ i ] = ( struct adc_buf * )0;
}

SIGNAL( SIG_ADC )
{
  uint8_t adc_input = ADMUX & 0x7;
  struct adc_buf *buf = buffers[ adc_input ];
  uint16_t adc_value = ADCW;
  /* Store result */
  adc_samples[ adc_input ] = adc_value;

  if ( buf ) {
    uint8_t new_head = buf->head + 1;
    if ( new_head >= AV_NB_SAMPLE ) new_head = 0;
    buf->sum -= buf->values[ new_head ];
    buf->values[ new_head ] = adc_value;
    buf->sum += adc_value;
    buf->head = new_head;
  }

  /* Find the next input */
  adc_input++;
  if ( adc_input >= 8 )
    adc_input = 0;
  /* Select it */
  ADMUX = adc_input | ANALOG_VREF;
  /* Restart the conversion */
  sbi( ADCSR, ADSC );

}

/* ================= sw/airborne/autopilot/spi.c ================= */
volatile uint8_t spi_cur_slave;
uint8_t spi_nb_ovrn;

void spi_init( void )
{
  /* Set MOSI and SCK output, all others input */
  SPI_DDR |= _BV( SPI_MOSI_PIN ) | _BV( SPI_SCK_PIN );

  /* enable pull up for miso */
  //  SPI_PORT |= _BV(SPI_MISO_PIN);

  /* Set SS0 output */
  sbi( SPI_SS0_DDR, SPI_SS0_PIN );
  /* SS0 idles high (don't select slave yet)*/
  SPI_UNSELECT_SLAVE0();

  /* Set SS1 output */
  sbi( SPI_SS1_DDR, SPI_SS1_PIN );
  /* SS1 idles high (don't select slave yet)*/
  SPI_UNSELECT_SLAVE1();

  spi_cur_slave = SPI_NONE;
}

extern uint8_t fatal_error_nb;

SIGNAL( SIG_SPI )
{
  if ( spi_cur_slave == SPI_SLAVE0 )
    link_fbw_on_spi_it();
  else
    fatal_error_nb++;
}

/* ================= sw/airborne/autopilot/link_fbw.c ================= */
struct inter_mcu_msg from_fbw;
struct inter_mcu_msg to_fbw;
volatile uint8_t link_fbw_receive_complete = TRUE;
volatile uint8_t link_fbw_receive_valid = FALSE;
volatile uint8_t link_fbw_nb_err;
uint8_t link_fbw_fbw_nb_err;

static uint8_t idx_buf;
static uint8_t xor_in, xor_out;
static uint8_t spi_rx; /* changed: the byte the SPI shifted in (SPDR's read side) */

void link_fbw_init( void )
{
  link_fbw_nb_err;
  link_fbw_receive_complete = FALSE;
}

void _Pragma( "entrypoint" ) link_fbw_send( void )
{
  if ( spi_cur_slave != SPI_NONE ) {
    spi_nb_ovrn++;
    return;
  }

  /* Enable SPI, Master, set clock rate fck/16 */
  SPI_START( _BV( SPE ) | _BV( MSTR ) | _BV( SPR0 ) ); // | _BV(SPR1);
  SPI_SELECT_SLAVE0();

  idx_buf = 0;
  xor_in = 0;
  xor_out = ( ( uint8_t * )&to_fbw )[ idx_buf ];
  SPDR = xor_out;
  link_fbw_receive_valid = FALSE;
  // Other bytes will follow SIG_SPI interrupts
}

void link_fbw_on_spi_it( void )
{
  /* setup OCR1A to pop in 200 clock cycles */
  /* this leaves time for the slave (fbw)   */
  /* to process the byte we've sent and to  */
  /* prepare a new one to be sent           */
  OCR1A = TCNT1 + 200;
  /* clear interrupt flag  */
  sbi( TIFR, OCF1A );
  /* enable OC1A interrupt */
  sbi( TIMSK, OCIE1A );
}


/* send the next byte */
SIGNAL( SIG_OUTPUT_COMPARE1A )
{
  uint8_t tmp;

  /* disable OC1A interrupt */
  cbi( TIMSK, OCIE1A );

  idx_buf++;

  /* we have sent/received a complete frame */
  if ( idx_buf == FRAME_LENGTH ) {
    /* read checksum from receive register  */
    tmp = spi_rx; /* changed: SPDR's read side */
    /* notify valid frame                   */
    if ( tmp == xor_in ) {
      link_fbw_receive_valid = TRUE;
      link_fbw_fbw_nb_err = from_fbw.nb_err;
    } else
      link_fbw_nb_err++;
    link_fbw_receive_complete = TRUE;
    /* unselect slave0                      */
    SPI_UNSELECT_SLAVE0();
    SPI_STOP();
    return;
  }

  /* we are sending/receiving payload       */
  if ( idx_buf < FRAME_LENGTH - 1 ) {
    /* place new payload byte in send register */
    tmp = ( ( uint8_t * )&to_fbw )[ idx_buf ];
    SPI_SEND( tmp );
    xor_out ^= tmp;
  }
  /* we are done sending the payload */
  else { // idx_buf == FRAME_LENGTH - 1
    /* place checksum in send register */
    SPI_SEND( xor_out );
  }

  /* read the byte from receive register */
  tmp = spi_rx; /* changed: SPDR's read side */
  ( ( uint8_t * )&from_fbw )[ idx_buf - 1 ] = tmp;
  xor_in ^= tmp;
}

/* ================= sw/airborne/autopilot/uart.c (uart1_init) ================= */
void uart1_init( void )
{
  /* Baudrate is 38.4k */
  UBRR1H = 0;
  UBRR1L = 25; // 38.4
  // UBRR1L = 103; //9600


  /* single speed */
  UCSR1A = 0;
  /* Enable receiver and transmitter */
  UCSR1B = _BV( RXEN ) | _BV( TXEN );
  /* Set frame format: 8data, 1stop bit */
  UCSR1C = _BV( UCSZ1 ) | _BV( UCSZ0 );
  /* Enable uart receive interrupt */
  sbi( UCSR1B, RXCIE );
}

#define ReceiveUart1(cb) \
  SIGNAL( SIG_UART1_RECV ) { \
    uint8_t c = UDR1; \
    cb(c); \
}

/* ================= sw/var/include/ubx_protocol.h (the fields read) ================= */
#define UBX_SYNC1 0xB5
#define UBX_SYNC2 0x62
#define UBX_NAV_ID 0x01
#define UBX_NAV_POSUTM_ID 0x08
#define UBX_NAV_POSUTM_EAST(_ubx_payload) (*((int32_t*)(_ubx_payload+4)))
#define UBX_NAV_POSUTM_NORTH(_ubx_payload) (*((int32_t*)(_ubx_payload+8)))
#define UBX_NAV_POSUTM_ALT(_ubx_payload) (*((int32_t*)(_ubx_payload+12)))
#define UBX_NAV_STATUS_ID 0x03
#define UBX_NAV_STATUS_GPSfix(_ubx_payload) (*((uint8_t*)(_ubx_payload+4)))
#define UBX_NAV_VELNED_ID 0x12
#define UBX_NAV_VELNED_ITOW(_ubx_payload) (*((uint32_t*)(_ubx_payload+0)))
#define UBX_NAV_VELNED_VEL_D(_ubx_payload) (*((int32_t*)(_ubx_payload+12)))
#define UBX_NAV_VELNED_GSpeed(_ubx_payload) (*((uint32_t*)(_ubx_payload+20)))
#define UBX_NAV_VELNED_Heading(_ubx_payload) (*((int32_t*)(_ubx_payload+24)))

/* ================= sw/airborne/autopilot/gps_ubx.c ================= */
float gps_ftow;
float gps_falt;
float gps_fspeed;
float gps_fclimb;
float gps_fcourse;
int32_t gps_utm_east, gps_utm_north;
float gps_east, gps_north;
uint8_t gps_mode;
volatile bool_t gps_msg_received;
bool_t gps_pos_available;
const int32_t utm_east0 = NAV_UTM_EAST0;
const int32_t utm_north0 = NAV_UTM_NORTH0;

#define UBX_MAX_PAYLOAD 255
static uint8_t  ubx_msg_buf[ UBX_MAX_PAYLOAD ];

#define RadianOfDeg(d) ((d)/180.f*3.1415927f) /* changed: f */

#define UNINIT        0
#define GOT_SYNC1     1
#define GOT_SYNC2     2
#define GOT_CLASS     3
#define GOT_ID        4
#define GOT_LEN1      5
#define GOT_LEN2      6
#define GOT_PAYLOAD   7
#define GOT_CHECKSUM1 8

static uint8_t  ubx_status;
static uint16_t ubx_len;
static uint8_t  ubx_msg_idx;
// was static
uint8_t ck_a, ck_b, ubx_id, ubx_class;

void gps_init( void )
{
  /* Enable uart                   */
  uart1_init();
  ubx_status = UNINIT;
}

void parse_gps_msg( void )
{
  if ( ubx_class == UBX_NAV_ID ) {
    if ( ubx_id == UBX_NAV_POSUTM_ID ) {
      gps_utm_east = UBX_NAV_POSUTM_EAST( ubx_msg_buf );
      gps_utm_north = UBX_NAV_POSUTM_NORTH( ubx_msg_buf );
      gps_falt = ( float )UBX_NAV_POSUTM_ALT( ubx_msg_buf ) / 100.f; /* changed: f */
    } else
      if ( ubx_id == UBX_NAV_STATUS_ID )
        gps_mode = UBX_NAV_STATUS_GPSfix( ubx_msg_buf );

      else
        if ( ubx_id == UBX_NAV_VELNED_ID ) {
          gps_fspeed = ( ( float )UBX_NAV_VELNED_GSpeed( ubx_msg_buf ) ) / 1e2f; /* changed: f */
          gps_fclimb = ( ( float )UBX_NAV_VELNED_VEL_D( ubx_msg_buf ) ) / -1e2f; /* changed: f */
          gps_fcourse = RadianOfDeg( ( ( float )UBX_NAV_VELNED_Heading(
                                         ubx_msg_buf ) ) / 1e5f ); /* changed: f */
          gps_ftow = ( ( float )UBX_NAV_VELNED_ITOW( ubx_msg_buf ) ) / 1e3f; /* changed: f */

          gps_east = gps_utm_east / 100 - NAV_UTM_EAST0;
          gps_north = gps_utm_north / 100 - NAV_UTM_NORTH0;


          gps_pos_available = TRUE; /* The 3 UBX messages are sent in one rafale */
        }
  }
}


uint8_t gps_nb_ovrn;


static void parse_ubx( uint8_t c )
{
  if ( ubx_status < GOT_PAYLOAD ) {
    ck_a += c;
    ck_b += ck_a;
  }
  if ( ubx_status == UNINIT ) {
    if ( c == UBX_SYNC1 )
      ubx_status++;
  } else
    if ( ubx_status == GOT_SYNC1 ) {
      if ( c != UBX_SYNC2 )
        goto error;
      ck_a = 0;
      ck_b = 0;
      ubx_status++;
    } else
      if ( ubx_status == GOT_SYNC2 ) {
        if ( gps_msg_received ) {
          /* Previous message has not yet been parsed: discard this one */
          gps_nb_ovrn++;
          goto error;
        }
        ubx_class = c;
        ubx_status++;
      } else
        if ( ubx_status == GOT_CLASS ) {
          ubx_id = c;
          ubx_status++;
        } else
          if ( ubx_status == GOT_ID ) {
            ubx_len = c;
            ubx_status++;
          } else
            if ( ubx_status == GOT_LEN1 ) {
              ubx_len |= ( c << 8 );
              if ( ubx_len > UBX_MAX_PAYLOAD )
                goto error;
              ubx_msg_idx = 0;
              ubx_status++;
            } else
              if ( ubx_status == GOT_LEN2 ) {
                ubx_msg_buf[ ubx_msg_idx ] = c;
                ubx_msg_idx++;
                if ( ubx_msg_idx >= ubx_len )
                  ubx_status++;
              } else
                if ( ubx_status == GOT_PAYLOAD ) {
                  if ( c != ck_a )
                    goto error;
                  ubx_status++;
                } else
                  if ( ubx_status == GOT_CHECKSUM1 ) {
                    if ( c != ck_b )
                      goto error;
                    gps_msg_received = TRUE;
                    goto restart;
                  } else {}
//#endif
  return;
error:
restart:
  ubx_status = UNINIT;
  return;
}

ReceiveUart1( parse_ubx )

/* ================= sw/airborne/autopilot/infrared.c ================= */
int16_t ir_roll;
int16_t ir_pitch;

int16_t ir_contrast     = IR_DEFAULT_CONTRAST;
int16_t ir_roll_neutral  = IR_ROLL_NEUTRAL_DEFAULT;
int16_t ir_pitch_neutral = IR_PITCH_NEUTRAL_DEFAULT;

#define RadOfIrFromConstrast(c) ir_rad_of_ir = IR_RAD_OF_IR_CONTRAST / c;

//float ir_rad_of_ir = IR_RAD_OF_IR_CONTRAST / IR_DEFAULT_CONTRAST;
float ir_rad_of_ir = 0.00375f; /* changed: f */


static struct adc_buf buf_ir1;
static struct adc_buf buf_ir2;

void ir_init( void )
{
  RadOfIrFromConstrast( IR_DEFAULT_CONTRAST );
  adc_buf_channel( ADC_CHANNEL_IR1, &buf_ir1 );
  adc_buf_channel( ADC_CHANNEL_IR2, &buf_ir2 );
}

void ir_update( void )
{
  int16_t x1_mean = buf_ir1.sum / AV_NB_SAMPLE;
  int16_t x2_mean = buf_ir2.sum / AV_NB_SAMPLE;
  ir_roll = IR_RollOfIrs( x1_mean, x2_mean ) - ir_roll_neutral;
  ir_pitch = IR_PitchOfIrs( x1_mean, x2_mean ) - ir_pitch_neutral;
}

void ir_gain_calib( void )      // Plane nose down
{
  /* plane nose down -> negativ value */
  ir_contrast = - ir_pitch;
  RadOfIrFromConstrast( ir_contrast );
}

/* ================= sw/airborne/autopilot/estimator.c ================= */
/* position in meters */
float estimator_x;
float estimator_y;
float estimator_z;

/* attitude in radian */
float estimator_phi;
float estimator_psi;
float estimator_theta;

/* speed in meters per second */
float estimator_x_dot;
float estimator_y_dot;
float estimator_z_dot;

/* rotational speed in radians per second */
float estimator_phi_dot;
float estimator_psi_dot;
float estimator_theta_dot;

/* flight time in seconds */
uint16_t estimator_flight_time;
/* flight time in seconds */
float estimator_t;

/* horizontal speed in module and dir */
float estimator_hspeed_mod;
float estimator_hspeed_dir;

float estimator_rad_of_ir, estimator_ir, estimator_rad;

#define EstimatorSetPos(x, y, z) { estimator_x = x; estimator_y = y; estimator_z = z; }
#define EstimatorSetAtt(phi, psi, theta) { estimator_phi = phi; estimator_psi = psi; estimator_theta = theta; }

#define EstimatorSetSpeedPol(vhmod, vhdir, vz) { \
  estimator_hspeed_mod = vhmod; \
  estimator_hspeed_dir = vhdir; \
  estimator_z_dot = vz; \
}

#define EstimatorSetRotSpeed(phi_dot, psi_dot, theta_dot) { \
  estimator_phi_dot = phi_dot; \
  estimator_psi_dot = psi_dot; \
  estimator_theta_dot = theta_dot; \
}

void estimator_init( void )
{

  EstimatorSetPos ( 0., 0., 0. );

  EstimatorSetAtt ( 0., 0., 0 );

  EstimatorSetSpeedPol ( 0., 0., 0. );

  EstimatorSetRotSpeed ( 0., 0., 0. );

  estimator_flight_time = 0;

  estimator_rad_of_ir = ir_rad_of_ir;
}

#define EstimatorIrGainIsCorrect() (TRUE)

void estimator_update_state_infrared( void )
{
  float rad_of_ir = ( ir_estim_mode == IR_ESTIM_MODE_ON &&
                      EstimatorIrGainIsCorrect() ) ?
                    estimator_rad_of_ir : ir_rad_of_ir;
  estimator_phi  = rad_of_ir * ir_roll;

  estimator_theta = rad_of_ir * ir_pitch;
}

#define INIT_WEIGHT 100.f /* changed: f */
#define RHO 0.999f /* changed: f */

#define g 9.81f /* changed: f */


void estimator_update_ir_estim( void )
{
  static float last_hspeed_dir;
  static float last_t;
  static bool_t initialized = FALSE;
  static float sum_xy, sum_xx;
  float absphi;
  float init_ir2;

  if ( initialized ) {
    float dt = gps_ftow - last_t;
    if ( dt > 0.1f ) { // Against division by zero /* changed: f */
      float phi = ( estimator_hspeed_dir - last_hspeed_dir );
      //NORM_RAD_ANGLE(phi);
      _Pragma( "loopbounds min 0 max 1" )
      while ( phi > M_PI ) phi -= 2 * M_PI;
      _Pragma( "loopbounds min 0 max 1" )
      while ( phi < -M_PI ) phi += 2 * M_PI;
      phi = phi / dt * NOMINAL_AIRSPEED / g; /* tan linearized */
      //NORM_RAD_ANGLE(phi);
      _Pragma( "loopbounds min 0 max 1" )
      while ( phi > M_PI ) phi -= 2 * M_PI;
      _Pragma( "loopbounds min 0 max 1" )
      while ( phi < -M_PI ) phi += 2 * M_PI;
      estimator_ir = ( float )ir_roll;
      estimator_rad = phi;
      absphi = fabs( phi );
      if ( absphi < 1.0f && absphi > 0.05f && ( - ir_contrast / 2 < ir_roll && /* changed: f */
                                              ir_roll < ir_contrast / 2 ) ) {
        sum_xy = estimator_rad * estimator_ir + RHO * sum_xy;
        sum_xx = estimator_ir * estimator_ir + RHO * sum_xx;
        #if defined IR_RAD_OF_IR_MIN_VALUE & defined IR_RAD_OF_IR_MAX_VALUE
        float result = sum_xy / sum_xx;
        if ( result < IR_RAD_OF_IR_MIN_VALUE )
          estimator_rad_of_ir = IR_RAD_OF_IR_MIN_VALUE;
        else
          if ( result > IR_RAD_OF_IR_MAX_VALUE )
            estimator_rad_of_ir = IR_RAD_OF_IR_MAX_VALUE;
          else
            estimator_rad_of_ir = result;
        #else
        estimator_rad_of_ir = sum_xy / sum_xx;
        #endif
      }
    }
  } else {
    initialized = TRUE;
    init_ir2 = ir_contrast;
    init_ir2 = init_ir2 * init_ir2;
    sum_xy = INIT_WEIGHT * estimator_rad_of_ir * init_ir2;
    sum_xx = INIT_WEIGHT * init_ir2;
  }

  last_hspeed_dir = estimator_hspeed_dir;
  last_t = gps_ftow;
}
#undef g /* changed: g is a macro only here */


void estimator_update_state_gps( void )
{
  if ( GPS_FIX_VALID( gps_mode ) ) {
    EstimatorSetPos( gps_east, gps_north, gps_falt );
    EstimatorSetSpeedPol( gps_fspeed, gps_fcourse, gps_fclimb );

    if ( estimator_flight_time )
      estimator_update_ir_estim();
  }
}

void estimator_propagate_state( void )
{

}

/* ================= sw/airborne/autopilot/nav.c (and flight_plan.h's auto_nav) ================= */
extern float desired_course, nav_desired_roll, pre_climb, desired_climb;

uint8_t nav_stage, nav_block;
uint8_t excpt_stage; /*To save the current stage when an exception is raised */
static float last_x, last_y;
static uint8_t last_wp;
float rc_pitch;
uint16_t stage_time, block_time;
float stage_time_ds;

#define RcRoll(travel) (from_fbw.channels[ RADIO_ROLL ]* (float)travel /(float)MAX_PPRZ)

#define RcEvent1() CheckEvent(rc_event_1)
#define RcEvent2() CheckEvent(rc_event_2)
#define Block(x) case x: nav_block=x;
#define InitBlock() { nav_stage = 0; block_time = 0; InitStage(); }
#define NextBlock() { nav_block++; InitBlock(); }
#define GotoBlock(b) { nav_block=b; InitBlock(); }

#define Stage(s) case s: nav_stage=s;
#define InitStage() { last_x = estimator_x; last_y = estimator_y; stage_time = 0; stage_time_ds = 0.0; return; }
#define NextStage() { nav_stage++; InitStage() }
#define NextStageFrom(wp) { last_wp = wp; NextStage() }
#define GotoStage(s) { nav_stage = s; InitStage() }

#define Label(x) label_ ## x:
#define Goto(x) { goto label_ ## x; }

#define Exception(x) { excpt_stage = nav_stage; goto label_ ## x; }
#define ReturnFromException(_) { GotoStage(excpt_stage) }

static bool_t approaching( uint8_t );
static inline void fly_to_xy( float x, float y );
static void fly_to( uint8_t wp );
static void route_to( uint8_t last_wp, uint8_t wp );

#define MIN_DX ((int16_t)(MAX_PPRZ * 0.05))

#define DegOfRad(x) ((x) / M_PI * 180.f) /* changed: f */
#define RadOfDeg(x) ((x)/180.f * M_PI) /* changed: f */
#define NormCourse(x) { _Pragma("loopbound min 0 max 0") while (x < 0) x += 360; _Pragma("loopbound min 0 max 0") while (x >= 360) x -= 360;}

static float qdr; /* Degrees from 0 to 360 */

#define CircleXY(x,y,radius) { float alpha = atan2(estimator_y - y, estimator_x - x);float alpha_carrot = alpha + CARROT / (-radius * estimator_hspeed_mod); fly_to_xy(x+cos(alpha_carrot)*fabs(radius),y+sin(alpha_carrot)*fabs(radius)); qdr = DegOfRad(M_PI/2 - alpha_carrot); NormCourse(qdr);}

#define MAX_DIST_CARROT 250.f /* changed: f */
#define MIN_HEIGHT_CARROT 50.f /* changed: f */
#define MAX_HEIGHT_CARROT 150.f /* changed: f */

#define Circle(wp, radius) CircleXY(waypoints[ wp ].x, waypoints[ wp ].y, radius)

#define And(x, y) ((x) && (y))
#define Or(x, y) ((x) || (y))
#define Qdr(x) (Min(x, 350) < qdr && qdr < x+10)

extern float desired_altitude, nav_pitch, desired_x, desired_y;
extern uint16_t nav_desired_gaz;
extern struct point waypoints[];

static inline void auto_nav( void )
{
  if ( nav_block == 0 ) {
    // init

    if ( nav_stage == 0 ) {
      Label( while_1 )
      nav_stage = 0;
      if ( ! ( !( estimator_flight_time ) ) ) Goto( endwhile_2 )
        else NextStage();
    } else
      if ( nav_stage == 1 ) {
        Goto( while_1 )
      } else
        if ( nav_stage == 2 ) {
          Label( endwhile_2 )
          nav_stage = 2;
          if ( ( estimator_flight_time > 8 ) ) NextStage() else {
              desired_course = RadOfDeg( QFU );
              auto_pitch = FALSE;
              nav_pitch = 0.150000f; /* changed: f */
              vertical_mode = VERTICAL_MODE_AUTO_GAZ;
              nav_desired_gaz = TRIM_UPPRZ( 0.800000f * MAX_PPRZ ); /* changed: f */
            }
          return;
        } else
          if ( nav_stage == 3 ) {
            nav_stage = 3;
            if ( ( estimator_z > SECURITY_ALT ) ) NextStage() else {
                desired_course = RadOfDeg( QFU );
                auto_pitch = FALSE;
                nav_pitch = 0.000000;
                vertical_mode = VERTICAL_MODE_AUTO_CLIMB;
                desired_climb = 8.000000;
              }
            return;
          } else
            if ( nav_stage == 4 )
              NextBlock()
              else { }
  } else
    if ( nav_block == 1 ) { // two
      nav_block = 1;
      if RcEvent1() {
        GotoBlock( 2 )
      }
      if ( nav_stage == 0 ) {
        Label( while_3 )
        if ( ! ( TRUE ) ) Goto( endwhile_4 ) else NextStage();
      } else
        if ( nav_stage == 1 ) {
          nav_stage = 1;
          if ( approaching( 1 ) ) NextStageFrom( 1 ) else {
              fly_to( 1 );
              auto_pitch = FALSE;
              nav_pitch = 0.000000;
              vertical_mode = VERTICAL_MODE_AUTO_ALT;
              desired_altitude = waypoints[ 1 ].a;
              pre_climb = 0.;
            }
          return;
        } else
          if ( nav_stage == 2 ) {
            nav_stage = 2;
            if ( approaching( 4 ) ) NextStageFrom( 4 ) else {
                fly_to( 4 );
                auto_pitch = FALSE;
                nav_pitch = 0.000000;
                vertical_mode = VERTICAL_MODE_AUTO_ALT;
                desired_altitude = waypoints[ 4 ].a;
                pre_climb = 0.;
              }
            return;
          } else
            if ( nav_stage == 3 ) {
              nav_stage = 3;
              Goto( while_3 )
            } else
              if ( nav_stage == 4 ) {
                Label( endwhile_4 )
                nav_stage = 4;
                NextBlock()
              } else { }
    } else
      if ( nav_block == 2 ) { // height
        nav_block = 2;
        if RcEvent1() {
          GotoBlock( 3 )
        }

        if ( nav_stage == 0 ) {
          Label( while_5 )
          nav_stage = 0;
          if ( ! ( TRUE ) ) Goto( endwhile_6 ) else NextStage();
        } else
          if ( nav_stage == 1 ) {
            nav_stage = 1;
            if ( approaching( 6 ) ) NextStageFrom( 6 ) else {
                fly_to( 6 );
                auto_pitch = FALSE;
                nav_pitch = 0.000000;
                vertical_mode = VERTICAL_MODE_AUTO_ALT;
                desired_altitude = waypoints[ 6 ].a;
                pre_climb = 0.;
              }
            return;
          } else
            if ( nav_stage == 2 ) {
              nav_stage = 2;
              if ( approaching( 1 ) ) NextStageFrom( 1 ) else {
                  fly_to( 1 );
                  auto_pitch = FALSE;
                  nav_pitch = 0.000000;
                  vertical_mode = VERTICAL_MODE_AUTO_ALT;
                  desired_altitude = waypoints[ 1 ].a;
                  pre_climb = 0.;
                }
              return;
            } else
              if ( nav_stage == 3 ) {
                nav_stage = 3;
                if ( approaching( 2 ) ) NextStageFrom( 2 ) else {
                    route_to( last_wp, 2 );
                    auto_pitch = FALSE;
                    nav_pitch = 0.000000;
                    vertical_mode = VERTICAL_MODE_AUTO_ALT;
                    desired_altitude = waypoints[ 2 ].a;
                    pre_climb = 0.;
                  }
                return;
              } else
                if ( nav_stage == 4 ) {
                  nav_stage = 4;
                  if ( approaching( 3 ) ) NextStageFrom( 3 ) else {
                      fly_to( 3 );
                      auto_pitch = FALSE;
                      nav_pitch = 0.000000;
                      vertical_mode = VERTICAL_MODE_AUTO_ALT;
                      desired_altitude = waypoints[ 3 ].a;
                      pre_climb = 0.;
                    }
                  return;
                } else
                  if ( nav_stage == 5 ) {
                    nav_stage = 5;
                    if ( approaching( 4 ) ) NextStageFrom( 4 ) else {
                        fly_to( 4 );
                        auto_pitch = FALSE;
                        nav_pitch = 0.000000;
                        vertical_mode = VERTICAL_MODE_AUTO_ALT;
                        desired_altitude = waypoints[ 4 ].a;
                        pre_climb = 0.;
                      }
                    return;
                  } else
                    if ( nav_stage == 6 ) {
                      nav_stage = 6;
                      if ( approaching( 5 ) ) NextStageFrom( 5 ) else {
                          route_to( last_wp, 5 );
                          auto_pitch = FALSE;
                          nav_pitch = 0.000000;
                          vertical_mode = VERTICAL_MODE_AUTO_ALT;
                          desired_altitude = waypoints[ 5 ].a;
                          pre_climb = 0.;
                        }
                      return;
                    } else
                      if ( nav_stage == 7 ) {
                        nav_stage = 7;
                        Goto( while_5 )
                      }

                      else
                        if ( nav_stage == 8 ) {
                          Label( endwhile_6 )
                          nav_stage = 8;
                          NextBlock();
                        } else { }
      } else
        if ( nav_block == 3 ) { // xyz
          nav_block = 3;
          if RcEvent1() {
            GotoBlock( 4 )
          }
          if ( nav_stage == 0 ) {
            nav_stage = 0;
            //Goto3D(50)
            {
              static float carrot_x, carrot_y;
              int16_t pitch;
              int16_t roll;
              if ( pprz_mode == PPRZ_MODE_AUTO2 ) {
                int16_t yaw = from_fbw.channels[ RADIO_YAW ];
                if ( yaw > MIN_DX || yaw < -MIN_DX ) {
                  carrot_x += FLOAT_OF_PPRZ( yaw, 0, -20.f ); /* changed: f */
                  carrot_x = Min( carrot_x, MAX_DIST_CARROT );
                  carrot_x = Max( carrot_x, -MAX_DIST_CARROT );
                }
                pitch = from_fbw.channels[ RADIO_PITCH ];
                if ( pitch > MIN_DX || pitch < -MIN_DX ) {
                  carrot_y += FLOAT_OF_PPRZ( pitch, 0, -20.f ); /* changed: f */
                  carrot_y = Min( carrot_y,
                                  MAX_DIST_CARROT );
                  carrot_y = Max( carrot_y, -MAX_DIST_CARROT );
                }
                vertical_mode = VERTICAL_MODE_AUTO_ALT;
                roll =  from_fbw.channels[ RADIO_ROLL ];
                if ( roll > MIN_DX || roll < -MIN_DX ) {
                  desired_altitude += FLOAT_OF_PPRZ( roll, 0, -1.0f ); /* changed: f */
                  desired_altitude = Max( desired_altitude, MIN_HEIGHT_CARROT + GROUND_ALT );
                  desired_altitude = Min( desired_altitude, MAX_HEIGHT_CARROT + GROUND_ALT );
                }
              }
              {
                float alpha = atan2( estimator_y - carrot_y, estimator_x - carrot_x );
                float alpha_carrot = alpha + CARROT / ( -50 * estimator_hspeed_mod );
                fly_to_xy( carrot_x + cos( alpha_carrot )*fabs( 50 ),
                           carrot_y + sin( alpha_carrot )*fabs( 50 ) );
                qdr = DegOfRad( M_PI / 2 - alpha_carrot );
                {
                  _Pragma( "loopbounds min 0 max 1" )
                  while ( qdr < 0 ) qdr += 360;
                  _Pragma( "loopbounds min 0 max 1" )
                  while ( qdr >= 360 ) qdr -= 360;
                }
              }
            }

            return;
          } else
            if ( nav_stage == 1 ) {
              nav_stage = 1;
              NextBlock()
            } else { }
        } else
          if ( nav_block == 4 ) {
            nav_block = 4;
            if RcEvent1() {
              GotoBlock( 5 )
            }
            if ( nav_stage == 0 ) {
              nav_stage = 0;
              auto_pitch = FALSE;
              nav_pitch = 0.000000;
              vertical_mode = VERTICAL_MODE_AUTO_ALT;
              desired_altitude = waypoints[ 0 ].a;
              pre_climb = 0.;
              Circle( 0, 150 );
              return;
            } else
              if ( nav_stage == 1 ) {
                nav_stage = 1;
                NextBlock()
              } else {}
          } else
            if ( nav_block == 5 ) {
              nav_block = 5;
              if RcEvent1() {
                GotoBlock( 1 )
              }
              if ( nav_stage == 0 ) {
                Label( while_7 )
                nav_stage = 0;
                if ( ! ( TRUE ) ) Goto( endwhile_8 ) else NextStage();
              }

              else
                if ( nav_stage == 1 ) {
                  nav_stage = 1;
                  auto_pitch = FALSE;
                  nav_pitch = 0.000000;
                  vertical_mode = VERTICAL_MODE_AUTO_ALT;
                  desired_altitude = waypoints[ 1 ].a;
                  pre_climb = 0.;
                  Circle( 1, 100 );
                  if ( Qdr( 0 ) ) NextStage();
                  return;
                } else
                  if ( nav_stage == 2 ) {
                    nav_stage = 2;
                    auto_pitch = FALSE;
                    nav_pitch = 0.000000;
                    vertical_mode = VERTICAL_MODE_AUTO_ALT;
                    desired_altitude = waypoints[ 4 ].a;
                    pre_climb = 0.;
                    Circle( 4, 100 );
                    if ( Qdr( 180 ) ) NextStage();
                    return;
                  } else
                    if ( nav_stage == 3 ) {
                      nav_stage = 3;
                      Goto( while_7 )
                    } else
                      if ( nav_stage == 4 ) {
                        Label( endwhile_8 )
                        nav_stage = 4;
                        NextBlock()
                      } else { }
            } else { }

//#endif
}


#define MIN_DIST2_WP (15.f*15.f) /* changed: f */

#define DISTANCE2(p1_x, p1_y, p2) ((p1_x-p2.x)*(p1_x-p2.x)+(p1_y-p2.y)*(p1_y-p2.y))

const int32_t nav_east0 = NAV_UTM_EAST0;
const int32_t nav_north0 = NAV_UTM_NORTH0;

float desired_altitude = GROUND_ALT + MIN_HEIGHT_CARROT;
float desired_x, desired_y;
uint16_t nav_desired_gaz;
float nav_pitch = NAV_PITCH;
float nav_desired_roll;

float dist2_to_wp, dist2_to_home;
bool_t too_far_from_home;
const uint8_t nb_waypoint = NB_WAYPOINT;

struct point waypoints[ NB_WAYPOINT + 1 ] = WAYPOINTS

      static float carrot;
static bool_t approaching( uint8_t wp )
{
  float pw_x = waypoints[ wp ].x - estimator_x;
  float pw_y = waypoints[ wp ].y - estimator_y;
  float scal_prod;//changes for PowerPc Fev-06

  dist2_to_wp = pw_x * pw_x + pw_y * pw_y;
  carrot = CARROT * estimator_hspeed_mod;
  carrot = ( carrot < 40 ? 40 : carrot );
  if ( dist2_to_wp < carrot * carrot )
    return TRUE;

  scal_prod = ( waypoints[ wp ].x - last_x ) * pw_x + ( waypoints[ wp ].y - last_y ) *
              pw_y;

  return ( scal_prod < 0 );
}

static inline void fly_to_xy( float x, float y )
{
  desired_x = x;
  desired_y = y;
  desired_course = M_PI / 2.f - atan2( y - estimator_y, x - estimator_x ); /* changed: f */
}

static void fly_to( uint8_t wp )
{
  fly_to_xy( waypoints[ wp ].x, waypoints[ wp ].y );
}

static float alpha, leg;
static void route_to( uint8_t _last_wp, uint8_t wp )
{
  float last_wp_x = waypoints[ _last_wp ].x;
  float last_wp_y = waypoints[ _last_wp ].y;
  float leg_x = waypoints[ wp ].x - last_wp_x;
  float leg_y = waypoints[ wp ].y - last_wp_y;
  float leg2 = leg_x * leg_x + leg_y * leg_y;
  alpha = ( ( estimator_x - last_wp_x ) * leg_x + ( estimator_y - last_wp_y ) *
            leg_y ) / leg2;
  alpha = Max( alpha, 0.f ); /* changed: f */
  leg = sqrt( leg2 );
  alpha += Max( carrot / leg, 0.f ); /* carrot computed in approaching() */ /* changed: f */
  alpha = Min( 1.f, alpha ); /* changed: f */
  fly_to_xy( last_wp_x + alpha * leg_x, last_wp_y + alpha * leg_y );
}

static inline void compute_dist2_to_home( void )
{
  float ph_x = waypoints[ WP_HOME ].x - estimator_x;
  float ph_y = waypoints[ WP_HOME ].y - estimator_y;
  dist2_to_home = ph_x * ph_x + ph_y * ph_y;
  too_far_from_home = dist2_to_home > ( MAX_DIST_FROM_HOME * MAX_DIST_FROM_HOME );
}

void nav_home( void )
{
  //Circle(WP_HOME, 50); /* FIXME: radius should be defined elsewhere */
  {
    float alpha = atan2( estimator_y - waypoints[ WP_HOME ].y,
                         estimator_x - waypoints[ WP_HOME ].x );
    float alpha_carrot = alpha + CARROT / ( -50 * estimator_hspeed_mod );
    fly_to_xy( waypoints[ WP_HOME ].x + cos( alpha_carrot )*fabs( 50 ),
               waypoints[ WP_HOME ].y + sin( alpha_carrot )*fabs( 50 ) );
    qdr = DegOfRad( M_PI / 2 - alpha_carrot );
    {
      _Pragma( "loopbounds min 0 max 2" )
      while ( qdr < 0 ) qdr += 360;
      _Pragma( "loopbounds min 0 max 2" )
      while ( qdr >= 360 ) qdr -= 360;
    }
  }

  nav_pitch = 0.; /* Nominal speed */
  vertical_mode = VERTICAL_MODE_AUTO_ALT;
  desired_altitude = GROUND_ALT + 50;
  compute_dist2_to_home();
  dist2_to_wp = dist2_to_home;
}

void nav_update( void )
{
  compute_dist2_to_home();

  auto_nav();
}


void nav_init( void )
{
  nav_block = 0;
  nav_stage = 0;
}

/* ================= sw/airborne/autopilot/pid.c ================= */
float desired_roll = 0.;
float desired_pitch = 0.;
int16_t desired_gaz, desired_aileron, desired_elevator;
float roll_pgain = ROLL_PGAIN;
float pitch_pgain = PITCH_PGAIN;
float pitch_of_roll = PITCH_OF_ROLL;

float pitch_of_vz_pgain = CLIMB_PITCH_OF_VZ_PGAIN;
float pitch_of_vz = 0.;


/** \brief Computes ::desired_aileron and ::desired_elevator from attitude estimation and expected attitude. */
void roll_pitch_pid_run( void )
{
  float err =  estimator_phi - desired_roll;
  desired_aileron = TRIM_PPRZ( roll_pgain * err );
  if ( pitch_of_roll < 0.f ) /* changed: f */
    pitch_of_roll = 0.;
  err = -( estimator_theta - desired_pitch - pitch_of_roll * fabs(
             estimator_phi ) );
  desired_elevator = TRIM_PPRZ( pitch_pgain * err );
}

float course_pgain = COURSE_PGAIN;
float desired_course = 0.;
float max_roll = MAX_ROLL;

void course_pid_run( void )
{
  float err = estimator_hspeed_dir - desired_course;
  //NORM_RAD_ANGLE(err);
  _Pragma( "loopbound min 0 max 1" )
  while ( err > M_PI ) err -= 2 * M_PI;
  _Pragma( "loopbound min 0 max 1" )
  while ( err < -M_PI ) err += 2 * M_PI;
  nav_desired_roll = course_pgain * err; //  * fspeed / AIR_SPEED;
  if ( nav_desired_roll > max_roll )
    nav_desired_roll = max_roll;
  else
    if ( nav_desired_roll < -max_roll )
      nav_desired_roll = -max_roll;
}

const float climb_pgain   = CLIMB_PGAIN;
const float climb_igain   =  CLIMB_IGAIN;
float desired_climb = 0., pre_climb = 0.;
static const float level_gaz = CLIMB_LEVEL_GAZ;
float climb_sum_err  = 0;

float climb_pitch_pgain = CLIMB_PITCH_PGAIN;
float climb_pitch_igain = CLIMB_PITCH_IGAIN;
float climb_pitch_sum_err = 0.;
float max_pitch = MAX_PITCH;
float min_pitch = MIN_PITCH;


#define MAX_CLIMB_SUM_ERR 100
#define MAX_PITCH_CLIMB_SUM_ERR 100

/** \brief Computes desired_gaz and desired_pitch from desired_climb */
void climb_pid_run ( void )
{
  float err  = estimator_z_dot - desired_climb;
  float fgaz;
  if ( auto_pitch ) { /* gaz constant */
    desired_gaz = nav_desired_gaz;
    desired_pitch = climb_pitch_pgain * ( err + climb_pitch_igain *
                                          climb_pitch_sum_err );
    if ( desired_pitch > max_pitch )
      desired_pitch = max_pitch;
    if ( desired_pitch < min_pitch )
      desired_pitch = min_pitch;
    climb_pitch_sum_err += err;
    if ( climb_pitch_sum_err > MAX_PITCH_CLIMB_SUM_ERR )
      climb_pitch_sum_err = MAX_PITCH_CLIMB_SUM_ERR;
    if ( climb_pitch_sum_err < - MAX_PITCH_CLIMB_SUM_ERR )
      climb_pitch_sum_err = - MAX_PITCH_CLIMB_SUM_ERR;
  } else { /* pitch almost constant */
    /* pitch offset for climb */
    pitch_of_vz = ( desired_climb > 0 ) ? desired_climb * pitch_of_vz_pgain : 0.f; /* changed: f */
    fgaz = climb_pgain * ( err + climb_igain * climb_sum_err ) + CLIMB_LEVEL_GAZ +
           CLIMB_GAZ_OF_CLIMB * desired_climb;
    climb_sum_err += err;
    if ( climb_sum_err > MAX_CLIMB_SUM_ERR ) climb_sum_err = MAX_CLIMB_SUM_ERR;
    if ( climb_sum_err < - MAX_CLIMB_SUM_ERR ) climb_sum_err = - MAX_CLIMB_SUM_ERR;
    desired_gaz = TRIM_UPPRZ( fgaz * MAX_PPRZ );
    desired_pitch = nav_pitch + pitch_of_vz;
  }
}

float altitude_pgain = ALTITUDE_PGAIN;


void altitude_pid_run( void )
{
  float err = estimator_z - desired_altitude;
  desired_climb = pre_climb + altitude_pgain * err;
  if ( desired_climb < -CLIMB_MAX ) desired_climb = -CLIMB_MAX;
  if ( desired_climb > CLIMB_MAX ) desired_climb = CLIMB_MAX;
}

/* ================= sw/airborne/autopilot/if_calib.c and sw/var/include/inflight_calib.h ================= */
#define ParamValInt16(param_init_val, param_travel, cur_pulse, init_pulse) \
(param_init_val + (int16_t)(((float)(cur_pulse - init_pulse)) * param_travel / (float)MAX_PPRZ))

#define ParamValFloat(param_init_val, param_travel, cur_pulse, init_pulse) \
(param_init_val + ((float)(cur_pulse - init_pulse)) * param_travel / (float)MAX_PPRZ)



uint8_t  inflight_calib_mode = IF_CALIB_MODE_NONE;

static int16_t slider1_init, slider2_init;

void inflight_calib( bool_t mode_changed )
{
  if ( pprz_mode == PPRZ_MODE_AUTO1 ) {
    if ( inflight_calib_mode == IF_CALIB_MODE_UP ) {
      static int16_t ir_pitch_neutral_init;
      if ( mode_changed ) {
        ir_pitch_neutral_init = ir_pitch_neutral;
        slider1_init = from_fbw.channels[ RADIO_GAIN1 ];
      }
      ir_pitch_neutral = ParamValInt16( ir_pitch_neutral_init, 60.000000f, /* changed: f */
                                        from_fbw.channels[ RADIO_GAIN1 ], slider1_init );
      slider_1_val = ( float )ir_pitch_neutral;
    }
    if ( inflight_calib_mode == IF_CALIB_MODE_UP ) {
      static int16_t ir_roll_neutral_init;
      if ( mode_changed ) {
        ir_roll_neutral_init = ir_roll_neutral;
        slider2_init = from_fbw.channels[ RADIO_GAIN2 ];
      }
      ir_roll_neutral = ParamValInt16( ir_roll_neutral_init, -60.000000f, /* changed: f */
                                       from_fbw.channels[ RADIO_GAIN2 ], slider2_init );
      slider_2_val = ( float )ir_roll_neutral;
    }
  }
  if ( pprz_mode == PPRZ_MODE_AUTO2 ) {
    if ( inflight_calib_mode == IF_CALIB_MODE_UP ) {
      static float course_pgain_init;
      if ( mode_changed ) {
        course_pgain_init = course_pgain;
        slider1_init = from_fbw.channels[ RADIO_GAIN1 ];
      }
      course_pgain = ParamValFloat( course_pgain_init, 0.100000f, /* changed: f */
                                    from_fbw.channels[ RADIO_GAIN1 ], slider1_init );
      slider_1_val = ( float )course_pgain;
    }
    if ( inflight_calib_mode == IF_CALIB_MODE_UP ) {
      static float max_roll_init;
      if ( mode_changed ) {
        max_roll_init = max_roll;
        slider2_init = from_fbw.channels[ RADIO_GAIN2 ];
      }
      max_roll = ParamValFloat( max_roll_init, -0.200000f, /* changed: f */
                                from_fbw.channels[ RADIO_GAIN2 ], slider2_init );
      slider_2_val = ( float )max_roll;
    }
  }
}

/* ================= sw/airborne/autopilot/main.c ================= */
/** Define minimal speed for takeoff in m/s */
#define MIN_SPEED_FOR_TAKEOFF 5.f /* changed: f */


uint8_t fatal_error_nb = 0;
static const uint16_t version = 1;

/**  in seconds */
static uint16_t cputime = 0;

uint8_t pprz_mode = PPRZ_MODE_MANUAL;
uint8_t vertical_mode = VERTICAL_MODE_MANUAL;
uint8_t lateral_mode = LATERAL_MODE_MANUAL;
uint8_t ir_estim_mode = IR_ESTIM_MODE_ON;
bool_t auto_pitch = FALSE;

bool_t rc_event_1, rc_event_2;

uint8_t vsupply;

static uint8_t  mcu1_status, mcu1_ppm_cpt;

static bool_t low_battery = FALSE;

float slider_1_val, slider_2_val;

bool_t launch = FALSE;
static uint8_t boot = TRUE;
static uint8_t count;


#define NO_CALIB               0  /**< \enum No calibration state */
#define WAITING_CALIB_CONTRAST 1  /**< \enum Waiting calibration contrast state */
#define CALIB_DONE             2  /**< \enum Calibration done state */

/** Maximal delay for calibration */
#define MAX_DELAY_FOR_CALIBRATION 10

static inline void ground_calibrate( void ) /* changed: static */
{
  static uint8_t calib_status = NO_CALIB;
  if ( calib_status == NO_CALIB ) {
    if ( cputime < MAX_DELAY_FOR_CALIBRATION && pprz_mode == PPRZ_MODE_AUTO1 ) {
      calib_status = WAITING_CALIB_CONTRAST;
      DOWNLINK_SEND_CALIB_START();
    }
  } else
    if ( calib_status == WAITING_CALIB_CONTRAST ) {
      if ( STICK_PUSHED( from_fbw.channels[ RADIO_ROLL ] ) ) {
        ir_gain_calib();
        estimator_rad_of_ir = ir_rad_of_ir;
        DOWNLINK_SEND_RAD_OF_IR( &estimator_ir, &estimator_rad, &estimator_rad_of_ir,
                                 &ir_roll_neutral, &ir_pitch_neutral );
        calib_status = CALIB_DONE;
        DOWNLINK_SEND_CALIB_CONTRAST( &ir_contrast );
      }
    } else {}

//#endif
}


static inline uint8_t pprz_mode_update( void ) /* changed: static */
{
  /** We remain in home mode until explicit reset from the RC */
  if ( pprz_mode != PPRZ_MODE_HOME || CheckEvent( rc_event_1 ) )
    ModeUpdate( pprz_mode, PPRZ_MODE_OF_PULSE( from_fbw.channels[ RADIO_MODE ],
                from_fbw.status ) ) /* changed: no ";" before else (upstream does not compile) */

  else
    return FALSE;
}

#ifdef RADIO_LLS
static inline uint8_t ir_estim_mode_update( void ) /* changed: static */
{
  ModeUpdate( ir_estim_mode,
              IR_ESTIM_MODE_OF_PULSE( from_fbw.channels[ RADIO_LLS ] ) );
}
#endif


static inline uint8_t mcu1_status_update( void ) /* changed: static */
{
  uint8_t new_mode = from_fbw.status;
  if ( mcu1_status != new_mode ) {
    bool_t changed = ( ( mcu1_status & MASK_FBW_CHANGED ) !=
                       ( new_mode & MASK_FBW_CHANGED ) );
    mcu1_status = new_mode;
    return changed;
  }
  return FALSE;
}

/** Delay between @@@@@ A FIXER @@@@@ */
#define EVENT_DELAY 20

#define EventUpdate(_cpt, _cond, _event) \
  if (_cond) { \
    if (_cpt < EVENT_DELAY) { \
      _cpt++; \
      if (_cpt == EVENT_DELAY) \
        _event = TRUE; \
    } \
  } else { \
    _cpt = 0; \
    _event = FALSE; \
  }
#define EventPos(_cpt, _channel, _event) \
 EventUpdate(_cpt, (inflight_calib_mode==IF_CALIB_MODE_NONE && from_fbw.channels[ _channel ]>(int)(0.75*MAX_PPRZ)), _event)

#define EventNeg(_cpt, _channel, _event) \
 EventUpdate(_cpt, (inflight_calib_mode==IF_CALIB_MODE_NONE && from_fbw.channels[ _channel ]<(int)(-0.75*MAX_PPRZ)), _event)

static inline void events_update( void )
{
  static uint16_t event1_cpt = 0;
  static uint16_t event2_cpt = 0;
  EventPos( event1_cpt, RADIO_GAIN1, rc_event_1 );
  EventNeg( event2_cpt, RADIO_GAIN1, rc_event_2 );
}


static inline void copy_from_to_fbw ( void ) /* changed: static */
{
  to_fbw.channels[ RADIO_YAW ] = from_fbw.channels[ RADIO_YAW ];
  #ifdef ANTON_T7
  to_fbw.channels[ RADIO_PITCH ] = from_fbw.channels[ RADIO_PITCH ];
  #endif
  to_fbw.status = 0;
}

#define INIT_MSG_NB 2
#define HI_FREQ_PHASE_NB  5

#define PERIODIC_SEND_BAT() DOWNLINK_SEND_BAT(&vsupply, &estimator_flight_time, &low_battery, &block_time, &stage_time)
#define PERIODIC_SEND_DEBUG() DOWNLINK_SEND_DEBUG(&link_fbw_nb_err, &link_fbw_fbw_nb_err, &modem_nb_ovrn, &gps_nb_ovrn, &mcu1_ppm_cpt);
#define PERIODIC_SEND_ATTITUDE() DOWNLINK_SEND_ATTITUDE(&estimator_phi, &estimator_psi, &estimator_theta);
#define PERIODIC_SEND_ADC() DOWNLINK_SEND_ADC(&ir_roll, &ir_pitch);
#define PERIODIC_SEND_STABILISATION() DOWNLINK_SEND_STABILISATION(&roll_pgain, &pitch_pgain);
#define PERIODIC_SEND_CLIMB_PID() DOWNLINK_SEND_CLIMB_PID(&desired_gaz, &desired_climb, &climb_sum_err, &climb_pgain);
#define PERIODIC_SEND_PPRZ_MODE() DOWNLINK_SEND_PPRZ_MODE(&pprz_mode, &vertical_mode, &inflight_calib_mode, &mcu1_status, &ir_estim_mode);
#define PERIODIC_SEND_DESIRED() DOWNLINK_SEND_DESIRED(&desired_roll, &desired_pitch, &desired_x, &desired_y, &desired_altitude);
#define PERIODIC_SEND_PITCH() DOWNLINK_SEND_PITCH(&ir_pitch, &ir_pitch_neutral, &ir_gain);

#define PERIODIC_SEND_NAVIGATION_REF()  DOWNLINK_SEND_NAVIGATION_REF(&utm_east0, &utm_north0);

#ifdef RADIO_CALIB
#define PERIODIC_SEND_SETTINGS() if (inflight_calib_mode != IF_CALIB_MODE_NONE) DOWNLINK_SEND_SETTINGS(&inflight_calib_mode, &slider_1_val, &slider_2_val);
#else
#define PERIODIC_SEND_SETTINGS()
#endif

void send_boot( void )
{
  /** initialisation phase during boot */
  if ( boot ) {
    DOWNLINK_SEND_BOOT( &version );
    DOWNLINK_SEND_RAD_OF_IR( &estimator_ir, &estimator_rad, &estimator_rad_of_ir,
                             &ir_roll_neutral, &ir_pitch_neutral );
    boot = FALSE;
  }
}
void send_attitude( void ) //500ms
{
  if ( !boot ) {
    count++;
    if ( count == 250 ) count = 0;
    if ( count % 5 == 0 )
      PERIODIC_SEND_ATTITUDE();
  }
}

void send_adc( void ) //500ms
{
  if ( !boot ) {
    if ( count % 5 == 1 ) PERIODIC_SEND_ADC();
  }
}
void send_settings( void ) //500ms
{
  if ( !boot ) {
    if ( count % 5 == 2 ) PERIODIC_SEND_SETTINGS();
  }
}
void send_desired( void ) //1000ms
{
  if ( !boot ) {
    if ( count % 10 == 3 ) PERIODIC_SEND_DESIRED();
  }
}
void send_bat( void ) //2000ms
{
  if ( !boot ) {
    if ( count % 20 == 8 ) PERIODIC_SEND_BAT();
  }
}
void send_climb( void ) //2000ms
{
  if ( !boot ) {
    if ( count % 20 == 18 ) PERIODIC_SEND_CLIMB_PID();
  }
}
void send_mode( void ) //5000ms
{
  if ( !boot ) {
    if ( count % 50 == 9 ) PERIODIC_SEND_PPRZ_MODE();
  }
}
void send_debug( void ) //5000ms
{
  if ( !boot ) {
    if ( count % 50 == 29 ) PERIODIC_SEND_DEBUG();
  }
}
void send_nav_ref( void ) //10000ms
{
  if ( !boot ) {
    if ( count % 100 == 49 ) PERIODIC_SEND_NAVIGATION_REF();
  }
}

static inline uint8_t inflight_calib_mode_update ( void ) /* changed: static */
{
  ModeUpdate( inflight_calib_mode,
              IF_CALIB_MODE_OF_PULSE( from_fbw.channels[ RADIO_CALIB ] ) );
}


void _Pragma( "entrypoint" ) radio_control_task( void )
{
  bool_t calib_mode_changed;
  if ( link_fbw_receive_valid ) {
    uint8_t mode_changed = FALSE;
    copy_from_to_fbw();
    if ( ( bit_is_set( from_fbw.status, RADIO_REALLY_LOST ) &&
           ( pprz_mode == PPRZ_MODE_AUTO1 || pprz_mode == PPRZ_MODE_MANUAL ) ) ||
         too_far_from_home ) {
      pprz_mode = PPRZ_MODE_HOME;
      mode_changed = TRUE;
    }
    if ( bit_is_set( from_fbw.status, AVERAGED_CHANNELS_SENT ) ) {
      bool_t pprz_mode_changed = pprz_mode_update();
      mode_changed |= pprz_mode_changed;
      #ifdef RADIO_LLS
      mode_changed |= ir_estim_mode_update();
      #endif
      #ifdef RADIO_CALIB
      calib_mode_changed = inflight_calib_mode_update();
      inflight_calib( calib_mode_changed || pprz_mode_changed );
      mode_changed |= calib_mode_changed;
      #endif
    }
    mode_changed |= mcu1_status_update();
    if ( mode_changed )
      DOWNLINK_SEND_PPRZ_MODE( &pprz_mode, &vertical_mode, &inflight_calib_mode,
                               &mcu1_status, &ir_estim_mode );

    if ( pprz_mode == PPRZ_MODE_AUTO1 ) {
      desired_roll = FLOAT_OF_PPRZ( from_fbw.channels[ RADIO_ROLL ], 0.f, -0.6f ); /* changed: f */
      desired_pitch = FLOAT_OF_PPRZ( from_fbw.channels[ RADIO_PITCH ], 0.f, 0.5f ); /* changed: f */
    } // else asynchronously set by course_pid_run()
    if ( pprz_mode == PPRZ_MODE_MANUAL || pprz_mode == PPRZ_MODE_AUTO1 ) {
      desired_gaz = from_fbw.channels[ RADIO_THROTTLE ];
    }
    // else asynchronously set by climb_pid_run();

    mcu1_ppm_cpt = from_fbw.ppm_cpt;
    vsupply = from_fbw.vsupply;

    events_update();

    if ( !estimator_flight_time ) {
      ground_calibrate();
      if ( pprz_mode == PPRZ_MODE_AUTO2 &&
           from_fbw.channels[ RADIO_THROTTLE ] > GAZ_THRESHOLD_TAKEOFF )
        launch = TRUE;
    }
  }

}

void navigation_update( void )
{

  /* Default to keep compatibility with previous behaviour */
  lateral_mode = LATERAL_MODE_COURSE;
  if ( pprz_mode == PPRZ_MODE_HOME )
    nav_home();
  else
    nav_update();
}

void send_nav_values( void )
{

  DOWNLINK_SEND_NAVIGATION( &nav_block, &nav_stage, &estimator_x, &estimator_y,
                            &desired_course, &dist2_to_wp, &course_pgain, &dist2_to_home );
}

void course_run( void )
{

  if ( pprz_mode == PPRZ_MODE_AUTO2 || pprz_mode == PPRZ_MODE_HOME ) {
    if ( lateral_mode >= LATERAL_MODE_COURSE )
      course_pid_run(); /* aka compute nav_desired_roll */
    desired_roll = nav_desired_roll;
  }
}

void _Pragma( "entrypoint" ) altitude_control_task( void )
{
  if ( pprz_mode == PPRZ_MODE_AUTO2 || pprz_mode == PPRZ_MODE_HOME ) {
    if ( vertical_mode == VERTICAL_MODE_AUTO_ALT )
      altitude_pid_run();
  }
}
void _Pragma( "entrypoint" ) climb_control_task( void )
{
  if ( pprz_mode == PPRZ_MODE_AUTO2 || pprz_mode == PPRZ_MODE_HOME ) {
    if ( vertical_mode >= VERTICAL_MODE_AUTO_CLIMB )
      climb_pid_run();
    if ( vertical_mode == VERTICAL_MODE_AUTO_GAZ )
      desired_gaz = nav_desired_gaz;
    if ( low_battery || ( !estimator_flight_time && !launch ) )
      desired_gaz = 0.;
  }
}
#define PERIOD (256.f * 1024.f / CLOCK / 1000000.f) /* changed: f */

/** Maximum time allowed for low battery level */
#define LOW_BATTERY_DELAY 5

static uint8_t _20Hz   = 0;
static uint8_t _1Hz   = 0;
void stabilisation_task( void );
void periodic_task( void )
{
  static uint8_t _10Hz   = 0;
  static uint8_t _4Hz   = 0;
  static uint8_t t = 0;

  estimator_t += PERIOD;

  _20Hz++;
  if ( _20Hz >= 3 ) _20Hz = 0;
  _10Hz++;
  if ( _10Hz >= 6 ) _10Hz = 0;
  _4Hz++;
  if ( _4Hz >= 15 ) _4Hz = 0;
  _1Hz++;
  if ( _1Hz >= 61 ) _1Hz = 0;

  if ( !_10Hz )
    stage_time_ds = stage_time_ds + .1f; /* changed: f */
  if ( !_1Hz ) {
    if ( estimator_flight_time ) estimator_flight_time++;
    cputime++;
    stage_time_ds = ( int16_t )( stage_time_ds + .5f ); /* changed: f */
    stage_time++;
    block_time++;

    if ( vsupply < LOW_BATTERY ) t++;
    else t = 0;
    low_battery |= ( t >= LOW_BATTERY_DELAY );
  }
  if ( _4Hz == 0 ) {
    estimator_propagate_state();
    /*navigation_task */
    navigation_update();
    send_nav_values();
    course_run();
    /*end navigation*/
    altitude_control_task();
    climb_control_task();
  }

  if ( _20Hz == 0 )
  {}
  else
    if ( _20Hz == 1 ) {
      static uint8_t odd;
      odd++;
      if ( odd & 0x01 ) {
        /*reporting_task()*/
        send_boot();
        send_attitude();
        send_adc();
        send_settings();
        send_desired();
        send_bat();
        send_climb();
        send_mode();
        send_debug();
        send_nav_ref();
      }
    } else
      if ( _20Hz == 2 ) {
        stabilisation_task();
        link_fbw_send();
      } else
        fatal_error_nb++;
//#endif
}

void _Pragma( "entrypoint" ) stabilisation_task( void )
{
  ir_update();
  estimator_update_state_infrared();
  roll_pitch_pid_run(); // Set  desired_aileron & desired_elevator
  to_fbw.channels[ RADIO_THROTTLE ] =
    desired_gaz; // desired_gaz is set upon GPS message reception
  to_fbw.channels[ RADIO_ROLL ] = desired_aileron;
  #ifndef ANTON_T7
  to_fbw.channels[ RADIO_PITCH ] = desired_elevator;
  #endif

  // Code for camera stabilization, FIXME put that elsewhere
  to_fbw.channels[ RADIO_GAIN1 ] = TRIM_PPRZ( MAX_PPRZ / 0.75f * /* changed: f */
                                 ( -estimator_phi ) );
}

void send_gps_pos( void )
{
  gps_msg_received = FALSE;
  if ( gps_pos_available ) {
    DOWNLINK_SEND_GPS( &gps_mode, &gps_utm_east, &gps_utm_north, &gps_fcourse,
                       &gps_falt, &gps_fspeed, &gps_fclimb, &gps_ftow );
    estimator_update_state_gps();
  }
}

void send_radIR( void )
{
  if ( gps_pos_available )
    DOWNLINK_SEND_RAD_OF_IR( &estimator_ir, &estimator_rad, &estimator_rad_of_ir,
                             &ir_roll_neutral, &ir_pitch_neutral );
}

void send_takeOff( void )
{
  if ( gps_pos_available ) {
    if ( !estimator_flight_time &&
         ( estimator_hspeed_mod > MIN_SPEED_FOR_TAKEOFF ) ) {
      estimator_flight_time = 1;
      launch = TRUE; /* Not set in non auto launch */
      DOWNLINK_SEND_TAKEOFF( &cputime );
    }
    gps_pos_available = FALSE;
  }
}

/* ================= sw/airborne/autopilot/mainloop.c ================= */
void ap_init( void ) /* changed: main's initialisation */
{
  uint8_t init_cpt;
  /* init peripherals */
  timer_init();
  modem_init();
  adc_init();
  spi_init();
  link_fbw_init();
  gps_init();
  nav_init();
  ir_init();
  estimator_init();

  /* Wait 0.5s (for modem init ?) */
  init_cpt = 30;
  _Pragma( "loopbound min 31 max 31" )
  while ( init_cpt ) {
    if ( timer_periodic() )
      init_cpt--;
  }
}

void ap_loop( void ) /* changed: one pass of main's loop */
{
    if ( timer_periodic() ) {
      periodic_task();
    }
    if ( gps_msg_received ) {
      /*receive_gps_data_task()*/
      parse_gps_msg();
      send_gps_pos();
      send_radIR();
      send_takeOff();
    }
    if ( link_fbw_receive_complete ) {
      link_fbw_receive_complete = FALSE;
      radio_control_task();
    }
}

/* ================= the simulation (written for this repository) ================= */
#define HASH(h, x) ((h) = (h) * 31u + (uint32_t)(x))
static uint32_t h_dl, h_spi;

/* a triangle wave: 0 up to p and back, period 2p */
static int tri( uint32_t k, int p )
{
  int m = ( int )( k % ( uint32_t )( 2 * p ) );
  return m < p ? m : 2 * p - m;
}

/* the ADC: one sweep of the 8 channels; IR1 and IR2 move */
static uint16_t adc_input_value( uint32_t k, int ch )
{
  if ( ch == ADC_CHANNEL_IR1 ) return 445 + tri( k, 40 );
  if ( ch == ADC_CHANNEL_IR2 ) return 420 + tri( k + 23, 32 );
  return 300 + 37 * ch;
}

static void sim_adc( uint32_t k )
{
  int i;
  for ( i = 0; i < NB_ADC; i++ ) {
    ADCW = adc_input_value( k, ADMUX & 0x7 );
    SIG_ADC();
  }
}

/* the GPS: a 4 Hz sample g every 15 ticks, sent as POSUTM, STATUS and VELNED
   on its first 3 ticks. The aircraft waits at home for 40 samples, then flies
   a circle of radius R (an integer Minsky circle, 1/64 rad per sample, centre
   R west of home) climbing 0.5 m per sample for 150 samples, then 10 m up and
   down every 80 samples. */
#define R_CM 26000
#define G0 40
static int32_t gx = R_CM, gy = 0, ghdg = 0;
static uint8_t ubx[ 64 ];

static void put32( uint8_t *p, uint32_t v )
{
  p[ 0 ] = v; p[ 1 ] = v >> 8; p[ 2 ] = v >> 16; p[ 3 ] = v >> 24;
}

static void sim_gps( uint32_t k )
{
  uint32_t gs = k / 15, type = k % 15, len, i;
  int32_t up = ( int32_t )gs - G0;
  uint8_t a = 0, b = 0, id;
  if ( type > 2 ) return;
  for ( i = 0; i < 64; i++ ) ubx[ i ] = 0;
  if ( type == 0 ) {
    if ( up > 0 ) {
      gx -= gy >> 6;
      gy += gx >> 6;
      ghdg = ( ghdg + 36000000 - 89525 ) % 36000000;
    }
    id = UBX_NAV_POSUTM_ID; len = 18;
    put32( ubx + 6, 100000 + 250 * gs );
    put32( ubx + 10, NAV_UTM_EAST0 * 100 + gx - R_CM );
    put32( ubx + 14, NAV_UTM_NORTH0 * 100 + gy );
    put32( ubx + 18, up < 0 ? 12500 : ( up < 150 ? 12500 + 50 * up : 20000 + 25 * ( tri( up, 80 ) - 40 ) ) );
    ubx[ 22 ] = 32;
  } else if ( type == 1 ) {
    id = UBX_NAV_STATUS_ID; len = 16;
    put32( ubx + 6, 100000 + 250 * gs );
    ubx[ 10 ] = gs < 4 ? 2 : 3;
    ubx[ 11 ] = 0x0d;
    put32( ubx + 14, 30000 );
    put32( ubx + 18, 100000 + 250 * gs );
  } else {
    id = UBX_NAV_VELNED_ID; len = 36;
    put32( ubx + 6, 100000 + 250 * gs );
    put32( ubx + 18, up >= 0 && up < 150 ? -200 : 0 );
    put32( ubx + 22, up >= 0 ? 1625 : 0 );
    put32( ubx + 26, up >= 0 ? 1625 : 0 );
    put32( ubx + 30, up >= 0 ? ghdg : 0 );
    put32( ubx + 34, 50 );
    put32( ubx + 38, 100 );
  }
  ubx[ 0 ] = UBX_SYNC1; ubx[ 1 ] = UBX_SYNC2;
  ubx[ 2 ] = UBX_NAV_ID; ubx[ 3 ] = id; ubx[ 4 ] = len; ubx[ 5 ] = 0;
  for ( i = 2; i < 6 + len; i++ ) {
    a += ubx[ i ];
    b += a;
  }
  ubx[ 6 + len ] = a;
  ubx[ 7 + len ] = type == 1 && gs % 53 == 52 ? b ^ 0x55 : b;
  for ( i = 0; i < 8 + len; i++ ) {
    UDR1 = ubx[ i ];
    SIG_UART1_RECV();
  }
}

/* the fly-by-wire side of the SPI link: a frame of radio channels from a pilot
   script (manual, then auto1 with the ground calibration, then auto2 with a
   take-off; in flight, auto1 for 1024 of every 8192 ticks with the in-flight
   calibration on, and the GAIN1 stick pushed for 100 of every 1024 ticks) */
static uint32_t fbw_frames;
static uint8_t fbw_frame[ FRAME_LENGTH ];

static void sim_fbw_frame( uint32_t k, uint32_t f )
{
  int16_t ch[ RADIO_CTL_NB ];
  uint32_t cyc = k % 8192, i;
  uint8_t x = 0;
  ch[ RADIO_THROTTLE ] = k < 300 ? 0 : ( k < 600 ? 4800 : 9600 );
  ch[ RADIO_ROLL ] = k >= 450 && k < 480 ? -9600 : ( tri( k, 256 ) - 128 ) * 10;
  ch[ RADIO_PITCH ] = ( tri( k + 100, 320 ) - 160 ) * 6;
  ch[ RADIO_YAW ] = ( tri( k + 50, 200 ) - 100 ) * 9;
  ch[ RADIO_MODE ] = k < 300 ? -9600 : ( k < 600 || cyc < 1024 ? 0 : 9600 );
  ch[ RADIO_GAIN1 ] = k >= 1200 && k % 1024 < 100 ? 9600 : 0;
  ch[ RADIO_GAIN2 ] = tri( k, 1000 ) * 4 - 2000;
  ch[ RADIO_LLS ] = k % 16384 < 12000 ? 9600 : -9600;
  ch[ RADIO_CALIB ] = k >= 600 && cyc >= 200 && cyc < 800 ? -9600 : 0;
  for ( i = 0; i < RADIO_CTL_NB; i++ ) {
    fbw_frame[ 2 * i ] = ( uint16_t )ch[ i ] & 0xff;
    fbw_frame[ 2 * i + 1 ] = ( uint16_t )ch[ i ] >> 8;
  }
  fbw_frame[ 18 ] = 40 + ( f & 3 );
  fbw_frame[ 19 ] = _BV( STATUS_RADIO_OK ) | ( f % 5 == 0 ? _BV( AVERAGED_CHANNELS_SENT ) : 0 );
  fbw_frame[ 20 ] = ( f >> 7 ) & 0xff;
  fbw_frame[ 21 ] = 100 + ( k >> 12 ) % 20;
  for ( i = 0; i < FRAME_LENGTH - 1; i++ ) x ^= fbw_frame[ i ];
  fbw_frame[ FRAME_LENGTH - 1 ] = f % 97 == 96 ? x ^ 0xff : x;
}

/* the SPI exchange link_fbw_send started: SIG_SPI then SIG_OUTPUT_COMPARE1A per byte */
static void sim_spi( uint32_t k )
{
  uint32_t i;
  if ( spi_cur_slave != SPI_SLAVE0 ) return;
  sim_fbw_frame( k, fbw_frames++ );
  HASH( h_spi, SPDR );
  for ( i = 0; i < FRAME_LENGTH; i++ ) {
    spi_rx = fbw_frame[ i ];
    SIG_SPI();
    SIG_OUTPUT_COMPARE1A();
    if ( i < FRAME_LENGTH - 1 ) HASH( h_spi, SPDR );
  }
}

/* the modem clock: 80 bits per tick (4800 baud) while its interrupt is on */
static void sim_modem( void )
{
  int i;
  for ( i = 0; i < 80; i++ ) {
    if ( EIMSK & _BV( MODEM_CLK_INT ) ) {
      MODEM_CLK_INT_SIG();
      HASH( h_dl, ( PORTD >> MODEM_TX_DATA ) & 1 );
    }
  }
}

int main( int argc, char **argv )
{
  uint32_t ticks = argc > 1 ? ( uint32_t )atoi( argv[ 1 ] ) : 1, k;
  uint32_t nonfinite = 0, modes[ 4 ] = { 0, 0, 0, 0 }, blocks[ 6 ] = { 0, 0, 0, 0, 0, 0 };
  TIFR |= _BV( TOV2 ); /* Timer2 has overflowed */
  ap_init();
  for ( k = 0; k < ticks; k++ ) {
    TIFR |= _BV( TOV2 ); /* Timer2 overflows: one tick */
    sim_adc( k );
    sim_gps( k );
    ap_loop();
    sim_spi( k );
    sim_modem();
    modes[ pprz_mode & 3 ]++;
    if ( !isfinite( estimator_phi ) || !isfinite( desired_course ) || !isfinite( desired_roll ) || !isfinite( estimator_rad_of_ir ) || !isfinite( desired_x ) || !isfinite( climb_sum_err ) ) nonfinite++;
    if ( nav_block < 6 ) blocks[ nav_block ]++;
  }
  printf( "runs %u downlink %u spi %u\n", ticks, h_dl, h_spi );
  fprintf( stderr, "nonfinite %u\n", nonfinite );
  fprintf( stderr, "modes manual %u auto1 %u auto2 %u home %u\n", modes[ 0 ], modes[ 1 ], modes[ 2 ], modes[ 3 ] );
  fprintf( stderr, "blocks %u %u %u %u %u %u\n", blocks[ 0 ], blocks[ 1 ], blocks[ 2 ], blocks[ 3 ], blocks[ 4 ], blocks[ 5 ] );
  fprintf( stderr, "flight_time %u modem_ovrn %u link_err %u gps_ovrn %u spi_ovrn %u fatal %u calib %d rad_of_ir %g\n",
           estimator_flight_time, modem_nb_ovrn, link_fbw_nb_err, gps_nb_ovrn, spi_nb_ovrn, fatal_error_nb, ir_contrast, estimator_rad_of_ir );
  fprintf( stderr, "pos %g %g %g course %g roll %g gaz %d ail %d elev %d\n", estimator_x, estimator_y, estimator_z,
           desired_course, desired_roll, desired_gaz, desired_aileron, desired_elevator );
  return 0;
}
