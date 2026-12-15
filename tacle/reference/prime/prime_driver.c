/* Origin: written for nicolas-abril/bend-benchmarks from TACLeBench's
   prime.c (tacle/tacle-bench @ c6a0d73e47).
   Changed (marked "changed"): prime_initSeed and prime_init take the seed;
   main runs prime_init and prime_main RUNS times, run k with the seed
   k % 8095, and prints the run count and a hash of every result
   (h = h * 31 + result, 32-bit), and on stderr TACLeBench's check of run 0
   (seed 0; prime_return is 0).
   Build: cc -O2 prime_driver.c; run: ./a.out RUNS.
   Licence: "may be used, modified, and re-distributed freely", in the header
   below. */

#include <stdio.h>
#include <stdlib.h>
/*

  This program is part of the TACLeBench benchmark suite.
  Version V 2.0

  Name: prime

  Author: unknown

  Function: prime calculates whether numbers are prime.

  Source: MRTC
          http://www.mrtc.mdh.se/projects/wcet/wcet_bench/prime/prime.c

  Changes: no major functional changes

  License: may be used, modified, and re-distributed freely

*/


/*
  Forward declaration of functions
*/

unsigned char prime_divides ( unsigned int n, unsigned int m );
unsigned char prime_even ( unsigned int n );
unsigned char prime_prime ( unsigned int n );
void prime_swap ( unsigned int *a, unsigned int *b );
unsigned int prime_randomInteger();
void prime_initSeed( int s ); /* changed */
void prime_init ( int s ); /* changed */
int prime_return ();
void prime_main ();
int main( int argc, char **argv ); /* changed */


/*
  Declaration of global variables
*/

unsigned int prime_x;
unsigned int prime_y;
int prime_result;
volatile int prime_seed;


/*
  Initialization- and return-value-related functions
*/


void prime_initSeed( int s ) /* changed: s */
{
  prime_seed = s; /* changed: s */
}


unsigned int prime_randomInteger()
{
  prime_seed = ( ( prime_seed * 133 ) + 81 ) % 8095;
  return ( prime_seed );
}


void prime_init ( int s ) /* changed: s */
{
  prime_initSeed( s ); /* changed: s */

  prime_x = prime_randomInteger();
  prime_y = prime_randomInteger();
}


int prime_return ()
{
  return prime_result;
}


/*
  Algorithm core functions
*/

unsigned char prime_divides ( unsigned int n, unsigned int m )
{
  return ( m % n == 0 );
}


unsigned char prime_even ( unsigned int n )
{
  return ( prime_divides ( 2, n ) );
}


unsigned char prime_prime ( unsigned int n )
{
  unsigned int i;
  if ( prime_even ( n ) )
    return ( n == 2 );
  _Pragma( "loopbound min 0 max 16" )               
  for ( i = 3; i * i <= n; i += 2 ) {
    if ( prime_divides ( i, n ) ) /* ai: loop here min 0 max 357 end; */
      return 0;
  }
  return ( n > 1 );
}


void prime_swap ( unsigned int *a, unsigned int *b )
{
  unsigned int tmp = *a;
  *a = *b;
  *b = tmp;
}


/*
  Main functions
*/

void _Pragma( "entrypoint" ) prime_main()
{
  prime_swap ( &prime_x, &prime_y );

  prime_result = !( !prime_prime( prime_x ) && !prime_prime( prime_y ) );
}


/* changed: runs runs times, run k with the seed k % 8095 */
int main( int argc, char **argv )
{
  int runs = argc > 1 ? atoi( argv[ 1 ] ) : 1;
  unsigned h = 0;
  for ( int k = 0; k < runs; k ++ ) {
    prime_init( k % 8095 );
    prime_main();
    if ( k == 0 )
      fprintf( stderr, "run 0 check: %d\n", prime_return() );
    h = h * 31 + ( unsigned ) prime_return();
  }
  printf( "runs %d hash %u\n", runs, h );
  return 0;
}


