// Origin: written for this repository (nicolas-abril/bend-benchmarks).
// A C transcription of koka-lang/koka @ b66091b2a5, test/bench/koka/hamming.kk,
// to check the Bend port's output (Koka is not installed here).
// Licence: Apache-2.0 (LICENSES/koka-Apache-2.0, for the program it transcribes).
// Build: cc -O2 hamming-check.c; run: ./a.out 300000 (prints 299995).
#include <stdio.h>
#include <stdlib.h>
#include <stdint.h>
static int32_t gcd(int32_t x, int32_t y) {
  if (x > y) return gcd(x - y, y);
  if (x < y) return gcd(x, y - x);
  return x;
}
int main(int argc, char **argv) {
  int32_t upto = argc > 1 ? atoi(argv[1]) : 300000, acc = 0;
  for (int32_t i = 1; i <= upto; i++) acc = gcd(i, 42) == 1 ? i : acc;
  printf("%d\n", acc);
  return 0;
}
