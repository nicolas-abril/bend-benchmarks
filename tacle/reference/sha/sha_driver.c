/* Origin: written for nicolas-abril/bend-benchmarks from TACLeBench's sha
   (tacle/tacle-bench @ c6a0d73e47: sha.h, memhelper.h, memcpy.h, memset.h,
   memhelper.c, memcpy.c, memset.c, sha.c, in that order, in one file, and
   input_small.c included).
   Changed (marked "changed"): LONG and op_t are unsigned int (TACLeBench
   targets 32-bit machines, where unsigned long is 32 bits; on a 64-bit host
   sha_byte_reverse would swap 8-byte words and the glibc copy, whose
   misaligned branch copies nothing, would see sha_info.data misaligned);
   the files' own #includes are dropped (one file; printf and atoi declared
   by hand, as sha.h's size_t clashes with the system headers); main runs
   sha_init and sha_main runs times, run k first adding 1 to input byte
   k mod 32743 (so the input changes every run), and prints the run count
   and a hash (h = h * 31 + word, 32-bit) of every run's 5 digest words, and
   on stderr how many runs sha_return flagged (it checks the bit count).
   Build: cc -O2 sha_driver.c; run: ./a.out RUNS.
   Licence: the GNU LGPL (sha.c, memhelper.h, memset.c, memset.h), the FSF
   copyright of glibc (memcpy.c, memcpy.h, memhelper.c), "May be used,
   modified, and re-distributed freely" (sha.h, input_small.c), as each
   file's header below says. */

int printf( const char *restrict format, ... ); /* changed */
int dprintf( int fd, const char *restrict format, ... ); /* changed */
int atoi( const char *s ); /* changed */

/*

  This program is part of the TACLeBench benchmark suite.
  Version V 1.x

  Name: sha.h

  Author: Peter C. Gutmann's (heavily modified by Uwe Hollerbach)

  NIST Secure Hash Algorithm

  Source: Peter C. Gutmann's implementation as found in Applied Cryptography by Bruce Schneier

  Changes: no major functional changes

  License: May be used, modified, and re-distributed freely.
*/

#ifndef SHA_H
#define SHA_H

/* Useful defines & typedefs */

typedef unsigned char BYTE;
typedef unsigned int LONG; /* changed: unsigned long */
typedef unsigned size_t;

/* Type to use for unaligned operations. */
#define SHA_BLOCKSIZE   64
#define SHA_DIGESTSIZE    20
#define LITTLE_ENDIAN
#define NULL ((void*)0)

extern unsigned volatile char sha_data[ 32743 ];

struct SHA_MY_FILE {
  unsigned volatile char *data;
  size_t size;
  unsigned cur_pos;
};

struct SHA_INFO {
  LONG digest[ 5 ];   /* message digest */
  LONG count_lo, count_hi;  /* 64-bit bit count */
  LONG data[ 16 ];    /* SHA data buffer */
};

/*
  Forward declaration of functions
*/
void sha_transform( struct SHA_INFO * );
void sha_byte_reverse( LONG *buffer, int count );
void sha_init( void );
size_t sha_fread( void *, size_t, size_t, struct SHA_MY_FILE * );
void sha_update( struct SHA_INFO *, BYTE *, int );
void sha_final( struct SHA_INFO * );
void sha_stream( struct SHA_INFO *, struct SHA_MY_FILE * );
void sha_main( void );
int sha_return ( void );
int main( int argc, char **argv ); /* changed */

#endif  // SHA_H


/*

  This program is part of the TACLeBench benchmark suite.
  Version V 1.x

  Name: memhelper.h

  Author: Peter C. Gutmann's (heavily modified by Uwe Hollerbach)

  NIST Secure Hash Algorithm

  Source: Peter C. Gutmann's implementation as found in Applied Cryptography by Bruce Schneier

  License: GNU Lesser General Public License

  Changes: no major functional changes

*/

#ifndef MEM_HELPER_H
#define MEM_HELPER_H

/* changed: one file: include "sha.h" */

void sha_wordcopy_fwd_aligned( long int dstp, long int srcp, size_t len );

/* Type to use for aligned memory operations.
   This should normally be the biggest type supported by a single load
   and store.  */
