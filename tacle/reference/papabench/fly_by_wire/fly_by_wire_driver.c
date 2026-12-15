/* Origin: written for nicolas-abril/bend-benchmarks from TACLeBench's PapaBench
   fly-by-wire (tacle/tacle-bench @ c6a0d73e47, bench/parallel/PapaBench:
   sw/airborne/fly_by_wire/{main,ppm,servo,spi,adc_fbw,uart}.c and their
   headers, sw/airborne/fly_by_wire/{timer,link_autopilot}.h, sw/var/include/
   {airframe,radio}.h and sw/include/std.h), copied into one file. Register
   bit numbers are those of arch/include/avr/arch/iom8.h.
   Changed (each changed line is marked "changed"):
   - one file: the headers' declarations are merged, the .c files follow in
     dependency order, and the hardware registers of the ATmega8 are plain
     variables (PapaBench's README: "they may be simply considered as simple
     memory accesses"); <stdint.h> gives the AVR widths; airframe.h keeps the
     lines the fly-by-wire uses;
   - double is float: every floating constant has an f suffix (avr-gcc's
     double is 32 bits, so this is the arithmetic of the target);
   - main.c's main is split into fbw_init and fbw_loop (one pass of the main
     loop);
   - spi.c's SIG_SPI reads the received byte from spi_rx: on the AVR, SPDR is
     two registers (a write sends, a read gives the byte shifted in), which
     one plain variable cannot be;
   - uart_print_string's argument is cast to const uint8_t *.
   The simulation at the end (written for this repository) drives the program
   on the host: every tick is one Timer2 overflow (1024 * 256 cycles of the
   16 MHz clock, 61 Hz), so timer_periodic is true once per tick, and runs, in
   order, the input-capture interrupt for every edge of the receiver's PPM
   signal that falls in the tick (a frame every 25 ms of 9 pulses from a
   fixed pilot script, with too short and too long pulses and two dropouts),
   one sweep of the ADC interrupt (6 channels), on every third tick the SPI
   exchange with the autopilot (23 bytes, a fixed script with bad checksums
   and a stall), one pass of the main loop, and the servo output-compare
   interrupt for every compare that falls in the tick. It prints the tick
   count, a hash of the servo pulse train (OCR1A after every compare) and a
   hash of every byte sent to the autopilot (h = h * 31 + x, 32 bits). The
   UART is not simulated: it sends only the constant boot banner
   (servo_transmit, its other caller, is unreachable: _20Hz is below 3 when
   fbw_schedule tests it). Build: cc -O2 fly_by_wire_driver.c; run:
   ./a.out TICKS.
   Licence: GPL-2.0-or-later, as PapaBench is:

   Copyright (C) 2003 Pascal Brisset, Antoine Drouin
   Copyright (C) 2002, 2003 Trammell Hudson <hudson@rotomotion.com>
   (ppm, servo, adc_fbw, timer)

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

/* ---- the ATmega8 registers, plain variables (changed) ---- */
static volatile uint8_t TCCR1A, TCCR1B, TCCR2, TCNT2, TIFR, TIMSK;
static volatile uint8_t DDRB, DDRC, DDRD, PORTB, PORTC, PORTD, PINB;
static volatile uint8_t SPCR, SPDR, ADMUX, ADCSRA;
static volatile uint8_t UBRRH, UBRRL, UCSRA, UCSRB, UCSRC, UDR;
static volatile uint16_t TCNT1, TCNT1L, ICR1, OCR1A, ADCW;
static volatile uint8_t spi_rx; /* changed: the byte SPDR has shifted in */
#define ADCSR ADCSRA
#define _BV(bit) (1 << (bit))
#define _SFR_BYTE(sfr) (sfr)
#define bit_is_set(sfr, bit) (_SFR_BYTE(sfr) & _BV(bit))
#define bit_is_clear(sfr, bit) (!(_SFR_BYTE(sfr) & _BV(bit)))
#define TICIE1 5
#define OCIE1A 4
#define TOV2 6
#define OCF1A 4
#define COM1A1 7
#define COM1A0 6
#define FOC1A 3
#define ICNC1 7
#define ICES1 6
#define URSEL 7
#define UCSZ1 2
#define UCSZ0 1
#define PB1 1
#define PB0 0
#define SPIE 7
#define SPE 6
#define RXCIE 7
#define TXCIE 6
#define RXEN 4
#define TXEN 3
#define ADEN 7
#define ADSC 6
#define ADIE 3
#define REFS1 7
#define REFS0 6
#define SIGNAL(signame) void signame (void)
#define SIG_INPUT_CAPTURE1 __vector_5
#define SIG_OUTPUT_COMPARE1A __vector_6
#define SIG_SPI __vector_10
#define SIG_UART_TRANS __vector_13
#define SIG_ADC __vector_14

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

/* ---- sw/var/include/airframe.h (the lines the fly-by-wire uses) ---- */
#define CTL_BRD_V1_2_1 1

#define SERVO_MOTOR_LEFT 3
#define SERVO_MOTOR_LEFT_TRAVEL 0.833333333333f /* changed: f */
#define SERVOS_NEUTRALS_3 1000

#define SERVO_MOTOR_RIGHT 9
#define SERVO_MOTOR_RIGHT_TRAVEL 0.833333333333f /* changed: f */
#define SERVOS_NEUTRALS_9 1000

#define SERVO_AILERON_LEFT 0
#define SERVO_AILERON_LEFT_TRAVEL -0.55f /* changed: f */
#define SERVOS_NEUTRALS_0 1600

#define SERVO_AILERON_RIGHT 2
#define SERVO_AILERON_RIGHT_TRAVEL -0.520833333333f /* changed: f */
#define SERVOS_NEUTRALS_2 1650

#define SERVO_ELEVATOR 6
#define SERVO_ELEVATOR_TRAVEL 0.496666666667f /* changed: f */
#define SERVOS_NEUTRALS_6 1530

#define SERVO_RUDDER 7
#define SERVO_RUDDER_TRAVEL -0.483333333333f /* changed: f */
#define SERVOS_NEUTRALS_7 1450

#define SERVO_MIN_US 1000ul
#define SERVO_MAX_US 2000ul

#define ServoSet(values) { \
  uint16_t servo_value;\
  int16_t _var_roll;\
  servo_value = SERVO_NEUTRAL(SERVO_MOTOR_LEFT) + (int16_t)((2 * values[ RADIO_GAIN1 ])*SERVO_MOTOR_LEFT_TRAVEL);\
  servo_widths[ SERVO_MOTOR_LEFT ] = ChopServo(servo_value);\
