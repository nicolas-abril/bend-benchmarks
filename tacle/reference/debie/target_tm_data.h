/* Origin: TACLeBench, github.com/tacle/tacle-bench @ c6a0d73e47
   (bench/parallel/DEBIE/code/arch/x86/target_tm_data.h), copied unchanged below this comment
   (all files of code/, code/harness/ and code/arch/x86/ are in this one
   directory, as the x86 build.sh include paths see them).
   Licence: the debie1 Terms of Use of May 2014, terms_of_use-2014-05.pdf beside
   this file (see README.txt); they replace the older notice in the header below. */

/*------------------------------------------------------------------------------

      Copyright (C) 1998 : Space Systems Finland Ltd.

   Space Systems Finland Ltd (SSF) allows you to use this version of
   the DEBIE-I DPU software for the specific purpose and under the
   specific conditions set forth in the Terms Of Use document enclosed
   with or attached to this software. In particular, the software
   remains the property of SSF and you must not distribute the software
   to third parties without written and signed authorization from SSF.

      System Name:   DEBIE DPU SW
      Module     :   target_tm_data.h

   The target-specific aspects of the Telemetry Data Structure.

   Based on the SSF file tm_data.h, rev 1.22, Mon May 31 10:10:12 1999.

  - * --------------------------------------------------------------------------
*/

#ifndef TARGET_TM_DATA_H
#define TARGET_TM_DATA_H

#define MAX_EVENTS   1261
/* Same as in the original DEBIE-1 SW, although there limited
   by the size of the data memory.
*/

#endif
