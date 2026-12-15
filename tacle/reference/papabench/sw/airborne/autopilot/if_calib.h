/* Origin: TACLeBench, github.com/tacle/tacle-bench @ c6a0d73e47
   (bench/parallel/PapaBench/sw/airborne/autopilot/if_calib.h), copied unchanged below this comment.
   Licence: GPL-2.0-or-later, as PapaBench is (README, COPYING); this file has no header. */
#ifndef IF_CALIB_H

#include "link_fbw.h"

extern uint8_t  inflight_calib_mode;
void inflight_calib( bool_t calib_mode_changed );


#define IF_CALIB_MODE_NONE      0
#define IF_CALIB_MODE_DOWN      1
#define IF_CALIB_MODE_UP        2

#ifdef ANTON_T7
#define IF_CALIB_MODE_OF_PULSE(pprz) (pprz < TRESHOLD1 ? IF_CALIB_MODE_UP : \
              IF_CALIB_MODE_NONE)
#else
#define IF_CALIB_MODE_OF_PULSE(pprz) (pprz < TRESHOLD1 ? IF_CALIB_MODE_UP : \
              (pprz < TRESHOLD2 ? IF_CALIB_MODE_NONE :   \
                                   IF_CALIB_MODE_DOWN))
#endif /* ANTON_T7 */

#endif // IF_CALIB_H