\
  servo_value = SERVO_NEUTRAL(SERVO_MOTOR_RIGHT) + (int16_t)((2 * values[ RADIO_THROTTLE ])*SERVO_MOTOR_RIGHT_TRAVEL);\
  servo_widths[ SERVO_MOTOR_RIGHT ] = ChopServo(servo_value);\
\
  servo_value = SERVO_NEUTRAL(SERVO_ELEVATOR) + (int16_t)((values[ RADIO_PITCH ])*SERVO_ELEVATOR_TRAVEL);\
  servo_widths[ SERVO_ELEVATOR ] = ChopServo(servo_value);\
\
  _var_roll = values[ RADIO_ROLL ];\
  servo_value = SERVO_NEUTRAL(SERVO_AILERON_LEFT) + (int16_t)(((_var_roll > 0 ? 1 : AILERON_DIFF) * _var_roll)*SERVO_AILERON_LEFT_TRAVEL);\
  servo_widths[ SERVO_AILERON_LEFT ] = ChopServo(servo_value);\
\
  servo_value = SERVO_NEUTRAL(SERVO_AILERON_RIGHT) + (int16_t)(((_var_roll > 0 ? AILERON_DIFF : 1) * _var_roll)*SERVO_AILERON_RIGHT_TRAVEL);\
  servo_widths[ SERVO_AILERON_RIGHT ] = ChopServo(servo_value);\
\
  servo_value = SERVO_NEUTRAL(SERVO_RUDDER) + (int16_t)((values[ RADIO_YAW ] + values[ RADIO_ROLL ]*COMBI_SWITCH)*SERVO_RUDDER_TRAVEL);\
  servo_widths[ SERVO_RUDDER ] = ChopServo(servo_value);\
\
}
#define AILERON_DIFF 0.66f /* changed: f */
#define COMBI_SWITCH 1.0f /* changed: f */

#define VOLTAGE_ADC_A 0.0175f /* changed: f */
#define VOLTAGE_ADC_B 0.088f /* changed: f */
#define VoltageOfAdc(adc) (VOLTAGE_ADC_A * adc + VOLTAGE_ADC_B)

/* ---- sw/var/include/radio.h ---- */
#define RADIO_NAME "mc3030"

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

#define PPM_MIN_PULSE_WIDTH 850ul*CLOCK
#define PPM_MAX_PULSE_WIDTH 2100ul*CLOCK

#define PPM_SYNC_PULSE (uint8_t)(((uint32_t)(5000ul*CLOCK))/1024ul)

#define LastRadioFromPpm() {\
  static uint8_t avg_cpt = 0; /* Counter for averaging */\
   int16_t tmp_radio;\
  tmp_radio = ppm_pulses[ RADIO_THROTTLE ] - (CLOCK*1000);\
  last_radio[ RADIO_THROTTLE ] = tmp_radio * (MAX_PPRZ / 1 / (float)(CLOCK*(2200-1000)));\
  if (last_radio[ RADIO_THROTTLE ] > MAX_PPRZ) last_radio[ RADIO_THROTTLE ] = MAX_PPRZ;\
 else if (last_radio[ RADIO_THROTTLE ] < 0) last_radio[ RADIO_THROTTLE ] = 0; \
\
  tmp_radio = ppm_pulses[ RADIO_ROLL ] - (CLOCK*1600);\
  last_radio[ RADIO_ROLL ] = tmp_radio * (tmp_radio >=0 ? (MAX_PPRZ/1/(float)(CLOCK*(2200-1600))) : (MIN_PPRZ/1/(float)(CLOCK*(1000-1600))));\
  if (last_radio[ RADIO_ROLL ] > MAX_PPRZ) last_radio[ RADIO_ROLL ] = MAX_PPRZ;\
 else if (last_radio[ RADIO_ROLL ] < MIN_PPRZ) last_radio[ RADIO_ROLL ] = MIN_PPRZ; \
\
  tmp_radio = ppm_pulses[ RADIO_PITCH ] - (CLOCK*1600);\
  last_radio[ RADIO_PITCH ] = tmp_radio * (tmp_radio >=0 ? (MAX_PPRZ/1/(float)(CLOCK*(2200-1600))) : (MIN_PPRZ/1/(float)(CLOCK*(1000-1600))));\
  if (last_radio[ RADIO_PITCH ] > MAX_PPRZ) last_radio[ RADIO_PITCH ] = MAX_PPRZ;\
 else if (last_radio[ RADIO_PITCH ] < MIN_PPRZ) last_radio[ RADIO_PITCH ] = MIN_PPRZ; \
\
  tmp_radio = ppm_pulses[ RADIO_YAW ] - (CLOCK*1600);\
  last_radio[ RADIO_YAW ] = tmp_radio * (tmp_radio >=0 ? (MAX_PPRZ/1/(float)(CLOCK*(2200-1600))) : (MIN_PPRZ/1/(float)(CLOCK*(1000-1600))));\
  if (last_radio[ RADIO_YAW ] > MAX_PPRZ) last_radio[ RADIO_YAW ] = MAX_PPRZ;\
 else if (last_radio[ RADIO_YAW ] < MIN_PPRZ) last_radio[ RADIO_YAW ] = MIN_PPRZ; \
\
  tmp_radio = ppm_pulses[ RADIO_MODE ] - (CLOCK*1600);\
  avg_last_radio[ RADIO_MODE ] += tmp_radio * (tmp_radio >=0 ? (MAX_PPRZ/AVERAGING_PERIOD/(float)(CLOCK*(2200-1600))) : (MIN_PPRZ/AVERAGING_PERIOD/(float)(CLOCK*(1000-1600))));\
  tmp_radio = ppm_pulses[ RADIO_GAIN1 ] - (CLOCK*1600);\
  avg_last_radio[ RADIO_GAIN1 ] += tmp_radio * (tmp_radio >=0 ? (MAX_PPRZ/AVERAGING_PERIOD/(float)(CLOCK*(2200-1600))) : (MIN_PPRZ/AVERAGING_PERIOD/(float)(CLOCK*(1000-1600))));\
  tmp_radio = ppm_pulses[ RADIO_GAIN2 ] - (CLOCK*1600);\
  avg_last_radio[ RADIO_GAIN2 ] += tmp_radio * (tmp_radio >=0 ? (MAX_PPRZ/AVERAGING_PERIOD/(float)(CLOCK*(2200-1600))) : (MIN_PPRZ/AVERAGING_PERIOD/(float)(CLOCK*(1000-1600))));\
  tmp_radio = ppm_pulses[ RADIO_LLS ] - (CLOCK*1600);\
  avg_last_radio[ RADIO_LLS ] += tmp_radio * (tmp_radio >=0 ? (MAX_PPRZ/AVERAGING_PERIOD/(float)(CLOCK*(2200-1600))) : (MIN_PPRZ/AVERAGING_PERIOD/(float)(CLOCK*(1000-1600))));\
  tmp_radio = ppm_pulses[ RADIO_CALIB ] - (CLOCK*1600);\
  avg_last_radio[ RADIO_CALIB ] += tmp_radio * (tmp_radio >=0 ? (MAX_PPRZ/AVERAGING_PERIOD/(float)(CLOCK*(2200-1600))) : (MIN_PPRZ/AVERAGING_PERIOD/(float)(CLOCK*(1000-1600))));\
