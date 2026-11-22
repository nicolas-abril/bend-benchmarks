// Origin: written for this repository (nicolas-abril/bend-benchmarks).
// Licence: MIT (LICENSES/this-repo-MIT).
// PolyBench's lu.c, unchanged, with its dump hashed (polybench/dump-hash.h).
// Build (from polybench/), as expected.txt was:
//   cc -O2 -ffp-contract=off -DDATA_TYPE_IS_FLOAT -DPOLYBENCH_DUMP_ARRAYS -DN=1000 \
//      -Ireference/utilities lu/reference/c/check.c reference/utilities/polybench.c -lm
#include "../../../dump-hash.h"
#include "../lu.c"