#define op_t  unsigned int /* changed: unsigned long int */
#define OPSIZ (sizeof(op_t))

/* Threshold value for when to enter the unrolled loops.  */
#define OP_T_THRES  16

#define PAGE_COPY_FWD_MAYBE(dstp, srcp, nbytes_left, nbytes)
#define MERGE(w0, sh_1, w1, sh_2) (((w0) >> (sh_1)) | ((w1) << (sh_2)))


/* Copy *up to* NBYTES bytes from SRC_BP to DST_BP, with
   the assumption that DST_BP is aligned on an OPSIZ multiple.  If
   not all bytes could be easily copied, store remaining number of bytes
   in NBYTES_LEFT, otherwise store 0.  */
#define WORD_COPY_FWD(dst_bp, src_bp, nbytes_left, nbytes)          \
    {                       \
      if (src_bp % OPSIZ == 0)                  \
  sha_wordcopy_fwd_aligned (dst_bp, src_bp, (nbytes) / OPSIZ);        \
      else                      \
      src_bp += (nbytes) & -OPSIZ;                \
      dst_bp += (nbytes) & -OPSIZ;                \
      (nbytes_left) = (nbytes) % OPSIZ;               \
    }

#endif  // MEM_HELPER_H


/*

  This program is part of the TACLeBench benchmark suite.
  Version V 1.x

  Name: memcpy.c

  Author: Torbjorn Granlund

  NIST Secure Hash Algorithm

  Copy memory to memory until the specified number of bytes
  has been copied. Overlap is NOT handled correctly.

  Source: GNU C Library

  Changes: no major functional changes

  License: Copyright (C) 1991, 1997, 2003 Free Software Foundation, Inc.
*/

/* changed: one file: include "memhelper.h" */
/* changed: one file: include "sha.h" */

void *sha_glibc_memcpy( void *dstpp, const void *srcpp, size_t len );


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
/* changed: one file: include "memhelper.h" */

void *sha_glibc_memset( void *dstpp, int c, size_t len );


/*

  This program is part of the TACLeBench benchmark suite.
  Version V 1.x

  Name: memhelper.c

  Author: Torbjorn Granlund

  NIST Secure Hash Algorithm

  Copy block beginning at SRCP to
  block beginning at DSTP with LEN `op_t' words (not LEN bytes!).
  Both SRCP and DSTP should be aligned for memory operations on `op_t's.

  Source: GNU C Library

  Changes: no major functional changes

  License: Copyright (C) 1991, 1997, 2003 Free Software Foundation, Inc.
*/

/* changed: one file: include "memhelper.h" */
/* changed: printf declared above */
/* sha_wordcopy_fwd_aligned -- Copy block beginning at SRCP to
   block beginning at DSTP with LEN `op_t' words (not LEN bytes!).
   Both SRCP and DSTP should be aligned for memory operations on `op_t's.
*/

