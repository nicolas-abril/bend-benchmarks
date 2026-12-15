/* Origin: written for nicolas-abril/bend-benchmarks from TACLeBench's
   audiobeam.c (tacle/tacle-bench @ c6a0d73e47, bench/sequential/audiobeam).
   Changed (marked "changed"): all float (Bend has no double): audiobeam_M_PI
   and the Hamming weights' 0.54 and 0.46 are float constants, so the weights
   are computed in float where audiobeam.c promotes them to double; no FMA
   contraction (the pragma below); calc_single_pos keeps max_delay and the
   results for main. main runs audiobeam_init once, then audiobeam_main runs
   times: before run k it resets the input position, the checksum and the
   simulated heap (audiobeamlibmalloc.c), and moves the source by
   (k mod 1024) * 2^-22 along x (1.16770 .. 1.16794). It prints the run count
   and a hash (h = h * 31 + value, 32-bit) of each run's 371 beamformed
   samples (IEEE bits) and its checksum (an int); stderr has run 0's values
   and how many runs had a max_delay other than 14 or an audiobeam_return
   other than 0 (TACLeBench's run gives 0). audiobeamlibm.c,
   audiobeamlibmalloc.c and audiobeaminput.c (with the .h files beside them)
   are included unchanged.
   Build: cc -O2 audiobeam_driver.c; run: ./a.out RUNS.
   Licence: MIT (license.txt beside this file); audiobeamlibm.c carries Sun
   Microsystems' notice. */

#pragma STDC FP_CONTRACT OFF /* changed */
#include <stdio.h>
#include <stdlib.h>
/*

  This program is part of the TACLeBench benchmark suite.
  Version V 2.0

  Name: audiobeam

  Author: Eugene Weinstein

  Function: Audio beam former

  Source: StreamIt
          http://groups.csail.mit.edu/cag/streamit/

  Changes: no functional changes

  License: see license.txt

*/


/*
  Include section
*/

#include "audiobeamlibm.h"
#include "audiobeamlibmalloc.h"
#include "audiobeam.h"
#undef audiobeam_M_PI /* changed */
#define audiobeam_M_PI 3.14159265358979323846f /* changed: f */

/*
  Forward declaration of functions
*/

void audiobeam_init();
int audiobeam_return();
void audiobeam_main( void );
int main( int argc, char **argv ); /* changed */
void audiobeam_preprocess_delays( struct audiobeam_PreprocessedDelays
                                  prep_delays[  ], float *delays );
float *audiobeam_parse_line( float *float_arr, int num_mic );
long int audiobeam_find_max_in_arr( float *arr, int size );
long int audiobeam_find_min_in_arr( float *arr, int size );
int audiobeam_wrapped_inc_offset( int i, int offset, int max_i );
int audiobeam_wrapped_dec_offset( int i, int offset, int max_i );
int audiobeam_wrapped_inc( int i, int max_i );
int audiobeam_wrapped_dec( int i, int max_i );
struct audiobeam_DataQueue *audiobeam_init_data_queue( int max_delay,
    int num_mic );
struct audiobeam_Delays *audiobeam_init_delays ( int num_angles, int num_mic );
void audiobeam_calc_distances( float *source_location,
                               float audiobeam_mic_locations[ 15 ][ 3 ],
                               float *distances,
                               int num_mic );
void audiobeam_calc_delays( float *distances, float *delays, int sound_speed,
                            int sampling_rate, int num_mic );
void audiobeam_adjust_delays( float *delays, int num_mic );
float *audiobeam_calc_weights_lr ( int num_mic );
float *audiobeam_calc_weights_left_only ( int num_mic );
float audiobeam_calculate_energy( float *samples, int num_samples );
float audiobeam_do_beamforming( struct audiobeam_PreprocessedDelays
                                preprocessed_delays[  ],
                                float **sample_queue,
                                int queue_head,
                                long int max_delay,
                                int num_mic,
                                float *weights );
int audiobeam_process_signal( struct audiobeam_Delays *delays, int num_mic,
                              float sampling_rate, float **beamform_results,
                              struct audiobeam_DataQueue *queue,
                              int num_beams, int window, float *weights );
int audiobeam_calc_beamforming_result( struct audiobeam_Delays *delays,
                                       float **beamform_results,
                                       float *energies,
                                       struct audiobeam_DataQueue *queue,
                                       int num_beams, int window,
                                       int hamming );
