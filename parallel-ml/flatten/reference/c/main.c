// Origin: written for this repository (nicolas-abril/bend-benchmarks).
// A second, sequential implementation of MPLLang/parallel-ml-bench @ 3831357ad8,
// mpl/bench/flatten/flatten.sml (-impl lib: ArraySequence.flatten), written
// from the SML to check the Bend port: the same input (mpllib's Util.hash32
// for Util.hash), its offsets sorted (any correct sort gives the same result),
// the sequences flattened in order and compared with elems. expected.txt is
// its output.
// Licence: MIT (LICENSES/this-repo-MIT).
// usage: main [numElems]   (default 50000000; numSeqs = numElems / 5)
#include <stdio.h>
#include <stdlib.h>
#include "../../../common/hash32.h"

static int cmp(const void *a, const void *b) {
  uint32_t x = *(const uint32_t *)a, y = *(const uint32_t *)b;
  return x < y ? -1 : x > y;
}
int main(int argc, char **argv) {
  uint32_t e = argc > 1 ? (uint32_t)atol(argv[1]) : 50000000u, s = e / 5;
  uint32_t *off = malloc(4 * (size_t)s), *el = malloc(4 * (size_t)e), *r = malloc(4 * (size_t)e);
  for (uint32_t i = 0; i < s; i++) off[i] = hash32(i) % e;
  qsort(off, s, 4, cmp);
  for (uint32_t i = 0; i < e; i++) el[i] = i;
  uint32_t k = 0;
  for (uint32_t i = 0; i < s; i++) {
    uint32_t lo = i == 0 ? 0 : off[i], hi = i + 1 >= s ? e : off[i + 1];
    for (uint32_t j = lo; j < hi; j++) r[k++] = el[j];
  }
  int ok = k == e;
  for (uint32_t i = 0; ok && i < e; i++) ok = r[i] == el[i];
  printf("num-elems %u\nnum-seqs  %u\nimpl      lib\ngenerated input\ncorrect? %s\nresult [", e, s, ok ? "yes" : "no");
  for (int i = 0; i < 9; i++) printf("%u, ", r[i]);
  printf("..., %u]\n", r[e - 1]);
  return 0;
}
