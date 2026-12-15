/* Origin: written for nicolas-abril/bend-benchmarks from TACLeBench's
   dijkstra.c (tacle/tacle-bench @ c6a0d73e47, bench/sequential/dijkstra).
   Changed (marked "changed"): dijkstra_main takes the run number k and runs
   its 20 searches from node (i + k) mod 100 to node (j + k) mod 100; main
   runs dijkstra_init once, then RUNS times resets the queue and checksum and
   runs dijkstra_main(k), and prints the run count and a hash of every run's
   checksum (h = h * 31 + checksum, 32-bit); on stderr, whether run 0 passes
   dijkstra_return, how many runs ran out of queue items, and the most queue
   items a search took. Build: cc -O2 dijkstra_driver.c; run: ./a.out RUNS.
   Licence: GPL, as dijkstra.c is (its header below). */

#include <stdio.h>
#include <stdlib.h>
#include "input.c" /* changed: one file to build */
/*

  This program is part of the TACLeBench benchmark suite.
  Version V 2.0

  Name: dijkstra

  Author: unknown

  Function: dijkstra finds the shortest path between nodes in a graph

  Source: network section of MiBench

  Changes: Made some variables local, compute checksum

  License: GPL

*/


/*
  Definitions of symbolic constants
*/
#define NONE 9999
#define OUT_OF_MEMORY -1
#define QUEUE_SIZE 1000

/*
  Type declarations
*/
struct _NODE {
  int dist;
  int prev;
};

struct _QITEM {
  int node;
  int dist;
  int prev;
  struct _QITEM *next;
};

/*
  Global variable definitions
*/
struct _NODE dijkstra_rgnNodes[ NUM_NODES ];

int dijkstra_queueCount;
int dijkstra_queueNext;
struct _QITEM *dijkstra_queueHead;
struct _QITEM dijkstra_queueItems[ QUEUE_SIZE ];

int dijkstra_checksum = 0;

/*
  Forward declaration of functions
*/
void dijkstra_init( void );
int dijkstra_return( void );
int dijkstra_enqueue( int node, int dist, int prev );
void dijkstra_dequeue( int *node, int *dist, int *prev );
int dijkstra_qcount( void );
int dijkstra_find( int chStart, int chEnd );
void dijkstra_main( int k ); /* changed */
int main( int argc, char **argv ); /* changed */
int dijkstra_maxnext = 0; /* changed */

void dijkstra_init( void )
{
  int i, k;
  volatile int x = 0;
  _Pragma( "loopbound min 100 max 100" )
  for ( i = 0; i < NUM_NODES; i++ ) {
    _Pragma( "loopbound min 100 max 100" )
    for ( k = 0; k < NUM_NODES; k++ )
      dijkstra_AdjMatrix[ i ][ k ] ^= x;
  }

  dijkstra_queueCount = 0;
  dijkstra_queueNext = 0;
  dijkstra_queueHead = ( struct _QITEM * )0;

  dijkstra_checksum = 0;
}

int dijkstra_return( void )
{
  return ( ( dijkstra_checksum == 25 ) ? 0 : -1 );
}

int dijkstra_enqueue( int node, int dist, int prev )
{
  struct _QITEM *newItem = &dijkstra_queueItems[ dijkstra_queueNext ];
  struct _QITEM *last = dijkstra_queueHead;

  if ( ++dijkstra_queueNext >= QUEUE_SIZE )
    return OUT_OF_MEMORY;
  if ( dijkstra_queueNext > dijkstra_maxnext ) /* changed */
    dijkstra_maxnext = dijkstra_queueNext; /* changed */
  newItem->node = node;
  newItem->dist = dist;
  newItem->prev = prev;
  newItem->next = 0;

  if ( !last )
    dijkstra_queueHead = newItem;
  else {
    _Pragma( "loopbound min 0 max 1000" )
    while ( last->next )
      last = last->next;
    last->next = newItem;
  }
  dijkstra_queueCount++;
  return 0;
}

