/* Origin: written for nicolas-abril/bend-benchmarks from TACLeBench's
   binarysearch.c (tacle/tacle-bench @ c6a0d73e47).
   Changed (marked "changed"): binarysearch_main searches for a given key; main
   makes the records once, then searches RUNS times, run k for (8 + k) % 8095,
   and prints the run count and a hash of every result (h = h * 31 + result,
   32-bit), and on stderr TACLeBench's check of run 0 (which searches 8).
   Build: cc -O2 binarysearch_driver.c; run: ./a.out RUNS.
   Licence: "May be used, modified, and re-distributed freely, but the SNU-RT
   Benchmark Suite must be acknowledged", in the header below. */

#include <stdio.h>
#include <stdlib.h>
/*

  This program is part of the TACLeBench benchmark suite.
  Version V 2.0

  Name: binarysearch

  Author: Sung-Soo Lim <sslim@archi.snu.ac.kr>

  Function: binarysearch performs binary search in an array of 15 integer
    elements.
    This program is completely structured (no unconditional jumps, no exits
    from loop bodies), and does not contain switch statements, no do-while
    loops.

  Source: MRTC
          http://www.mrtc.mdh.se/projects/wcet/wcet_bench/bs/bs.c

  Original name: bs

  Changes: No major functional changes.

  License: May be used, modified, and re-distributed freely, but
           the SNU-RT Benchmark Suite must be acknowledged

*/

/*
  This program is derived from the SNU-RT Benchmark Suite for Worst
  Case Timing Analysis by Sung-Soo Lim
*/


/*
  Forward declaration of functions
*/

void binarysearch_initSeed( void );
long binarysearch_randomInteger( void );
void binarysearch_init( void );
int binarysearch_return( void );
int binarysearch_binary_search( int );
void binarysearch_main( int x ); /* changed */
int main( int argc, char **argv ); /* changed */


/*
  Declaration of global variables
*/

volatile int binarysearch_seed;

struct binarysearch_DATA {
  int key;
  int value;
};

struct binarysearch_DATA binarysearch_data[ 15 ];

int binarysearch_result;


/*
  Initialization- and return-value-related functions
*/

/*
  binarysearch_initSeed initializes the seed used in the "random" number
  generator.
*/
void binarysearch_initSeed( void )
{
  binarysearch_seed = 0;
}


/*
  binarysearch_RandomInteger generates "random" integers between 0 and 8094.
*/
long binarysearch_randomInteger( void )
{
  binarysearch_seed = ( ( binarysearch_seed * 133 ) + 81 ) % 8095;
  return ( binarysearch_seed );
}


void binarysearch_init( void )
{
  int i;

  binarysearch_initSeed();

  _Pragma( "loopbound min 15 max 15" )
  for ( i = 0; i < 15; ++i ) {
    binarysearch_data[ i ].key = binarysearch_randomInteger();
    binarysearch_data[ i ].value = binarysearch_randomInteger();
  }
}


int binarysearch_return( void )
{
  return ( binarysearch_result );
}


/*
  Algorithm core functions
*/

int binarysearch_binary_search( int x )
{
  int fvalue, mid, up, low;

  low = 0;
  up = 14;
  fvalue = -1;

  _Pragma( "loopbound min 1 max 4" )
  while ( low <= up ) {
    mid = ( low + up ) >> 1;

    if ( binarysearch_data[ mid ].key == x ) {
      /* Item found */
      up = low - 1;
      fvalue = binarysearch_data[ mid ].value;
    } else

      if ( binarysearch_data[ mid ].key > x )
        /* Item not found */
        up = mid - 1;
      else
        low = mid + 1;
  }

  return ( fvalue );
}


/*
  Main functions
*/

void _Pragma( "entrypoint" ) binarysearch_main( int x ) /* changed: x */
{
  binarysearch_result = binarysearch_binary_search( x ); /* changed: x */
}


/* changed: searches runs times, run k for (8 + k) % 8095 */
int main( int argc, char **argv )
{
  int runs = argc > 1 ? atoi( argv[ 1 ] ) : 1;
  unsigned h = 0;
  binarysearch_init();
  for ( int k = 0; k < runs; k ++ ) {
    binarysearch_main( ( 8 + k ) % 8095 );
    if ( k == 0 )
      fprintf( stderr, "run 0 check: %d\n", binarysearch_return() - ( -1 ) != 0 );
    h = h * 31 + ( unsigned ) binarysearch_return();
  }
  printf( "runs %d hash %u\n", runs, h );
  return 0;
}