avg_cpt++;\
  if (avg_cpt == AVERAGING_PERIOD) {\
    avg_cpt = 0;\
    last_radio[ RADIO_MODE ] = avg_last_radio[ RADIO_MODE ];\
    avg_last_radio[ RADIO_MODE ] = 0;\
  if (last_radio[ RADIO_MODE ] > MAX_PPRZ) last_radio[ RADIO_MODE ] = MAX_PPRZ;\
 else if (last_radio[ RADIO_MODE ] < MIN_PPRZ) last_radio[ RADIO_MODE ] = MIN_PPRZ; \
\
    last_radio[ RADIO_GAIN1 ] = avg_last_radio[ RADIO_GAIN1 ];\
    avg_last_radio[ RADIO_GAIN1 ] = 0;\
  if (last_radio[ RADIO_GAIN1 ] > MAX_PPRZ) last_radio[ RADIO_GAIN1 ] = MAX_PPRZ;\
 else if (last_radio[ RADIO_GAIN1 ] < MIN_PPRZ) last_radio[ RADIO_GAIN1 ] = MIN_PPRZ; \
\
    last_radio[ RADIO_GAIN2 ] = avg_last_radio[ RADIO_GAIN2 ];\
    avg_last_radio[ RADIO_GAIN2 ] = 0;\
  if (last_radio[ RADIO_GAIN2 ] > MAX_PPRZ) last_radio[ RADIO_GAIN2 ] = MAX_PPRZ;\
 else if (last_radio[ RADIO_GAIN2 ] < MIN_PPRZ) last_radio[ RADIO_GAIN2 ] = MIN_PPRZ; \
\
    last_radio[ RADIO_LLS ] = avg_last_radio[ RADIO_LLS ];\
    avg_last_radio[ RADIO_LLS ] = 0;\
  if (last_radio[ RADIO_LLS ] > MAX_PPRZ) last_radio[ RADIO_LLS ] = MAX_PPRZ;\
 else if (last_radio[ RADIO_LLS ] < MIN_PPRZ) last_radio[ RADIO_LLS ] = MIN_PPRZ; \
\
    last_radio[ RADIO_CALIB ] = avg_last_radio[ RADIO_CALIB ];\
    avg_last_radio[ RADIO_CALIB ] = 0;\
  if (last_radio[ RADIO_CALIB ] > MAX_PPRZ) last_radio[ RADIO_CALIB ] = MAX_PPRZ;\
 else if (last_radio[ RADIO_CALIB ] < MIN_PPRZ) last_radio[ RADIO_CALIB ] = MIN_PPRZ; \
\
    last_radio_contains_avg_channels = TRUE;\
 }\
}

/* ---- sw/airborne/fly_by_wire/link_autopilot.h ---- */
/*
   System clock in MHz.
*/
#define CLOCK   16

typedef int16_t pprz_t; // type of commands

/* !!!!!!!!!!!!!!!!!!! Value used in gen_airframe.ml !!!!!!!!!!!!!!!!! */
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

void test_ppm_task( void );
void check_mega128_values_task( void );
void send_data_to_autopilot_task( void );
void check_failsafe_task( void );

/* ---- sw/airborne/fly_by_wire/timer.h ---- */
/*
   Enable Timer1 (16-bit) running at Clk/1 for the global system
   clock.  This will be used for computing the servo pulse widths,
   PPM decoding, etc.

   Low frequency periodic tasks will be signaled by timer 2
   running at Clk/1024.  For 16 Mhz clock, this will be every
   16384 microseconds, or 61 Hz.
*/
static inline void
timer_init( void )
{
  /* Timer1 @ Clk/1: System clock, ppm and servos pulses */
  TCCR1A    = 0x00;
  TCCR1B    = 0x01;

  /* Timer2 @ Clk/1024: Periodic clock            */
  TCCR2   = 0x07;
}

/*
   Retrieve the current time from the global clock in Timer1,
   disabling interrupts to avoid stomping on the TEMP register.
   If interrupts are already off, the non_atomic form can be used.
*/
static inline uint16_t
timer_now( void )
{
  return TCNT1;
}

static inline uint16_t
timer_now_non_atomic( void )
{
  return TCNT1L;
}

/*
    Periodic tasks occur when Timer2 overflows.  Check and unset
   the overflow bit.  We cycle through four possible periodic states,
   so each state occurs every 60 Hz.
*/
static inline bool_t
timer_periodic( void )
{
  if ( !bit_is_set( TIFR, TOV2 ) )
    return FALSE;
  TIFR = 1 << TOV2;
  return TRUE;
}

/* ---- sw/airborne/fly_by_wire/uart.h ---- */
void uart_init_tx( void );
void uart_init_rx( void );
void uart_transmit( unsigned char data );
void uart_print_hex ( uint8_t c );
void uart_print_hex16 ( uint16_t c );
void uart_print_string( const uint8_t *s );
void uart_print_float( const float *f );

/* ---- sw/airborne/fly_by_wire/servo.h ---- */
extern void servo_init( void );
extern void servo_set( const pprz_t values[  ] );
extern void servo_set_one( uint8_t servo, uint16_t value_us );
extern void servo_transmit( void );

/* ---- sw/airborne/fly_by_wire/ppm.h ---- */
/**
    Receiver types
*/
#define RXFUTABA 0
#define RXJR     1

#define PPM_RX_TYPE  RXFUTABA

#define PPM_FREQ     40 // 25ms

