// Origin: written for this repository (nicolas-abril/bend-benchmarks).
// A second, sequential implementation of MPLLang/parallel-ml-bench @ 3831357ad8,
// mpl/bench/grep (main.sml, MkGrep.sml), written from the SML to check the Bend
// port, on the port's generated text and the harness's pattern "EE".
// expected.txt is its output. Licence: MIT (LICENSES/this-repo-MIT).
// usage: main [n]   (default 64000000)
#include <stdio.h>
#include <stdlib.h>
#include "../../../common/hash32.h"

int main(int argc, char **argv) {
  long n = argc > 1 ? atol(argv[1]) : 64000000;
  const char *pat = "EE"; long pm = 2;
  unsigned char *s = malloc(n);
  for (long i = 0; i < n; i++) {
    uint32_t h = hash32((uint32_t)i);
    s[i] = (h & 7) == 0 ? '\n' : 65 + (h >> 3) % 26;
  }
  long *nl = malloc(n * sizeof(long)), m = 0;
  for (long i = 0; i < n; i++) if (s[i] == '\n') nl[m++] = i;
  // line i is [nl[i - 1] (or 0), nl[i] (or n)): it starts at the newline before it
  long count = 0; uint32_t h = 0;
  for (long i = 0; i <= m; i++) {
    long start = i == 0 ? 0 : nl[i - 1], stop = i == m ? n : nl[i], len = stop - start;
    int found = 0;
    for (long k = 0; k + pm <= len && !found; k++) {
      long j = 0;
      while (j < pm && s[start + k + j] == (unsigned char)pat[j]) j++;
      found = j == pm;
    }
    if (found) { count++; h = h * 31 + (uint32_t)start; h = h * 31 + (uint32_t)stop; }
  }
  printf("n %ld\nnum matching lines %ld\ncheck %u\n", n, count, h);
  return 0;
}
