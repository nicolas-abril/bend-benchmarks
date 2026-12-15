/* Origin: written for nicolas-abril/bend-benchmarks from TACLeBench's
   ludcmp.c (tacle/tacle-bench @ c6a0d73e47), from the SNU-RT Benchmark Suite
   for Worst Case Timing Analysis by Sung-Soo Lim.
   Changed (marked "changed"): double is float throughout (the Bend port has
   only F32); ludcmp_init's volatile x, which TACLeBench sets to 0 to keep
   the input from being folded, is the float (k mod 64) / 64 in run k (0 in
   run 0, as TACLeBench), added to every entry of a and b; main runs init and
   ludcmp_main runs times and prints the run count and a hash of every run's
   ludcmp_chkerr and solution x[0..5] (h = h * 31 + value, x as IEEE bits,
   32-bit); run 0's ludcmp_return and the count of failed solves go to
   stderr. FP_CONTRACT is off so no a * b + c is fused, as in the Bend port.
   Build: cc -O2 ludcmp_driver.c; run: ./a.out RUNS.
   Licence: "may be used, modified, and re-distributed freely, but the SNU-RT
   Benchmark Suite must be acknowledged", in the header below. */

#pragma STDC FP_CONTRACT OFF /* changed */
#include <stdio.h> /* changed */
#include <stdlib.h> /* changed */
#include <string.h> /* changed */
/*

  This program is part of the TACLeBench benchmark suite.
  Version V 2.0

  Name: ludcmp

  Author: Sung-Soo Lim

  Function: Simultaneous linear equations by LU decomposition.

  Source: SNU-RT Benchmark Suite, via MRTC
          http://www.mrtc.mdh.se/projects/wcet/wcet_bench/ludcmp/ludcmp.c

  Changes: Moved initialization into separate function.

  License: May be used, modified, and re-distributed freely, but
           the SNU-RT Benchmark Suite must be acknowledged

*/

/*
  This program is derived from the SNU-RT Benchmark Suite for Worst
  Case Timing Analysis by Sung-Soo Lim

  III-4. ludcmp.c : Simultaneous Linear Equations by LU Decomposition
                    (from the book C Programming for EEs by Hyun Soon Ahn)
*/

/*
  Forward declaration of functions
*/

void ludcmp_init( int k ); /* changed */
int ludcmp_return( void );
int  ludcmp_test( int n, float eps ); /* changed: float */
void ludcmp_main( void );
int main( int argc, char **argv ); /* changed */

float ludcmp_a[ 50 ][ 50 ], ludcmp_b[ 50 ], ludcmp_x[ 50 ]; /* changed: float */
int ludcmp_chkerr;

void ludcmp_init( int k ) /* changed: k */
{
  int             i, j, n = 5;
  float           w; /* changed: float */
  volatile float  x = ( float )( k & 63 ) / 64; /* changed: float, (k & 63) / 64 */

  _Pragma( "loopbound min 6 max 6" )
  for ( i = 0; i <= n; i++ ) {
    w = 0;
    _Pragma( "loopbound min 6 max 6" )
    for ( j = 0; j <= n; j++ ) {
      ludcmp_a[ i ][ j ] = ( i + 1 ) + ( j + 1 );

      if ( i == j )
        ludcmp_a[ i ][ j ] *= 10;
      w += ludcmp_a[ i ][ j ];

      if ( x )
        ludcmp_a[ i ][ j ] += x;
    }

    ludcmp_b[ i ] = w;
    if ( x )
      ludcmp_b[ i ] += x;
  }
}

int ludcmp_return( void )
{
  int i, n = 5;
  float checksum = ludcmp_chkerr; /* changed: float */

  _Pragma( "loopbound min 6 max 6" )
  for ( i = 0; i <= n; i++ )
    checksum += ludcmp_x[ i ];

  /* allow rounding errors for the checksum */
  checksum -= 6.0f; /* changed: float */
  return ( ( checksum < 0.000001f && checksum > -0.000001f ) ? 0 : -1 ); /* changed: float */
}