void sha_wordcopy_fwd_aligned( long int dstp, long int srcp, size_t len )
{
  op_t a0 = 0;
  op_t a1 = 0;
  char switch_target;

  switch ( len % 8 ) {
    case 2:
      a0 = ( ( op_t * ) srcp )[ 0 ];
      srcp -= 6 * OPSIZ;
      dstp -= 7 * OPSIZ;
      len += 6;
      switch_target = 1;
      break;
    case 3:
      a1 = ( ( op_t * ) srcp )[ 0 ];
      srcp -= 5 * OPSIZ;
      dstp -= 6 * OPSIZ;
      len += 5;
      switch_target = 2;
      break;
    case 4:
      a0 = ( ( op_t * ) srcp )[ 0 ];
      srcp -= 4 * OPSIZ;
      dstp -= 5 * OPSIZ;
      len += 4;
      switch_target = 3;
      break;
    case 5:
      a1 = ( ( op_t * ) srcp )[ 0 ];
      srcp -= 3 * OPSIZ;
      dstp -= 4 * OPSIZ;
      len += 3;
      switch_target = 4;
      break;
    case 6:
      a0 = ( ( op_t * ) srcp )[ 0 ];
      srcp -= 2 * OPSIZ;
      dstp -= 3 * OPSIZ;
      len += 2;
      switch_target = 5;
      break;
    case 7:
      a1 = ( ( op_t * ) srcp )[ 0 ];
      srcp -= 1 * OPSIZ;
      dstp -= 2 * OPSIZ;
      len += 1;
      switch_target = 6;
      break;
    case 0:
      if ( OP_T_THRES <= 3 * OPSIZ && len == 0 )
        return;
      a0 = ( ( op_t * ) srcp )[ 0 ];
      srcp -= 0 * OPSIZ;
      dstp -= 1 * OPSIZ;
      switch_target = 7;
      break;
    case 1:
      a1 = ( ( op_t * ) srcp )[ 0 ];
      srcp -= -1 * OPSIZ;
      dstp -= 0 * OPSIZ;
      len -= 1;
      if ( OP_T_THRES <= 3 * OPSIZ && len == 0 ) {
        ( ( op_t * ) dstp )[ 0 ] = a1;
        return;
      } else {
        switch_target = 8;
        break;
      }
  }

  _Pragma( "loopbound min 1 max 2" )            //max 1
  do {
    switch ( switch_target ) {
      case 8:
        a0 = ( ( op_t * ) srcp )[ 0 ];
        ( ( op_t * ) dstp )[ 0 ] = a1;
        break;
      case 7:
        a1 = ( ( op_t * ) srcp )[ 1 ];
        ( ( op_t * ) dstp )[ 1 ] = a0;
        break;
      case 6:
        a0 = ( ( op_t * ) srcp )[ 2 ];
        ( ( op_t * ) dstp )[ 2 ] = a1;
        break;
      case 5:
        a1 = ( ( op_t * ) srcp )[ 3 ];
        ( ( op_t * ) dstp )[ 3 ] = a0;
        break;
      case 4:
        a0 = ( ( op_t * ) srcp )[ 4 ];
        ( ( op_t * ) dstp )[ 4 ] = a1;
        break;
      case 3:
        a1 = ( ( op_t * ) srcp )[ 5 ];
        ( ( op_t * ) dstp )[ 5 ] = a0;
        break;
      case 2:
        a0 = ( ( op_t * ) srcp )[ 6 ];
        ( ( op_t * ) dstp )[ 6 ] = a1;
        break;
      case 1:
        a1 = ( ( op_t * ) srcp )[ 7 ];
        ( ( op_t * ) dstp )[ 7 ] = a0;
        break;
    }

    srcp += 8 * OPSIZ;
    dstp += 8 * OPSIZ;
    len -= 8;
    switch_target = 8;
  } while ( len != 0 );

  ( ( op_t * ) dstp )[ 0 ] = a1;
}


/*

  This program is part of the TACLeBench benchmark suite.
  Version V 1.x

  Name: memcpy.c

  Author: Torbjorn Granlund

  NIST Secure Hash Algorithm

  Copy memory to memory until the specified number of bytes
  has been copied. Overlap is NOT handled correctly.

  Source: GNU C Library

  Changes: no major functional changes

  License: Copyright (C) 1991, 1997, 2003 Free Software Foundation, Inc.
*/

/* changed: one file: include "memcpy.h" */

void *sha_glibc_memcpy( void *dstpp, const void *srcpp, size_t len )
{
  unsigned long int dstp = ( long int ) dstpp;
  unsigned long int srcp = ( long int ) srcpp;
  size_t __nbytes;

  /* Copy from the beginning to the end.  */

  /* If there not too few bytes to copy, use word copy.  */
  if ( len >= OP_T_THRES ) {
    /* Copy just a few bytes to make DSTP aligned.  */
    len -= ( -dstp ) % OPSIZ;

    __nbytes = ( -dstp ) % OPSIZ;
    _Pragma( "loopbound min 0 max 0" )
    while ( __nbytes > 0 ) {
      BYTE __x = ( ( BYTE * ) srcp )[ 0 ];
      srcp += 1;
      __nbytes -= 1;
      ( ( BYTE * ) dstp )[ 0 ] = __x;
      dstp += 1;
    }

    /* Copy whole pages from SRCP to DSTP by virtual address manipulation,
      as much as possible.  */

    PAGE_COPY_FWD_MAYBE ( dstp, srcp, len, len );

    /* Copy from SRCP to DSTP taking advantage of the known alignment of
      DSTP.  Number of bytes remaining is put in the third argument,
      i.e. in LEN.  This number may vary from machine to machine.  */

    WORD_COPY_FWD ( dstp, srcp, len, len );

    /* Fall out and copy the tail.  */
  }

  /* There are just a few bytes to copy.  Use byte memory operations.  */
  __nbytes = len;
  _Pragma( "loopbound min 0 max 7" )
  while ( __nbytes > 0 ) {
    BYTE __x = ( ( BYTE * ) srcp )[ 0 ];
    srcp += 1;
    __nbytes -= 1;
    ( ( BYTE * ) dstp )[ 0 ] = __x;
    dstp += 1;
  }

  return dstpp;
}