#define PpmOfUs(x) ((x)*CLOCK)

#define PPM_DDR  DDRB
#define PPM_PORT PORTB
#define PPM_PIN  PB0

/*
   PPM pulses are falling edge clocked on the ICP, which records
   the state of the global clock.  We do not use any noise
   canceling features.

   JR might be rising edge clocked; set that as an option
*/
static inline void
ppm_init( void )
{
  #if   PPM_RX_TYPE == RXFUTABA
  cbi( TCCR1B, ICES1 );
  #elif PPM_RX_TYPE == RXJR
  sbi( TCCR1B, ICES1 );
  #else
# error "ppm.h: Unknown receiver type in PPM_RX_TYPE"
  #endif

  /* No noise cancelation */
  sbi( TCCR1B, ICNC1 );

  /* Set ICP to input, no internal pull up */
  cbi( PPM_DDR, PPM_PIN );

  /* Enable interrupt on input capture */
  sbi( TIMSK, TICIE1 );
}

#define PPM_NB_PULSES RADIO_CTL_NB

extern volatile bool_t  ppm_valid;
extern pprz_t last_radio[ PPM_NB_PULSES ];
extern bool_t last_radio_contains_avg_channels;

#define  MODE_MANUAL   0
#define  MODE_AUTO     1
#define MODE_OF_PPRZ(mode) ((mode) < TRESHOLD_MANUAL_PPRZ ? MODE_MANUAL : MODE_AUTO)

extern void last_radio_from_ppm( void );

/* ---- sw/airborne/fly_by_wire/spi.h ---- */
#define SPI_PORT   PORTB
#define SPI_PIN    PINB
#define SPI_SS_PIN 2

#define SpiIsSelected() (bit_is_clear(SPI_PIN, SPI_SS_PIN))

extern struct inter_mcu_msg from_mega128;
extern struct inter_mcu_msg to_mega128;
extern volatile bool_t mega128_receive_valid;
extern volatile bool_t spi_was_interrupted;

void spi_init( void );
void spi_reset( void );
void fbw_spi_init( void ); /* changed: declared (main.c calls it) */

/* ---- sw/airborne/fly_by_wire/adc_fbw.h ---- */
#define NB_ADC 8

/* Array containing the last measured value */
extern uint16_t   adc_samples[ NB_ADC ];

void adc_init( void );

#define AV_NB_SAMPLE 0x20

struct adc_buf {
  uint16_t sum;
  uint16_t values[ AV_NB_SAMPLE ];
  uint8_t  head;
};

/* Facility to store last values in a circular buffer for a specific
   channel: allocate a (struct adc_buf) and register it with the following
   function */
void adc_buf_channel( uint8_t adc_channel, struct adc_buf *s );

void fbw_adc_init( void );
void fbw_adc_buf_channel( uint8_t adc_channel, struct adc_buf *s );

/* ---- sw/airborne/fly_by_wire/uart.c ---- */
#define TX_BUF_SIZE      256
static uint8_t           tx_head; /* next free in buf */
static volatile uint8_t  tx_tail; /* next char to send */
static uint8_t           tx_buf[ TX_BUF_SIZE ];

/*
   UART Baud rate generation settings:

   With 16.0 MHz clock,UBRR=25  => 38400 baud

*/
void uart_init_tx( void )
{
  #ifndef WCET_ANALYSIS
  /* Baudrate is 38.4k */
  UBRRH = 0;
  UBRRL = 25;
  /* single speed */
  UCSRA = 0;
  /* Enable transmitter */
  UCSRB = _BV( TXEN );
  /* Set frame format: 8data, 1stop bit */
  UCSRC = _BV( URSEL ) | _BV( UCSZ1 ) | _BV( UCSZ0 );
  #endif
}

void uart_init_rx()
{
  #ifndef WCET_ANALYSIS
  /* Enable receiver               */
  UCSRB |= _BV( RXEN );
  /* Enable uart receive interrupt */
  sbi( UCSRB, RXCIE );
  #endif
}

void uart_transmit( unsigned char data )
{
  #ifndef WCET_ANALYSIS
  if ( UCSRB & _BV( TXCIE ) ) {
    /* we are waiting for the last char to be sent : buffering */
    if ( tx_tail == tx_head + 1 ) { /* BUF_SIZE = 256 */
      /* Buffer is full (almost, but tx_head = tx_tail means "empty" */
      return;
    }
    tx_buf[ tx_head ] = data;
    tx_head++; /* BUF_SIZE = 256 */
  } else { /* Channel is free: just send */
    UDR = data;
    sbi( UCSRB, TXCIE );
  }
  #endif
}

void uart_print_hex ( uint8_t c )
{
  #ifndef WCET_ANALYSIS
  const uint8_t hex[ 16 ] = { '0', '1', '2', '3', '4', '5', '6', '7',
                            '8', '9', 'A', 'B', 'C', 'D', 'E', 'F'
                          };
  uint8_t high = ( c & 0xF0 ) >> 4;
  uint8_t low  = c & 0x0F;
  uart_transmit( hex[ high ] );
  uart_transmit( hex[ low ] );
  #endif
}

void uart_print_hex16 ( uint16_t c )
{
  #ifndef WCET_ANALYSIS
  uint8_t high = ( uint8_t )( c >> 8 );
  uint8_t low  = ( uint8_t )( c );
  uart_print_hex( high );
  uart_print_hex( low );
  #endif
}

void uart_print_string( const uint8_t *s )
{
  #ifndef WCET_ANALYSIS
  uint8_t i = 0;
  _Pragma( "loopbound min 100 max 100" )
  while ( s[ i ] ) {
    uart_transmit( s[ i ] );
    i++;
  }
  #endif
}

SIGNAL( SIG_UART_TRANS )
{
  #ifndef WCET_ANALYSIS
  if ( tx_head == tx_tail ) {
    /* Nothing more to send */
    cbi( UCSRB, TXCIE ); /* disable interrupt */
  } else {
    UDR = tx_buf[ tx_tail ];
    tx_tail++; /* warning tx_buf_len is 256 */
  }
  #endif
}

/* ---- sw/airborne/fly_by_wire/adc_fbw.c ---- */
//// ADC3 MVSUP
//// ADC6 MVSERVO

#if defined CTL_BRD_V1_2 || defined CTL_BRD_V1_2_1
#define VOLTAGE_TIME  0x07
#define ANALOG_PORT PORTC
#define ANALOG_PORT_DIR DDRC
//
#define ANALOG_VREF _BV(REFS0) | _BV(REFS1)

