// Origin: ellipog/calx @ 662de4a008, bench/suite/parsum/parsum.c, changed for this repository:
// every double is a float, and the sum is cut as parsum.calx and the Bend port cut it,
// 1,024 chunks of n / 1,024 strips each summed in order, the chunks' sums added up a
// balanced binary tree, so the result is the same at any thread count (the original's
// OpenMP reduction is not). x = ((float)i + 0.5f) * step, step = 1.0f / (float)n. It
// prints the float to six decimals and its 32 bits. n must be a multiple of 1,024.
// Licence: MIT (LICENSES/calx-MIT)
// Build (Apple clang has no OpenMP; Homebrew llvm does): L=$(brew --prefix llvm);
//   $L/bin/clang -O3 -ffp-contract=off -fopenmp parsum-f32.c -L$L/lib -Wl,-rpath,$L/lib -lm
//   run: ./a.out 1024000000 1

// Parallel float sum: π by the midpoint rule, 4 / (1 + x²) over n strips, the classic OpenMP
// reduction example, summed on the given number of threads. C uses an OpenMP `reduction`, whose
// partial sums depend on the thread count; Calx gives each of 1,024 chunks its own sum, Rust uses
// Rayon's `sum`, and Go one partial sum per goroutine.
#include <omp.h>
#include <stdint.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>

static float sums[1024];

static float tree(int lo, int count) {
    if (count == 1) return sums[lo];
    return tree(lo, count / 2) + tree(lo + count / 2, count / 2);
}

int main(int argc, char **argv) {
    long long n = atoll(argv[1]);
    omp_set_num_threads(atoi(argv[2]));
    long long chunk = n / 1024;
    float step = 1.0f / (float)n;
#pragma omp parallel for schedule(dynamic)
    for (int c = 0; c < 1024; c++) {
        float acc = 0.0f;
        for (long long i = c * chunk; i < (c + 1) * chunk; i++) {
            float x = ((float)(uint32_t)i + 0.5f) * step;
            acc += 4.0f / (1.0f + x * x);
        }
        sums[c] = acc;
    }
    float pi = tree(0, 1024) * step;
    uint32_t bits;
    memcpy(&bits, &pi, sizeof bits);
    printf("%.6f\ninfo bits %08x\n", pi, bits);
    return 0;
}
