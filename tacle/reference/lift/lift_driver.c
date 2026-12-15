/* Origin: written for nicolas-abril/bend-benchmarks from TACLeBench's
   lift.c (tacle/tacle-bench @ c6a0d73e47), by Martin Schoeberl and Benedikt
   Huber; liftlibio.c and liftlibcontrol.c are included unchanged.
   Changed (marked "changed"): lift_main takes the run number k and feeds the
   controller a sensor stimulus that depends on k and the tick (TACLeBench
   feeds 0 on every tick); lift_reset clears every global of the program
   before each run, as a fresh process starts; main runs the 1001 ticks runs
   times and prints the run count and a hash (h = h * 31 + x, 32-bit) of
   every run's lift_checksum and final lift_cnt, and on stderr whether a run
   with TACLe's zero stimulus gives TACLe's checksum (lift_return).
   Build: cc -O2 lift_driver.c; run: ./a.out RUNS.
   Licence: GPL version 3 or later, as lift.c's header below states. */

#include <stdio.h>  /* changed */
#include <stdlib.h> /* changed */
#include <string.h> /* changed */
#include "liftlibio.c" /* changed: the libraries, unchanged, in this file */
#include "liftlibcontrol.c" /* changed */
/*

  This program is part of the TACLeBench benchmark suite.
  Version V 2.0

  Name: lift

  Author: Martin Schoeberl, Benedikt Huber

  Function: Lift Controler

  Source: C-Port from http://www.jopdesign.com/doc/jembench.pdf

  Original name: run_lift.c

  Changes: no major functional changes

  License: GPL version 3 or later

*/


/*
  Include section
*/

#include "liftlibio.h"
#include "liftlibcontrol.h"


/*
  Forward declaration of functions
*/

void lift_controller();
void lift_init();
void lift_main( int k ); /* changed */
int lift_return();


/*
  Declaration of global variables
*/

int lift_checksum;/* Checksum */


/*
  Initialization- and return-value-related functions
*/

void lift_init()
{
  unsigned int i;
  unsigned char *p;
  volatile char bitmask = 0;

  /*
    Apply volatile XOR-bitmask to entire input array.
  */
  p = ( unsigned char * ) &lift_ctrl_io_in[ 0 ];
  _Pragma( "loopbound min 40 max 40" )
  for ( i = 0; i < sizeof( lift_ctrl_io_in ); ++i, ++p )
    *p ^= bitmask;

  p = ( unsigned char * ) &lift_ctrl_io_out[ 0 ];
  _Pragma( "loopbound min 16 max 16" )
  for ( i = 0; i < sizeof( lift_ctrl_io_out ); ++i, ++p )
    *p ^= bitmask;

  p = ( unsigned char * ) &lift_ctrl_io_analog[ 0 ];
  _Pragma( "loopbound min 16 max 16" )
  for ( i = 0; i < sizeof( lift_ctrl_io_analog ); ++i, ++p )
    *p ^= bitmask;

  p = ( unsigned char * ) &lift_ctrl_io_led[ 0 ];
  _Pragma( "loopbound min 64 max 64" )
  for ( i = 0; i < sizeof( lift_ctrl_io_led ); ++i, ++p )
    *p ^= bitmask;

  lift_checksum = 0;
  lift_ctrl_init();
}


int lift_return()
{
  return ( lift_checksum - 4005888 != 0 );
}


/*
  Algorithm core functions
*/

void lift_controller()
{
  lift_ctrl_get_vals();
  lift_ctrl_loop();
  lift_ctrl_set_vals();
}


/*
/* changed: the sensor word of tick i of run k: the impulse sensor (bit 0)
   is a square wave of period 4; every 8 ticks a hash g of (k, i / 8) presses
   one of the 5 buttons (bits 4 .. 8) with probability 1/4 and sets the load,
   top and bottom sensors (bits 3, 1, 2) with probability 1/8, 1/64, 1/32 */
static int lift_stimulus( int k, int i ) /* changed */
{
  unsigned g = ( ( unsigned ) k * 1000003u + ( unsigned ) ( i >> 3 ) ) * 2654435761u;
  unsigned in = ( ( unsigned ) i >> 1 ) & 1;
  g ^= g >> 15;
  if ( ( g & 7 ) < 2 )
    in |= 16u << ( ( g >> 3 ) % 5 );
  if ( ( ( g >> 12 ) & 7 ) == 0 )
    in |= 8;
  if ( ( ( g >> 16 ) & 63 ) == 0 )
    in |= 2;
  if ( ( ( g >> 22 ) & 31 ) == 0 )
    in |= 4;
  return ( int ) in;
}


void  _Pragma( "entrypoint" ) lift_main( int k ) /* changed: k */
{
  int i = 0;
  _Pragma( "loopbound min 1001 max 1001" )
  while ( 1 ) {
    /* zero input stimulus */
    lift_simio_in = k < 0 ? 0 : lift_stimulus( k, i ); /* changed: k < 0 is TACLe's zero stimulus */
    lift_simio_adc1 = 0;
    lift_simio_adc2 = 0;
    lift_simio_adc3 = 0;
    /* run lift_controller */
    lift_controller();
    if ( i++ >= 1000 )
      break;
  }
}


/* changed: every global of the program back to its value at program start */
static void lift_reset( void )
{
  memset( lift_ctrl_io_in, 0, sizeof( lift_ctrl_io_in ) );
  memset( lift_ctrl_io_out, 0, sizeof( lift_ctrl_io_out ) );
  memset( lift_ctrl_io_analog, 0, sizeof( lift_ctrl_io_analog ) );
  memset( lift_ctrl_io_led, 0, sizeof( lift_ctrl_io_led ) );
  memset( lift_levelPos, 0, sizeof( lift_levelPos ) );
  lift_ctrl_dly1 = lift_ctrl_dly2 = 0;
  lift_simio_in = lift_simio_out = lift_simio_led = 0;
  lift_simio_adc1 = lift_simio_adc2 = lift_simio_adc3 = 0;
  lift_one_level = lift_cntValid = lift_cnt = lift_level = 0;
  lift_loadLevel = lift_loadPending = lift_loadSensor = lift_cmd = 0;
  lift_timMotor = lift_timImp = lift_directionUp = lift_lastImp = 0;
  lift_dbgCnt = lift_endCnt = 0;
  lift_checksum = 0;
}


/* changed: runs the controller runs times, run k on stimulus k */
int main( int argc, char **argv )
{
  int runs = argc > 1 ? atoi( argv[ 1 ] ) : 1;
  unsigned h = 0;
  lift_reset();
  lift_init();
  lift_main( -1 );
  fprintf( stderr, "zero stimulus: lift_return %d (0 is TACLe's checksum)\n", lift_return() );
  for ( int k = 0; k < runs; k ++ ) {
    lift_reset();
    lift_init();
    lift_main( k );
    h = h * 31 + ( unsigned ) lift_checksum;
    h = h * 31 + ( unsigned ) lift_cnt;
  }
  printf( "runs %d hash %u\n", runs, h );
  return 0;
}
