/* Origin: written for nicolas-abril/bend-benchmarks from TACLeBench's
   rad2deg.c (tacle/tacle-bench @ c6a0d73e47).
   Changed (marked "changed"): the loop starts at X0 = (k mod 64) / 4096 in
   run k (0 in run 0, as TACLeBench), so every run still does 360 steps; a
   counter checks that; main runs the conversion runs times and prints the run
   count and a hash of every run's Y (h = h * 31 + IEEE bits, 32-bit).
   FP_CONTRACT is off so no a * b + c is fused, as in the Bend port.
   Build: cc -O2 rad2deg_driver.c; run: ./a.out RUNS.
   Licence: "this code is FREE with no restrictions", in the header below. */

#pragma STDC FP_CONTRACT OFF /* changed */
#include <stdio.h> /* changed */
#include <stdlib.h> /* changed */
#include <string.h> /* changed */
/*

  This program is part of the TACLeBench benchmark suite.
  Version V 1.9

  Name: rad2deg

  Author: unknown

  Function: rad2deg performs conversion of radiant to degree

  Source: MiBench
          http://wwweb.eecs.umich.edu/mibench

  Original name: basicmath_small

  Changes: no major functional changes

  License: this code is FREE with no restrictions

*/


#include "pi.h"

#define rad2deg(r) ((r)*180/PI)


/*
  Forward declaration of functions
*/

void rad2deg_init( int k ); /* changed */
void rad2deg_main( void );
int rad2deg_return( void );
int main( int argc, char **argv ); /* changed */


/*
  Declaration of global variables
*/

float rad2deg_X, rad2deg_Y;
float rad2deg_X0; /* changed */
int rad2deg_steps; /* changed */


/*
  Initialization function
*/

void rad2deg_init( int k ) /* changed: k */
{
  rad2deg_X = 0;
  rad2deg_Y = 0;
  rad2deg_X0 = ( float )( k & 63 ) / 4096; /* changed */
  rad2deg_steps = 0; /* changed */
}


/*
  Return function
*/

int rad2deg_return( void )
{
  int temp = rad2deg_Y;

  if ( temp == 64620 )
    return 0;
  else
    return -1;
}


/*
  Main functions
*/

void _Pragma ( "entrypoint" ) rad2deg_main( void )
{
  _Pragma( "loopbound min 360 max 360" )
  for ( rad2deg_X = rad2deg_X0; rad2deg_X <= ( 2 * PI + 1e-6f ); rad2deg_X += ( PI / 180 ) ) { /* changed: X0 */
    rad2deg_Y += rad2deg( rad2deg_X );
    rad2deg_steps++; /* changed */
  } /* changed */
}


/* changed: runs the conversion runs times, run k from X0 = (k mod 64) / 4096 */
int main( int argc, char **argv )
{
  int runs = argc > 1 ? atoi( argv[ 1 ] ) : 1;
  unsigned h = 0, bits;
  int bad = 0;
  for ( int k = 0; k < runs; k ++ ) {
    rad2deg_init( k );
    rad2deg_main();
    if ( rad2deg_steps != 360 ) bad ++;
    memcpy( &bits, &rad2deg_Y, 4 );
    h = h * 31 + bits;
    if ( k == 0 )
      fprintf( stderr, "run 0: rad2deg_return %d\n", rad2deg_return() );
  }
  printf( "runs %d hash %u\n", runs, h );
  fprintf( stderr, "runs without 360 steps: %d\n", bad );
  return 0;
}