/*

  This program is part of the TACLeBench benchmark suite.
  Version V 1.x

  Name: menset.h

  Author: Torbjorn Granlund

  NIST Secure Hash Algorithm

  Copy memory to memory until the specified number of bytes
  has been copied. Overlap is NOT handled correctly.

  Source: GNU C Library

  Changes: no major functional changes

  License: GNU Lesser General Public License
*/
/* changed: one file: include "memset.h" */
/* changed: printf declared above */

void *sha_glibc_memset( void *dstpp, int c, size_t len )
{
  long int dstp = ( long int ) dstpp;

  if ( len >= 8 ) {
    size_t xlen;
    op_t cccc;

    cccc = ( unsigned char ) c;
    cccc |= cccc << 8;
    cccc |= cccc << 16;
    if ( OPSIZ > 4 )
      /* Do the shift in two steps to avoid warning if long has 32 bits.  */
      cccc |= ( cccc << 16 ) << 16;

    /* There are at least some bytes to set.
      No need to test for LEN == 0 in this alignment loop.  */
    _Pragma( "loopbound min 3 max 3" )
    while ( dstp % OPSIZ != 0 ) {
      ( ( BYTE * ) dstp )[ 0 ] = c;
      dstp += 1;
      len -= 1;
    }

    /* Write 8 `op_t' per iteration until less than 8 `op_t' remain.  */
    xlen = len / ( OPSIZ * 8 );
    _Pragma( "loopbound min 0 max 1" )
    while ( xlen > 0 ) {
      ( ( op_t * ) dstp )[ 0 ] = cccc;
      ( ( op_t * ) dstp )[ 1 ] = cccc;
      ( ( op_t * ) dstp )[ 2 ] = cccc;
      ( ( op_t * ) dstp )[ 3 ] = cccc;
      ( ( op_t * ) dstp )[ 4 ] = cccc;
      ( ( op_t * ) dstp )[ 5 ] = cccc;
      ( ( op_t * ) dstp )[ 6 ] = cccc;
      ( ( op_t * ) dstp )[ 7 ] = cccc;
      dstp += 8 * OPSIZ;
      xlen -= 1;
    }
    len %= OPSIZ * 8;

    /* Write 1 `op_t' per iteration until less than OPSIZ bytes remain.  */
    xlen = len / OPSIZ;
    _Pragma( "loopbound min 1 max 2" )      
    while ( xlen > 0 ) {
      ( ( op_t * ) dstp )[ 0 ] = cccc;
      dstp += OPSIZ;
      xlen -= 1;
    }
    len %= OPSIZ;
  }

  /* Write the last few bytes.  */
  _Pragma( "loopbound min 0 max 0" )
  while ( len > 0 ) {
    ( ( BYTE * ) dstp )[ 0 ] = c;
    dstp += 1;
    len -= 1;
  }

  return ( void * )dstpp;
}


#include "input_small.c" /* changed: included */

/*

  This program is part of the TACLeBench benchmark suite.
  Version V 1.x

  Name: sha.c

  Author: Peter C. Gutmann's (heavily modified by Uwe Hollerbach)

  NIST Secure Hash Algorithm

  Source: Peter C. Gutmann's implementation as found in Applied Cryptography by Bruce Schneier

  Changes: no major functional changes

  License: GNU Lesser General Public License

*/

