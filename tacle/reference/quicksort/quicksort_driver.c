/* Origin: written for nicolas-abril/bend-benchmarks from TACLeBench's
   quicksort.c (tacle/tacle-bench @ c6a0d73e47, bench/kernel/quicksort).
   Changed (marked "changed"): quicksort_init is split in two: what it does
   to the input (the constant-propagation border and each vector's distance,
   with TACLeBench's own powf and sqrtf) runs once, in quicksort_setup; the
   copy into the arrays that are sorted runs before every sort, in
   quicksort_init(k), which on run k copies string (i + k) mod 681 to slot i
   and vector (i + k) mod 1000 to slot i. main runs RUNS times and prints the
   run count and a hash of every run's sorted strings (each one's chars up
   to its 0) and vectors (x, y, z), h = h * 31 + value, 32-bit; on stderr,
   whether run 0 passes TACLeBench's check and how many runs came out
   unsorted. Build: cc -O2 quicksort_driver.c; run: ./a.out RUNS.
   Licence: GPL, as quicksort.c is (its header below); quicksortlibm.c, which
   it includes, is Sun's fdlibm (its own notice). */

#include <stdio.h>
#include <stdlib.h>
/*

  This program is part of the TACLeBench benchmark suite.
  Version V 2.0

  Name: quicksort

  Author: Matthew R. Guthaus

  Function: quicksort applies a recursive quicksort algorithm to two different
    input sets.

  Source: MiBench
          http://wwweb.eecs.umich.edu/mibench

  Original name: qsort

  Changes: No major functional changes.

  License: GPL

*/


/*
  Include section
*/

#include "quicksort.h"
#include "quicksortlibm.h"
#include "quicksortstdlib.h"
#include "quicksortlibm.c" /* changed: one file to build */
#include "quicksortstdlib.c" /* changed */
#include "input.c" /* changed */


/*
  Forward declaration of functions
*/

void quicksort_setup( void ); /* changed */
void quicksort_init( int k ); /* changed */
int quicksort_return( void );
void quicksort_str( char *, unsigned long, unsigned long );
void quicksort_vec( char *, unsigned long, unsigned long );
void quicksort_main( void );
int main( int argc, char **argv ); /* changed */


/*
  Declaration of global variables
*/

extern const char *quicksort_input_string[  681  ];
char quicksort_strings[  681  ][  20  ];

extern unsigned int quicksort_input_vector[  1000 * 3  ];
struct quicksort_3DVertexStruct quicksort_vectors[  1000  ];
double quicksort_distance[  1000  ]; /* changed: each input vector's distance */

volatile int quicksort_const_prop_border_i = 0;
volatile char quicksort_const_prop_border_c = 0;


/*
  Initialization- and return-value-related functions
*/

/* changed: the part of quicksort_init that works on the input, once */
void quicksort_setup( void )
{
  unsigned int i;
  unsigned int x, y, z;
  unsigned int read_counter = 0;

  /* constant propagation border */
  _Pragma( "loopbound min 3000 max 3000" )
  for ( i = 0; i < 3000; i++ )
    quicksort_input_vector[  i  ] += quicksort_const_prop_border_i;

  _Pragma( "loopbound min 1000 max 1000" )
  for ( i = 0; i < 1000; i++ ) {
    x = quicksort_input_vector[  read_counter++  ];
    y = quicksort_input_vector[  read_counter++  ];
    z = quicksort_input_vector[  read_counter++  ];

    quicksort_distance[  i  ] = /* changed: into a table */
      quicksort_sqrt(
        quicksort_pow( x, 2 ) + quicksort_pow( y, 2 ) + quicksort_pow( z, 2 ) );
  }
}


void quicksort_init( int k ) /* changed: k */
{
  unsigned int i, j;
  unsigned int r; /* changed */

  /* Init arrays */
  _Pragma( "loopbound min 681 max 681" )
  for ( i = 0; i < 681; i++ ) {
    r = ( i + k ) % 681; /* changed */
    _Pragma( "loopbound min 1 max 20" )
    for ( j = 0; j < 20 - 1; j++ ) {
      quicksort_strings[  i  ][  j  ] = quicksort_input_string[  r  ][  j  ]; /* changed: r */
      quicksort_strings[  i  ][  j  ] += quicksort_const_prop_border_c;

      if ( quicksort_input_string[  r  ][  j  ] == '\0' ) /* changed: r */
        break;
    }

    /* Terminate with '\0' anyways. */
    quicksort_strings[  i  ][  20 - 1  ] = '\0';
  }

  _Pragma( "loopbound min 1000 max 1000" )
  for ( i = 0; i < 1000; i++ ) {
    r = ( i + k ) % 1000; /* changed */
    quicksort_vectors[  i  ].x = quicksort_input_vector[  3 * r  ]; /* changed: r */
    quicksort_vectors[  i  ].y = quicksort_input_vector[  3 * r + 1  ]; /* changed: r */
    quicksort_vectors[  i  ].z = quicksort_input_vector[  3 * r + 2  ]; /* changed: r */

    quicksort_vectors[  i  ].distance = quicksort_distance[  r  ]; /* changed: from the table */
  }
}


