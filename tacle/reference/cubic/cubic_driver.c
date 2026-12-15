/* Origin: written for nicolas-abril/bend-benchmarks from TACLeBench's
   cubic.c (tacle/tacle-bench @ c6a0d73e47, bench/kernel/cubic).
   Changed (marked "changed"): cubic_init takes the run number k and shifts
   the constant term d of every equation (the four fixed ones and the start
   of the d loop) down by e = (k mod 1000) * 0.001f; after every solve,
   cubic_hash folds the solution count and the three floats of cubic_x
   (their IEEE bits) into h = h * 31 + value (32-bit); main runs it RUNS
   times and prints the run count, the sum of every run's checksum and the
   hash, and on stderr run 0's checksum and cubic_return. FP_CONTRACT is off
   (no fused multiply-adds), as in Bend. Build: cc -O2 cubic_driver.c (it
   includes wcclibm.c); run: ./a.out RUNS.
   Licence: "this code is FREE with no restrictions", in the header below;
   wcclibm.c is under Sun Microsystems' notice, in its header. */

#pragma STDC FP_CONTRACT OFF /* changed */
#include <stdio.h> /* changed */
#include <stdlib.h> /* changed */
#include <string.h> /* changed */
/*
**  CUBIC.C - Solve a cubic polynomial
**  public domain by Ross Cottrell
*/

/*

  This program is part of the TACLeBench benchmark suite.
  Version V 1.9

  Name: cubic

  Author: Ross Cottrell

  Function: cubic solves some cubic functions

  Source: MiBench
          http://wwweb.eecs.umich.edu/mibench

  Original name: basicmath_small

  Changes: no major functional changes

  License: this code is FREE with no restrictions

*/


#include "wcclibm.h"
#include "snipmath.h"
#include "wcclibm.c" /* changed: one translation unit */


/*
  Forward declaration of functions
*/

void cubic_solveCubic( float a, float b, float c, float d,
                 int *solutions, float *x );
void cubic_main( void );
void cubic_init( int k ); /* changed: k */
void cubic_hash( void ); /* changed */
int cubic_return( void );
int main( int argc, char **argv ); /* changed */


/*
  Declaration of global variables
*/

float cubic_a1, cubic_b1, cubic_c1, cubic_d1;
float cubic_a2, cubic_b2, cubic_c2, cubic_d2;
float cubic_a3, cubic_b3, cubic_c3, cubic_d3;
float cubic_a4, cubic_b4, cubic_c4, cubic_d4;
float cubic_x[3];
float cubic_X, cubic_Y;
int cubic_solutions;
int cubic_checksum;
float cubic_e; /* changed */
unsigned cubic_h; /* changed */


/*
  Initialization function
*/

void cubic_init( int k ) /* changed: k */
{
  cubic_e = ( float )( k % 1000 ) * 0.001f; /* changed */
  cubic_a1 = 1.0f, cubic_b1 = -10.5f, cubic_c1 = 32.0f, cubic_d1 = -30.0f - cubic_e; /* changed: - e */
  cubic_a2 = 1.0f, cubic_b2 = -4.5f, cubic_c2 = 17.0f, cubic_d2 = -30.0f - cubic_e; /* changed: - e */
  cubic_a3 = 1.0f, cubic_b3 = -3.5f, cubic_c3 = 22.0f, cubic_d3 = -31.0f - cubic_e; /* changed: - e */
  cubic_a4 = 1.0f, cubic_b4 = -13.7f, cubic_c4 = 1.0f, cubic_d4 = -35.0f - cubic_e; /* changed: - e */
  cubic_X = 0, cubic_Y = 0;
  cubic_checksum = 0;
}


/*
  Return function
*/

int cubic_return( void )
{
  if ( cubic_checksum == 1051 )
    return 0;
  else
    return -1;
}


/*
  Main functions
*/

