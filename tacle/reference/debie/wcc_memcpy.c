/* Origin: TACLeBench, github.com/tacle/tacle-bench @ c6a0d73e47
   (bench/parallel/DEBIE/code/arch/x86/wcc_memcpy.c), copied unchanged below this comment
   (all files of code/, code/harness/ and code/arch/x86/ are in this one
   directory, as the x86 build.sh include paths see them).
   Licence: the debie1 Terms of Use of May 2014, terms_of_use-2014-05.pdf beside
   this file (see README.txt); they replace the older notice in the header below. */

#include "keyword.h"

void wcc_memcpy( void *dest, void *src, int size )
{
  int i;
  _Pragma( "loopbound min 2 max 4" )
  for ( i = 0; i < size; i++ )
    ( ( unsigned char * )dest )[ i ] = ( ( unsigned char * )src )[ i ];
  return;
}