uint16_t    adc_samples[ NB_ADC ];

static struct adc_buf *buffers[ NB_ADC ];

void fbw_adc_buf_channel( uint8_t adc_channel, struct adc_buf *s )
{
  buffers[ adc_channel ] = s;
}

void
fbw_adc_init( void )
{
  uint8_t i;
  /* Ensure that our port is for input with no pull-ups */
  ANALOG_PORT   = 0x00;
  ANALOG_PORT_DIR = 0x00;

  /* Select our external voltage ref */
  ADMUX   = ANALOG_VREF;

  /* Select out clock, turn on the ADC interrupt and start conversion */
  ADCSRA = 0
           | VOLTAGE_TIME
           | _BV( ADEN )
           | _BV( ADIE )
           | _BV( ADSC );

  /* Init to 0 (usefull ?) */
  _Pragma( "loopbound min 8 max 8" )
  for ( i = 0; i < NB_ADC; i++ )
    buffers[ i ] = ( struct adc_buf * )0;
}

/**
   Called when the voltage conversion is finished

    8.913kHz on mega128@16MHz 1kHz/channel ??
*/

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
  if ( adc_input == 4 )
    adc_input = 6; // ADC 4 and 5 for i2c
  if ( adc_input >= 8 ) {
    adc_input = 0;
    #ifdef CTL_BRD_V1_2
    adc_input = 1; // WARNING ADC0 is for rservo driver reset on v1.2.0
    #endif /* CTL_BRD_V1_2 */
  }
  /* Select it */
  ADMUX = adc_input | ANALOG_VREF;
  /* Restart the conversion */
  sbi( ADCSR, ADSC );
}
#endif /* CTL_BRD_V1_2 || CTL_BRD_V1_2_1 */

/* ---- sw/airborne/fly_by_wire/spi.c ---- */
#define IT_PORT PORTD
#define IT_DDR  DDRD
#define IT_PIN  7

#define SPI_DDR  DDRB
#define SPI_MOSI_PIN 3
#define SPI_MISO_PIN 4
#define SPI_SCK_PIN  5

struct inter_mcu_msg from_mega128;
struct inter_mcu_msg to_mega128;
volatile bool_t mega128_receive_valid = FALSE;
volatile bool_t spi_was_interrupted = FALSE;

static volatile uint8_t idx_buf = 0;
static volatile uint8_t xor_in, xor_out;

void spi_reset( void )
{
  idx_buf = 0;
  xor_in = 0;
  xor_out = ( ( uint8_t * )&to_mega128 )[ idx_buf ];
  SPDR = xor_out;
  mega128_receive_valid = FALSE;
}

void fbw_spi_init( void )
{
  to_mega128.status = 0;
  to_mega128.nb_err = 0;

  /* set it pin output */
  //  IT_DDR |= _BV(IT_PIN);

  /* set MISO pin output */
  SPI_DDR |= _BV( SPI_MISO_PIN );
  /* enable SPI, slave, MSB first, sck idle low */
  SPCR = _BV( SPE );
  /* enable interrupt */
  SPCR |= _BV( SPIE );
}

SIGNAL( SIG_SPI )
{
  static uint8_t tmp;

  idx_buf++;

  spi_was_interrupted = TRUE;

  if ( idx_buf > FRAME_LENGTH )
    return;
  /* we have sent/received a complete frame */
  if ( idx_buf == FRAME_LENGTH ) {
    /* read checksum from receive register */
    tmp = spi_rx; /* changed: SPDR */
    /* notify valid frame                  */
    if ( tmp == xor_in )
      mega128_receive_valid = TRUE;
    else
      to_mega128.nb_err++;
    return;
  }

  /* we are sending/receiving payload       */
  if ( idx_buf < FRAME_LENGTH - 1 ) {
    /* place new payload byte in send register */
    tmp = ( ( uint8_t * )&to_mega128 )[ idx_buf ];
    SPDR = tmp;
    xor_out = xor_out ^ tmp;
  }
  /* we are done sending the payload */
  else { // idx_buf == FRAME_LENGTH - 1
    /* place checksum in send register */
    SPDR = xor_out;
  }

  /* read the byte from receive register */
  tmp = spi_rx; /* changed: SPDR */
  ( ( uint8_t * )&from_mega128 )[ idx_buf - 1 ] = tmp;
  xor_in = xor_in ^ tmp;
}

/* ---- sw/airborne/fly_by_wire/servo.c ---- */
/*
   Paparazzi boards have one 4017 servo driver.
   It is driven by OCR1A (PB1) with reset on PORTD5.
*/
#define _4017_NB_CHANNELS 10

#ifdef CTL_BRD_V1_1
#define _4017_RESET_PORT        PORTD
#define _4017_RESET_DDR         DDRD
#define _4017_RESET_PIN         5
#endif /* CTL_BRD_V1_1 */

#ifdef CTL_BRD_V1_2
#define _4017_RESET_PORT        PORTC
#define _4017_RESET_DDR         DDRC
#define _4017_RESET_PIN         0
#endif /* CTL_BRD_V1_2 */

#ifdef CTL_BRD_V1_2_1
#define _4017_RESET_PORT        PORTD
#define _4017_RESET_DDR         DDRD
#define _4017_RESET_PIN         7
#endif /* CTL_BRD_V1_2 */

#define _4017_CLOCK_PORT        PORTB
#define _4017_CLOCK_DDR         DDRB
#define _4017_CLOCK_PIN         PB1

#define SERVO_OCR   OCR1A
#define SERVO_ENABLE    OCIE1A
#define SERVO_FLAG    OCF1A
#define SERVO_FORCE   FOC1A
#define SERVO_COM0    COM1A0
#define SERVO_COM1    COM1A1

/* Following macro is required since the compiler does not solve at
   compile-time indexation in a known array with a known index */
#define SERVO_NEUTRAL_(i) SERVOS_NEUTRALS_ ## i
#define SERVO_NEUTRAL(i) (SERVO_NEUTRAL_(i)*CLOCK)

#define SERVO_NEUTRAL_I(i) (((int[  ])SERVOS_NEUTRALS[ i ])*CLOCK)
#define SERVO_MIN_I(i) (((int[  ])SERVOS_MINS[ i ])*CLOCK)

#define SERVO_MIN (SERVO_MIN_US*CLOCK)
#define SERVO_MAX (SERVO_MAX_US*CLOCK)
#define ChopServo(x) ((x) < SERVO_MIN ? SERVO_MIN : ((x) > SERVO_MAX ? SERVO_MAX : (x)))