float ludcmp_fabs( float n ) /* changed: float */
{
  float           f; /* changed: float */

  if ( n >= 0 )
    f = n;
  else
    f = -n;

  return f;
}

int ludcmp_test( int n, float eps ) /* changed: float */
{
  int             i, j, k;
  float           w, y[ 100 ]; /* changed: float */


  if ( n > 99 || eps <= 0 )
    return ( 999 );

  _Pragma( "loopbound min 5 max 5" )
  for ( i = 0; i < n; i++ ) {
    if ( ludcmp_fabs( ludcmp_a[ i ][ i ] ) <= eps )
      return ( 1 );

    _Pragma( "loopbound min 1 max 5" )
    for ( j = i + 1; j <= n; j++ ) {
      w = ludcmp_a[ j ][ i ];

      if ( i != 0 ) {
        _Pragma( "loopbound min 1 max 4" )
        for ( k = 0; k < i; k++ )
          w -= ludcmp_a[ j ][ k ] * ludcmp_a[ k ][ i ];
      }

      ludcmp_a[ j ][ i ] = w / ludcmp_a[ i ][ i ];
    }

    _Pragma( "loopbound min 1 max 5" )
    for ( j = i + 1; j <= n; j++ ) {
      w = ludcmp_a[ i + 1 ][ j ];

      _Pragma( "loopbound min 1 max 5" )
      for ( k = 0; k <= i; k++ )
        w -= ludcmp_a[ i + 1 ][ k ] * ludcmp_a[ k ][ j ];

      ludcmp_a[ i + 1 ][ j ] = w;
    }
  }

  y[ 0 ] = ludcmp_b[ 0 ];

  _Pragma( "loopbound min 5 max 5" )
  for ( i = 1; i <= n; i++ ) {
    w = ludcmp_b[ i ];

    _Pragma( "loopbound min 1 max 5" )
    for ( j = 0; j < i; j++ )
      w -= ludcmp_a[ i ][ j ] * y[ j ];

    y[ i ] = w;
  }

  ludcmp_x[ n ] = y[ n ] / ludcmp_a[ n ][ n ];

  _Pragma( "loopbound min 5 max 5" )
  for ( i = n - 1; i >= 0; i-- ) {
    w = y[ i ];

    _Pragma( "loopbound min 1 max 5" )
    for ( j = i + 1; j <= n; j++ )
      w -= ludcmp_a[ i ][ j ] * ludcmp_x[ j ];

    ludcmp_x[ i ] = w / ludcmp_a[ i ][ i ];
  }

  return ( 0 );
}

void _Pragma( "entrypoint" ) ludcmp_main( void )
{
  int n = 5;
  float eps = 1; /* changed: float */
  ludcmp_chkerr = ludcmp_test( n, eps );
}

/* changed: runs init and ludcmp_main runs times, run k with x = (k mod 64) / 64 */
int main( int argc, char **argv )
{
  int runs = argc > 1 ? atoi( argv[ 1 ] ) : 1;
  unsigned h = 0, bits;
  int bad = 0;
  for ( int k = 0; k < runs; k ++ ) {
    ludcmp_init( k );
    ludcmp_main();
    h = h * 31 + ( unsigned ) ludcmp_chkerr;
    for ( int i = 0; i <= 5; i ++ ) {
      memcpy( &bits, &ludcmp_x[ i ], 4 );
      h = h * 31 + bits;
    }
    if ( ludcmp_chkerr != 0 )
      bad ++;
    if ( k == 0 )
      fprintf( stderr, "run 0: ludcmp_return %d\n", ludcmp_return() );
  }
  printf( "runs %d hash %u\n", runs, h );
  fprintf( stderr, "runs whose ludcmp_test failed: %d\n", bad );
  return 0;
}