void audiobeam_calc_single_pos( float source_location[ 3 ],
                                float audiobeam_mic_locations[ 15 ][ 3 ],
                                int hamming );


/*
  Declaration of global variables
*/

extern float audiobeam_input[ 5760 ];
extern float audiobeam_mic_locations[ 15 ][ 3 ];
extern float audiobeam_source_location[ 3 ];
extern float audiobeam_origin_location[ 3 ];
int audiobeam_input_pos;
int audiobeam_checksum;
long int audiobeam_max_delay; /* changed: the run's max_delay, for main */
float *audiobeam_results; /* changed: the run's beamform_results[ 0 ], for main */


/*
  Initialization- and return-value-related functions
*/

void audiobeam_init()
{
  audiobeam_input_pos = 0;
  audiobeam_checksum = 0;

  unsigned int i;
  unsigned char *p;
  volatile char bitmask = 0;

  /*
    Apply volatile XOR-bitmask to entire input array.
  */
  p = ( unsigned char * ) &audiobeam_input[  0  ];
  _Pragma( "loopbound min 23040 max 23040" )
  for ( i = 0; i < sizeof( audiobeam_input ); ++i, ++p )
    *p ^= bitmask;

  p = ( unsigned char * ) &audiobeam_mic_locations[  0  ];
  _Pragma( "loopbound min 180 max 180" )
  for ( i = 0; i < sizeof( audiobeam_mic_locations ); ++i, ++p )
    *p ^= bitmask;

  p = ( unsigned char * ) &audiobeam_source_location[  0  ];
  _Pragma( "loopbound min 12 max 12" )
  for ( i = 0; i < sizeof( audiobeam_source_location ); ++i, ++p )
    *p ^= bitmask;

  p = ( unsigned char * ) &audiobeam_origin_location[  0  ];
  _Pragma( "loopbound min 12 max 12" )
  for ( i = 0; i < sizeof( audiobeam_origin_location ); ++i, ++p )
    *p ^= bitmask;
}


int audiobeam_return()
{
  return ( audiobeam_checksum + 1 != 0 );
}


/*
  Algorithm core functions
*/

void audiobeam_preprocess_delays( struct audiobeam_PreprocessedDelays
                                  prep_delays[  ], float *delays )
{
  int i;

  _Pragma( "loopbound min 15 max 15" )
  for ( i = 0; i < 15; i++ ) {
    prep_delays[ i ].delay = delays[ i ];
    prep_delays[ i ].high = ( int ) audiobeam_ceil( delays[ i ] );
    prep_delays[ i ].low = ( int ) audiobeam_floor( delays[ i ] );
    prep_delays[ i ].offset = delays[ i ] - prep_delays[ i ].low;
  }
}


float *audiobeam_parse_line( float *float_arr, int num_mic )
{
  int i;

  _Pragma( "loopbound min 15 max 15" )
  for ( i = 0; i < num_mic; i++ )
    float_arr[ i ] = audiobeam_input[ audiobeam_input_pos++ ];

  return float_arr;
}


long int audiobeam_find_max_in_arr( float *arr, int size )
{
  int i;
  float max = 0;

  _Pragma( "loopbound min 15 max 15" )
  for ( i = 0; i < size; i++ ) {
    if ( arr[ i ] > max )
      max = arr[ i ];
  }

  return audiobeam_ceil( max );
}


long int audiobeam_find_min_in_arr( float *arr, int size )
{
  int i;
  float min = arr[ 0 ];

  _Pragma( "loopbound min 15 max 15" )
  for ( i = 0; i < size; i++ ) {
    if ( arr[ i ] < min )
      min = arr[ i ];
  }

  return audiobeam_floor( min );
}


int audiobeam_wrapped_inc_offset( int i, int offset, int max_i )
{
  if ( i + offset > max_i )
    return ( i + offset - max_i - 1 );
  else
    return ( i + offset );
}


int audiobeam_wrapped_dec_offset( int i, int offset, int max_i )
{
  if ( i - offset < 0 )
    return ( max_i - ( offset - i ) + 1 );
  else
    return ( i - offset );
}


int audiobeam_wrapped_inc( int i, int max_i )
{
  return audiobeam_wrapped_inc_offset( i, 1, max_i );
}


int audiobeam_wrapped_dec( int i, int max_i )
{
  return audiobeam_wrapped_dec_offset( i, 1, max_i );
}


