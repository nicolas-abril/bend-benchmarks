// Origin: written for this repository (nicolas-abril/bend-benchmarks).
// A second, sequential implementation of MPLLang/parallel-ml-bench @ 3831357ad8,
// mpl/bench/dedup-entangled-fixed/NondetDedup.sml, written from the SML to
// check the Bend port: the same keys (mpllib's Util.hash32, below 2^32 - 1),
// mapped to options up front (key + 1 for SOME key, 0 for NONE), the same
// ordered linear-probing table of 4n slots, the options inserted in order,
// then the keys read out in table order. The table's final contents do not depend on the order of the
// inserts, so the parallel port prints the same. expected.txt is its output.
// Licence: MIT (LICENSES/this-repo-MIT).
// usage: main [n]   (default 20000000)
#include <stdio.h>
#include <stdlib.h>
#include "../../../common/hash32.h"

typedef uint32_t u32;

int main(int argc, char **argv) {
  u32 n = argc > 1 ? (u32)atol(argv[1]) : 20000000, m = 4 * n;
  u32 *keys = malloc((size_t)n * 4), *t = calloc(m, 4);
  for (u32 i = 0; i < n; i++) keys[i] = hash32(i) % 4294967295u;
  u32 *opts = malloc((size_t)n * 4);
  for (u32 i = 0; i < n; i++) opts[i] = keys[i] + 1;
  for (u32 k = 0; k < n; k++) {
    u32 x = opts[k], i = hash32(x - 1) % m;
    while (x != 0) {
      u32 y = t[i];
      if (x == y) break;
      if (x < y) { i = i == m - 1 ? 0 : i + 1; continue; }
      t[i] = x; x = y; i = i == m - 1 ? 0 : i + 1;
    }
  }
  u32 c = 0, h = 0;
  for (u32 i = 0; i < m; i++) if (t[i] != 0) { c++; h = h * 31 + (t[i] - 1); }
  printf("distinct %u\ncheck %u\n", c, h);
  return 0;
}
