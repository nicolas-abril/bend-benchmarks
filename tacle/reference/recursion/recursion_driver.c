/* Origin: written for nicolas-abril/bend-benchmarks from TACLeBench's
   recursion.c (tacle/tacle-bench @ c6a0d73e47).
   Changed (marked "changed"): recursion_fib's recursion ends in
   recursion_base (TACLeBench: 1); main runs recursion_init and recursion_main
   RUNS times, run k with recursion_base = 1 + k % 1024, and prints the run
   count and a hash of every run's result (h = h * 31 + result, 32-bit), and
   on stderr how many runs failed recursion_return's check (scaled: the
   result is 89 recursion_base).
   Build: cc -O2 recursion_driver.c; run: ./a.out RUNS.
   Licence: "May be used, modified, and re-distributed freely.", in the header
   below. */

#include <stdio.h>
#include <stdlib.h>
/*
  This program is part of the TACLeBench benchmark suite.
  Version V 1.x

  Name: recursion

  Author: unknown

  Function: recursion is a recursion program.
    This program computes the Fibonacci number recursively.

  Source: MRTC
          http://www.mrtc.mdh.se/projects/wcet/wcet_bench/recursion/recursion.c

  Changes: no major functional changes

  License: May be used, modified, and re-distributed freely.

*/


/*
   Global Variables
*/
int recursion_result;
int recursion_input;
int recursion_base; /* changed */

/*
  Forward declaration of functions
*/
int recursion_fib( int i );
void recursion_main( void );
void recursion_init( void );
int recursion_return( void );
int main ( int argc, char **argv ); /* changed */


void recursion_init()
{
  int volatile temp_input = 10;
  recursion_input = temp_input;
}


int recursion_fib( int i )
{
  if ( i == 0 )
    return recursion_base; /* changed: recursion_base */
  if ( i == 1 )
    return recursion_base; /* changed: recursion_base */

  return recursion_fib( i - 1 ) + recursion_fib( i - 2 );
}

int recursion_return()
{
  return ( recursion_result  + ( -89 ) * recursion_base ) != 0; /* changed: * recursion_base */
}

void _Pragma( "entrypoint" ) recursion_main( void )
{
  _Pragma( "marker recursivecall" )
  _Pragma( "flowrestriction 1*fib <= 177*recursivecall" )
  recursion_result = recursion_fib( recursion_input );
}

/* changed: runs runs times, run k with recursion_base = 1 + k % 1024 */
int main( int argc, char **argv )
{
  int runs = argc > 1 ? atoi( argv[ 1 ] ) : 1;
  unsigned h = 0;
  int bad = 0;
  for ( int k = 0; k < runs; k ++ ) {
    recursion_base = 1 + k % 1024;
    recursion_init();
    recursion_main();
    bad += recursion_return();
    h = h * 31 + ( unsigned ) recursion_result;
  }
  printf( "runs %d hash %u\n", runs, h );
  fprintf( stderr, "bad runs: %d\n", bad );
  return 0;
}
