// Origin: written for this repository (nicolas-abril/bend-benchmarks).
// Licence: MIT (LICENSES/this-repo-MIT).
// PolyBench's cholesky.c, unchanged, with its dump hashed (polybench/dump-hash.h).
// Build (from polybench/), as expected.txt was:
//   cc -O2 -ffp-contract=off -DPOLYBENCH_DUMP_ARRAYS -DDATA_TYPE_IS_FLOAT -DN=1000 \
//      -Ireference/utilities cholesky/reference/c/check.c reference/utilities/polybench.c -lm
#include "../../../dump-hash.h"
#include "../cholesky.c"
