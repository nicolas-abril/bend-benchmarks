/* Origin: written for nicolas-abril/bend-benchmarks from TACLeBench's
   minver.c (tacle/tacle-bench @ c6a0d73e47), from the SNU-RT Benchmark Suite
   for Worst Case Timing Analysis by Sung-Soo Lim.
   Changed (marked "changed"): double is float throughout (the Bend port has
   only F32), with float literals; minver_a's initial value is minver_a0,
   which minver_init copies into minver_a every run (minver_minver inverts
   minver_a in place); minver_init's volatile x, which TACLeBench sets to 0 to
   keep the input from being folded, is the float (k mod 64) / 64 in run k (0
   in run 0, as TACLeBench), added to every entry; main runs init and
   minver_main runs times and prints the run count and a hash of every run's
   inverse minver_a_i, product minver_c and determinant minver_det
   (h = h * 31 + IEEE bits, 32-bit); run 0's minver_return goes to stderr.
   FP_CONTRACT is off so no a * b + c is fused, as in the Bend port.
   Build: cc -O2 minver_driver.c; run: ./a.out RUNS.
   Licence: "may be used, modified, and re-distributed freely, but the SNU-RT
   Benchmark Suite must be acknowledged", in the header below. */

#pragma STDC FP_CONTRACT OFF /* changed */
#include <stdio.h> /* changed */
#include <stdlib.h> /* changed */
#include <string.h> /* changed */
/*

    This program is part of the TACLeBench benchmark suite.
    Version V 1.x

    Name: minver

    Author: Sung-Soo Lim

    Function: Matrix inversion for 3x3 floating point matrix.

    Source: SNU-RT Benchmark Suite, via MRTC
           http://www.mrtc.mdh.se/projects/wcet/wcet_bench/minver/minver.c

    Changes: a brief summary of major functional changes (not formatting)

    License: may be used, modified, and re-distributed freely, but
             the SNU-RT Benchmark Suite must be acknowledged

*/

/*
    This program is derived from the SNU-RT Benchmark Suite for Worst
    Case Timing Analysis by Sung-Soo Lim

    Original source: Turbo C Programming for Engineering by Hyun Soo Ahn
*/

/*
    Forward declaration of functions
*/

int minver_minver( int side, float eps ); /* changed: float */
int minver_mmul( int row_a, int col_a, int row_b, int col_b );
float minver_fabs( float n ); /* changed: float */
void minver_init( int k ); /* changed */
int minver_return();
void minver_main();
int main( int argc, char **argv ); /* changed */

/*
    Declaration of global variables
*/

float  minver_a0[ 3 ][ 3 ] = { /* changed: float, a0 (minver_a's initial value) */
  {3.0, -6.0,  7.0},
  {9.0,  0.0, -5.0},
  {5.0, -8.0,  6.0},
};
float minver_a[ 3 ][ 3 ]; /* changed */
float minver_b[ 3 ][ 3 ]; /* changed: float */
float minver_c[ 3 ][ 3 ]; /* changed: float */
float minver_aa[ 3 ][ 3 ]; /* changed: float */
float minver_a_i[ 3 ][ 3 ]; /* changed: float */
float minver_det; /* changed: float */

/*
    Arithmetic math functions
*/


float minver_fabs( float n ) /* changed: float */
{
  float f; /* changed: float */

  if ( n >= 0 )
    f = n;
  else
    f = -n;
  return f;
}


int  minver_mmul( int row_a, int col_a, int row_b, int col_b )
{
  int i, j, k, row_c, col_c;
  float w; /* changed: float */

  row_c = row_a;
  col_c = col_b;

  if ( row_c < 1 || row_b < 1 || col_c < 1 || col_a != row_b )
    return ( 999 );

  _Pragma( "loopbound min 3 max 3" )
  for ( i = 0; i < row_c; i++ ) {
    _Pragma( "loopbound min 3 max 3" )
    for ( j = 0; j < col_c; j++ ) {
      w = 0.0f; /* changed: float */
      _Pragma( "loopbound min 3 max 3" )
      for ( k = 0; k < row_b; k++ )
        w += minver_a[ i ][ k ] * minver_b[ k ][ j ];

      minver_c[ i ][ j ] = w;

    }
  }
  return ( 0 );

}


