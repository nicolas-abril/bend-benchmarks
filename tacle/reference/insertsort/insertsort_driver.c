/* Origin: written for nicolas-abril/bend-benchmarks from TACLeBench's
   insertsort.c (tacle/tacle-bench @ c6a0d73e47).
   Changed (marked "changed"): insertsort_init shifts every value but the
   sentinel by the run number k; main sorts RUNS times and prints the run count
   and a hash of every sorted array and its counters (iters_i, min_i, max_i,
   iters_a, min_a, max_a; h = h * 31 + value, 32-bit), and on stderr how many
   runs failed insertsort_return's check (shifted by k: the sum is 65 + 10k).
   Build: cc -O2 insertsort_driver.c; run: ./a.out RUNS.
   Licence: "may be used, modified, and re-distributed freely, but the SNU-RT
   Benchmark Suite must be acknowledged", in the header below. */

#include <stdio.h>
#include <stdlib.h>
/*

  This program is part of the TACLeBench benchmark suite.
  Version V 1.x

  Name: insertsort

  Author: Sung-Soo Lim

  Function: Insertion sort for 10 integer numbers.
     The integer array insertsort_a[  ] is initialized in main function.
     Input-data dependent nested loop with worst-case of
     (n^2)/2 iterations (triangular loop).

  Source: MRTC
          http://www.mrtc.mdh.se/projects/wcet/wcet_bench/insertsort/insertsort.c

  Changes: a brief summary of major functional changes (not formatting)

  License: may be used, modified, and re-distributed freely, but
           the SNU-RT Benchmark Suite must be acknowledged

*/

/*
  This program is derived from the SNU-RT Benchmark Suite for Worst
  Case Timing Analysis by Sung-Soo Lim
*/


/*
  Forward declaration of functions
*/
void insertsort_initialize( unsigned int *array, int k ); /* changed */
void insertsort_init( int k ); /* changed */
int insertsort_return( int k ); /* changed */
void insertsort_main( void );
int main( int argc, char **argv ); /* changed */

/*
  Declaration of global variables
*/
unsigned int insertsort_a[ 11 ];
int insertsort_iters_i, insertsort_min_i, insertsort_max_i;
int insertsort_iters_a, insertsort_min_a, insertsort_max_a;

/*
  Initialization- and return-value-related functions
*/

void insertsort_initialize( unsigned int *array, int k ) /* changed: k */
{

  register volatile int i;
  _Pragma( "loopbound min 11 max 11" )
  for ( i = 0; i < 11; i++ )
    insertsort_a[ i ] = array[ i ] + ( i > 0 ? k : 0 ); /* changed: + k */

}


void insertsort_init( int k ) /* changed: k */
{
  unsigned int a[ 11 ] = {0, 11, 10, 9, 8, 7, 6, 5, 4, 3, 2};

  insertsort_iters_i = 0;
  insertsort_min_i = 100000;
  insertsort_max_i = 0;
  insertsort_iters_a = 0;
  insertsort_min_a = 100000;
  insertsort_max_a = 0;

  insertsort_initialize( a, k ); /* changed: k */
}

int insertsort_return( int k ) /* changed: k */
{
  int i, returnValue = 0;

  _Pragma( "loopbound min 11 max 11" )
  for ( i = 0; i < 11; i++ )
    returnValue += insertsort_a[ i ];

  return ( returnValue + ( -65 ) - 10 * k ) != 0; /* changed: - 10 * k */
}


/*
  Main functions
*/


void _Pragma( "entrypoint" ) insertsort_main()
{
  int  i, j, temp;
  i = 2;

  insertsort_iters_i = 0;

  _Pragma( "loopbound min 9 max 9" )
  while ( i <= 10 ) {

    insertsort_iters_i++;

    j = i;

    insertsort_iters_a = 0;

    _Pragma( "loopbound min 1 max 9" )
    while ( insertsort_a[ j ] < insertsort_a[ j - 1 ] ) {
      insertsort_iters_a++;

      temp = insertsort_a[ j ];
      insertsort_a[ j ] = insertsort_a[ j - 1 ];
      insertsort_a[ j - 1 ] = temp;
      j--;
    }

    if ( insertsort_iters_a < insertsort_min_a )
      insertsort_min_a = insertsort_iters_a;
    if ( insertsort_iters_a > insertsort_max_a )
      insertsort_max_a = insertsort_iters_a;

    i++;
  }

  if ( insertsort_iters_i < insertsort_min_i )
    insertsort_min_i = insertsort_iters_i;
  if ( insertsort_iters_i > insertsort_max_i )
    insertsort_max_i = insertsort_iters_i;
}

/* changed: sorts runs times, run k on the input shifted by k */
int main( int argc, char **argv )
{
  int runs = argc > 1 ? atoi( argv[ 1 ] ) : 1;
  unsigned h = 0;
  int bad = 0;
  for ( int k = 0; k < runs; k ++ ) {
    insertsort_init( k );
    insertsort_main();
    bad += insertsort_return( k );
    for ( int i = 0; i < 11; i ++ )
      h = h * 31 + insertsort_a[ i ];
    h = h * 31 + ( unsigned ) insertsort_iters_i;
    h = h * 31 + ( unsigned ) insertsort_min_i;
    h = h * 31 + ( unsigned ) insertsort_max_i;
    h = h * 31 + ( unsigned ) insertsort_iters_a;
    h = h * 31 + ( unsigned ) insertsort_min_a;
    h = h * 31 + ( unsigned ) insertsort_max_a;
  }
  printf( "runs %d hash %u\n", runs, h );
  fprintf( stderr, "bad runs: %d\n", bad );
  return 0;
}