struct audiobeam_DataQueue *audiobeam_init_data_queue( int max_delay,
    int num_mic )
{
  int i, j;

  struct audiobeam_DataQueue *queue;
  queue = ( struct audiobeam_DataQueue * ) audiobeam_malloc( sizeof(
            struct audiobeam_DataQueue ) );
  queue->sample_queue = ( float ** ) audiobeam_malloc( ( max_delay + 1 )
                        * sizeof( float * ) );

  _Pragma( "loopbound min 15 max 15" )
  for ( i = 0; i < ( max_delay + 1 ); i++ ) {
    ( queue->sample_queue )[ i ] = ( float * ) audiobeam_malloc( num_mic
                                 * sizeof( float ) );
    _Pragma( "loopbound min 15 max 15" )
    for ( j = 0; j < num_mic; j++ ) {
      ( queue->sample_queue )[ i ][ j ] = 0.0; // Initialize values to 0
    }
  }

  queue->head = 0;
  queue->tail = 0;
  queue->full = 0;

  return queue;
}


struct audiobeam_Delays *audiobeam_init_delays ( int num_angles, int num_mic )
{
  struct audiobeam_Delays *delays;
  int i;

  delays = ( struct audiobeam_Delays * ) audiobeam_malloc( sizeof(
             struct audiobeam_Delays ) );

  // Initialize the delays array
  delays->delay_values = ( float ** ) audiobeam_malloc( num_angles
                         * sizeof( float * ) );

  _Pragma( "loopbound min 1 max 1" )
  for ( i = 0; i < ( num_angles ); i++ ) {
    delays->delay_values[ i ] = ( float * ) audiobeam_malloc( num_mic
                              * sizeof( float ) );
  }

  return delays;
}

void audiobeam_calc_distances( float *source_location,
                               float audiobeam_mic_locations[ 15 ][ 3 ],
                               float *distances,
                               int num_mic )
{
  int i;

  _Pragma( "loopbound min 15 max 15" )
  for ( i = 0; i < num_mic; i++ ) {
    distances[ i ] = ( audiobeam_sqrt( ( audiobeam_mic_locations[ i ][ 0 ]
                                       - source_location[ 0 ] ) *
                                     ( audiobeam_mic_locations[ i ][ 0 ]
                                       - source_location[ 0 ] ) +
                                     ( audiobeam_mic_locations[ i ][ 1 ]
                                       - source_location[ 1 ] ) *
                                     ( audiobeam_mic_locations[ i ][ 1 ]
                                       - source_location[ 1 ] ) +
                                     ( audiobeam_mic_locations[ i ][ 2 ]
                                       - source_location[ 2 ] ) *
                                     ( audiobeam_mic_locations[ i ][ 2 ]
                                       - source_location[ 2 ] ) ) );
  }
}


void audiobeam_calc_delays( float *distances, float *delays, int sound_speed,
                            int sampling_rate, int num_mic )
{
  int i;

  _Pragma( "loopbound min 15 max 15" )
  for ( i = 0; i < num_mic; i++ )
    delays[ i ] = ( distances[ i ] / sound_speed ) * sampling_rate;
}


void audiobeam_adjust_delays( float *delays, int num_mic )
{
  int i;
  long int min_delay = audiobeam_find_min_in_arr ( delays, num_mic ) - 1;

  _Pragma( "loopbound min 15 max 15" )
  for ( i = 0; i < num_mic; i++ )
    delays[ i ] -= min_delay;
}


float *audiobeam_calc_weights_lr ( int num_mic )
{
  float *weights = ( float * ) audiobeam_malloc( num_mic * sizeof( float ) );
  int index = 0;
  int y, z;

  int half = num_mic / 4;

  _Pragma( "loopbound min 0 max 0" )
  for ( z = 1; z >= -1; z -= 2 ) {
    _Pragma( "loopbound min 0 max 0" )
    for ( y = 0; y < half; y++ ) {
      weights[ index ] = 0.54f + 0.46f * audiobeam_cos( audiobeam_M_PI * y
                       / half ); /* changed: f */
      index++;
    }
    _Pragma( "loopbound min 0 max 0" )
    for ( y = 0; y < half; y++ ) {
      weights[ index ] = 0.54f + 0.46f * audiobeam_cos( audiobeam_M_PI * ( -y )
                       / half ); /* changed: f */
      index++;
    }
  }

  return weights;
}


