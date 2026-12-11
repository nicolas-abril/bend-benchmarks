// Origin: written for this repository (nicolas-abril/bend-benchmarks).
// Licence: MIT (LICENSES/this-repo-MIT).
// The check of the scimark/ Bend ports: runs one SciMark 2.0 kernel of the
// float copies in this directory at the size and count the Bend port runs, and
// prints what the port prints. It replaces SciMark's kernel.c and scimark2.c:
// the data is set up as kernel.c sets it up, but each kernel runs a fixed
// number of cycles (times the multiplier, 1 by default) instead of doubling
// them until 2 s have passed, and prints a result instead of Mflops.
// Every kernel draws from SciMark's generator seeded with RANDOM_SEED, after
// skipping the draws that scimark2 at its default sizes makes for the kernels
// run before it, so each kernel sees the data it sees in scimark2.
// Build (in scimark/reference/float/), as expected.txt was:
//   cc -std=c11 -O3 -ffp-contract=off *.c -lm -o driver
// Run: ./driver fft|sor|monte-carlo|sparse-matmult|lu [multiplier]

#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <stdint.h>
#include <math.h>

#include "Random.h"
#include "FFT.h"
#include "SOR.h"
#include "MonteCarlo.h"
#include "SparseCompRow.h"
#include "LU.h"
#include "array.h"

// constants.h's default (small) sizes and seed
#define RANDOM_SEED    101010
#define FFT_SIZE       1024
#define SOR_SIZE       100
#define SPARSE_SIZE_M  1000
#define SPARSE_SIZE_nz 5000
#define LU_SIZE        100

// the fixed counts, the same as the Bend ports'
#define FFT_CYCLES     80000
#define SOR_CYCLES     64000
#define MC_SAMPLES     500000000
#define SPARSE_CYCLES  600000
#define LU_CYCLES      8000

// h = h * 31 + bits, wrapping, over values in order (polybench/dump-hash.h)
static uint32_t hash(uint32_t h, float x) {
  uint32_t b;
  memcpy(&b, &x, 4);
  return h * 31 + b;
}

static void skip(Random R, int n) {
  for (int i = 0; i < n; i++) Random_nextDouble(R);
}

// x rounded half up to k decimals from its float value, as the Bend ports'
// show.fixed: floor(x * 10^k + 0.5) in float
static void print_fixed(const char *name, float x, int k) {
  uint32_t m = 1;
  for (int i = 0; i < k; i++) m *= 10;
  uint32_t t = (uint32_t) floorf(x * (float) m + 0.5f);
  printf("%s %u.%0*u\n", name, t / m, k, t % m);
}

static void fft(long mult) {
  Random R = new_Random_seed(RANDOM_SEED);
  int N = FFT_SIZE;
  int twoN = 2 * N;
  float *x = RandomVector(twoN, R);
  long cycles = FFT_CYCLES * mult;
  for (long i = 0; i < cycles; i++) {
    FFT_transform(twoN, x);     /* forward transform */
    FFT_inverse(twoN, x);       /* backward transform */
  }
  uint32_t h = 0;
  for (int i = 0; i < twoN; i++) h = hash(h, x[i]);
  printf("x %d %u\n", twoN, h);
}

static void sor(long mult) {
  Random R = new_Random_seed(RANDOM_SEED);
  int N = SOR_SIZE;
  skip(R, 2 * FFT_SIZE);
  float **G = RandomMatrix(N, N, R);
  SOR_execute(N, N, 1.25f, G, (int) (SOR_CYCLES * mult));
  uint32_t h = 0;
  for (int i = 0; i < N; i++)
    for (int j = 0; j < N; j++) h = hash(h, G[i][j]);
  printf("G %d %u\n", N * N, h);
}

static void monte_carlo(long mult) {
  int samples = (int) (MC_SAMPLES * mult);
  float pi = MonteCarlo_integrate(samples);
  uint32_t b;
  memcpy(&b, &pi, 4);
  printf("samples %d\n", samples);
  print_fixed("pi", pi, 6);
  printf("bits %u\n", b);
}

static void sparse_matmult(long mult) {
  Random R = new_Random_seed(RANDOM_SEED);
  int N = SPARSE_SIZE_M;
  int nz = SPARSE_SIZE_nz;
  skip(R, 2 * FFT_SIZE + SOR_SIZE * SOR_SIZE);
  float *x = RandomVector(N, R);
  float *y = (float*) malloc(sizeof(float)*N);
  int nr = nz/N;      /* average number of nonzeros per row  */
  int anz = nr *N;    /* _actual_ number of nonzeros         */
  float *val = RandomVector(anz, R);
  int *col = (int*) malloc(sizeof(int)*nz);
  int *row = (int*) malloc(sizeof(int)*(N+1));
  row[0] = 0;
  for (int r=0; r<N; r++) {
    int rowr = row[r];
    int step = r/ nr;
    row[r+1] = rowr + nr;
    if (step < 1) step = 1;   /* take at least unit steps */
    for (int i=0; i<nr; i++)
      col[rowr+i] = i*step;
  }
  SparseCompRow_matmult(N, y, val, row, col, x, (int) (SPARSE_CYCLES * mult));
  uint32_t h = 0;
  for (int i = 0; i < N; i++) h = hash(h, y[i]);
  printf("y %d %u\n", N, h);
}

static void lu(long mult) {
  Random R = new_Random_seed(RANDOM_SEED);
  int N = LU_SIZE;
  skip(R, 2 * FFT_SIZE + SOR_SIZE * SOR_SIZE + SPARSE_SIZE_M + SPARSE_SIZE_nz);
  float **A = RandomMatrix(N, N, R);
  float **lu = new_Array2D_float(N, N);
  int *pivot = (int *) malloc(N * sizeof(int));
  long cycles = LU_CYCLES * mult;
  for (long i = 0; i < cycles; i++) {
    Array2D_float_copy(N, N, lu, A);
    LU_factor(N, N, lu, pivot);
  }
  uint32_t h = 0;
  for (int i = 0; i < N; i++)
    for (int j = 0; j < N; j++) h = hash(h, lu[i][j]);
  printf("lu %d %u\n", N * N, h);
  h = 0;
  for (int i = 0; i < N; i++) h = h * 31 + (uint32_t) pivot[i];
  printf("pivot %d %u\n", N, h);
}

int main(int argc, char *argv[]) {
  if (argc < 2) {
    fprintf(stderr, "usage: driver fft|sor|monte-carlo|sparse-matmult|lu [multiplier]\n");
    return 1;
  }
  long mult = argc > 2 ? atol(argv[2]) : 1;
  const char *k = argv[1];
  if (!strcmp(k, "fft")) fft(mult);
  else if (!strcmp(k, "sor")) sor(mult);
  else if (!strcmp(k, "monte-carlo")) monte_carlo(mult);
  else if (!strcmp(k, "sparse-matmult")) sparse_matmult(mult);
  else if (!strcmp(k, "lu")) lu(mult);
  else { fprintf(stderr, "unknown kernel %s\n", k); return 1; }
  return 0;
}