/* changed: one file: include "memcpy.h" */
/* changed: one file: include "memset.h" */
/* changed: one file: include "sha.h" */

/*
  Declaration of global variables
*/
struct SHA_INFO sha_info;

/* SHA f()-functions */
#define f1(x,y,z) ((x & y) | (~x & z))
#define f2(x,y,z) (x ^ y ^ z)
#define f3(x,y,z) ((x & y) | (x & z) | (y & z))
#define f4(x,y,z) (x ^ y ^ z)

/* SHA constants */
#define CONST1  0x5a827999L
#define CONST2  0x6ed9eba1L
#define CONST3  0x8f1bbcdcL
#define CONST4  0xca62c1d6L

#define BLOCK_SIZE 8192

/* 32-bit rotate */

#define ROT32(x,n) ((x << n) | (x >> (32 - n)))

#define FUNC(n,i)      \
    temp = ROT32(A,5) + f##n(B,C,D) + E + W[ i ] + CONST##n; \
    E = D; D = C; C = ROT32(B,30); B = A; A = temp

/* do SHA transformation */
void sha_transform( struct SHA_INFO *sha_info )
{
  int i;
  LONG temp, A, B, C, D, E, W[ 80 ];

  _Pragma( "loopbound min 16 max 16" )
  for ( i = 0; i < 16; ++i )
    W[ i ] = sha_info->data[ i ];
  _Pragma( "loopbound min 64 max 64" )
  for ( i = 16; i < 80; ++i )
    W[ i ] = W[ i - 3 ] ^ W[ i - 8 ] ^ W[ i - 14 ] ^ W[ i - 16 ];

  A = sha_info->digest[ 0 ];
  B = sha_info->digest[ 1 ];
  C = sha_info->digest[ 2 ];
  D = sha_info->digest[ 3 ];
  E = sha_info->digest[ 4 ];


  _Pragma( "loopbound min 20 max 20" )
  for ( i = 0; i < 20; ++i ) {
    FUNC( 1, i );
  }
  _Pragma( "loopbound min 20 max 20" )
  for ( i = 20; i < 40; ++i ) {
    FUNC( 2, i );
  }
  _Pragma( "loopbound min 20 max 20" )
  for ( i = 40; i < 60; ++i ) {
    FUNC( 3, i );
  }
  _Pragma( "loopbound min 20 max 20" )
  for ( i = 60; i < 80; ++i ) {
    FUNC( 4, i );
  }
  sha_info->digest[ 0 ] += A;
  sha_info->digest[ 1 ] += B;
  sha_info->digest[ 2 ] += C;
  sha_info->digest[ 3 ] += D;
  sha_info->digest[ 4 ] += E;
}


/* change endianness of data */
void sha_byte_reverse( LONG *buffer, int count )
{
  int i;
  BYTE ct[ 4 ], *cp;

  count /= sizeof( LONG );
  cp = ( BYTE * ) buffer;
  _Pragma( "loopbound min 16 max 16" )
  for ( i = 0; i < count; ++i ) {
    ct[ 0 ] = cp[ 0 ];
    ct[ 1 ] = cp[ 1 ];
    ct[ 2 ] = cp[ 2 ];
    ct[ 3 ] = cp[ 3 ];
    cp[ 0 ] = ct[ 3 ];
    cp[ 1 ] = ct[ 2 ];
    cp[ 2 ] = ct[ 1 ];
    cp[ 3 ] = ct[ 0 ];
    cp += sizeof( LONG );
  }
}

/* initialize the SHA digest */
void sha_init( void )
{
  int i;
  sha_info.digest[ 0 ] = 0x67452301L;
  sha_info.digest[ 1 ] = 0xefcdab89L;
  sha_info.digest[ 2 ] = 0x98badcfeL;
  sha_info.digest[ 3 ] = 0x10325476L;
  sha_info.digest[ 4 ] = 0xc3d2e1f0L;
  sha_info.count_lo = 0L;
  sha_info.count_hi = 0L;
  for ( i = 0; i < 16; i++ )
    sha_info.data[ i ] = 0;
}

