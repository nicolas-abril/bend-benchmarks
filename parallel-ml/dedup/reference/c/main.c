// Origin: written for this repository (nicolas-abril/bend-benchmarks).
// A second, sequential implementation of MPLLang/parallel-ml-bench @ 3831357ad8,
// mpl/bench/dedup/dedup.sml (with mpllib Tokenize.tokens and CountingSort.sort),
// written from the SML to check the Bend port: the same generated text, the
// tokens put in their buckets in order (CountingSort's blocked sort is stable),
// each bucket deduplicated by the same linear-probing table, and the tables'
// keys written out bucket by bucket. expected.txt is its output.
// Licence: MIT (LICENSES/this-repo-MIT).
// usage: main [n]   (default 96000000)
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include "../../../common/hash32.h"

static uint32_t chr(uint32_t i) {
  uint32_t t = i / 12, o = i % 12;
  uint32_t v = hash32(t) & 65535;
  uint32_t len = 3 + hash32(v + 1000000) % 9;
  return o < len ? 65 + (hash32(v * 16 + o + 2000000) >> 3) % 26 : 10;
}
static int space(uint8_t c) { return c == 32 || (c >= 9 && c <= 13); }

static uint8_t *cs;
static uint32_t *ids;
static uint32_t word(uint32_t t) {
  uint32_t a = ids[2 * t], b = ids[2 * t + 1], n = b - a < 32 ? b - a : 32, h = 7;
  for (uint32_t i = 0; i < n; i++) h = h * 31 + cs[a + i];
  return h;
}
static int eq(uint32_t x, uint32_t y) {
  uint32_t a = ids[2 * x], b = ids[2 * x + 1], c = ids[2 * y], d = ids[2 * y + 1];
  return b - a == d - c && memcmp(cs + a, cs + c, b - a) == 0;
}

int main(int argc, char **argv) {
  uint32_t n = argc > 1 ? (uint32_t)atol(argv[1]) : 96000000u;
  uint8_t *s = malloc(n);
  for (uint32_t i = 0; i < n; i++) s[i] = (uint8_t)chr(i);
  ids = malloc(4 * ((size_t)n + 2));
  uint32_t c = 0;
  for (uint32_t i = 0; i <= n; i++) {
    int b;
    if (i == n) b = !space(s[n - 1]);
    else if (i == 0) b = !space(s[0]);
    else b = space(s[i]) != space(s[i - 1]);
    if (b) ids[c++] = i;
  }
  uint32_t m = c / 2;
  cs = malloc(n);
  for (uint32_t t = 0; t < m; t++) memcpy(cs + ids[2 * t], s + ids[2 * t], ids[2 * t + 1] - ids[2 * t]);
  // dedup
  uint32_t lg = 0;
  while ((m >> lg) > 0) lg++;  // Util.log2 m
  uint32_t bb = m < (1u << 27) ? (lg - 7) / 2 : lg - 17;
  uint32_t nb = 1u << (bb + 1), mask = nb - 1;
  uint32_t *cnt = calloc(nb + 1, 4), *key = malloc(4 * (size_t)m), *B = malloc(4 * (size_t)m);
  for (uint32_t t = 0; t < m; t++) { key[t] = hash32(word(t)) & mask; cnt[key[t] + 1]++; }
  for (uint32_t k = 0; k < nb; k++) cnt[k + 1] += cnt[k];
  uint32_t *pos = malloc(4 * (size_t)nb);
  memcpy(pos, cnt, 4 * (size_t)nb);
  for (uint32_t t = 0; t < m; t++) B[pos[key[t]]++] = t;
  uint32_t *out = malloc(4 * (size_t)m), u = 0;
  uint32_t *tab = malloc(4 * (size_t)m * 2 + 8);
  for (uint32_t k = 0; k < nb; k++) {
    uint32_t lo = cnt[k], hi = cnt[k + 1], len = hi - lo, tn = 1;
    while (tn < len) tn *= 2;
    for (uint32_t i = 0; i < tn; i++) tab[i] = 0xffffffffu;
    for (uint32_t j = lo; j < hi; j++) {
      uint32_t x = B[j], i = hash32(word(x) + 1111111) & (tn - 1);
      for (;;) {
        if (tab[i] == 0xffffffffu) { tab[i] = x; break; }
        if (eq(tab[i], x)) break;
        i = i + 1 == tn ? 0 : i + 1;
      }
    }
    for (uint32_t i = 0; i < tn; i++) if (tab[i] != 0xffffffffu) out[u++] = tab[i];
  }
  uint32_t h = 0;
  for (uint32_t i = 0; i < u; i++) {
    uint32_t x = out[i];
    for (uint32_t k = ids[2 * x]; k < ids[2 * x + 1]; k++) h = h * 31 + cs[k];
    h = h * 31 + 10;
  }
  printf("tokens %u\nunique %u\ncheck %u\n", m, u, h);
  return 0;
}