void _Pragma( "entrypoint" ) cubic_main( void )
{
  /* solve some cubic functions */
  /* should get 3 solutions: 2, 6 & 2.5   */
  cubic_solveCubic( cubic_a1, cubic_b1, cubic_c1, cubic_d1, &cubic_solutions, cubic_x );
  cubic_checksum += cubic_solutions;
  cubic_hash(); /* changed */
  cubic_solveCubic( cubic_a2, cubic_b2, cubic_c2, cubic_d2, &cubic_solutions, cubic_x );
  cubic_checksum += cubic_solutions;
  cubic_hash(); /* changed */
  cubic_solveCubic( cubic_a3, cubic_b3, cubic_c3, cubic_d3, &cubic_solutions, cubic_x );
  cubic_checksum += cubic_solutions;
  cubic_hash(); /* changed */
  cubic_solveCubic( cubic_a4, cubic_b4, cubic_c4, cubic_d4, &cubic_solutions, cubic_x );
  cubic_checksum += cubic_solutions;
  cubic_hash(); /* changed */

  /* Now solve some random equations */
  _Pragma( "loopbound min 5 max 5" )
  for ( cubic_a1 = 1; cubic_a1 < 10; cubic_a1 += 2 ) {
    _Pragma( "loopbound min 5 max 5" )
    for ( cubic_b1 = 10; cubic_b1 > 0; cubic_b1 -= 2 ) {
      _Pragma( "loopbound min 7 max 7" )
      for ( cubic_c1 = 5; cubic_c1 < 15; cubic_c1 += 1.5f ) {
        _Pragma( "loopbound min 5 max 5" )
        for ( cubic_d1 = -1 - cubic_e; cubic_d1 > -11; cubic_d1 -= 2 ) { /* changed: - e */
          cubic_solveCubic( cubic_a1, cubic_b1, cubic_c1, cubic_d1, &cubic_solutions, cubic_x );
          cubic_checksum += cubic_solutions;
          cubic_hash(); /* changed */
        }
      }
    }
  }
}


void cubic_solveCubic( float a, float b, float c, float d,
                 int *solutions, float *x )
{
  float a1 = b / a, a2 = c / a, a3 = d / a;
  float Q = ( a1 * a1 - 3.0f * a2 ) / 9.0f;
  float R = ( 2.0f * a1 * a1 * a1 - 9.0f * a1 * a2 + 27.0f * a3 ) / 54.0f;
  float R2_Q3 = R * R - Q * Q * Q;
  float theta;

  if ( R2_Q3 <= 0 ) {
    *solutions = 3;
    theta = basicmath___ieee754_acosf( R / basicmath___ieee754_sqrtf( Q * Q * Q ) );
    x[0] = -2.0f * basicmath___ieee754_sqrtf( Q ) * basicmath___cosf(
             theta / 3.0f ) - a1 / 3.0f;
    x[1] = -2.0f * basicmath___ieee754_sqrtf( Q ) * basicmath___cosf( (
             theta + 2.0f * PI ) / 3.0f ) - a1 / 3.0f;
    x[2] = -2.0f * basicmath___ieee754_sqrtf( Q ) * basicmath___cosf( (
             theta + 4.0f * PI ) / 3.0f ) - a1 / 3.0f;
  } else {
    *solutions = 1;
    x[0] = basicmath___ieee754_powf( basicmath___ieee754_sqrtf( R2_Q3 ) +
                                     basicmath___fabsf( R ), 1 / 3.0f );
    x[0] += Q / x[0];
    x[0] *= ( R < 0.0f ) ? 1 : -1;
    x[0] -= a1 / 3.0f;
  }
}


/* changed: folds a solve's result into cubic_h */
void cubic_hash( void )
{
  unsigned b;
  cubic_h = cubic_h * 31 + ( unsigned ) cubic_solutions;
  for ( int i = 0; i < 3; i ++ ) {
    memcpy( &b, &cubic_x[ i ], 4 );
    cubic_h = cubic_h * 31 + b;
  }
}


/* changed: runs cubic_main RUNS times, run k with every d shifted by
   e = (k mod 1000) * 0.001f, and prints the run count, the sum of the
   runs' checksums and the hash of every solve's result; on stderr, run 0's
   cubic_return */
int main( int argc, char **argv )
{
  int runs = argc > 1 ? atoi( argv[ 1 ] ) : 1;
  unsigned sum = 0;
  cubic_h = 0;
  for ( int k = 0; k < runs; k ++ ) {
    cubic_init( k );
    cubic_main();
    if ( k == 0 )
      fprintf( stderr, "run 0 checksum: %d (cubic_return %d)\n",
               cubic_checksum, cubic_return() );
    sum += ( unsigned ) cubic_checksum;
  }
  printf( "runs %d solutions %u hash %u\n", runs, sum, cubic_h );
  return 0;
}
