// Origin: written for this repository (nicolas-abril/bend-benchmarks).
// A second, sequential implementation of MPLLang/parallel-ml-bench @ 3831357ad8,
// mpl/bench/grep-old (main.sml, Grep.sml), written from the SML to check the Bend
// port, on the port's generated text and the pattern "EE". expected.txt is its
// output. Licence: MIT (LICENSES/this-repo-MIT).
// usage: main [n]   (default 64000000)
#include <stdio.h>
#include <stdlib.h>
#include "../../../common/hash32.h"

int main(int argc, char **argv) {
  long n = argc > 1 ? atol(argv[1]) : 64000000;
  const char *pat = "EE"; long pm = 2;
  unsigned char *s = malloc(n), *out = malloc(n + 1);
  for (long i = 0; i < n; i++) {
    uint32_t h = hash32((uint32_t)i);
    s[i] = (h & 7) == 0 ? '\n' : 65 + (h >> 3) % 26;
  }
  long *nl = malloc(n * sizeof(long)), m = 0;
  for (long i = 0; i < n; i++) if (s[i] == '\n') nl[m++] = i;
  long matched = 0, len = 0;
  for (long i = 0; i <= m; i++) {  // line i is [lineStart i, lineEnd i)
    long start = i == 0 ? 0 : nl[i - 1] + 1, stop = i == m ? n : nl[i], ll = stop - start;
    int found = 0;
    for (long k = 0; k + pm <= ll && !found; k++) {
      long j = 0;
      while (j < pm && s[start + k + j] == (unsigned char)pat[j]) j++;
      found = j == pm;
    }
    if (found) {
      matched++;
      for (long k = start; k < stop; k++) out[len++] = s[k];
      out[len++] = '\n';
    }
  }
  uint32_t h = 0;
  for (long k = 0; k < len; k++) h = h * 31 + out[k];
  printf("number of matched lines: %ld\nlength of output: %ld\ncheck %u\n", matched, len, h);
  return 0;
}
