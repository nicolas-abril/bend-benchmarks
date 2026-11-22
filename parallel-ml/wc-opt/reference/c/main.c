// Origin: written for this repository (nicolas-abril/bend-benchmarks).
// A second, sequential implementation of MPLLang/parallel-ml-bench @ 3831357ad8,
// mpl/bench/wc and wc-opt (main.sml, MkWC.sml, WC.sml), written from the SML to
// check the Bend ports, on main.sml's generated text (mpllib's Util.hash32 for
// Util.hash). expected.txt is its output. Licence: MIT (LICENSES/this-repo-MIT).
// usage: main [n]   (default 100000000)
#include <stdio.h>
#include <stdlib.h>
#include "../../../common/hash32.h"

static int is_space(unsigned char c) { return c == '\n' || c == '\t' || c == ' '; }
int main(int argc, char **argv) {
  long n = argc > 1 ? atol(argv[1]) : 100000000;
  unsigned char *s = malloc(n);
  for (long i = 0; i < n; i++) s[i] = hash32((uint32_t)i) % 255;
  long lines = 0, words = 0;
  for (long i = 0; i < n; i++) {
    lines += s[i] == '\n';
    words += (i == 0 || is_space(s[i - 1])) && !is_space(s[i]);
  }
  printf("lines %ld\nwords %ld\nchars %ld\n", lines, words, n);
  return 0;
}
