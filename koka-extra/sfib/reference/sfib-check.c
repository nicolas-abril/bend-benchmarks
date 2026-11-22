// Origin: written for this repository (nicolas-abril/bend-benchmarks).
// A C transcription of koka-lang/koka @ b66091b2a5, test/bench/koka/sfib.kk,
// to check the Bend port's output (Koka is not installed here); int32
// arithmetic wraps, as Koka's does.
// Licence: Apache-2.0 (LICENSES/koka-Apache-2.0, for the program it transcribes).
// Build: cc -O2 sfib-check.c; run: ./a.out 50000000
#include <stdio.h>
#include <stdlib.h>
#include <stdint.h>
int main(int argc, char **argv) {
  int32_t n = argc > 1 ? atoi(argv[1]) : 50000000, x1 = 1, x2 = 2;
  for (; n > 0; n--) {
    if (x2 > 1000000000) { x1 = 1; x2 = 2; }
    else {
      int32_t y1 = (int32_t)((uint32_t)x2 - (uint32_t)x1);
      int32_t y2 = (int32_t)((uint32_t)x1 * (uint32_t)x2 + (uint32_t)x1);
      x1 = y1; x2 = y2;
    }
  }
  printf("%d\n", x1);
  return 0;
}