float *audiobeam_calc_weights_left_only ( int num_mic )
{
  float *weights = ( float * ) audiobeam_malloc( num_mic * sizeof( float ) );
  int index = 0;
  int y;

  int half = num_mic / 2;

  _Pragma( "loopbound min 15 max 15" )
  for ( y = -half; y <= half; y++ ) {
    weights[ index ] = 0.54f + 0.46f * audiobeam_cos( audiobeam_M_PI * y / half ); /* changed: f */
    index++;
  }

  return weights;
}


float audiobeam_calculate_energy( float *samples, int num_samples )
{
  int i;
  float sum = 0.0;

  _Pragma( "loopbound min 0 max 0" )
  for ( i = 0; i < num_samples; i++ )
    sum += ( samples[ i ] * samples[ i ] );

  return sum;
}


float audiobeam_do_beamforming( struct audiobeam_PreprocessedDelays
                                preprocessed_delays[  ],
                                float **sample_queue,
                                int queue_head,
                                long int max_delay,
                                int num_mic,
                                float *weights )
{
  int i;
  float sum = 0;
  int delay_floor;
  int delay_ceil;
  int low_index;
  int high_index;
  float interpolated_value;

  // add up all the num_mic delayed samples
  _Pragma( "loopbound min 15 max 15" )
  for ( i = 0; i < num_mic; i++ ) {
    delay_floor = preprocessed_delays[ i ].low;
    delay_ceil = preprocessed_delays[ i ].high;

    // Inline wrap around here
    // Low index gets index of sample right before desired sample
    low_index = queue_head + delay_floor;
    if ( low_index > max_delay )
      low_index -= ( max_delay + 1 );

    // High index gets index of sample right after desired sample
    high_index = queue_head + delay_ceil;
    if ( high_index > max_delay )
      high_index -= ( max_delay + 1 );

    // i gives the value of the microphone we want. However, since
    // the array only has microphones first_mic to last_mic, we
    // need to offset our index by first_mic

    interpolated_value = ( ( ( sample_queue[ high_index ][ i ] -
                               sample_queue[ low_index ][ i ] )
                             * ( preprocessed_delays[ i ].offset ) )
                           + sample_queue[ low_index ][ i ] );

    // If we have microphone weights, multiply the value by the weight
    if ( weights != 0 )
      sum += ( interpolated_value * weights[ i ] );
    else
      sum += interpolated_value;
  }

  return sum;

}


int audiobeam_process_signal( struct audiobeam_Delays *delays, int num_mic,
                              float sampling_rate, float **beamform_results,
                              struct audiobeam_DataQueue *queue,
                              int num_beams, int window, float *weights )
{
  int i, j;
  float time_index = 0;
  float time_index_inc = ( 1.0f / sampling_rate ); /* changed: f */

  float value;

  int done = 0;

  struct audiobeam_PreprocessedDelays preprocessed_delays[ 15 ];

  audiobeam_preprocess_delays( preprocessed_delays, delays->delay_values[ 0 ] );

  _Pragma( "loopbound min 13 max 13" )
  for ( i = 0; i < delays->max_delay - 1; i++ ) {
    if ( audiobeam_input_pos < 5760 )
      audiobeam_parse_line( ( queue->sample_queue )[ queue->head ], 15 );
    else
      return -1;
    queue->head = audiobeam_wrapped_inc( queue->head, delays->max_delay );
  }
  _Pragma( "loopbound min 371 max 371" )
  for ( i = 0; ( i < window ) || ( window < 0 ) ; i++ ) {
    if ( audiobeam_input_pos < 5760 )
      audiobeam_parse_line( ( queue->sample_queue )[ queue->head ], 15 );
    else {
      done = 1;
      break;
    }

    _Pragma( "loopbound min 1 max 1" )
    for ( j = 0; j < num_beams; j++ ) {
      value = audiobeam_do_beamforming( preprocessed_delays,
                                        ( queue->sample_queue ),
                                        audiobeam_wrapped_inc( queue->head,
                                            delays->max_delay ),
                                        delays->max_delay, num_mic, weights );


      value = value / num_mic;

      if ( beamform_results != 0 )
        beamform_results[ j ][ i ] = value;
    }

    queue->tail = queue->head;
    queue->head = audiobeam_wrapped_inc( queue->head, delays->max_delay );

    time_index += time_index_inc;
  }

  return ( done );
}