void dijkstra_dequeue( int *node, int *dist, int *prev )
{
  if ( dijkstra_queueHead ) {
    *node = dijkstra_queueHead->node;
    *dist = dijkstra_queueHead->dist;
    *prev = dijkstra_queueHead->prev;
    dijkstra_queueHead = dijkstra_queueHead->next;
    dijkstra_queueCount--;
  }
}

int dijkstra_qcount( void )
{
  return ( dijkstra_queueCount );
}

int dijkstra_find( int chStart, int chEnd )
{
  int ch;
  int prev, node = 0;
  int cost, dist = 0;
  int i;

  _Pragma( "loopbound min 100 max 100" )
  for ( ch = 0; ch < NUM_NODES; ch++ ) {
    dijkstra_rgnNodes[ ch ].dist = NONE;
    dijkstra_rgnNodes[ ch ].prev = NONE;
  }

  if ( chStart == chEnd ) {
  } else {
    dijkstra_rgnNodes[ chStart ].dist = 0;
    dijkstra_rgnNodes[ chStart ].prev = NONE;

    if ( dijkstra_enqueue ( chStart, 0, NONE ) == OUT_OF_MEMORY )
      return OUT_OF_MEMORY;
    
    _Pragma( "loopbound min 100 max 1000" )
    while ( dijkstra_qcount() > 0 ) {
      dijkstra_dequeue ( &node, &dist, &prev );
      _Pragma( "loopbound min 100 max 100" )
      for ( i = 0; i < NUM_NODES; i++ ) {
        if ( ( cost = dijkstra_AdjMatrix[ node ][ i ] ) != NONE ) {
          if ( ( NONE == dijkstra_rgnNodes[ i ].dist ) ||
               ( dijkstra_rgnNodes[ i ].dist > ( cost + dist ) ) ) {
            dijkstra_rgnNodes[ i ].dist = dist + cost;
            dijkstra_rgnNodes[ i ].prev = node;
            if ( dijkstra_enqueue ( i, dist + cost, node ) == OUT_OF_MEMORY )
              return OUT_OF_MEMORY;
          }
        }
      }
    }
  }
  return 0;
}

void _Pragma( "entrypoint" ) dijkstra_main( int k ) /* changed: k */
{
  int i, j;

  /* finds 20 shortest paths between nodes */
  _Pragma( "loopbound min 20 max 20" )
  for ( i = 0, j = NUM_NODES / 2; i < 20; i++, j++ ) {
    j = j % NUM_NODES;
    if ( dijkstra_find( ( i + k ) % NUM_NODES, ( j + k ) % NUM_NODES ) == OUT_OF_MEMORY ) { /* changed: + k */
      dijkstra_checksum += OUT_OF_MEMORY;
      return;
    } else
      dijkstra_checksum += dijkstra_rgnNodes[ ( j + k ) % NUM_NODES ].dist; /* changed: + k */
    dijkstra_queueNext = 0;
  }
}

/* changed: runs dijkstra_main RUNS times, run k from the shifted nodes */
int main( int argc, char **argv )
{
  int runs = argc > 1 ? atoi( argv[ 1 ] ) : 1;
  unsigned h = 0;
  int oom = 0, ok0 = 0;
  dijkstra_init();
  for ( int k = 0; k < runs; k ++ ) {
    dijkstra_queueCount = 0;
    dijkstra_queueNext = 0;
    dijkstra_queueHead = ( struct _QITEM * )0;
    dijkstra_checksum = 0;
    dijkstra_main( k );
    if ( k == 0 )
      ok0 = dijkstra_return() == 0;
    if ( dijkstra_checksum < 0 )
      oom ++;
    h = h * 31 + ( unsigned ) dijkstra_checksum;
  }
  printf( "runs %d hash %u\n", runs, h );
  fprintf( stderr, "run 0 passes dijkstra_return: %d, runs out of queue items: %d, most queue items: %d\n", ok0, oom, dijkstra_maxnext );
  return 0;
}
