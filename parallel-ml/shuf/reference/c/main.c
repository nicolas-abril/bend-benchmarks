// Origin: written for this repository (nicolas-abril/bend-benchmarks).
// A second, sequential implementation of MPLLang/parallel-ml-bench @ 3831357ad8,
// mpl/bench/shuf/main.sml (mpllib Tokenize.tokens, Shuffle.shuffle,
// CountingSort.sort), written from the SML to check the Bend port: the same
// generated text, the same buckets (CountingSort's blocks, each a stable
// counting sort, then the runs gathered bucket by bucket) and the same Knuth
// shuffle of each bucket. expected.txt is its output.
// Licence: MIT (LICENSES/this-repo-MIT).
// usage: main [n]   (default 64000000)
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include "../../../common/hash32.h"

static uint32_t chr(uint32_t i) {
  uint32_t h = hash32(i);
  return (h & 7) == 0 ? 10 : 65 + (h >> 3) % 26;
}

int main(int argc, char **argv) {
  uint32_t n = argc > 1 ? (uint32_t)atol(argv[1]) : 64000000u;
  const uint32_t seed = 15210;
  uint8_t *s = malloc(n);
  for (uint32_t i = 0; i < n; i++) s[i] = (uint8_t)chr(i);
  // Tokenize.tokenRanges: boundaries in [0, n]
  uint32_t *ids = malloc(4 * ((size_t)n + 2)), c = 0;
  for (uint32_t i = 0; i <= n; i++) {
    int b;
    if (i == n) b = s[n - 1] != 10;
    else if (i == 0) b = s[0] != 10;
    else b = (s[i] == 10) != (s[i - 1] == 10);
    if (b) ids[c++] = i;
  }
  uint32_t m = c / 2;
  // the lines, copied
  uint8_t *cs = malloc(n);
  for (uint32_t t = 0; t < m; t++) memcpy(cs + ids[2 * t], s + ids[2 * t], ids[2 * t + 1] - ids[2 * t]);
  // Shuffle.bucket_shuffle (m >= 1000)
  uint32_t l = 0;
  while ((1ull << l) < m) l++;
  uint32_t bits = m < (1u << 27) ? (l - 7) / 2 : l - 17;
  uint32_t nb = 1u << bits, mask = nb - 1, nbp = nb < 16 ? 16 : nb;
  uint32_t bl = m / (nb * 32); if (bl < 1) bl = 1;
  uint32_t bs = (m - 1) / bl + 1;
  uint32_t *in = malloc(4 * (size_t)m), *B = malloc(4 * (size_t)m), *R = malloc(4 * (size_t)m);
  uint32_t *cnt = calloc((size_t)bl * nbp, 4), *bo = malloc(4 * ((size_t)nb + 1));
  for (uint32_t i = 0; i < m; i++) in[i] = i;
  for (uint32_t b = 0; b < bl; b++) {
    uint32_t st = b * bs < m ? b * bs : m, en = (b + 1) * bs < m ? (b + 1) * bs : m;
    uint32_t *C = cnt + (size_t)b * nbp;
    for (uint32_t j = st; j < en; j++) C[hash32(seed + j) & mask]++;
    uint32_t pos[4096], acc = 0;
    for (uint32_t k = 0; k < nbp; k++) { pos[k] = acc; acc += C[k]; }
    for (uint32_t j = st; j < en; j++) B[st + pos[hash32(seed + j) & mask]++] = in[j];
  }
  // the runs gathered bucket by bucket (transposeBlocks after the two scans)
  uint32_t o = 0;
  for (uint32_t k = 0; k < nbp; k++) {
    if (k <= nb) bo[k] = o;
    for (uint32_t b = 0; b < bl; b++) {
      uint32_t st = b * bs < m ? b * bs : m, off = 0;
      for (uint32_t q = 0; q < k; q++) off += cnt[(size_t)b * nbp + q];
      for (uint32_t x = 0; x < cnt[(size_t)b * nbp + k]; x++) R[o++] = B[st + off + x];
    }
  }
  bo[nb] = m;
  for (uint32_t k = 0; k < nb; k++) {
    uint32_t lo = bo[k], hi = bo[k + 1];
    for (uint32_t li = lo; hi - li >= 2 && li < hi; li++) {
      uint32_t j = hash32(seed + li) % (li - lo + 1) + lo;
      uint32_t t = R[li]; R[li] = R[j]; R[j] = t;
    }
  }
  uint32_t h = 0;
  for (uint32_t i = 0; i < m; i++) {
    uint32_t p = R[i];
    for (uint32_t k = ids[2 * p]; k < ids[2 * p + 1]; k++) h = h * 31 + cs[k];
    h = h * 31 + 10;
  }
  printf("n %u\nlines %u\ncheck %u\n", n, m, h);
  return 0;
}
