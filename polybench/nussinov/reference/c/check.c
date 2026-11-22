// Origin: written for this repository (nicolas-abril/bend-benchmarks).
// Licence: MIT (LICENSES/this-repo-MIT).
// PolyBench's nussinov.c, unchanged, with its dump hashed (polybench/dump-hash.h).
// Build (from polybench/), as expected.txt was:
//   cc -O2 -ffp-contract=off -DPOLYBENCH_DUMP_ARRAYS -DLARGE_DATASET \
//      -Ireference/utilities nussinov/reference/c/check.c reference/utilities/polybench.c -lm
#include "../../../dump-hash.h"
#include "../nussinov.c"
