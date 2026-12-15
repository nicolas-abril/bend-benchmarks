/* Origin: written for nicolas-abril/bend-benchmarks from TACLeBench's
   fac.c (tacle/tacle-bench @ c6a0d73e47).
   Changed (marked "changed"): fac_fac's recursion ends in fac_base
   (TACLeBench: 1); main runs fac_init and fac_main RUNS times, run k with
   fac_base = 1 + k % 1024, and prints the run count and a hash of every
   run's sum (h = h * 31 + sum, 32-bit), and on stderr how many runs failed
   fac_return's check (scaled: the sum is 154 fac_base).
   Build: cc -O2 fac_driver.c; run: ./a.out RUNS.
   Licence: public domain, as the header below says. */

#include <stdio.h>
#include <stdlib.h>
/*

  This program is part of the TACLeBench benchmark suite.
  Version V 1.x

  Name: fac

  Author: unknown

  Function: fac is a program to calculate factorials.
    This program computes the sum of the factorials
    from zero to five.

  Source: MRTC
          http://www.mrtc.mdh.se/projects/wcet/wcet_bench/fac/fac.c

  Changes: CS 2006/05/19: Changed loop bound from constant to variable.

  License: public domain

*/

/*
  Forward declaration of functions
*/
int fac_fac( int n );
void fac_init();
int fac_return();
void fac_main();
int main( int argc, char **argv ); /* changed */
/*
  Declaration of global variables
*/

int fac_s;
volatile int fac_n;
volatile int fac_base; /* changed */


/*
  Initialization- and return-value-related functions
*/


void fac_init()
{
  fac_s = 0;
  fac_n = 5;
}


int fac_return()
{
  int expected_result = 154 * fac_base; /* changed: * fac_base */
  return fac_s - expected_result;
}


/*
  Arithmetic math functions
*/


int fac_fac ( int n )
{
  if ( n == 0 )
    return fac_base; /* changed: fac_base */
  else
    return ( n * fac_fac ( n - 1 ) );
}


/*
  Main functions
*/


void _Pragma( "entrypoint" ) fac_main ()
{
  int i;

  _Pragma( "loopbound min 6 max 6" )
  for ( i = 0;  i <= fac_n; i++ ) {
    _Pragma( "marker recursivecall" )
    fac_s += fac_fac ( i );
    _Pragma( "flowrestriction 1*fac_fac <= 6*recursivecall" )
  }
}


/* changed: runs runs times, run k with fac_base = 1 + k % 1024 */
int main ( int argc, char **argv )
{
  int runs = argc > 1 ? atoi( argv[ 1 ] ) : 1;
  unsigned h = 0;
  int bad = 0;
  for ( int k = 0; k < runs; k ++ ) {
    fac_base = 1 + k % 1024;
    fac_init();
    fac_main();
    bad += fac_return() != 0;
    h = h * 31 + ( unsigned ) fac_s;
  }
  printf( "runs %d hash %u\n", runs, h );
  fprintf( stderr, "bad runs: %d\n", bad );
  return 0;
}