/* holds the servo pulses width in clock ticks */
static uint16_t servo_widths[ _4017_NB_CHANNELS ];

/*
   We use the output compare registers to generate our servo pulses.
   These should be connected to a decade counter that routes the
   pulses to the appropriate servo.

   Initialization involves:

   - Reseting the decade counters
   - Writing the first pulse width to the counters
   - Setting output compare to set the clock line by calling servo_enable()
   - Bringing down the reset lines

   Ideally, you can use two decade counters to drive 20 servos.
*/
void
servo_init( void )
{
  uint8_t     i;

  /* Configure the reset and clock lines */
  _4017_RESET_DDR |= _BV( _4017_RESET_PIN );
  _4017_CLOCK_DDR |= _BV( _4017_CLOCK_PIN );

  /* Reset the decade counter */
  sbi( _4017_RESET_PORT, _4017_RESET_PIN );

  /* Lower the regular servo line */
  cbi( _4017_CLOCK_PORT, _4017_CLOCK_PIN );

  /* Set all servos at their midpoints */
  _Pragma( "loopbound min 10 max 10" )
  for ( i = 0 ; i < _4017_NB_CHANNELS ; i++ )
    //    servo_widths[ i ] = SERVO_MIN;
    servo_widths[ i ] = ( SERVO_MIN + SERVO_MAX ) / 2;

  /* Set servos to go off some long time from now */
  SERVO_OCR = 32768ul;

  /*
     Configure output compare to toggle the output bits.
  */
  TCCR1A |=  _BV( SERVO_COM0 );

  /* Clear the interrupt flags in case they are set */
  TIFR = _BV( SERVO_FLAG );

  /* Unassert the decade counter reset to start it running */
  cbi( _4017_RESET_PORT, _4017_RESET_PIN );

  /* Enable our output compare interrupts */
  TIMSK |= _BV( SERVO_ENABLE );
}

/*
    Interrupt routine

    write the next pulse width to OCR register and
    assert the servo signal. It will be cleared by
    the following compare match.
*/
SIGNAL( SIG_OUTPUT_COMPARE1A )
{
  static uint8_t servo = 0;
  uint16_t width;

  if ( servo >= _4017_NB_CHANNELS ) {
    sbi( _4017_RESET_PORT, _4017_RESET_PIN );
    servo = 0;
    // FIXME: 500 ns required by 4017 reset ???? why does it work without!
    // asm( "nop; nop; nop; nop;nop; nop; nop; nop;nop; nop; nop; nop;nop; nop; nop; nop;" );
    cbi( _4017_RESET_PORT, _4017_RESET_PIN );
  }

  width = servo_widths[ servo ];

  SERVO_OCR += width;

  TCCR1A |= _BV( SERVO_FORCE );

  servo++;
}

void servo_set_one( uint8_t servo, uint16_t value_us )
{
  servo_widths[ servo ] = ChopServo( CLOCK * value_us );
}

void
_Pragma( "entrypoint" ) servo_transmit( void )
{
  uint8_t servo;
  uart_transmit( ( uint8_t )0 );
  uart_transmit( ( uint8_t )0 );

  _Pragma( "loopbound min 10 max 10" )
  for ( servo = 0; servo < _4017_NB_CHANNELS; servo++ ) {
    uart_transmit( ( uint8_t )( servo_widths[ servo ] >> 8 ) );
    uart_transmit( ( uint8_t )( servo_widths[ servo ] & 0xff ) );
  }
  uart_transmit( ( uint8_t )'\n' );
}

/*
   defines how servos react to radio control or autopilot channels
*/
void servo_set( const pprz_t values[  ] )
{
  ServoSet( values ); /*Generated from airframe.xml */
}

/* ---- sw/airborne/fly_by_wire/ppm.c ---- */
#define AVERAGING_PERIOD (PPM_FREQ/4)

/*
   Pulse width is computed as the difference between now and the
   previous pulse.  If no pulse has been received between then and
   now, the time of the last pulse will be equal to the last pulse
   we measured.  Unfortunately, the Input Capture Flag (ICF1) will
   not be set since the interrupt routine disables it.

   Sync pulses are timed with Timer2, which runs at Clk/1024.  This
   is slow enough at both 4 and 8 Mhz to measure the lengthy (10ms
   or longer) pulse.

   Otherwise, compute the pulse width with the 16-bit timer1,
   push the pulse width onto the stack and increment the
   pulse counter until we have received eight pulses.
*/

uint16_t ppm_pulses[ PPM_NB_PULSES ];
pprz_t last_radio[ PPM_NB_PULSES ];
pprz_t avg_last_radio[ PPM_NB_PULSES ];
bool_t last_radio_contains_avg_channels = FALSE;
volatile bool_t ppm_valid;

/* MC3030, Trame PPM7: 25ms, 10.4 au neutre,
   sync pulse = 16.2ms with low value on every channels */

#define RestartPpmCycle() { state = 0;  sync_start = TCNT2; return; }

#ifdef PAPABENCH_SINGLE
SIGNAL( SIG_SPM_READY )
#else
SIGNAL( SIG_INPUT_CAPTURE1 )
#endif
{
  static uint16_t   last;
  uint16_t    this;
  uint16_t    width;
  static uint8_t    state;
  static uint8_t    sync_start;

  this    = ICR1;
  width   = this - last;
  last    = this;

  if ( state == 0 ) {
    uint8_t end = TCNT2;
    uint8_t diff = ( end - sync_start );
    sync_start = end;

    /* The frame period of the mc3030 seems to be 25ms.
       One pulse lasts from 1.05ms to 2.150ms.
       Sync pulse is at least 7ms : (7000*CLOCK)/1024 = 109
    */
    if ( diff > ( uint8_t )( ( ( uint32_t )( 7000ul * CLOCK ) ) / 1024ul ) )
      state = 1;
  } else {
    /* Read a data pulses */
    if ( width < 700ul * CLOCK || width > 2300ul * CLOCK )
      RestartPpmCycle();
    ppm_pulses[ state - 1 ] = width;
    if ( state >= PPM_NB_PULSES ) {
      ppm_valid = 1;
      RestartPpmCycle();
    } else
      state++;
  }
  return;
}

/* Copy from the ppm receiving buffer to the buffer sent to mcu0 */
void last_radio_from_ppm()
{
  LastRadioFromPpm()
}

