// Origin: written for this repository (nicolas-abril/bend-benchmarks).
// Licence: MIT (LICENSES/this-repo-MIT).
// PolyBench's jacobi-1d.c with its 0.33333 made float (jacobi-1d-f32.c), with its dump hashed (polybench/dump-hash.h).
// Build (from polybench/), as expected.txt was:
//   cc -O2 -ffp-contract=off -DPOLYBENCH_DUMP_ARRAYS -DDATA_TYPE_IS_FLOAT -DN=40000 -DTSTEPS=40000 \
//      -Ireference/utilities jacobi-1d/reference/c/check.c reference/utilities/polybench.c -lm
#include "../../../dump-hash.h"
#include "jacobi-1d-f32.c"
