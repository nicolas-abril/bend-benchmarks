// Origin: written for this repository (nicolas-abril/bend-benchmarks).
// Licence: MIT (LICENSES/this-repo-MIT).
// PolyBench's bicg.c, unchanged, with its dump hashed (polybench/dump-hash.h).
// Build (from polybench/), as expected.txt was:
//   cc -O2 -ffp-contract=off -DPOLYBENCH_DUMP_ARRAYS -DDATA_TYPE_IS_FLOAT -DM=7600 -DN=8400 \
//      -Ireference/utilities bicg/reference/c/check.c reference/utilities/polybench.c -lm
#include "../../../dump-hash.h"
#include "../bicg.c"
