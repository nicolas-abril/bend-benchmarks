/* Origin: TACLeBench, github.com/tacle/tacle-bench @ c6a0d73e47
   (bench/app/powerwindow/wcclib.c), copied unchanged below this comment.
   Licence: none stated in this file; powerwindow is under the GNU General Public License (see powerwindow.c). */
#include "wcclib.h"


void *wcclib_memset( void *s, int c, size_t n )
{
  unsigned char *p = s;

  _Pragma( "loopbound min 1 max 368" )
  while ( n-- )
    *p++ = ( unsigned char ) c;
  return ( s );
}
