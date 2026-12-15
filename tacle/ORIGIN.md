# Origin

Ports of TACLeBench (Falk et al., "TACLeBench: A Benchmark Collection to Support
Worst-Case Execution Time Research", WCET 2016; https://github.com/tacle/tacle-bench),
at commit c6a0d73e47bbd2bc86e34637156fb26dd4d5cf08 (2025-10-25). TACLeBench has
no licence of its own: every program carries its own, in its source headers or
in a licence file beside them. Each section below names the TACLeBench files a
program follows, their licence, the licence of the port, and what each file here
is.

Throughout:
- `reference/<program>/`: TACLeBench's files of the program, copied unchanged
  apart from an origin header prepended to each `.c` and `.h` (naming the
  upstream path and the licence); ChangeLogs, READMEs and licence files copied
  as they are. Only files whose licence allows redistribution are copied
  (`epic` and `susan` are not; see `README.md`).
- `reference/<program>/<program>_driver.c`: the program changed for this
  repository, saying so in its header, every changed line marked
  `/* changed */`; it is under the program's licence. Its output is the
  `expected.txt` of the port.
- `<program>/main.bend`: the Bend port, written for this repository. It is MIT
  (`LICENSES/this-repo-MIT`) unless its program's licence covers derived works:
  then it is under that licence, which its header names (GPL: `quicksort`,
  `dijkstra`, `powerwindow` (GPL, no version given; `LICENSES/GPL-2.0`),
  `lift` (GPL-3.0-or-later), `papabench` (GPL-2.0-or-later), `ammunition`
  (GPL-2.0 and LGPL-2.0); LGPL: `sha` (no version given; `LICENSES/LGPL-2.1`),
  `rosace` (LGPL-2.1-or-later); IJG: `jfdctint`, `cjpeg_transupp`,
  `cjpeg_wrbmp`; the debie1 terms of use: `debie`). Conditions that travel with
  the code (the SNU-RT acknowledgement, RSA's "derived from the RSA Data
  Security, Inc. MD5 Message-Digest Algorithm", Sun's fdlibm notice, Gladman's,
  Degener and Bormann's, Chen's and Bourgin's notices, DEBIE's provenance text)
  are in the port's header.
- `README.md`, `core.txt` and the `expected.txt` files: written for this
  repository.
- `LICENSES/GPL-2.0`, `GPL-3.0`, `LGPL-2.0`, `LGPL-2.1`: the FSF's texts
  (gnu.org); `LICENSES/tacle-*`: licence files and notices of single programs,
  named in their sections.


## binarysearch

Follows `bench/kernel/`: bench/kernel/binarysearch/binarysearch.c, ChangeLog.txt.

Licence: "May be used, modified, and re-distributed freely, but the SNU-RT Benchmark Suite must be acknowledged" (header); the acknowledgement is in the port's header; no separate LICENSES file

- `reference/binarysearch/binarysearch.c`, `ChangeLog.txt`: copied unchanged apart from an origin header on the `.c`.
- `reference/binarysearch/binarysearch_driver.c`: binarysearch.c changed for this repository (the key searched for is a parameter; a main that makes the records once, searches RUNS times for a key varied by the run number, and prints the port's output).

## bitcount

Follows `bench/kernel/`: bench/kernel/bitcount/bitcount.c, bitcnt_1.c, bitcnt_2.c, bitcnt_3.c, bitcnt_4.c, bitops.h, LICENSE, ChangeLog.txt.

Licence: "May be used, modified, and re-distributed freely." (headers); LICENSE: "From http://www.snippets.org/. This code is FREE with no restrictions.", copied to LICENSES/tacle-bitcount-free and named in the port's header

- `reference/bitcount/bitcount.c`, `bitcnt_1.c`, `bitcnt_2.c`, `bitcnt_3.c`, `bitcnt_4.c`, `bitops.h`, `LICENSE`, `ChangeLog.txt`: copied unchanged apart from an origin header on the `.c` and `.h` files.
- `reference/bitcount/bitcount_driver.c`: bitcount.c changed for this repository (includes the bitcnt files, bitcnt_4.c's table renamed; a main that runs bitcount_main RUNS times and prints the port's output).
- `LICENSES/tacle-bitcount-free`: bitcount's LICENSE, copied unchanged.

## bitonic

Follows `bench/kernel/`: bench/kernel/bitonic/bitonic.c, license.txt, ChangeLog.txt.

Licence: MIT (header; license.txt, the MIT template without a copyright holder filled in), copied to LICENSES/tacle-bitonic-MIT and named in the port's header

- `reference/bitonic/bitonic.c`, `license.txt`, `ChangeLog.txt`: copied unchanged apart from an origin header on the `.c`.
- `reference/bitonic/bitonic_driver.c`: bitonic.c changed for this repository (input shifted by the run number; the check shifted to match; a main that runs it RUNS times and prints the port's output).
- `LICENSES/tacle-bitonic-MIT`: bitonic's license.txt, copied unchanged.

## bsort

Follows `bench/kernel/`: bench/kernel/bsort/bsort.c, ChangeLog.txt.

Licence: "May be used, modified, and re-distributed freely." (header); no separate LICENSES file needed beyond the header kept in reference/

- `reference/bsort/bsort.c`, `ChangeLog.txt`: copied unchanged apart from an origin header on the `.c`.
- `reference/bsort/bsort_driver.c`: bsort.c changed for this repository (input shifted by the run number; a main that runs it RUNS times and prints the port's output).

## complex_updates

Follows `bench/kernel/`: bench/kernel/complex_updates/complex_updates.c, ChangeLog.txt.

Licence: "may be used, modified, and re-distributed freely" (header); no separate LICENSES file needed beyond the header kept in reference/

- `reference/complex_updates/complex_updates.c`, `ChangeLog.txt`: copied unchanged apart from an origin header on the `.c`.
- `reference/complex_updates/complex_updates_driver.c`: complex_updates.c changed for this repository (the init's volatile x varied by the run number; a main that runs it RUNS times and prints the port's output).

## cosf

Follows `bench/kernel/`: bench/kernel/cosf/cosf.c, wcclibm.c, wcclibm.h, math_private.h, ChangeLog.txt.

Licence: cosf.c: "this code is FREE with no restrictions" (header); wcclibm.c, wcclibm.h, math_private.h: Sun's fdlibm notice ("Permission to use, copy, modify, and distribute this software is freely granted, provided that this notice is preserved"), in their headers, and copied into the port's header (the port includes a port of wcclibm.c); no separate LICENSES file needed

- `reference/cosf/cosf.c`, `wcclibm.c`, `wcclibm.h`, `math_private.h`, `ChangeLog.txt`: copied unchanged apart from an origin header on the `.c`/`.h` files.
- `reference/cosf/cosf_driver.c`: cosf.c changed for this repository (arguments offset by the run number; one translation unit with wcclibm.c; FP_CONTRACT off; a main that runs it RUNS times and prints the port's output).

## countnegative

Follows `bench/kernel/`: bench/kernel/countnegative/countnegative.c, ChangeLog.txt.

Licence: "May be used, modified, and re-distributed freely" (header); no separate LICENSES file needed beyond the header kept in reference/

- `reference/countnegative/countnegative.c`, `ChangeLog.txt`: copied unchanged apart from an origin header on the `.c`.
- `reference/countnegative/countnegative_driver.c`: countnegative.c changed for this repository (the matrix made once, and shifted by the run number before each run; a main that runs it RUNS times and prints the port's output).

## cubic

Follows `bench/kernel/`: bench/kernel/cubic/cubic.c, wcclibm.c, wcclibm.h, math_private.h, snipmath.h, pi.h, ChangeLog.txt.

Licence: cubic.c, snipmath.h, pi.h: "this code is FREE with no restrictions" (headers; cubic.c is "public domain by Ross Cottrell"); wcclibm.c, wcclibm.h, math_private.h: Sun's fdlibm notice ("Permission to use, copy, modify, and distribute this software is freely granted, provided that this notice is preserved"), in their headers, and copied into the port's header (the port includes a port of wcclibm.c); no separate LICENSES file needed

- `reference/cubic/cubic.c`, `wcclibm.c`, `wcclibm.h`, `math_private.h`, `snipmath.h`, `pi.h`, `ChangeLog.txt`: copied unchanged apart from an origin header on the `.c`/`.h` files.
- `reference/cubic/cubic_driver.c`: cubic.c changed for this repository (d shifted by the run number; a hash of every solve; one translation unit with wcclibm.c; FP_CONTRACT off; a main that runs it RUNS times and prints the port's output).

## deg2rad

Follows `bench/kernel/`: bench/kernel/deg2rad/deg2rad.c, pi.h, ChangeLog.txt.

Licence: "this code is FREE with no restrictions" (headers of deg2rad.c and pi.h); no separate LICENSES file needed

- `reference/deg2rad/deg2rad.c`, `pi.h`, `ChangeLog.txt`: copied unchanged apart from an origin header on the `.c` and `.h`.
- `reference/deg2rad/deg2rad_driver.c`: deg2rad.c changed for this repository (loop start shifted by the run number, a step counter; a main that runs it RUNS times and prints the port's output).

## fac

Follows `bench/kernel/`: bench/kernel/fac/fac.c, ChangeLog.txt.

Licence: public domain (header); no separate LICENSES file

- `reference/fac/fac.c`, `ChangeLog.txt`: copied unchanged apart from an origin header on the `.c`.
- `reference/fac/fac_driver.c`: fac.c changed for this repository (the recursion's base value varied by the run number; the check scaled to match; a main that runs it RUNS times and prints the port's output).

## fft

Follows `bench/kernel/`: bench/kernel/fft/fft.c, fft_input.c, ChangeLog.txt.

Licence: "may be used, modified, and re-distributed freely" (fft.c's header; fft_input.c is data with no header); no separate LICENSES file needed beyond the header kept in reference/

- `reference/fft/fft.c`, `fft_input.c`, `ChangeLog.txt`: copied unchanged apart from an origin header on the `.c` files.
- `reference/fft/fft_driver.c`: fft.c changed for this repository (conversion once, input rotated by the run number, the volatile additions dropped; one translation unit with fft_input.c; a main that runs it RUNS times and prints the port's output).

## filterbank

Follows `bench/kernel/`: bench/kernel/filterbank/filterbank.c, license.txt, ChangeLog.txt.

Licence: MIT (header: "License: MIT License"; license.txt is the MIT text, with "<year> <copyright holders>" not filled in); copied to LICENSES/tacle-filterbank-MIT (new) and kept in reference/filterbank/license.txt

- `reference/filterbank/filterbank.c`, `license.txt`, `ChangeLog.txt`: copied unchanged apart from an origin header on the `.c`.
- `reference/filterbank/filterbank_driver.c`: filterbank.c changed for this repository (input shifted by the run number, output kept and checked; a main that runs it RUNS times and prints the port's output).
- `LICENSES/tacle-filterbank-MIT`: filterbank's `license.txt`, unchanged.

## fir2dim

Follows `bench/kernel/`: bench/kernel/fir2dim/fir2dim.c, changeLog.txt.

Licence: "may be used, modified, and re-distributed freely" (header); no separate LICENSES file needed

- `reference/fir2dim/fir2dim.c`, `changeLog.txt`: copied unchanged apart from an origin header on the `.c`.
- `reference/fir2dim/fir2dim_driver.c`: fir2dim.c changed for this repository (image value from the run number, outputs hashed in fir2dim_main; a main that runs it RUNS times and prints the port's output).

## iir

Follows `bench/kernel/`: bench/kernel/iir/iir.c, ChangeLog.txt.

Licence: "may be used, modified, and re-distributed freely" (header); no separate LICENSES file needed

- `reference/iir/iir.c`, `ChangeLog.txt`: copied unchanged apart from an origin header on the `.c`.
- `reference/iir/iir_driver.c`: iir.c changed for this repository (input sample set from the run number; a main that runs it RUNS times and prints the port's output).

## insertsort

Follows `bench/kernel/`: bench/kernel/insertsort/insertsort.c, ChangeLog.txt.

Licence: "may be used, modified, and re-distributed freely, but the SNU-RT Benchmark Suite must be acknowledged" (header); the acknowledgement is in the port's header; no separate LICENSES file

- `reference/insertsort/insertsort.c`, `ChangeLog.txt`: copied unchanged apart from an origin header on the `.c`.
- `reference/insertsort/insertsort_driver.c`: insertsort.c changed for this repository (input shifted by the run number; the check shifted to match; a main that runs it RUNS times and prints the port's output).

## isqrt

Follows `bench/kernel/`: bench/kernel/isqrt/isqrt.c, basicmath_libc.c, basicmath_libc.h, snipmath.h, pi.h, wcclibm.c, wcclibm.h, math_private.h, ChangeLog.txt (all copied; isqrt uses isqrt.c, basicmath_libc.[ch] and snipmath.h's struct).

Licence: isqrt.c and basicmath_libc.*: "this code is FREE with no restrictions" (headers); the unused wcclibm.* and math_private.h carry Sun's fdlibm notice in their headers; no separate LICENSES file needed

- `reference/isqrt/isqrt.c`, `basicmath_libc.c`, `basicmath_libc.h`, `snipmath.h`, `pi.h`, `wcclibm.c`, `wcclibm.h`, `math_private.h`, `ChangeLog.txt`: copied unchanged apart from an origin header on the `.c`/`.h` files.
- `reference/isqrt/isqrt_driver.c`: isqrt.c changed for this repository (inputs shifted by the run number; one translation unit with basicmath_libc.c; a main that runs it RUNS times and prints the port's output).

## jfdctint

Follows `bench/kernel/`: bench/kernel/jfdctint/jfdctint.c, README, ChangeLog.txt.

Licence: the IJG's (README, LEGAL ISSUES: the README must accompany the source, changes must be indicated, "based in part on the work of the Independent JPEG Group"); the program also names the SNU-RT Benchmark Suite (Seoul National University) as its source. README copied to reference/jfdctint/ and to LICENSES/tacle-jfdctint-IJG (byte-identical to LICENSES/tacle-cjpeg_wrbmp-IJG: the coordinator may keep one); the port carries the IJG licence (derived software), its header says so

- `reference/jfdctint/jfdctint.c`: copied unchanged apart from an origin header; `README` (the IJG README, with its LEGAL ISSUES) and `ChangeLog.txt` copied unchanged.
- `reference/jfdctint/jfdctint_driver.c`: jfdctint.c changed for this repository (the generator's seed kept between runs; a main that runs init, the DCT and a hash RUNS times and prints the port's output), changes marked.
- `LICENSES/tacle-jfdctint-IJG`: TACLeBench's jfdctint/README (the IJG README), the licence of the port.

## lms

Follows `bench/kernel/`: bench/kernel/lms/lms.c, ChangeLog.txt.

Licence: ISC, Copyright (c) 2016 Jörg Mische (header; "the above copyright notice and this permission notice appear in all copies"); copied to LICENSES/tacle-lms-ISC (new), named in the port's header

- `reference/lms/lms.c`, `ChangeLog.txt`: copied unchanged apart from an origin header on the `.c`.
- `reference/lms/lms_driver.c`: lms.c changed for this repository (double as float; input built once and rotated by the run number; a main that runs it RUNS times and prints the port's output).
- `LICENSES/tacle-lms-ISC`: lms.c's copyright and ISC notice, from its header.

## ludcmp

Follows `bench/kernel/`: bench/kernel/ludcmp/ludcmp.c, ChangeLog.txt.

Licence: "May be used, modified, and re-distributed freely, but the SNU-RT Benchmark Suite must be acknowledged" (header); the acknowledgement is in the port's header; no separate LICENSES file needed

- `reference/ludcmp/ludcmp.c`, `ChangeLog.txt`: copied unchanged apart from an origin header on the `.c`.
- `reference/ludcmp/ludcmp_driver.c`: ludcmp.c changed for this repository (double as float; the volatile x set from the run number; a main that runs it RUNS times and prints the port's output).

## matrix1

Follows `bench/kernel/`: bench/kernel/matrix1/matrix1.c, ChangeLog.txt.

Licence: "may be used, modified, and re-distributed freely" (header); no separate LICENSES file needed beyond the header kept in reference/

- `reference/matrix1/matrix1.c`, `ChangeLog.txt`: copied unchanged apart from an origin header on the `.c`.
- `reference/matrix1/matrix1_driver.c`: matrix1.c changed for this repository (the pinned-down value varied by the run number; the check scaled to match; a main that runs it RUNS times and prints the port's output).

## md5

Follows `bench/kernel/`: bench/kernel/md5/md5.c, ChangeLog.txt.

Licence: RSA Data Security, Inc.'s MD5 conditions (header of md5.c): derived works must be identified as "derived from the RSA Data Security, Inc. MD5 Message-Digest Algorithm" in all material mentioning or referencing them, and the notices kept. The port's header says so and quotes the conditions and disclaimer; the README section must say it too (it does below). No separate LICENSES file (the text is in md5.c's header, kept in reference/).

- `reference/md5/md5.c`, `ChangeLog.txt`: copied unchanged apart from an origin header on the `.c`.
- `reference/md5/md5_driver.c`: md5.c changed for this repository (UINT4 32-bit, seed byte per run, file-scope random structures, a main that runs it RUNS times and prints the port's output).

## minver

Follows `bench/kernel/`: bench/kernel/minver/minver.c, ChangeLog.txt.

Licence: "may be used, modified, and re-distributed freely, but the SNU-RT Benchmark Suite must be acknowledged" (header); the acknowledgement is in the port's header; no separate LICENSES file needed

- `reference/minver/minver.c`, `ChangeLog.txt`: copied unchanged apart from an origin header on the `.c`.
- `reference/minver/minver_driver.c`: minver.c changed for this repository (double as float; a fresh copy of the matrix per run, the volatile x set from the run number; a main that runs it RUNS times and prints the port's output).

## pm

Follows `bench/kernel/`: bench/kernel/pm/pm.c, pm_libm.c, pm_math.h, pm_stdlib.c, pm_string.h, pm_input.c, license.txt, ChangeLog.txt.

Licence: BSD 3-clause, Copyright (c) 2006, Massachusetts Institute of Technology (license.txt; the files' headers say "BSD 3-clause"). Copied to reference/pm/license.txt and to LICENSES/tacle-pm-BSD-3-Clause; the port is MIT and names the BSD notice in its header

- `reference/pm/pm.c`, `pm_libm.c`, `pm_math.h`, `pm_stdlib.c`, `pm_string.h`, `pm_input.c`, `license.txt`, `ChangeLog.txt`: copied unchanged apart from an origin header on the `.c`/`.h` files (BSD 3-clause, MIT 2006, license.txt).
- `reference/pm/pm_driver.c`: pm.c changed for this repository (a working copy of the templates per run, rotated by the run number; a main that runs pm_main RUNS times and prints the port's output); BSD 3-clause, its header names license.txt.
- `LICENSES/tacle-pm-BSD-3-Clause`: pm's license.txt, unchanged.
- `pm/main.bend`: the Bend port, MIT; the program it ports is under LICENSES/tacle-pm-BSD-3-Clause.

## prime

Follows `bench/kernel/`: bench/kernel/prime/prime.c, ChangeLog.txt.

Licence: "may be used, modified, and re-distributed freely" (header); no separate LICENSES file needed beyond the header kept in reference/

- `reference/prime/prime.c`, `ChangeLog.txt`: copied unchanged apart from an origin header on the `.c`.
- `reference/prime/prime_driver.c`: prime.c changed for this repository (the generator's seed is a parameter, varied by the run number; a main that runs it RUNS times and prints the port's output).

## quicksort

Follows `bench/kernel/`: bench/kernel/quicksort/quicksort.c, quicksort.h, quicksortstdlib.c, quicksortstdlib.h, quicksortlibm.c, quicksortlibm.h, math_private.h, input.c, ChangeLog.txt.

Licence: GPL (quicksort.c, quicksortstdlib.c/.h, input.c say "GPL", no version); quicksortlibm.c/.h and math_private.h are Sun's fdlibm ("Permission to use, copy, modify, and distribute this software is freely granted, provided that this notice is preserved"). The port is GPL (header says so); it ports none of the fdlibm code (see deviations). No separate licence file upstream; the coordinator adds the GPL text

- `reference/quicksort/quicksort.c`, `quicksort.h`, `quicksortstdlib.c`, `quicksortstdlib.h`, `input.c`, `ChangeLog.txt`: copied unchanged apart from an origin header on the `.c`/`.h` files (GPL, per their headers).
- `reference/quicksort/quicksortlibm.c`, `quicksortlibm.h`, `math_private.h`: copied unchanged apart from an origin header (Sun's fdlibm notice, kept in the files).
- `reference/quicksort/quicksort_driver.c`: quicksort.c changed for this repository (the init split into a once-only part and a per-run copy of the input rotated by the run number; a main that sorts RUNS times and prints the port's output); GPL; includes the fdlibm file unchanged.
- `quicksort/main.bend`: the Bend port, GPL as quicksort is.

## rad2deg

Follows `bench/kernel/`: bench/kernel/rad2deg/rad2deg.c, pi.h, ChangeLog.txt.

Licence: "this code is FREE with no restrictions" (headers of rad2deg.c and pi.h); no separate LICENSES file needed

- `reference/rad2deg/rad2deg.c`, `pi.h`, `ChangeLog.txt`: copied unchanged apart from an origin header on the `.c` and `.h`.
- `reference/rad2deg/rad2deg_driver.c`: rad2deg.c changed for this repository (loop start shifted by the run number, a step counter; a main that runs it RUNS times and prints the port's output).

## recursion

Follows `bench/kernel/`: bench/kernel/recursion/recursion.c, ChangeLog.txt.

Licence: "May be used, modified, and re-distributed freely." (header); no separate LICENSES file needed beyond the header kept in reference/

- `reference/recursion/recursion.c`, `ChangeLog.txt`: copied unchanged apart from an origin header on the `.c`.
- `reference/recursion/recursion_driver.c`: recursion.c changed for this repository (the recursion's base value varied by the run number; the check scaled to match; a main that runs it RUNS times and prints the port's output).

## sha

Follows `bench/kernel/`: bench/kernel/sha/sha.c, sha.h, input_small.c, memcpy.c, memcpy.h, memhelper.c, memhelper.h, memset.c, memset.h, Changelog.txt.

Licence: sha.c, memhelper.h, memset.c, memset.h: "GNU Lesser General Public License" (no version stated); memcpy.c, memcpy.h, memhelper.c: "Copyright (C) 1991, 1997, 2003 Free Software Foundation, Inc." (glibc of that time, LGPL-2.1-or-later); sha.h, input_small.c: "May be used, modified, and re-distributed freely". The port is LGPL, as sha.c is: its header says "LGPL ... (LICENSES/LGPL-2.1)" -- the coordinator needs to add the LGPL-2.1 text as LICENSES/LGPL-2.1 (or change the name in the header if it goes elsewhere).

- `reference/sha/sha.c`, `sha.h`, `input_small.c`, `memcpy.c`, `memcpy.h`, `memhelper.c`, `memhelper.h`, `memset.c`, `memset.h`, `Changelog.txt`: copied unchanged apart from an origin header on each `.c`/`.h`.
- `reference/sha/sha_driver.c`: sha's files in one file, changed for this repository (32-bit LONG and op_t, input changed by the run number, a main that runs it RUNS times and prints the port's output).

## st

Follows `bench/kernel/`: bench/kernel/st/st.c, ChangeLog.txt.

Licence: "May be used, modified, and re-distributed freely" (header); no separate LICENSES file needed

- `reference/st/st.c`, `ChangeLog.txt`: copied unchanged apart from an origin header on the `.c`.
- `reference/st/st_driver.c`: st.c changed for this repository (seed from the run number; a main that runs it RUNS times and prints the port's output).

## adpcm_dec

Follows `bench/sequential/`: bench/sequential/adpcm_dec/adpcm_dec.c, ChangeLog.txt.

Licence: "may be used, modified, and re-distributed freely, but the SNU-RT Benchmark Suite must be acknowledged" (header, kept in reference/adpcm_dec/adpcm_dec.c); no separate licence file; the port's header acknowledges the SNU-RT Benchmark Suite; port MIT

- `reference/adpcm_dec/adpcm_dec.c`, `ChangeLog.txt`: copied unchanged apart from an origin header on the `.c`.
- `reference/adpcm_dec/adpcm_dec_driver.c`: adpcm_dec.c changed for this repository (a main that decodes RUNS times, codes varied by the run number, from a reset coder, and prints the port's output), changes marked.

## adpcm_enc

Follows `bench/sequential/`: bench/sequential/adpcm_enc/adpcm_enc.c, ChangeLog.txt.

Licence: "may be used, modified, and re-distributed freely, but the SNU-RT Benchmark Suite must be acknowledged" (header, kept in reference/adpcm_enc/adpcm_enc.c); no separate licence file; the port's header acknowledges the SNU-RT Benchmark Suite; port MIT

- `reference/adpcm_enc/adpcm_enc.c`, `ChangeLog.txt`: copied unchanged apart from an origin header on the `.c`.
- `reference/adpcm_enc/adpcm_enc_driver.c`: adpcm_enc.c changed for this repository (a main that encodes RUNS times, the input plus the run number, from a reset coder, and prints the port's output), changes marked.

## ammunition

Follows `bench/sequential/`: bench/sequential/ammunition/ammunition.c, arithm.c, arithm.h, bits.c, bits.h, ammunition_libc.c, ammunition_limits.h, ammunition_stdio.h, ammunition_stdlib.h, ammunition_string.h, ChangeLog.txt, README.

Licence: "GPL 2 and LGPL 2" (ammunition.c's header). arithm.c/.h and bits.c/.h carry no licence in TACLeBench (it dropped their headers); upstream (dino-lang/dino, AMMUNITION/) they are "GNU Library General Public License, version 2 or later", Copyright (C) 1997-2016 Vladimir Makarov. The port is GPL-2.0 and LGPL-2.0: its arithm.c and bits.c sections LGPL-2.0 (or later), the rest (tests, libc) GPL-2.0. Needs LICENSES/GPL-2.0 and LICENSES/LGPL-2.0 (texts, not added by me); no other licence file.

- `reference/ammunition/ammunition.c`, `arithm.c`, `arithm.h`, `bits.c`, `bits.h`, `ammunition_libc.c`, `ammunition_limits.h`, `ammunition_stdio.h`, `ammunition_stdlib.h`, `ammunition_string.h`, `ChangeLog.txt`, `README`: copied unchanged apart from an origin header on the `.c`/`.h` files (it notes that arithm and bits are LGPL-2.0-or-later upstream in dino-lang/dino).
- `reference/ammunition/ammunition_driver.c`: ammunition.c changed for this repository (includes the other `.c` files, its size_t renamed to avoid the system headers'; the arithm test's eleven loops shifted by the run number; the checked values folded into a hash; a main that runs it RUNS times and prints the port's output).
- `ammunition/main.bend`: the Bend port, written for this repository (GPL-2.0 and LGPL-2.0, as ammunition is; its header says which part is which).

## anagram

Follows `bench/sequential/`: bench/sequential/anagram/anagram.c, anagram_stdlib.c, anagram_stdlib.h, anagram_ctype.h, anagram_compare.h, anagram_strings.h, anagram_input.c, ChangeLog.txt.

Licence: Copyright 1991 Raymond Chen: "This program may be freely distributed provided all alterations to the original are clearly indicated as such." (anagram.c's header; the other files say "See anagram.c"). The port is MIT, and both the port and the driver state that they are altered versions and list the alterations (driver: every altered line marked "changed"; port: header + README section). No separate licence file upstream

- `reference/anagram/anagram.c`, `anagram_stdlib.c`, `anagram_stdlib.h`, `anagram_ctype.h`, `anagram_compare.h`, `anagram_strings.h`, `anagram_input.c`, `ChangeLog.txt`: copied unchanged apart from an origin header on the `.c`/`.h` files (Raymond Chen's licence, in anagram.c).
- `reference/anagram/anagram_driver.c`: anagram.c altered for this repository, saying so in its header and marking every altered line "changed" (dictionary walk from a run-dependent word, the hash of every anagram, a main that runs it RUNS times and prints the port's output).
- `anagram/main.bend`: the Bend port, MIT, an altered version of Chen's program whose header and README section list the alterations.

## audiobeam

Follows `bench/sequential/`: bench/sequential/audiobeam/audiobeam.c, audiobeam.h, audiobeaminput.c, audiobeamlibm.c, audiobeamlibm.h, audiobeamlibmath.h, audiobeamlibmalloc.c, audiobeamlibmalloc.h, license.txt, changeLog.txt, README.

Licence: MIT (license.txt, the StreamIt template, no copyright holder named; kept as LICENSES/tacle-audiobeam-MIT, same text as tacle-filterbank-MIT); audiobeamlibm.c and audiobeamlibmath.h carry Sun Microsystems' fdlibm notice ("Permission to use, copy, modify, and distribute this software is freely granted, provided that this notice is preserved"), repeated in the port's header since the port includes a port of that library

- `reference/audiobeam/audiobeam.c`, `audiobeam.h`, `audiobeaminput.c`, `audiobeamlibm.c`, `audiobeamlibm.h`, `audiobeamlibmath.h`, `audiobeamlibmalloc.c`, `audiobeamlibmalloc.h`, `license.txt`, `changeLog.txt`, `README`: copied unchanged apart from an origin header on the `.c`/`.h` files.
- `reference/audiobeam/audiobeam_driver.c`: audiobeam.c changed for this repository (float constants instead of double, no FMA contraction, the source moved by the run number, a main that runs it RUNS times and prints the port's output; includes audiobeamlibm.c, audiobeamlibmalloc.c and audiobeaminput.c unchanged).
- `LICENSES/tacle-audiobeam-MIT`: audiobeam's license.txt (identical to `tacle-filterbank-MIT`; one copy may do for all the StreamIt programs).

## cjpeg_transupp

Follows `bench/sequential/`: bench/sequential/cjpeg_transupp/cjpeg_transupp.c, jpeglib.h, README, ChangeLog.txt.

Licence: the IJG's (README, LEGAL ISSUES: the README must accompany the source, changes must be indicated, "based in part on the work of the Independent JPEG Group"); README copied to reference/cjpeg_transupp/ and to LICENSES/tacle-cjpeg_transupp-IJG; the port carries the IJG licence (derived software), its header says so

- `reference/cjpeg_transupp/cjpeg_transupp.c`, `jpeglib.h`: copied unchanged apart from an origin header on each; `README` (the IJG README, with its LEGAL ISSUES) and `ChangeLog.txt` copied unchanged.
- `reference/cjpeg_transupp/cjpeg_transupp_driver.c`: cjpeg_transupp.c changed for this repository (the random seed starts at the run number; a main that runs init + main RUNS times and prints the port's output), changes marked.
- `LICENSES/tacle-cjpeg_transupp-IJG`: TACLeBench's cjpeg_transupp/README (the IJG README), the licence of the port.

## cjpeg_wrbmp

Follows `bench/sequential/`: bench/sequential/cjpeg_wrbmp/cjpeg_wrbmp.c, input.c, cderror.h, cdjpeg.h, jconfig.h, jerror.h, jmorecfg.h, jpeglib.h, README, ChangeLog.txt.

Licence: the IJG's (README, LEGAL ISSUES: the README must accompany the source, changes must be indicated, "based in part on the work of the Independent JPEG Group"); README copied to reference/cjpeg_wrbmp/ and to LICENSES/tacle-cjpeg_wrbmp-IJG; the port carries the IJG licence (derived software), its header says so

- `reference/cjpeg_wrbmp/cjpeg_wrbmp.c`, `input.c`, `cderror.h`, `cdjpeg.h`, `jconfig.h`, `jerror.h`, `jmorecfg.h`, `jpeglib.h`: copied unchanged apart from an origin header on each; `README` (the IJG README, with its LEGAL ISSUES) and `ChangeLog.txt` copied unchanged.
- `reference/cjpeg_wrbmp/cjpeg_wrbmp_driver.c`: cjpeg_wrbmp.c and input.c changed for this repository (the colormap shifted by the run number; a main that runs init + main RUNS times and prints the port's output), changes marked.
- `LICENSES/tacle-cjpeg_wrbmp-IJG`: TACLeBench's cjpeg_wrbmp/README (the IJG README), the licence of the port.

## dijkstra

Follows `bench/sequential/`: bench/sequential/dijkstra/dijkstra.c, input.c, input.h, ChangeLog.txt.

Licence: GPL (dijkstra.c's header says "GPL", no version); the port is GPL too (header says so); no separate licence file upstream; the coordinator adds the GPL text

- `reference/dijkstra/dijkstra.c`, `input.c`, `input.h`, `ChangeLog.txt`: copied unchanged apart from an origin header on the `.c`/`.h` files (GPL, per dijkstra.c's header).
- `reference/dijkstra/dijkstra_driver.c`: dijkstra.c changed for this repository (searches shifted by the run number; a main that resets the queue and runs it RUNS times and prints the port's output); GPL.
- `dijkstra/main.bend`: the Bend port, GPL as dijkstra is.

## fmref

Follows `bench/sequential/`: bench/sequential/fmref/fmref.c, wcclibm.c, wcclibm.h, math_private.h, license.txt, Changelog.txt.

Licence: MIT (license.txt, the StreamIt template, no copyright holder named; kept as LICENSES/tacle-fmref-MIT, same text as tacle-filterbank-MIT); wcclibm.c and math_private.h carry Sun Microsystems' fdlibm notice ("Permission to use, copy, modify, and distribute this software is freely granted, provided that this notice is preserved"), repeated in the port's header since the port includes a port of that library

- `reference/fmref/fmref.c`, `wcclibm.c`, `wcclibm.h`, `math_private.h`, `license.txt`, `Changelog.txt`: copied unchanged apart from an origin header on the `.c`/`.h` files.
- `reference/fmref/fmref_driver.c`: fmref.c changed for this repository (float constants instead of double, no FMA contraction, the input ramp from the run number, a main that runs it RUNS times and prints the port's output; includes wcclibm.c unchanged).
- `LICENSES/tacle-fmref-MIT`: fmref's license.txt (identical to `tacle-filterbank-MIT`; one copy may do for both).

## g723_enc

Follows `bench/sequential/`: bench/sequential/g723_enc/g723_enc.c, license.txt, ChangeLog.txt.

Licence: Sun Microsystems' "provided for unrestricted use. Users may copy or modify this source code without charge", as is, no warranty or liability (license.txt; copied to reference/g723_enc/ and to LICENSES/tacle-g723_enc-Sun); port MIT

- `reference/g723_enc/g723_enc.c`, `ChangeLog.txt`: copied unchanged apart from an origin header on the `.c`; `license.txt` (Sun's terms) copied unchanged.
- `reference/g723_enc/g723_enc_driver.c`: g723_enc.c changed for this repository (pack_output's statics as globals reset per run; a main that encodes RUNS times, the input rotated by the run number, and prints the port's output), changes marked.
- `LICENSES/tacle-g723_enc-Sun`: TACLeBench's g723_enc/license.txt.

## gsm_dec

Follows `bench/sequential/`: bench/sequential/gsm_dec/gsm_dec.c, add.h, data.h, gsm.h, private.h, COPYRIGHT, ChangeLog.txt.

Licence: Copyright 1992-1994 Jutta Degener and Carsten Bormann, TU Berlin: any use permitted provided the notice is not removed and no representations are deemed made, no warranty (COPYRIGHT; copied to reference/gsm_dec/ and to LICENSES/tacle-gsm_dec-Degener-Bormann; the notice is also reproduced in the port's and the driver's headers); port MIT

- `reference/gsm_dec/gsm_dec.c`, `add.h`, `data.h`, `gsm.h`, `private.h`: copied unchanged apart from an origin header on each; `COPYRIGHT` (Degener and Bormann's notice) and `ChangeLog.txt` copied unchanged.
- `reference/gsm_dec/gsm_dec_driver.c`: gsm_dec.c changed for this repository (frames rotated by the run number through a new global; a main that decodes RUNS times from a fresh state and prints the port's output), changes marked; it includes the unchanged headers beside it.
- `LICENSES/tacle-gsm_dec-Degener-Bormann`: TACLeBench's gsm_dec/COPYRIGHT.

## gsm_enc

Follows `bench/sequential/`: bench/sequential/gsm_enc/gsm_enc.c, private.h, data.h, COPYRIGHT, ChangeLog.txt.

Licence: Copyright 1992, 1993, 1994 by Jutta Degener and Carsten Bormann, TU Berlin (COPYRIGHT: any use permitted provided the notice is not removed and neither the authors nor TU Berlin are deemed to make representations or held responsible; no warranty); copied to reference/gsm_enc/ and to LICENSES/tacle-gsm_enc-TUB (byte-identical to LICENSES/tacle-gsm_dec-Degener-Bormann: the coordinator may keep one); port MIT with the notice in its header

- `reference/gsm_enc/gsm_enc.c`, `private.h`, `data.h`: copied unchanged apart from an origin header on each; `COPYRIGHT` (Degener and Bormann's notice) and `ChangeLog.txt` copied unchanged.
- `reference/gsm_enc/gsm_enc_driver.c`: gsm_enc.c changed for this repository (a main that encodes the 20 frames RUNS times from a fresh state, run k starting at frame k % 20, and prints the port's output), changes marked.
- `LICENSES/tacle-gsm_enc-TUB`: TACLeBench's gsm_enc/COPYRIGHT.

## h264_dec

Follows `bench/sequential/`: bench/sequential/h264_dec/h264_dec.c, h264_dec.h, h264_decinput.c, copyright.txt, changeLog.txt.

Licence: ITU copyright and warranty disclaimer (copyright.txt: Copyright 2001, International Telecommunications Union, Geneva; no fee, "as is", no warranty or liability, no patent grant; no conditions on redistribution); copied to reference/h264_dec/ and to LICENSES/tacle-h264_dec-ITU; port MIT

- `reference/h264_dec/h264_dec.c`, `h264_dec.h`, `h264_decinput.c`: copied unchanged apart from an origin header on each; `copyright.txt` (the ITU's copyright and warranty disclaimer) and `changeLog.txt` copied unchanged.
- `reference/h264_dec/h264_dec_driver.c`: h264_dec.c changed for this repository (includes h264_decinput.c; a main that decodes RUNS macroblocks at moving positions and prints the port's output), changes marked.
- `LICENSES/tacle-h264_dec-ITU`: TACLeBench's h264_dec/copyright.txt.

## huff_enc and huff_dec

`huff_enc` and `huff_dec`, David Bourgin's Huffman encoder and decoder (`codhuff.c` and
`dcodhuff.c`, 1994), which TACLeBench changed to read and write char arrays,
to allocate tree nodes from a fixed array and (the encoder) to sort with its
own quicksort (their `ChangeLog.txt`). TACLeBench carries no licence of its
own for them; their headers carry Bourgin's conditions, copied to
`LICENSES/tacle-huffman-Bourgin`: the sources may be used in any program,
with his name in the header of each source file that includes them (every
file here that ports or copies them names him). Their `compress.txt`, a
document with a non-commercial licence, is not copied.

- `reference/huff_enc/huff_enc.c`, `reference/huff_dec/huff_dec.c` and their
  `ChangeLog.txt`: copied unchanged apart from an origin header on the `.c`.
- `reference/huff_enc/huff_enc_total.c` and `reference/huff_dec/huff_dec_driver.c`:
  the same programs, changed for this repository and saying so in their header
  (Bourgin's conditions): a main that runs the program a given number of times
  and prints what the Bend port prints; the encoder also orders equal weights
  (see `README.md`). The `expected.txt` files are their output.
- `<program>/main.bend`: the Bend ports, written for this repository (MIT,
  `LICENSES/this-repo-MIT`; the programs they port are Bourgin's, used under his
  conditions); `README.md` lists every deviation.
- `README.md`, `core.txt` and the `expected.txt` files: written for this
  repository.

## mpeg2

Follows `bench/sequential/`: bench/sequential/mpeg2/mpeg2.c, ChangeLog.txt.

Licence: the MPEG Software Simulation Group's disclaimer of warranty (mpeg2.c's header: no licence fee, "as is", no warranty or liability; no conditions on redistribution); no separate LICENSES file needed beyond the header kept in reference/; port MIT

- `reference/mpeg2/mpeg2.c`: copied unchanged apart from an origin header (13k lines, mostly the frame data); `ChangeLog.txt` copied unchanged.
- `reference/mpeg2/mpeg2_driver.c`: mpeg2.c changed for this repository (mpeg2_init's XOR bitmask is the run number; a main that runs init + main RUNS times and prints the port's output), changes marked.

## ndes

Follows `bench/sequential/`: bench/sequential/ndes/ndes.c, ChangeLog.txt.

Licence: "May be used, modified, and re-distributed freely." (header); no separate LICENSES file

- `reference/ndes/ndes.c`, `ChangeLog.txt`: copied unchanged apart from an origin header on the `.c`.
- `reference/ndes/ndes_driver.c`: ndes.c with a main changed for this repository (init once, input shifted by the run number, runs RUNS times and prints the port's output).

## petrinet

Follows `bench/sequential/`: bench/sequential/petrinet/petrinet.c, ChangeLog.txt.

Licence: "may be used, modified, and re-distributed freely" (petrinet.c's header); no separate LICENSES file needed beyond the header kept in reference/

- `reference/petrinet/petrinet.c`, `ChangeLog.txt`: copied unchanged apart from an origin header on the `.c`.
- `reference/petrinet/petrinet_driver.c`: petrinet.c changed for this repository (token values from the run number; petrinet_return answers the checksum; a main that runs it RUNS times and prints the port's output).

## rijndael_dec

Follows `bench/sequential/`: bench/sequential/rijndael_dec/rijndael_dec.c, aes.c, aes.h, aestab.h, rijndael_dec_libc.c, rijndael_dec_libc.h, input_small_enc.c, ChangeLog.txt.

Licence: Brian Gladman's BSD-style terms ("Copyright (c) 2001 Dr Brian Gladman <brg@gladman.uk.net>, Worcester, UK", redistributions of source must retain the notice, conditions and disclaimer; in the headers of rijndael_dec.c, aes.c, aes.h, aestab.h; "License: see below" in rijndael_dec.c). The port is MIT and its header quotes Gladman's notice, conditions and disclaimer in full. No separate LICENSES file needed (the text is in the source headers, kept in reference/). rijndael_dec_libc.c/.h and input_small_enc.c state no licence (TACLeBench's pseudo-file helpers and data); their origin headers say so.

- `reference/rijndael_dec/rijndael_dec.c`, `aes.c`, `aes.h`, `aestab.h`, `rijndael_dec_libc.c`, `rijndael_dec_libc.h`, `input_small_enc.c`, `ChangeLog.txt`: copied unchanged apart from an origin header on each `.c`/`.h`.
- `reference/rijndael_dec/rijndael_dec_driver.c`: aes.h, aes.c and rijndael_dec.c in one file, changed for this repository (32-bit word, input xor-ed with the run number, a main that runs it RUNS times and prints the port's output).

## rijndael_enc

Follows `bench/sequential/`: bench/sequential/rijndael_enc/rijndael_enc.c, aes.c, aes.h, aestab.h, rijndael_enc_libc.c, rijndael_enc_libc.h, input_small.c, ChangeLog.txt.

Licence: Brian Gladman's BSD-style terms ("Copyright (c) 2001 Dr Brian Gladman <brg@gladman.uk.net>, Worcester, UK", redistributions of source must retain the notice, conditions and disclaimer; in the headers of rijndael_enc.c, aes.c, aes.h, aestab.h; "License: see below" in rijndael_enc.c). The port is MIT and its header quotes Gladman's notice, conditions and disclaimer in full. No separate LICENSES file needed (the text is in the source headers, kept in reference/). rijndael_enc_libc.c/.h and input_small.c state no licence (TACLeBench's pseudo-file helpers and data); their origin headers say so.

- `reference/rijndael_enc/rijndael_enc.c`, `aes.c`, `aes.h`, `aestab.h`, `rijndael_enc_libc.c`, `rijndael_enc_libc.h`, `input_small.c`, `ChangeLog.txt`: copied unchanged apart from an origin header on each `.c`/`.h`.
- `reference/rijndael_enc/rijndael_enc_driver.c`: aes.h, aes.c and rijndael_enc.c in one file, changed for this repository (32-bit word, input xor-ed with the run number, a main that runs it RUNS times and prints the port's output).

## statemate

Follows `bench/sequential/`: bench/sequential/statemate/statemate.c, ChangeLog.txt.

Licence: "may be used, modified, and re-distributed freely" (statemate.c's header); no separate LICENSES file needed beyond the header kept in reference/

- `reference/statemate/statemate.c`, `ChangeLog.txt`: copied unchanged apart from an origin header on the `.c`.
- `reference/statemate/statemate_driver.c`: statemate.c changed for this repository (inputs from the run number and the step; every global cleared before each run; a main that runs it RUNS times and prints the port's output).

## lift

Follows `bench/app/`: bench/app/lift/lift.c, liftlibcontrol.c, liftlibcontrol.h, liftlibio.c, liftlibio.h, README, changeLog.txt.

Licence: GPL version 3 or later (lift.c's header; the lib files carry no header of their own). The port is GPL-3.0-or-later and says so in its header; needs LICENSES/GPL-3.0 (text, not added by me); no other licence file.

- `reference/lift/lift.c`, `liftlibcontrol.c`, `liftlibcontrol.h`, `liftlibio.c`, `liftlibio.h`, `README`, `changeLog.txt`: copied unchanged apart from an origin header on the `.c`/`.h` files.
- `reference/lift/lift_driver.c`: lift.c changed for this repository (a stimulus from the run number and the tick; every global cleared before each run; a main that runs it RUNS times and prints the port's output); includes liftlibio.c and liftlibcontrol.c unchanged.

## powerwindow

Follows `bench/app/`: bench/app/powerwindow/: powerwindow.c, powerwindow_PW_Control_DRV.c, powerwindow_PW_Control_PSG_Front.c, powerwindow_PW_Control_PSG_BackL.c, powerwindow_PW_Control_PSG_BackR.c, powerwindow_debounce.c, powerwindow_controlexclusion.c, powerwindow_powerwindow_control.c, powerwindow_const_params.c, powerwindow_inputs.c, wcclib.c, wcclib.h, powerwindow_HeaderFiles/*.h (26 headers), changeLog.

Licence: GPL, no version ("License: GNU General Public License" in every file header except powerwindow_inputs.c, wcclib.c and wcclib.h, which carry no header). The port is GPL too (its header says so); no separate licence file upstream; the coordinator adds the GPL text (an unversioned GPL lets the recipient pick any published version)

- `reference/powerwindow/powerwindow.c`, `powerwindow_PW_Control_DRV.c`, `powerwindow_PW_Control_PSG_Front.c`, `powerwindow_PW_Control_PSG_BackL.c`, `powerwindow_PW_Control_PSG_BackR.c`, `powerwindow_debounce.c`, `powerwindow_controlexclusion.c`, `powerwindow_powerwindow_control.c`, `powerwindow_const_params.c`, `powerwindow_inputs.c`, `wcclib.c`, `wcclib.h`, `powerwindow_HeaderFiles/*.h`, `changeLog`: copied unchanged apart from an origin header on the `.c`/`.h` files (GPL, per their headers; powerwindow_inputs.c and wcclib.* carry none).
- `reference/powerwindow/powerwindow_driver.c`: powerwindow.c changed for this repository (includes the other `.c` files; input copies rotated by the run number; the step's outputs hashed; a main that runs init + main RUNS times and prints the port's output).
- `powerwindow/main.bend`: the Bend port, written for this repository (GPL, as powerwindow is).

## debie

Follows `bench/parallel/`: bench/parallel/DEBIE: README.txt, terms_of_use-2014-05.pdf, code/*.c *.h, code/harness/*.c *.h, code/arch/x86/{keyword.h, problems.h, rpt_ipoint.h, target.c, target_tm_data.h, wcc_memcpy.c}.

Licence: the debie1 Terms of Use of May 2014 (signed scan terms_of_use-2014-05.pdf; transcribed in LICENSES/tacle-debie-terms). Not MIT: anyone may use, copy, distribute, publish, and translate it, provided (A) it never operates a space instrument for detecting micro-meteoroids or space debris, (B) every publication of it or of data obtained with it (benchmark results included) says the software is based on the DEBIE-1 on-board software developed by Space Systems Finland Ltd for Patria Aviation Oy, (C) every distribution carries provenance text (in the port's header and in LICENSES/tacle-debie-terms), (D) as is, and (E) redistributions impose the same conditions. The old "must not distribute" notices in the file headers are replaced by these terms (README.txt says so).

- `reference/debie/README.txt`, `terms_of_use-2014-05.pdf`: copied unchanged.
- `reference/debie/*.c`, `*.h` (upstream `code/`, `code/harness/` and `code/arch/x86/`, all in one directory as the x86 build's include paths see them): copied unchanged apart from an origin header. Not copied: `orig-docs/` (development documents of the original DEBIE-1 software), `code/arch/x86/build.sh` and `probs.txt` (a trace of the problem markers), and the other targets' `code/arch/*`.
- `reference/debie/debie_driver.c`: written for this repository; includes the upstream files and changes them only through the preprocessor (target hooks print nothing, `TARGET_REPEAT_TEST` repeats the round RUNS times and hashes the state, `main` renamed `debie_main`), and prints the port's output.
- `LICENSES/tacle-debie-terms`: the debie1 Terms of Use, transcribed from `terms_of_use-2014-05.pdf`, with the provenance text.
- `tacle/debie/main.bend`, `expected.txt`: the Bend port (under the debie1 Terms of Use, not MIT) and its expected output.

## papabench

Follows `bench/parallel/`: bench/parallel/PapaBench: sw/airborne/autopilot/{mainloop,main,estimator,pid,nav,infrared,gps_ubx,link_fbw,spi,modem,adc,uart,if_calib}.c and headers, sw/var/include/{airframe,radio,flight_plan,messages,ubx_protocol,inflight_calib}.h, sw/airborne/fly_by_wire/link_autopilot.h, sw/include/{std,math,inttypes}.h, sw/lib/c/math.c; README, COPYING, AUTHORS, PapaBench_for_wcet.txt, Loops_Bounds.txt.

Licence: GPL-2.0-or-later (README, COPYING, file headers); the port is GPL-2.0-or-later too (LICENSES/GPL-2.0). arch/include/avr/arch/iom128.h, iom8.h (copied for the register bit numbers) are avr-libc's BSD-3-Clause, in their headers; nothing of them is in the port but bit numbers.

- `reference/papabench/{README,COPYING,AUTHORS,PapaBench_for_wcet.txt,Loops_Bounds.txt}`: copied unchanged.
- `reference/papabench/sw/...` (sw/airborne/autopilot: the 13 .c files above and ad7714.h, adc.h, autopilot.h, downlink.h, estimator.h, gps.h, if_calib.h, infrared.h, link_fbw.h, modem.h, nav.h, pid.h, spi.h, timer.h, uart.h; sw/airborne/fly_by_wire: all 13 files; sw/var/include: all 6 headers; sw/include/{std,math,inttypes}.h; sw/lib/c/math.c) and `reference/papabench/arch/include/avr/arch/{iom128,iom8}.h`: copied unchanged apart from an origin header (GPL-2.0-or-later; the iom headers BSD-3-Clause; headerless generated files: GPL-2.0-or-later as PapaBench is).
- `reference/papabench/autopilot/autopilot_driver.c`: the autopilot's files merged into one C file and changed for this repository (registers as variables, float, pp_sqrt body, ModeUpdate `;`, static inline, spi_rx, main split) plus a simulation and a main that prints the port's output.
- `reference/papabench/fly_by_wire/fly_by_wire_driver.c`: the fly-by-wire's files merged into one C file and changed for this repository (registers as variables, float, spi_rx, main split) plus a simulation and a main that prints the port's output.
- `papabench/autopilot/main.bend`, `papabench/fly_by_wire/main.bend`: Bend ports (GPL-2.0-or-later, LICENSES/GPL-2.0).

## rosace

Follows `bench/parallel/`: bench/parallel/rosace/README, thread1..thread5/: ros_thN.c, common.c, common.h, io.c, io.h, assemblage.c, assemblage.h, assemblage_includes.c, assemblage_includes.h, com_patterns.h, multirate_precedence.h, nonencoded_task_params.h, types.h, math_all.c, wcclibm.h, math_private.h.

Licence: LGPL-2.1-or-later (Prelude / SchedMCore notice, Copyright (C) 2009-2011 ONERA and LIFL, in the headers of the ros_th*/common/io/assemblage* files); math_all.c, wcclibm.h, math_private.h: Sun's fdlibm notice ("Permission to use, copy, modify, and distribute this software is freely granted, provided that this notice is preserved"), math_all.c's expf part LGPL-2.1-or-later (GNU C Library). The ports carry LGPL-2.1-or-later with the notice in their headers, and thread2 (which ports math_all.c's sinf, cosf, atanf, sqrtf, powf) Sun's notice too. NEEDS LICENSES/LGPL-2.1 (the LGPL 2.1 text; bb/LICENSES has no LGPL text yet), e.g. as LICENSES/tacle-rosace-LGPL-2.1; the ports' headers point to "LICENSES/LGPL-2.1", adjust if it is named otherwise.

- `reference/rosace/README.txt`, `reference/rosace/thread1/` .. `thread5/` (every file of bench/parallel/rosace): copied unchanged apart from an origin header on each file (the README is copied as is).
- `reference/rosace/rosace_driver.c`: one driver for the five thread programs, from ros_thN.c, common.c, io.c, assemblage.c and assemblage_includes.c changed for this repository (float, per-run reset, commands varied by run, outputs hashed, sinf/cosf argument check on stderr; math_all.c and the headers #included unchanged from thread1/), printing the ports' output.
- `rosace/thread1/main.bend`, `rosace/thread2/main.bend`: Bend ports (LGPL-2.1-or-later; thread2 also under Sun's fdlibm notice for its math_all.c port).
