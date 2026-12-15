/* Origin: written for nicolas-abril/bend-benchmarks from TACLeBench's
   cosf.c (tacle/tacle-bench @ c6a0d73e47, bench/kernel/cosf).
   Changed (marked "changed"): cosf_main takes the run number k and adds
   d = (k mod 1000) * 0.0001f to every argument (the loop over i is the
   same); main runs it RUNS times and prints the run count and a hash of
   every run's sum, h = h * 31 + its IEEE bits (32-bit), and on stderr run
   0's sum and cosf_return. FP_CONTRACT is off (no fused multiply-adds), as
   in Bend. Build: cc -O2 cosf_driver.c (it includes wcclibm.c); run:
   ./a.out RUNS.
   Licence: "this code is FREE with no restrictions", in the header below;
   wcclibm.c is under Sun Microsystems' notice, in its header. */

#pragma STDC FP_CONTRACT OFF /* changed */
#include <stdio.h> /* changed */
#include <stdlib.h> /* changed */
#include <string.h> /* changed */
/*

  This program is part of the TACLeBench benchmark suite.
  Version V 1.9

  Name: cosf

  Author: Dustin Green

  Function: cosf performs calculations of the cosinus function

  Source: 

  Original name:

  Changes:

  License: this code is FREE with no restrictions

*/

#include "wcclibm.h"
#include "wcclibm.c" /* changed: one translation unit */


/*
  Forward declaration of functions
*/

void cosf_init( void );
void cosf_main( int k ); /* changed: k */
int cosf_return( void );
int main( int argc, char **argv ); /* changed */


/*
  Declaration of global variables
*/

float cosf_solutions;


/*
  Initialization function
*/

void cosf_init( void )
{
  cosf_solutions = 0.0f;
}


/*
  Return function
*/

int cosf_return( void )
{
  int temp = cosf_solutions;

  if ( temp == -4 )
    return 0;
  else
    return -1;
}


/*
  Main functions
*/

void _Pragma( "entrypoint" ) cosf_main( int k ) /* changed: k */
{
  float i;
  float d = ( float )( k % 1000 ) * 0.0001f; /* changed */
  _Pragma( "loopbound min 100 max 100" )
  for ( i = 0.0f; i < 10; i += 0.1f )
    cosf_solutions += basicmath___cosf( i + d ); /* changed: + d */
}


/* changed: runs cosf_main RUNS times, run k on the arguments offset by
   (k mod 1000) / 10000, and prints the run count and a hash of every run's
   sum (h = h * 31 + its bits); on stderr, run 0's cosf_return */
int main( int argc, char **argv )
{
  int runs = argc > 1 ? atoi( argv[ 1 ] ) : 1;
  unsigned h = 0;
  for ( int k = 0; k < runs; k ++ ) {
    cosf_init();
    cosf_main( k );
    if ( k == 0 )
      fprintf( stderr, "run 0 sum: %.9g (int %d, cosf_return %d)\n",
               cosf_solutions, ( int )cosf_solutions, cosf_return() );
    unsigned b;
    memcpy( &b, &cosf_solutions, 4 );
    h = h * 31 + b;
  }
  printf( "runs %d hash %u\n", runs, h );
  return 0;
}