int minver_minver( int side, float eps ) /* changed: float */
{

  int work[ 500 ], i, j, k, iw;
  int r = 0;
  float w = 0, wmax, pivot, api, w1; /* changed: float */

  if ( side < 2 || side > 500 || eps <= 0.0f ) /* changed: float */
    return ( 999 );
  w1 = 1.0f; /* changed: float */
  _Pragma( "loopbound min 3 max 3" )
  for ( i = 0; i < side; i++ )
    work[ i ] = i;
  _Pragma( "loopbound min 3 max 3" )
  for ( k = 0; k < side; k++ ) {
    wmax = 0.0f; /* changed: float */
    _Pragma( "loopbound min 1 max 3" )
    for ( i = k; i < side; i++ ) {
      w = minver_fabs( minver_a[ i ][ k ] );
      if ( w > wmax ) {
        wmax = w;
        r = i;
      }
    }
    pivot = minver_a[ r ][ k ];
    api = minver_fabs( pivot );
    if ( api <= eps ) {
      minver_det = w1;
      return ( 1 );
    }
    w1 *= pivot;
    if ( r != k ) {
      w1 = -w;
      iw = work[ k ];
      work[ k ] = work[ r ];
      work[ r ] = iw;
      _Pragma( "loopbound min 3 max 3" )
      for ( j = 0; j < side; j++ ) {
        w = minver_a[ k ][ j ];
        minver_a[ k ][ j ] = minver_a[ r ][ j ];
        minver_a[ r ][ j ] = w;
      }
    }
    _Pragma( "loopbound min 3 max 3" )
    for ( i = 0; i < side; i++ )
      minver_a[ k ][ i ] /= pivot;
    _Pragma( "loopbound min 3 max 3" )
    for ( i = 0; i < side; i++ ) {
      if ( i != k ) {
        w = minver_a[ i ][ k ];
        if ( w != 0.0f ) { /* changed: float */
          _Pragma( "loopbound min 3 max 3" )
          for ( j = 0; j < side; j++ ) {
            if ( j != k ) minver_a[ i ][ j ] -= w * minver_a[ k ][ j ];
          }
          minver_a[ i ][ k ] = -w / pivot;

        }
      }
    }
    minver_a[ k ][ k ] = 1.0f / pivot; /* changed: float */
  }
  _Pragma( "loopbound min 3 max 3" )
  for ( i = 0; i < side; ) {
    _Pragma( "loopbound min 1 max 3" )
    while ( 1 ) {
      k = work[ i ];
      if ( k == i ) break;
      iw = work[ k ];
      work[ k ] = work[ i ];
      work[ i ] = iw;
      _Pragma( "loopbound min 3 max 3" )
      for ( j = 0; j < side; j++ ) {
        w = minver_a [k ][ i ];
        minver_a[ k ][ i ] = minver_a[ k ][ k ];
        minver_a[ k ][ k ] = w;
      }
    }
    i++;
  }
  minver_det = w1;
  return ( 0 );

}

/*
    Initialization- and return-value-related functions
*/

void minver_init( int k ) /* changed: k */
{
  int i, j;
  volatile float x = ( float )( k & 63 ) / 64; /* changed: float, (k & 63) / 64 */

  for ( i = 0; i < 3; i++ ) /* changed */
    for ( j = 0; j < 3; j++ ) /* changed */
      minver_a[ i ][ j ] = minver_a0[ i ][ j ]; /* changed: a fresh copy */

  _Pragma( "loopbound min 3 max 3" )
  for ( i = 0; i < 3; i++ ) {
    _Pragma( "loopbound min 3 max 3" )
    for ( j = 0; j < 3; j++ )
      minver_a[ i ][ j ] += x;
  }
}


int minver_return()
{
  int i, j;
  float check_sum = 0; /* changed: float */

  _Pragma( "loopbound min 3 max 3" )
  for ( i = 0; i < 3; i++ ) {
    _Pragma( "loopbound min 3 max 3" )
    for ( j = 0; j < 3; j++ )
      check_sum += minver_a_i[ i ][ j ];
  }
  /* Avoid double comparison */
  return ( int )( check_sum * 100 ) != 48;
}


/*
    Main functions
*/


void _Pragma( "entrypoint" ) minver_main()
{
  int i, j;
  float eps; /* changed: float */
  eps = 1.0e-6f; /* changed: float */
  _Pragma( "loopbound min 3 max 3" )
  for ( i = 0; i < 3; i++ ) {
    _Pragma( "loopbound min 3 max 3" )
    for ( j = 0; j < 3; j++ )
      minver_aa[ i ][ j ] = minver_a[ i ][ j ];
  }

  minver_minver( 3, eps );
  _Pragma( "loopbound min 3 max 3" )
  for ( i = 0; i < 3; i++ ) {
    _Pragma( "loopbound min 3 max 3" )
    for ( j = 0; j < 3; j++ )
      minver_a_i[ i ][ j ] = minver_a[ i ][ j ];
  }

  minver_mmul( 3, 3, 3, 3 );
}


/* changed: runs init and minver_main runs times, run k on a + (k mod 64) / 64 */
static unsigned minver_hash( unsigned h, float v )
{
  unsigned bits;
  memcpy( &bits, &v, 4 );
  return h * 31 + bits;
}

int main( int argc, char **argv )
{
  int runs = argc > 1 ? atoi( argv[ 1 ] ) : 1;
  unsigned h = 0;
  for ( int k = 0; k < runs; k ++ ) {
    minver_init( k );
    minver_main();
    for ( int i = 0; i < 3; i ++ )
      for ( int j = 0; j < 3; j ++ )
        h = minver_hash( h, minver_a_i[ i ][ j ] );
    for ( int i = 0; i < 3; i ++ )
      for ( int j = 0; j < 3; j ++ )
        h = minver_hash( h, minver_c[ i ][ j ] );
    h = minver_hash( h, minver_det );
    if ( k == 0 ) {
      float s = 0;
      for ( int i = 0; i < 3; i ++ )
        for ( int j = 0; j < 3; j ++ )
          s += minver_a_i[ i ][ j ];
      fprintf( stderr, "run 0: minver_return %d (sum of a_i %.9g)\n", minver_return(), s );
    }
  }
  printf( "runs %d hash %u\n", runs, h );
  return 0;
}