int audiobeam_calc_beamforming_result( struct audiobeam_Delays *delays,
                                       float **beamform_results,
                                       float *energies,
                                       struct audiobeam_DataQueue *queue,
                                       int num_beams, int window,
                                       int hamming )
{
  int i;
  int done;
  float *weights = 0;

  if ( hamming ) {
    if ( ( 15 % 2 ) == 1 )
      weights = audiobeam_calc_weights_left_only( 15 );
    else
      weights = audiobeam_calc_weights_lr( 15 );
  }

  done = audiobeam_process_signal( delays, 15, 16000,
                                   beamform_results,
                                   queue, num_beams, window, weights );

  if ( beamform_results != 0 ) {
    _Pragma( "loopbound min 1 max 1" )
    for ( i = 0; i < num_beams; i++ )
      energies[ i ] = audiobeam_calculate_energy( beamform_results[ i ], window );
  }
  return done;
}


void audiobeam_calc_single_pos( float source_location[ 3 ],
                                float audiobeam_mic_locations[ 15 ][ 3 ],
                                int hamming )
{
  float mic_distances[ 15 ];
  struct audiobeam_Delays *delays = audiobeam_init_delays( 1, 15 );
  struct audiobeam_DataQueue *queue;

  float **beamform_results;
  float *energies;

  beamform_results = ( float ** ) audiobeam_malloc( 1 * sizeof( float * ) );
  beamform_results[ 0 ] = ( float * ) audiobeam_malloc( 384 * sizeof( float ) );
  energies = ( float * ) audiobeam_malloc( 1 * sizeof( float * ) );

  // Calculate distances from source to each of mics
  audiobeam_calc_distances( source_location, audiobeam_mic_locations,
                            mic_distances, 15 );

  audiobeam_calc_delays( mic_distances,
                         delays->delay_values[ 0 ],
                         342, 16000, 15 );

  audiobeam_adjust_delays( delays->delay_values[ 0 ], 15 );

  delays->max_delay = audiobeam_find_max_in_arr ( delays->delay_values[ 0 ], 15 );
  audiobeam_max_delay = delays->max_delay; /* changed */

  queue = audiobeam_init_data_queue( delays->max_delay, 15 );

  audiobeam_calc_beamforming_result( delays, beamform_results,
                                     energies, queue, 1, -1, hamming );

  audiobeam_checksum += beamform_results[ 0 ][ 0 ] * 1000;
  audiobeam_results = beamform_results[ 0 ]; /* changed */
}


/*
  Main functions
*/

void _Pragma( "entrypoint" ) audiobeam_main( void )
{
  char hamming = 1;
  audiobeam_calc_single_pos( audiobeam_source_location,
                             audiobeam_mic_locations,
                             hamming );
}


/* changed: main is at the end of this file */


#include "audiobeamlibm.c" /* changed: the library, unchanged */
#include "audiobeamlibmalloc.c" /* changed: unchanged */
#include "audiobeaminput.c" /* changed: the data, unchanged */

/* changed: runs audiobeam_main runs times, the source moved on run k */
int main( int argc, char **argv )
{
  int runs = argc > 1 ? atoi( argv[ 1 ] ) : 1;
  unsigned h = 0;
  int odd = 0, bad = 0;
  float x0;
  audiobeam_init();
  x0 = audiobeam_source_location[ 0 ];
  for ( int k = 0; k < runs; k ++ ) {
    audiobeam_input_pos = 0;
    audiobeam_checksum = 0;
    audiobeam_freeHeapPos = 0;
    audiobeam_source_location[ 0 ] = x0 + ( float )( k & 1023 ) * 2.38418579e-07f;
    audiobeam_main();
    for ( int i = 0; i < 371; i ++ ) {
      union {
        float f;
        unsigned u;
      } v;
      v.f = audiobeam_results[ i ];
      h = h * 31 + v.u;
    }
    h = h * 31 + ( unsigned ) audiobeam_checksum;
    odd += audiobeam_max_delay != 14;
    bad += audiobeam_return() != 0;
    if ( k == 0 )
      fprintf( stderr, "run 0: max_delay %ld, results %.9g %.9g .. %.9g, checksum %d\n",
               audiobeam_max_delay, audiobeam_results[ 0 ], audiobeam_results[ 1 ],
               audiobeam_results[ 370 ], audiobeam_checksum );
  }
  printf( "runs %d hash %u\n", runs, h );
  fprintf( stderr, "runs with max_delay != 14: %d, audiobeam_return != 0: %d\n", odd, bad );
  return 0;
}
