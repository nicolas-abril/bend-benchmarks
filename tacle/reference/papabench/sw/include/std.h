/* Origin: TACLeBench, github.com/tacle/tacle-bench @ c6a0d73e47
   (bench/parallel/PapaBench/sw/include/std.h), copied unchanged below this comment.
   Licence: GPL-2.0-or-later, as PapaBench is (README, COPYING); this file has no header. */
#ifndef STD_H
#define STD_H

#include <inttypes.h>

#ifndef FALSE
#define FALSE 0
#endif
#ifndef TRUE
#define TRUE (!FALSE)
#endif

typedef uint8_t bool_t; // Boolean values

#ifndef cbi
#define cbi(sfr, bit) (_SFR_BYTE(sfr) &= ~_BV(bit))
#endif
#ifndef sbi
#define sbi(sfr, bit) (_SFR_BYTE(sfr) |= _BV(bit))
#endif

#endif /* STD_H */
