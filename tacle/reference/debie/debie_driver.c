/* Origin: written for nicolas-abril/bend-benchmarks from TACLeBench's DEBIE
   (debie1) benchmark (tacle/tacle-bench @ c6a0d73e47, bench/parallel/DEBIE),
   whose files are beside this one, unchanged. This driver builds the x86
   (intel/linux) program as one unit: it includes the program's .c files.
   Changed (only through the preprocessor, before the includes; no line of the
   program is edited):
   - the target hooks of problems.h and keyword.h print nothing:
     TARGET_INIT, TARGET_START_TEST, TARGET_REBOOT, FOR_PROBLEM and END_PROBLEM
     do nothing, TARGET_MARK keeps the round's count of checks, and
     TARGET_REPEAT_TEST repeats the test round (as the arm7-lpc2138 target of
     the benchmark does) runs times, hashing the state after each round;
   - debie.c's main is renamed debie_main and called from this file's main;
   - keyword.h comes first, so that the x86 types are the program's (the host
     stdint.h of stdio.h would make uint_least16_t a short), and msg_ctrl.h is
     included once (its include guard tests MSG_CTRL_H but defines MSR_CTRL_H).
   Output: the run (round) count, the checks of all rounds, the failed checks,
   and a hash (h = h * 31 + x, 32-bit) over each round's telemetry_data (120
   octets), science_data (35352 octets) and data_memory (65536 octets), then
   the round's checks, the failed checks, internal_time, total_adc_hits and
   mail_overflows. Build: cc -O2 debie_driver.c; run: ./a.out RUNS.
   Licence: the debie1 Terms of Use of May 2014, terms_of_use-2014-05.pdf beside
   this file (see README.txt). This driver is derived from the DEBIE-1
   on-board software developed by Space Systems Finland Ltd for Patria Aviation
   Oy; it is not the original software nor its complete form. */

#include "keyword.h"
#include "msg_ctrl.h"
#define MSG_CTRL_H
#include "problems.h"

int atoi ( const char * );

#undef TARGET_INIT
#undef TARGET_MARK
#undef TARGET_REBOOT
#undef TARGET_START_TEST
#undef TARGET_REPEAT_TEST
#undef FOR_PROBLEM
#undef END_PROBLEM
static void drv_mark ( void );
static int drv_repeat ( void );
#define TARGET_INIT
#define TARGET_MARK        drv_mark ()
#define TARGET_REBOOT
#define TARGET_START_TEST
#define TARGET_REPEAT_TEST drv_repeat ()
#define FOR_PROBLEM(P)
#define END_PROBLEM

#define main debie_main
#include "debie.c"
#undef main
#include "class.c"
#include "classtab.c"
#include "harness.c"
#include "health.c"
#include "hw_if.c"
#include "measure.c"
#include "target.c"
#include "tc_hand.c"
#include "telem.c"
#include "wcc_memcpy.c"

static int drv_runs, drv_round;
static unsigned int drv_checks, drv_all_checks, drv_hash;

static void drv_mark ( void )
{
  drv_checks = checks;
}

static void drv_bytes ( const void *p, unsigned int n )
{
  const unsigned char *b = p;
  unsigned int i;
  for ( i = 0; i < n; i++ )
    drv_hash = drv_hash * 31 + b[ i ];
}

static int drv_repeat ( void )
{
  drv_bytes ( &telemetry_data, sizeof ( telemetry_data ) );
  drv_bytes ( &science_data, sizeof ( science_data ) );
  drv_bytes ( data_memory, sizeof ( data_memory ) );
  drv_hash = drv_hash * 31 + drv_checks;
  drv_hash = drv_hash * 31 + ( unsigned int ) check_errors;
  drv_hash = drv_hash * 31 + internal_time;
  drv_hash = drv_hash * 31 + total_adc_hits;
  drv_hash = drv_hash * 31 + ( unsigned int ) mail_overflows;
  drv_all_checks += drv_checks;
  drv_round++;
  return drv_round < drv_runs;
}

int main ( int argc, char **argv )
{
  drv_runs = argc > 1 ? atoi ( argv[ 1 ] ) : 1;
  debie_main ();
  printf ( "runs %d\nchecks %u\nerrors %d\nhash %u\n",
           drv_runs, drv_all_checks, check_errors, drv_hash );
  return 0;
}
