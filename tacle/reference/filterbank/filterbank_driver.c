/* Origin: written for nicolas-abril/bend-benchmarks from TACLeBench's
   filterbank.c (tacle/tacle-bench @ c6a0d73e47).
   Changed (marked "changed"): filterbank_main takes the run number k and
   builds the input r[i] = i + 1 + (k mod 256) (i + 1 in run 0, as
   TACLeBench), checks y[0] against 9408 * r[0] (TACLeBench's 9408 for
   r[0] = 1) and keeps y in filterbank_y; main runs init and filterbank_main
   runs times and prints the run count and a hash of every run's 256 outputs
   (h = h * 31 + IEEE bits, 32-bit). FP_CONTRACT is off so no a * b + c is
   fused, as in the Bend port.
   Build: cc -O2 filterbank_driver.c; run: ./a.out RUNS.
   Licence: MIT, in the header below and license.txt. */

#pragma STDC FP_CONTRACT OFF /* changed */
#include <stdio.h> /* changed */
#include <stdlib.h> /* changed */
#include <string.h> /* changed */
/*

  This program is part of the TACLeBench benchmark suite.
  Version 2.0

  Name: filterbank

  Author: unknown

  Function: Creates a filter bank to perform multirate signal processing.
            The coefficients for the sets of filters are created in the
            top-level init function, and passed down through the init
            functions to FIR filter objects.
            On each branch, a delay, filter, and downsample is performed,
            followed by an upsample, delay, and filter.

  Source: StreamIt
          (http://groups.csail.mit.edu/cag/streamit/shtml/benchmarks.shtml)

  Original name: filterbank

  Changes: See ChangeLog.txt

  License: MIT License

*/

/*
  Forward declaration of functions
*/

void filterbank_init( void );
void filterbank_main( int k ); /* changed */
int filterbank_return( void );
void filterbank_core( float r[ 256 ],
                      float y[ 256 ],
                      float H[ 8 ][ 32 ],
                      float F[ 8 ][ 32 ] );


/*
  Declaration of global variables
*/

static int filterbank_return_value;
static int filterbank_numiters;
static float filterbank_y[ 256 ]; /* changed */


/*
  Initialization- and return-value-related functions
*/

void filterbank_init( void )
{
  filterbank_numiters = 2;
}


int filterbank_return( void )
{
  return filterbank_return_value;
}


/*
  Core benchmark functions
*/

void _Pragma( "entrypoint" ) filterbank_main( int k ) /* changed: k */
{
  float r[ 256 ];
  float y[ 256 ];
  float H[ 8 ][ 32 ];
  float F[ 8 ][ 32 ];

  int i, j;

  _Pragma( "loopbound min 256 max 256" )
  for ( i = 0; i < 256; i++ )
    r[ i ] = i + 1 + ( k & 255 ); /* changed: + (k & 255) */

  _Pragma( "loopbound min 32 max 32" )
  for ( i = 0; i < 32; i++ ) {

    _Pragma( "loopbound min 8 max 8" )
    for ( j = 0; j < 8; j++ ) {
      H[ j ][ i ] = i * 32 + j * 8 + j + i + j + 1;
      F[ j ][ i ] = i * j + j * j + j + i;
    }
  }

  _Pragma( "loopbound min 2 max 2" )
  while ( filterbank_numiters-- > 0 )
    filterbank_core( r, y, H, F );

  filterbank_return_value = ( int )( y[ 0 ] ) - 9408 * ( 1 + ( k & 255 ) ); /* changed: * (1 + (k & 255)) */
  for ( i = 0; i < 256; i ++ ) /* changed */
    filterbank_y[ i ] = y[ i ]; /* changed */
}


/* the FB core gets the input vector (r) , the filter responses H and F and */
/* generates the output vector(y) */
void filterbank_core( float r[ 256 ],
                      float y[ 256 ],
                      float H[ 8 ][ 32 ],
                      float F[ 8 ][ 32 ] )
{
  int i, j, k;

  _Pragma( "loopbound min 256 max 256" )
  for ( i = 0; i < 256; i++ )
    y[ i ] = 0;

  _Pragma( "loopbound min 8 max 8" )
  for ( i = 0; i < 8; i++ ) {
    float Vect_H[ 256 ]; /* (output of the H) */
    float Vect_Dn[ ( int ) 256 / 8 ]; /* output of the down sampler; */
    float Vect_Up[ 256 ]; /* output of the up sampler; */
    float Vect_F[ 256 ]; /* this is the output of the */

    /* convolving H */
    _Pragma( "loopbound min 256 max 256" )
    for ( j = 0; j < 256; j++ ) {
      Vect_H[ j ] = 0;
      _Pragma( "loopbound min 1 max 32" )
      for ( k = 0; ( ( k < 32 ) & ( ( j - k ) >= 0 ) ); k++ )
        Vect_H[ j ] += H[ i ][ k ] * r[ j - k ];
    }

    /* Down Sampling */
    _Pragma( "loopbound min 32 max 32" )
    for ( j = 0; j < 256 / 8; j++ )
      Vect_Dn[ j ] = Vect_H[ j * 8 ];

    /* Up Sampling */
    _Pragma( "loopbound min 256 max 256" )
    for ( j = 0; j < 256; j++ )
      Vect_Up[ j ] = 0;
    _Pragma( "loopbound min 32 max 32" )
    for ( j = 0; j < 256 / 8; j++ )
      Vect_Up[ j * 8 ] = Vect_Dn[ j ];

    /* convolving F */
    _Pragma( "loopbound min 256 max 256" )
    for ( j = 0; j < 256; j++ ) {
      Vect_F[ j ] = 0;
      _Pragma( "loopbound min 1 max 32" )
      for ( k = 0; ( ( k < 32 ) & ( ( j - k ) >= 0 ) ); k++ )
        Vect_F[ j ] += F[ i ][ k ] * Vect_Up[ j - k ];
    }

    /* adding the results to the y matrix */

    _Pragma( "loopbound min 256 max 256" )
    for ( j = 0; j < 256; j++ )
      y[ j ] += Vect_F[ j ];
  }
}


/*
  Main function
*/

/* changed: runs init and filterbank_main runs times, run k on r[i] = i + 1 + (k mod 256) */
int main( int argc, char **argv )
{
  int runs = argc > 1 ? atoi( argv[ 1 ] ) : 1;
  unsigned h = 0, bits;
  int bad = 0;
  for ( int k = 0; k < runs; k ++ ) {
    filterbank_init();
    filterbank_main( k );
    for ( int i = 0; i < 256; i ++ ) {
      memcpy( &bits, &filterbank_y[ i ], 4 );
      h = h * 31 + bits;
    }
    if ( filterbank_return() != 0 )
      bad ++;
  }
  printf( "runs %d hash %u\n", runs, h );
  fprintf( stderr, "runs whose y[0] is not 9408 * r[0]: %d\n", bad );
  return 0;
}