/* ---- sw/airborne/fly_by_wire/main.c ---- */
#ifndef CTL_BRD_V1_1
struct adc_buf vsupply_adc_buf;
struct adc_buf vservos_adc_buf;
#endif

uint8_t mode;
static uint8_t time_since_last_mega128;
static uint16_t time_since_last_ppm;
bool_t radio_ok, mega128_ok, radio_really_lost;

static const pprz_t failsafe[  ] = {0, 0, 0, 0, 0, 0, 0, 0, 0};

static uint8_t ppm_cpt, last_ppm_cpt;

#define STALLED_TIME        30  // 500ms with a 60Hz timer
#define REALLY_STALLED_TIME 300 // 5s with a 60Hz timer

/* Prepare data to be sent to mcu0 */
static void to_autopilot_from_last_radio ( void )
{
  uint8_t i;
  _Pragma( "loopbound min 9 max 9" )
  for ( i = 0; i < RADIO_CTL_NB; i++ )
    to_mega128.channels[ i ] = last_radio[ i ];
  to_mega128.status = ( radio_ok ? _BV( STATUS_RADIO_OK ) : 0 );
  to_mega128.status |= ( radio_really_lost ? _BV( RADIO_REALLY_LOST ) : 0 );
  if ( last_radio_contains_avg_channels ) {
    to_mega128.status |= _BV( AVERAGED_CHANNELS_SENT );
    last_radio_contains_avg_channels = FALSE;
  }
  to_mega128.ppm_cpt = last_ppm_cpt;
  #ifndef CTL_BRD_V1_1
  to_mega128.vsupply = VoltageOfAdc( vsupply_adc_buf.sum / AV_NB_SAMPLE ) * 10;
  #else
  to_mega128.vsupply = 0;
  #endif
}

void _Pragma( "entrypoint" ) send_data_to_autopilot_task( void )
{
  #ifndef WCET_ANALYSIS
  if ( !SpiIsSelected() && spi_was_interrupted ) {
    spi_was_interrupted = FALSE;
    to_autopilot_from_last_radio();
    spi_reset();
  }
  #endif
}

#ifdef PAPABENCH_SINGLE
extern uint8_t _1Hz;
extern uint8_t _20Hz;
#else
static uint8_t _1Hz;
static uint8_t _20Hz;
#endif

void fbw_init( void )
{
  uart_init_tx();
  uart_print_string( ( const uint8_t * )"FBW Booting $Id: main.c,v 1.4 2011-01-25 10:42:14 plazar Exp $\n" ); /* changed: cast */

  #ifndef CTL_BRD_V1_1
  fbw_adc_init();
  fbw_adc_buf_channel( 3, &vsupply_adc_buf );
  fbw_adc_buf_channel( 6, &vservos_adc_buf );
  #endif
  timer_init();
  servo_init();
  ppm_init();
  fbw_spi_init();
  //sei(); //FN
}

void fbw_schedule( void )
{
  if ( time_since_last_mega128 < STALLED_TIME )
    time_since_last_mega128++;
  if ( time_since_last_ppm < REALLY_STALLED_TIME )
    time_since_last_ppm++;

  if ( _1Hz == 0 )  {
    last_ppm_cpt = ppm_cpt;
    ppm_cpt = 0;
  }

  test_ppm_task();
  check_mega128_values_task();
  send_data_to_autopilot_task();
  check_failsafe_task();
  if ( _20Hz >= 3 )
    servo_transmit();
}

static void fbw_loop( void ) /* changed: one pass of main's loop */
{
    fbw_schedule();
    if ( timer_periodic() ) {
      _1Hz++;
      _20Hz++;
      if ( _1Hz >= 60 )
        _1Hz = 0;
      if ( _20Hz >= 3 )
        _20Hz = 0;
    }
}

void _Pragma( "entrypoint" ) test_ppm_task( void )
{
  if ( ppm_valid ) {
    ppm_valid = FALSE;
    ppm_cpt++;
    radio_ok = TRUE;
    radio_really_lost = FALSE;
    time_since_last_ppm = 0;
    last_radio_from_ppm();
    if ( last_radio_contains_avg_channels )
      mode = MODE_OF_PPRZ( last_radio[ RADIO_MODE ] );
    if ( mode == MODE_MANUAL )
      servo_set( last_radio );
  } else
    if ( mode == MODE_MANUAL && radio_really_lost )
      mode = MODE_AUTO;
  if ( time_since_last_ppm >= STALLED_TIME )
    radio_ok = FALSE;
  if ( time_since_last_ppm >= REALLY_STALLED_TIME )
    radio_really_lost = TRUE;
}

void _Pragma( "entrypoint" ) check_failsafe_task( void )
{
  if ( ( mode == MODE_MANUAL && !radio_ok ) ||
       ( mode == MODE_AUTO && !mega128_ok ) )
    servo_set( failsafe );
}

void _Pragma( "entrypoint" ) check_mega128_values_task( void )
{
  #ifndef WCET_ANALYSIS
  if ( !SpiIsSelected() && spi_was_interrupted ) {
    if ( mega128_receive_valid ) {
      time_since_last_mega128 = 0;
      mega128_ok = TRUE;
      if ( mode == MODE_AUTO )
        servo_set( from_mega128.channels );
    }
  }
  if ( time_since_last_mega128 == STALLED_TIME )
    mega128_ok = FALSE;
  #endif
}

/* ================= the simulation (written for this repository) ================= */
#define HASH(h, x) ((h) = (h) * 31u + (uint32_t)(x))
#define TICK 262144  /* cycles per tick: Timer2 at Clk/1024 overflows every 256 counts */
#define FRAME 400000 /* cycles per PPM frame: 25 ms */
static uint32_t h_servo, h_spi;
static uint32_t now; /* the cycle count at the start of the tick (wraps) */

/* a triangle wave: 0 up to p and back, period 2p */
static uint32_t tri( uint32_t k, uint32_t p )
{
  uint32_t m = k % ( 2 * p );
  return m < p ? m : 2 * p - m;
}

/* the receiver: frame f, pulse c, in microseconds. Mode is manual for 700 of
   every 2000 frames; one pulse of every 50th frame is too short and one of
   every 73rd too long. */
