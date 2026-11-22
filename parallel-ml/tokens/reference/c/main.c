// Origin: written for this repository (nicolas-abril/bend-benchmarks).
// A second, sequential implementation of MPLLang/parallel-ml-bench @ 3831357ad8,
// mpl/bench/tokens/tokens.sml (mpllib @ 06b8a55d60's Tokenize.tokensSeq and
// SeqBasis.filter), written from the SML to check the Bend port, on the port's
// generated text. expected.txt is its output. Licence: MIT (LICENSES/this-repo-MIT).
// usage: main [n]   (default 64000000)
#include <stdio.h>
#include <stdlib.h>
#include "../../../common/hash32.h"

static int is_space(uint32_t c) { return c == 32 || (c >= 9 && c <= 13); }
int main(int argc, char **argv) {
  long n = argc > 1 ? atol(argv[1]) : 64000000;
  uint32_t *s = malloc(n * 4), *ids = malloc((n + 1) * 4);
  for (long i = 0; i < n; i++) {
    uint32_t h = hash32((uint32_t)i);
    s[i] = (h & 7) == 0 ? (((h >> 3) & 1) == 0 ? 32 : 10) : 65 + (h >> 3) % 26;
  }
  // Tokenize.tokenRanges: i in [0, n] is a boundary when exactly one side is a space
  long c = 0;
  for (long i = 0; i <= n; i++) {
    int b = i == n ? !is_space(s[n - 1]) : i == 0 ? !is_space(s[0])
          : is_space(s[i]) != is_space(s[i - 1]);
    if (b) ids[c++] = (uint32_t)i;
  }
  long m = c / 2;
  uint32_t h = 0;
  for (long t = 0; t < m; t++) {
    for (uint32_t k = ids[2 * t]; k < ids[2 * t + 1]; k++) h = h * 31 + s[k];
    h = h * 31 + 10;
  }
  printf("number of tokens %ld\noutput hash %u\n", m, h);
  return 0;
}
