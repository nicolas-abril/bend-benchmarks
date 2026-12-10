// Origin: ellipog/calx @ 662de4a008, bench/suite/parspectral/parspectral.c, changed for this repository:
// every double is a float (a() divides 1.0f by the index converted to float, the root is
// sqrtf), the arithmetic of the Bend port. It prints the float to nine decimals and its
// 32 bits. Each element is still summed in order by one thread.
// Licence: MIT (LICENSES/calx-MIT)
// Build (Apple clang has no OpenMP; Homebrew llvm does): L=$(brew --prefix llvm);
//   $L/bin/clang -O3 -ffp-contract=off -fopenmp parspectral-f32.c -L$L/lib -Wl,-rpath,$L/lib -lm
//   run: ./a.out 5500 1

// Parallel spectral-norm: the Benchmarks Game's power method at n = 5,500, each of its 40
// matrix-vector products split by rows across the given number of threads. Each element is summed
// in order by one thread, so every language gets the same digits at any thread count. Calx uses
// `parallel for`, Rust Rayon, Go goroutines and C OpenMP.
#include <math.h>
#include <omp.h>
#include <stdint.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>

static float a(size_t i, size_t j) {
    size_t ij = i + j;
    return 1.0f / (float)(ij * (ij + 1) / 2 + i + 1);
}

static void times(const float *v, float *out, long n, int transposed) {
#pragma omp parallel for
    for (long i = 0; i < n; i++) {
        float s = 0.0f;
        for (long j = 0; j < n; j++) s += (transposed ? a((size_t)j, (size_t)i) : a((size_t)i, (size_t)j)) * v[j];
        out[i] = s;
    }
}

int main(int argc, char **argv) {
    long n = atol(argv[1]);
    omp_set_num_threads(atoi(argv[2]));
    float *u = malloc((size_t)n * sizeof(float)), *v = malloc((size_t)n * sizeof(float)),
          *tmp = malloc((size_t)n * sizeof(float));
    for (long i = 0; i < n; i++) u[i] = 1.0f;
    for (int k = 0; k < 10; k++) {
        times(u, tmp, n, 0);
        times(tmp, v, n, 1);
        times(v, tmp, n, 0);
        times(tmp, u, n, 1);
    }
    float vbv = 0.0f, vv = 0.0f;
    for (long i = 0; i < n; i++) {
        vbv += u[i] * v[i];
        vv += v[i] * v[i];
    }
    float r = sqrtf(vbv / vv);
    uint32_t bits;
    memcpy(&bits, &r, sizeof bits);
    printf("%.9f\ninfo bits %08x\n", r, bits);
    free(u);
    free(v);
    free(tmp);
    return 0;
}
