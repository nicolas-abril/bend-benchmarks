// Origin: written for this repository (nicolas-abril/bend-benchmarks).
// Licence: MIT (LICENSES/this-repo-MIT).
// PolyBench's adi.c, unchanged, with its dump hashed (polybench/dump-hash.h).
// Build (from polybench/), as expected.txt was:
//   cc -O2 -ffp-contract=off -DPOLYBENCH_DUMP_ARRAYS -DDATA_TYPE_IS_FLOAT -DN=1000 -DTSTEPS=100 \
//      -Ireference/utilities adi/reference/c/check.c reference/utilities/polybench.c -lm
#include "../../../dump-hash.h"
#include "../adi.c"
