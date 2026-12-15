/* Origin: written for nicolas-abril/bend-benchmarks from TACLeBench's
   deg2rad.c (tacle/tacle-bench @ c6a0d73e47).
   Changed (marked "changed"): the loop starts at X0 = -(k mod 64) / 64 in run k
   (0 in run 0, as TACLeBench), so every run still does 361 steps; a counter
   checks that; main runs the conversion runs times and prints the run count
   and a hash of every run's Y (h = h * 31 + IEEE bits, 32-bit). FP_CONTRACT
   is off so no a * b + c is fused, as in the Bend port.
   Build: cc -O2 deg2rad_driver.c; run: ./a.out RUNS.
   Licence: "this code is FREE with no restrictions", in the header below. */

#pragma STDC FP_CONTRACT OFF /* changed */
#include <stdio.h> /* changed */
#include <stdlib.h> /* changed */
#include <string.h> /* changed */
/*

  This program is part of the TACLeBench benchmark suite.
  Version V 1.9

  Name: deg2rad

  Author: unknown

  Function: deg2rad performs conversion of degree to radiant

  Source: MiBench
          http://wwweb.eecs.umich.edu/mibench

  Original name: basicmath_small

  Changes: no major functional changes

  License: this code is FREE with no restrictions

*/

#include "pi.h"

#define deg2rad(d) ((d)*PI/180)


/*
  Forward declaration of functions
*/

void deg2rad_init( int k ); /* changed */
void deg2rad_main( void );
int deg2rad_return( void );
int main( int argc, char **argv ); /* changed */


/*
  Declaration of global variables
*/

float deg2rad_X, deg2rad_Y;
float deg2rad_X0; /* changed */
int deg2rad_steps; /* changed */


/*
  Initialization function
*/

void deg2rad_init( int k ) /* changed: k */
{
  deg2rad_X = 0;
  deg2rad_Y = 0;
  deg2rad_X0 = -( float )( k & 63 ) / 64; /* changed */
  deg2rad_steps = 0; /* changed */
}


/*
  Return function
*/

int deg2rad_return( void )
{
  int temp = deg2rad_Y;

  if ( temp == 1133 )
    return 0;
  else
    return -1;

}


/*
  Main functions
*/

void _Pragma( "entrypoint" ) deg2rad_main( void )
{
  /* convert some rads to degrees */
  _Pragma( "loopbound min 361 max 361" )
  for ( deg2rad_X = deg2rad_X0; deg2rad_X <= 360.0f; deg2rad_X += 1.0f ) { /* changed: X0 */
    deg2rad_Y += deg2rad( deg2rad_X );
    deg2rad_steps++; /* changed */
  } /* changed */
}


/* changed: runs the conversion runs times, run k from X0 = -(k mod 64) / 64 */
int main( int argc, char **argv )
{
  int runs = argc > 1 ? atoi( argv[ 1 ] ) : 1;
  unsigned h = 0, bits;
  int bad = 0;
  for ( int k = 0; k < runs; k ++ ) {
    deg2rad_init( k );
    deg2rad_main();
    if ( deg2rad_steps != 361 ) bad ++;
    memcpy( &bits, &deg2rad_Y, 4 );
    h = h * 31 + bits;
    if ( k == 0 )
      fprintf( stderr, "run 0: deg2rad_return %d\n", deg2rad_return() );
  }
  printf( "runs %d hash %u\n", runs, h );
  fprintf( stderr, "runs without 361 steps: %d\n", bad );
  return 0;
}
