/* Origin: written for nicolas-abril/bend-benchmarks from TACLeBench's
   isqrt.c (tacle/tacle-bench @ c6a0d73e47, bench/kernel/isqrt).
   Changed (marked "changed"): isqrt_main takes the run number k and roots
   i + k for i = 1 .. 1000 and isqrt_l + k (every root is 32 steps, so the
   work is the same); main runs it RUNS times and prints the run count and a
   hash of every run's checksum (h = h * 31 + checksum, 32-bit), and on stderr
   run 0's checksum, which isqrt_return expects to be 53364. All inputs stay
   below 2^30, so the 64-bit unsigned long of arm64 computes what the 32-bit
   long of TACLeBench's targets does (BITSPERLONG is 32).
   Build: cc -O2 isqrt_driver.c (it includes basicmath_libc.c); run: ./a.out RUNS.
   Licence: "this code is FREE with no restrictions", in the header below. */

#include <stdio.h>
#include <stdlib.h>
/*

  This program is part of the TACLeBench benchmark suite.
  Version V 1.9

  Name: isqrt

  Author: unknown

  Function: isqrt calculates the integer square root of a number

  Source: MiBench
          http://wwweb.eecs.umich.edu/mibench

  Original name: basicmath_small

  Changes: no major functional changes

  License: this code is FREE with no restrictions

*/

#include "basicmath_libc.h"
#include "basicmath_libc.c" /* changed: one translation unit */
#include "snipmath.h"

#define BITSPERLONG 32
#define TOP2BITS(x) ((x & (3L << (BITSPERLONG-2))) >> (BITSPERLONG-2))

/*
  Forward declaration of functions
*/

void isqrt_usqrt( unsigned long x, struct int_sqrt *q );
void isqrt_init( void );
void isqrt_main( unsigned long k ); /* changed */
int isqrt_return( void );
int main( int argc, char **argv ); /* changed */


/*
  Declaration of global variables
*/

int isqrt_i;
struct int_sqrt isqrt_q;
unsigned long isqrt_l;
unsigned long isqrt_checksum;


/*
  Initialization function
*/

void isqrt_init( void )
{
  isqrt_l = 0x3fed0169L;
  isqrt_checksum = 0;
}


/*
  Return function
*/

int isqrt_return( void )
{
  if ( isqrt_checksum == 53364 )
    return 0;
  else
    return -1;
}


/*
  Main functions
*/

void isqrt_usqrt( unsigned long x, struct int_sqrt *q )
{
  unsigned long a = 0L;                   /* accumulator      */
  unsigned long r = 0L;                   /* remainder        */
  unsigned long e = 0L;                   /* trial product    */

  int i;

  _Pragma( "loopbound min 32 max 32" )
  for ( i = 0; i < BITSPERLONG; i++ ) { /* NOTE 1 */
    r = ( r << 2 ) + TOP2BITS( x );
    x <<= 2;                            /* NOTE 2 */
    a <<= 1;
    e = ( a << 1 ) + 1;
    if ( r >= e ) {
      r -= e;
      a++;
    }
  }
  basicmath_memcpy( q, &a, sizeof( *q ) );
}


void _Pragma( "entrypoint" ) isqrt_main( unsigned long k ) /* changed: k */
{
  /* perform some integer square roots */
  _Pragma( "loopbound min 1000 max 1000" )
  for ( isqrt_i = 1; isqrt_i < 1001; isqrt_i += 1 ) {
    isqrt_usqrt( isqrt_i + k, &isqrt_q ); /* changed: + k */
    isqrt_checksum += isqrt_q.frac;
    // remainder differs on some machines
  }
  isqrt_usqrt( isqrt_l + k, &isqrt_q ); /* changed: + k */
  isqrt_checksum += isqrt_q.frac;
}


/* changed: runs isqrt_main RUNS times, run k on the inputs shifted by k */
int main( int argc, char **argv )
{
  int runs = argc > 1 ? atoi( argv[ 1 ] ) : 1;
  unsigned h = 0;
  for ( int k = 0; k < runs; k ++ ) {
    isqrt_init();
    isqrt_main( k );
    if ( k == 0 )
      fprintf( stderr, "run 0 checksum: %lu (isqrt_return %d)\n",
               isqrt_checksum, isqrt_return() );
    h = h * 31 + ( unsigned ) isqrt_checksum;
  }
  printf( "runs %d hash %u\n", runs, h );
  return 0;
}
