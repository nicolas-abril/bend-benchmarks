// Origin: written for this repository (nicolas-abril/bend-benchmarks).
// A C transcription of koka-lang/koka @ b66091b2a5, test/bench/koka/pyth.kk,
// to check the Bend port's output (Koka is not installed here). Koka's
// range/fold-int32 and range/fold-while-int32 include both ends.
// Licence: Apache-2.0 (LICENSES/koka-Apache-2.0, for the program it transcribes).
// Build: cc -O2 pyth-check.c; run: ./a.out 4000
#include <stdio.h>
#include <stdlib.h>
#include <stdint.h>
int main(int argc, char **argv) {
  int32_t n = argc > 1 ? atoi(argv[1]) : 4000, count = 0;
  for (int32_t x = 1; x <= n / 3; x++) {
    int32_t xx = x * x;
    for (int32_t y = x + 1; y <= n / 2; y++) {
      int32_t yy = y * y;
      for (int32_t z = y + 1; z <= n / 2; z++) {
        int32_t zz = z * z;
        if (xx + yy == zz) count++;
        else if (xx + yy >= zz && x + y + z <= n) {}
        else break;
      }
    }
  }
  printf("%d\n", count);
  return 0;
}
