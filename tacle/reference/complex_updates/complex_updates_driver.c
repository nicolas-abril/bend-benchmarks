/* Origin: written for nicolas-abril/bend-benchmarks from TACLeBench's
   complex_updates.c (tacle/tacle-bench @ c6a0d73e47).
   Changed (marked "changed"): complex_updates_init takes the run number k and
   its volatile x is (k % 64) * 0.125f (TACLeBench: 0); complex_updates_return
   is checked on run 0 only; main runs complex_updates_init and
   complex_updates_main RUNS times and prints the run count and a hash of
   every run's D (h = h * 31 + the float's bits, 32-bit), and on stderr
   TACLeBench's check of run 0. Floats are not contracted into FMAs (the
   pragma below), as Bend's C does not contract them.
   Build: cc -O2 complex_updates_driver.c; run: ./a.out RUNS.
   Licence: "may be used, modified, and re-distributed freely", in the header
   below. */

#pragma STDC FP_CONTRACT OFF
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
/*

  This program is part of the TACLeBench benchmark suite.
  Version V 2.0

  Name: complex_updates

  Author: Juan Martinez Velarde

  Function: complex_updates is a program for filter benchmarking.
    This program performs n complex updates of the form
              D(i) = C(i) + A(i)*B(i),
    where A(i), B(i), C(i) and D(i) are complex numbers,
    and i = 1,...,N
             A(i) = Ar(i) + j Ai(i)
             B(i) = Br(i) + j Bi(i)
             C(i) = Cr(i) + j Ci(i)
             D(i) = C(i) + A(i)*B(i) =   Dr(i)  +  j Di(i)
                         =>  Dr(i) = Cr(i) + Ar(i)*Br(i) - Ai(i)*Bi(i)
                         =>  Di(i) = Ci(i) + Ar(i)*Bi(i) + Ai(i)*Br(i)

  Source: DSP-Stone
    http://www.ice.rwth-aachen.de/research/tools-projects/entry/detail/dspstone/

  Original name: n_complex_updates_float

  Changes: no major functional changes

  License: may be used, modified, and re-distributed freely

*/

#define N 16


/*
  Forward declaration of functions
*/

void complex_updates_pin_down( float *pa, float *pb, float *pc, float *pd );
void complex_updates_init( int k ); /* changed */
void complex_updates_main( void );
int main( int argc, char **argv ); /* changed */


/*
  Declaration of global variables
*/

float complex_updates_A[ 2 * N ], complex_updates_B[ 2 * N ],
      complex_updates_C[ 2 * N ], complex_updates_D[ 2 * N ];


/*
  Initialization- and return-value-related functions
*/

void complex_updates_init( int k ) /* changed: k */
{
  int i;
  volatile float x = ( float )( k % 64 ) * 0.125f; /* changed: ( k % 64 ) * 0.125f */

  complex_updates_pin_down( &complex_updates_A[ 0 ], &complex_updates_B[ 0 ],
                            &complex_updates_C[ 0 ], &complex_updates_D[ 0 ] );

  /* avoid constant propagation */
  _Pragma( "loopbound min 16 max 16" )
  for ( i = 0 ; i < N ; i++ ) {
    complex_updates_A[ i ] += x;
    complex_updates_B[ i ] += x;
    complex_updates_C[ i ] += x;
    complex_updates_D[ i ] += x;
  }
}


void complex_updates_pin_down( float *pa, float *pb, float *pc, float *pd )
{
  register int i;

  _Pragma( "loopbound min 16 max 16" )
  for ( i = 0; i < N; i++ ) {
    *pa++ = 2;
    *pa++ = 1;
    *pb++ = 2;
    *pb++ = 5;
    *pc++ = 3;
    *pc++ = 4;
    *pd++ = 0;
    *pd++ = 0;
  }
}


int complex_updates_return( void )
{
  float check_sum = 0;
  int i;

  _Pragma( "loopbound min 16 max 16" )
  for ( i = 0; i < N; i++ )
    check_sum += complex_updates_D[ i ];

  return ( check_sum != 144.0f );
}


/*
  Main functions
*/

void _Pragma( "entrypoint" ) complex_updates_main( void )
{
  register float *p_a = &complex_updates_A[ 0 ], *p_b = &complex_updates_B[ 0 ];
  register float *p_c = &complex_updates_C[ 0 ], *p_d = &complex_updates_D[ 0 ];
  int i;

  _Pragma( "loopbound min 16 max 16" )
  for ( i = 0 ; i < N ; i++, p_a++ ) {
    *p_d    = *p_c++ + *p_a++ * *p_b++ ;
    *p_d++ -=          *p_a   * *p_b-- ;

    *p_d    = *p_c++ + *p_a-- * *p_b++ ;
    *p_d++ +=          *p_a++ * *p_b++ ;
  }

}

/* changed: runs runs times, run k with x = ( k % 64 ) * 0.125f */
int main( int argc, char **argv )
{
  int runs = argc > 1 ? atoi( argv[ 1 ] ) : 1;
  unsigned h = 0;
  for ( int k = 0; k < runs; k ++ ) {
    complex_updates_init( k );
    complex_updates_main();
    if ( k == 0 )
      fprintf( stderr, "run 0 check: %d\n", complex_updates_return() );
    for ( int i = 0; i < 2 * N; i ++ ) {
      unsigned bits;
      memcpy( &bits, &complex_updates_D[ i ], 4 );
      h = h * 31 + bits;
    }
  }
  printf( "runs %d hash %u\n", runs, h );
  return 0;
}
