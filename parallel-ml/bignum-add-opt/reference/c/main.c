// Origin: written for this repository (nicolas-abril/bend-benchmarks).
// A second, sequential implementation of MPLLang/parallel-ml-bench @ 3831357ad8,
// mpl/bench/bignum-add-opt (main.sml, Add.sml, ../bignum-add/Bignum.sml; mpllib @ 06b8a55d60's
// Util.hash32_2), written from the SML to check the Bend port: the same inputs,
// added with SequentialAdd.sml's carry loop. expected.txt is its output.
// Licence: MIT (LICENSES/this-repo-MIT).
// usage: main [n]   (default 100000000)
#include <stdio.h>
#include <stdlib.h>
#include <stdint.h>

static uint32_t hash32_2(uint32_t a) {  // mpllib's Util.hash32_2
  uint32_t z = a + 0x6D2B79F5u;
  z = (z ^ (z >> 15)) * (z | 1u);
  z ^= z + (z ^ (z >> 7)) * (z | 61u);
  return z ^ (z >> 14);
}
static uint8_t *generate(long n, uint32_t seed) {  // Bignum.generate
  uint8_t *a = malloc(n);
  for (long i = 0; i < n; i++) {
    uint32_t h = hash32_2(seed + (uint32_t)i);
    a[i] = i < n - 1 ? (h & 0x7F) : ((1 + h % 127) & 0x7F);
  }
  return a;
}
int main(int argc, char **argv) {
  long n = argc > 1 ? atol(argv[1]) : 100000000;
  uint8_t *x = generate(n, 15210), *y = generate(n, 15210 + (uint32_t)n);
  uint8_t *r = malloc(n + 1);
  uint8_t c = 0;
  for (long i = 0; i < n; i++) {  // SequentialAdd.add
    uint8_t s = x[i] + y[i] + c;
    r[i] = s & 0x7F; c = s >> 7;
  }
  r[n] = c;
  long len = c ? n + 1 : n;
  uint32_t h = 0;
  for (long i = 0; i < len; i++) h = h * 31 + r[i];
  printf("n %ld\nresult length %ld\ncheck %u\n", n, len, h);
  return 0;
}
