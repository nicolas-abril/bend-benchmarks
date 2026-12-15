/* Origin: TACLeBench, github.com/tacle/tacle-bench @ c6a0d73e47
   (bench/kernel/sha/memset.h), copied unchanged below this comment.
   Licence: GNU LGPL (sha.c, memhelper.h, memset.c), glibc copyright (memcpy.c,
   memhelper.c), "May be used, modified, and re-distributed freely" (sha.h,
   input_small.c), as its header says. */

/*

  This program is part of the TACLeBench benchmark suite.
  Version V 1.x

  Name: menset.h

  Author: Torbjorn Granlund

  NIST Secure Hash Algorithm

  Copy memory to memory until the specified number of bytes
  has been copied. Overlap is NOT handled correctly.

  Source: GNU C Library

  License: GNU Lesser General Public License

  Changes: no major functional changes
*/
#include "memhelper.h"

void *sha_glibc_memset( void *dstpp, int c, size_t len );