int quicksort_return( void )
{
  int checksum = 0;

  checksum +=
    quicksort_strings[  42  ][  1  ] +
    quicksort_vectors[  42  ].x + quicksort_vectors[  42  ].y +
    quicksort_vectors[  42  ].z;

  return ( checksum );
}


/*
  Algorithm core functions
*/

void quicksort_str( char *a, unsigned long n, unsigned long es )
{
  unsigned long j;
  char *pi, *pj, *pn;


  _Pragma( "loopbound min 0 max 8" )
  while ( n > 1 ) {
    if ( n > 10 )
      pi = quicksort_pivot_strings( a, n, es );
    else
      pi = a + ( n >> 1 ) * es;

    quicksort_swapi( a, pi, es );
    pi = a;
    pn = a + n * es;
    pj = pn;

    _Pragma( "loopbound min 0 max 169" )
    while ( 1 ) {
      _Pragma( "loopbound min 1 max 26" )
      do
        pi += es;
      while ( ( pi < pn ) && ( quicksort_compare_strings( pi, a ) < 0 ) );

      _Pragma( "loopbound min 1 max 23" )
      do
        pj -= es;
      while ( ( pj > a ) && ( quicksort_compare_strings( pj, a ) > 0 ) );

      if ( pj < pi )
        break;
      quicksort_swapi( pi, pj, es );
    }
    quicksort_swapi( a, pj, es );
    j = ( pj - a ) / es;
    n = n - j - 1;

    if ( j >= n ) {
      quicksort_str( a, j, es );
      a += ( j + 1 ) * es;
    } else {
      quicksort_str( a + ( j + 1 ) * es, n, es );
      n = j;
    }
  }
}


void quicksort_vec( char *a, unsigned long n, unsigned long es )
{
  unsigned long j;
  char *pi, *pj, *pn;


  _Pragma( "loopbound min 0 max 15" )
  while ( n > 1 ) {
    if ( n > 10 )
      pi = quicksort_pivot_vectors( a, n, es );
    else
      pi = a + ( n >> 1 ) * es;

    quicksort_swapi( a, pi, es );
    pi = a;
    pn = a + n * es;
    pj = pn;

    _Pragma( "loopbound min 1 max 250" )
    while ( 1 ) {
      _Pragma( "loopbound min 1 max 51" )
      do
        pi += es;
      while ( ( pi < pn ) && ( quicksort_compare_vectors( pi, a ) < 0 ) );

      _Pragma( "loopbound min 1 max 27" )
      do
        pj -= es;
      while ( ( pj > a ) && ( quicksort_compare_vectors( pj, a ) > 0 ) );

      if ( pj < pi )
        break;

      quicksort_swapi( pi, pj, es );
    }

    quicksort_swapi( a, pj, es );
    j = ( pj - a ) / es;
    n = n - j - 1;

    if ( j >= n ) {
      quicksort_vec( a, j, es );
      a += ( j + 1 ) * es;
    } else {
      quicksort_vec( a + ( j + 1 ) * es, n, es );
      n = j;
    }
  }
}


/*
  Main functions
*/

void _Pragma ( "entrypoint" ) quicksort_main( void )
{
  _Pragma( "marker recursivecall" )
  _Pragma( "flowrestriction 1*quicksort_str <= 521*recursivecall" )
  quicksort_str( *quicksort_strings, 681, sizeof( char[  20  ] ) );

  _Pragma( "marker recursivecall2" )
  _Pragma( "flowrestriction 1*quicksort_vec <= 650*recursivecall2" )
  quicksort_vec(
    ( char * ) quicksort_vectors, 1000,
    sizeof( struct quicksort_3DVertexStruct ) );
}


/* changed: sorts RUNS times, run k from the input rotated by k */
int main( int argc, char **argv )
{
  int runs = argc > 1 ? atoi( argv[ 1 ] ) : 1;
  unsigned h = 0;
  int ok0 = 0, bad = 0;
  quicksort_setup();
  for ( int k = 0; k < runs; k ++ ) {
    quicksort_init( k );
    quicksort_main();
    if ( k == 0 )
      ok0 = quicksort_return() - 1527923179 == 0;
    int sorted = 1;
    for ( int i = 0; i < 681; i ++ ) {
      for ( int j = 0; quicksort_strings[ i ][ j ] != 0; j ++ )
        h = h * 31 + ( unsigned char ) quicksort_strings[ i ][ j ];
      if ( i + 1 < 681 && quicksort_compare_strings( quicksort_strings[ i ], quicksort_strings[ i + 1 ] ) > 0 )
        sorted = 0;
    }
    for ( int i = 0; i < 1000; i ++ ) {
      h = h * 31 + quicksort_vectors[ i ].x;
      h = h * 31 + quicksort_vectors[ i ].y;
      h = h * 31 + quicksort_vectors[ i ].z;
      if ( i + 1 < 1000 && quicksort_vectors[ i ].distance > quicksort_vectors[ i + 1 ].distance )
        sorted = 0;
    }
    bad += !sorted;
  }
  printf( "runs %d hash %u\n", runs, h );
  fprintf( stderr, "run 0 passes quicksort_return: %d, unsorted runs: %d\n", ok0, bad );
  return 0;
}