size_t sha_fread( void *ptr, size_t size, size_t count,
                  struct SHA_MY_FILE *stream )
{
  unsigned i = stream->cur_pos, i2 = 0;
  size_t number_of_chars_to_read =
    stream->size - stream->cur_pos >= size * count ?
    size * count : stream->size - stream->cur_pos;
  _Pragma( "loopbound min 0 max 8192" )
  while ( i < stream->cur_pos + number_of_chars_to_read )
    ( ( unsigned char * )ptr )[ i2++ ] = stream->data[ i++ ];
  stream->cur_pos += number_of_chars_to_read;
  return ( number_of_chars_to_read );
}

/* update the SHA digest */
void sha_update( struct SHA_INFO *sha_info, BYTE *buffer, int count )
{
  if ( ( sha_info->count_lo + ( ( LONG ) count << 3 ) ) < sha_info->count_lo )
    ++sha_info->count_hi;
  sha_info->count_lo += ( LONG ) count << 3;
  sha_info->count_hi += ( LONG ) count >> 29;
  _Pragma( "loopbound min 8 max 128" )
  while ( count >= SHA_BLOCKSIZE ) {
    sha_glibc_memcpy( sha_info->data, buffer, SHA_BLOCKSIZE );
    sha_byte_reverse( sha_info->data, SHA_BLOCKSIZE );
    sha_transform( sha_info );
    buffer += SHA_BLOCKSIZE;
    count -= SHA_BLOCKSIZE;
  }

  sha_glibc_memcpy( sha_info->data, buffer, count );
}

/* finish computing the SHA digest */
void sha_final( struct SHA_INFO *sha_info )
{
  int count;
  LONG lo_bit_count, hi_bit_count;

  lo_bit_count = sha_info->count_lo;
  hi_bit_count = sha_info->count_hi;
  count = ( int ) ( ( lo_bit_count >> 3 ) & 0x3f );
  ( ( BYTE * ) sha_info->data )[ count++ ] = 0x80;
  if ( count > 56 ) {
    sha_glibc_memset( ( BYTE * ) &sha_info->data + count, 0, 64 - count );
    sha_byte_reverse( sha_info->data, SHA_BLOCKSIZE );
    sha_transform( sha_info );
    sha_glibc_memset( &sha_info->data, 0, 56 );
  } else
    sha_glibc_memset( ( BYTE * ) &sha_info->data + count, 0, 56 - count );

  sha_byte_reverse( sha_info->data, SHA_BLOCKSIZE );
  sha_info->data[ 14 ] = hi_bit_count;
  sha_info->data[ 15 ] = lo_bit_count;
  sha_transform( sha_info );
}

/* compute the SHA digest of a FILE stream */

void sha_stream( struct SHA_INFO *sha_info, struct SHA_MY_FILE *fin )
{
  int i;
  BYTE data[ BLOCK_SIZE ];
  _Pragma( "loopbound min 5 max 5" )
  while ( ( i = sha_fread( data, 1, BLOCK_SIZE, fin ) ) > 0 )
    sha_update( sha_info, data, i );

  sha_final( sha_info );
}

void _Pragma( "entrypoint" ) sha_main( void )
{
  struct SHA_MY_FILE fin;
  fin.data = sha_data;
  fin.size = 32743;  // set size = 3247552 for input_large
  fin.cur_pos = 0;
  sha_stream( &sha_info, &fin );
}

int sha_return( void )
{
  int sum = 0;
  sum = sha_info.data[ 14 ] + sha_info.data[ 15 ];
  return ( sum - 261944 != 0 );
}

/* changed: runs sha_init and sha_main runs times, run k with input byte
   k mod 32743 increased by 1 first */
int main ( int argc, char **argv )
{
  int runs = argc > 1 ? atoi( argv[ 1 ] ) : 1;
  unsigned h = 0;
  int bad = 0;
  for ( int k = 0; k < runs; k ++ ) {
    sha_data[ k % 32743 ] = ( unsigned char )( sha_data[ k % 32743 ] + 1 );
    sha_init();
    sha_main();
    bad += sha_return();
    for ( int i = 0; i < 5; i ++ )
      h = h * 31 + sha_info.digest[ i ];
  }
  printf( "runs %d hash %u\n", runs, h );
  dprintf( 2, "bad runs: %d\n", bad );
  return 0;
}
