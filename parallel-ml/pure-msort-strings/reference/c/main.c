// Origin: written for this repository (nicolas-abril/bend-benchmarks).
// A second, sequential implementation of MPLLang/parallel-ml-bench @ 3831357ad8,
// mpl/bench/pure-msort-strings/msort.sml, written from the SML to check the
// Bend port: the same generated words as msort-strings (16-character slots of
// one text, ended by a newline; a string is its offset), sorted by
// String.compare character by character (any correct sort gives the same
// result: equal strings are equal words). expected.txt is its output.
// Licence: MIT (LICENSES/this-repo-MIT).
// usage: main [N]   (default 4129984 words)
#include <stdio.h>
#include <stdlib.h>
#include "../../../common/hash32.h"

typedef uint32_t u32;
static u32 *W; // the text
static int scmp(const void *a, const void *b) {
  u32 x = *(const u32 *)a, y = *(const u32 *)b;
  for (;; x++, y++) {
    u32 c = W[x], d = W[y];
    if (c != d) return c < d ? -1 : 1;
    if (c == 10) return 0;
  }
}
static void pword(u32 x) { for (; W[x] != 10; x++) putchar((int)W[x]); }
int main(int argc, char **argv) {
  long n = argc > 1 ? atol(argv[1]) : 4129984;
  W = calloc(16 * n, 4);
  u32 *res = malloc(n * 4);
  for (long t = 0; t < n; t++) {
    u32 u = (u32)t % 64531u, len = 1 + hash32(16 * u) % 15, o = 16 * (u32)t;
    for (u32 k = 0; k < len; k++) W[o + k] = 65 + hash32(16 * u + 1 + k) % 26;
    W[o + len] = 10;
    res[t] = o;
  }
  qsort(res, n, 4, scmp);
  printf("result [");
  for (int i = 0; i < 7; i++) { pword(res[i]); printf(", "); }
  printf("..., "); pword(res[n - 1]); printf("]\n");
  u32 h = 0;
  for (long i = 0; i < n; i++) { u32 x = res[i]; for (; W[x] != 10; x++) h = h * 31 + W[x]; h = h * 31 + 10; }
  printf("check %u\n", h);
  return 0;
}