static uint32_t pulse_us( uint32_t f, uint32_t c )
{
  if ( f % 50 == 49 && c == ( f / 50 ) % 9 ) return 600;
  if ( f % 73 == 72 && c == ( f / 73 ) % 9 ) return 2350;
  switch ( c ) {
    case 0: return 1000 + 2 * tri( f, 400 );
    case 1: return 1300 + 2 * tri( f + 77, 300 );
    case 2: return 1350 + 2 * tri( f, 250 );
    case 3: return 1330 + 3 * tri( f + 33, 180 );
    case 4: return f % 2000 < 700 ? 1100 : 1900;
    case 5: return 1350 + tri( f, 500 );
    case 6: return 1500;
    case 7: return 1200;
    default: return f % 600 < 300 ? 1900 : 1300;
  }
}

/* the PPM signal: a falling edge at the end of the sync gap of frame f (at
   f * FRAME cycles from the start, plus 150000) and one at the end of each of
   its 9 pulses. Frames 1000 to 1029 and 4000 to 4299 of every 5000 are lost
   (0.75 s and 7.5 s without radio). */
static int32_t ppm_frame = 150000; /* start of frame f, from the tick's start */
static int32_t ppm_off;            /* the next edge, from the frame's start */
static uint32_t ppm_f, ppm_edge;

static void sim_ppm( void )
{
  while ( ppm_frame + ppm_off < TICK ) {
    uint32_t m = ppm_f % 5000, t = now + ( uint32_t )( ppm_frame + ppm_off );
    if ( !( m >= 1000 && m < 1030 ) && !( m >= 4000 && m < 4300 ) ) {
      ICR1 = ( uint16_t )t;
      TCNT2 = ( uint8_t )( t >> 10 );
      SIG_INPUT_CAPTURE1();
    }
    if ( ppm_edge < 9 ) {
      ppm_off += 16 * pulse_us( ppm_f, ppm_edge );
      ppm_edge++;
    } else {
      ppm_f++;
      ppm_edge = 0;
      ppm_off = 0;
      ppm_frame += FRAME;
    }
  }
  ppm_frame -= TICK;
}

/* the ADC: one sweep of the 6 channels; the supply voltage drifts */
static uint16_t adc_input_value( uint32_t k, uint32_t ch )
{
  if ( ch == 3 ) return 610 + tri( k, 3000 ) / 50;
  if ( ch == 6 ) return 500 + tri( k, 100 );
  return 300 + 37 * ch;
}

static void sim_adc( uint32_t k )
{
  int i;
  for ( i = 0; i < 6; i++ ) {
    ADCW = adc_input_value( k, ADMUX & 0x7 );
    SIG_ADC();
  }
}

/* the autopilot's side of exchange n: its commands (a script) and a checksum,
   wrong for every 97th exchange; exchanges 500 to 539 of every 600 do not
   happen (the autopilot stalls for 2 s) */
static uint8_t ap_frame[ FRAME_LENGTH ];

static void sim_spi( uint32_t n )
{
  uint32_t i, m = n % 600;
  uint8_t x = 0;
  if ( m >= 500 && m < 540 ) return;
  for ( i = 0; i < RADIO_CTL_NB; i++ ) {
    int16_t c = ( int16_t )( ( ( int32_t )tri( n * 7 + 100 * i, 900 ) - 450 ) * 21 );
    ap_frame[ 2 * i ] = ( uint16_t )c & 0xff;
    ap_frame[ 2 * i + 1 ] = ( uint16_t )c >> 8;
  }
  ap_frame[ 18 ] = n & 0xff;
  ap_frame[ 19 ] = _BV( STATUS_AUTO_OK );
  ap_frame[ 20 ] = ( n >> 8 ) & 0xff;
  ap_frame[ 21 ] = 110;
  for ( i = 0; i < FRAME_LENGTH - 1; i++ ) x ^= ap_frame[ i ];
  ap_frame[ FRAME_LENGTH - 1 ] = n % 97 == 96 ? x ^ 0x5a : x;
  PINB &= ~_BV( SPI_SS_PIN ); /* selected */
  for ( i = 0; i < FRAME_LENGTH; i++ ) {
    HASH( h_spi, SPDR );
    spi_rx = ap_frame[ i ];
    SIG_SPI();
  }
  PINB |= _BV( SPI_SS_PIN );
}

/* the servo pulse train: an output compare every servo width; the first at
   32768 cycles (servo_init) */
static int32_t servo_next = 32768; /* from the tick's start */

static void sim_servo( void )
{
  while ( servo_next < TICK ) {
    uint16_t before = OCR1A;
    SIG_OUTPUT_COMPARE1A();
    HASH( h_servo, OCR1A );
    servo_next += ( uint16_t )( OCR1A - before );
  }
  servo_next -= TICK;
}

int main( int argc, char **argv )
{
  uint32_t ticks = argc > 1 ? ( uint32_t )atoi( argv[ 1 ] ) : 1, k;
  uint32_t modes[ 2 ] = { 0, 0 }, radio[ 3 ] = { 0, 0, 0 }, mega = 0, n_failsafe = 0;
  PINB = _BV( SPI_SS_PIN ); /* not selected */
  fbw_init();
  for ( k = 0; k < ticks; k++ ) {
    TIFR |= _BV( TOV2 ); /* Timer2 overflows: one tick */
    sim_ppm();
    sim_adc( k );
    if ( k % 3 == 2 ) sim_spi( k / 3 );
    fbw_loop();
    sim_servo();
    now += TICK;
    modes[ mode & 1 ]++;
    radio[ radio_really_lost ? 2 : radio_ok ? 0 : 1 ]++;
    mega += mega128_ok;
    n_failsafe += ( mode == MODE_MANUAL && !radio_ok ) || ( mode == MODE_AUTO && !mega128_ok );
  }
  printf( "runs %u servo %u spi %u\n", ticks, h_servo, h_spi );
  fprintf( stderr, "modes manual %u auto %u\n", modes[ 0 ], modes[ 1 ] );
  fprintf( stderr, "radio ok %u stalled %u lost %u; mega128 ok %u; failsafe %u; nb_err %u\n",
           radio[ 0 ], radio[ 1 ], radio[ 2 ], mega, n_failsafe, to_mega128.nb_err );
  fprintf( stderr, "last_radio %d %d %d %d %d %d %d %d %d vsupply %u\n", last_radio[ 0 ], last_radio[ 1 ],
           last_radio[ 2 ], last_radio[ 3 ], last_radio[ 4 ], last_radio[ 5 ], last_radio[ 6 ], last_radio[ 7 ],
           last_radio[ 8 ], to_mega128.vsupply );
  return 0;
}
