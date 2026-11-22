// Origin: written for this repository (nicolas-abril/bend-benchmarks).
// A second, sequential implementation of MPLLang/parallel-ml-bench @ 3831357ad8,
// mpl/bench/suffix-array/main.sml (--benchmark) and PrefixDoubling.sml
// (makeSuffixArray with initSampleSort), written from the SML to check the Bend
// port, on the port's input (byte i = mpllib's 32-bit hash of i, mod 256).
// It takes its own route to the suffix array: the initial words are sorted with
// the C library's qsort, and each round sorts a group by rank alone with qsort
// (ties in any order, as MaPLe's quicksort leaves them); the printed numbers and
// the final suffix array do not depend on that order. expected.txt is its
// output. Licence: MIT (LICENSES/this-repo-MIT).
// usage: main [N [sigma [naive]]]   (default 10000000 256; byte i is hash(i) mod
// sigma; a third argument also checks the result against a plain comparison
// sort of the suffixes, on stderr)
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include "../../../common/hash32.h"

typedef struct { long off, len; } group;

static long n;
static unsigned char *str;
static long *ranks;   // ranks[i] = groupNum[i + k], or -1 past the end

static int cmp_word(const void *a, const void *b) {
  uint64_t x = *(const uint64_t *)a, y = *(const uint64_t *)b;
  return x < y ? -1 : x > y;
}

// PrefixDoubling's cmp: -1 (past the end) below every rank
static int cmp_rank(const void *a, const void *b) {
  long x = ranks[*(const long *)a], y = ranks[*(const long *)b];
  return x < y ? -1 : x > y;
}

// the plain comparison of two suffixes, for the naive check
static int cmp_suffix(const void *a, const void *b) {
  long i = *(const long *)a, j = *(const long *)b;
  long li = n - i, lj = n - j, m = li < lj ? li : lj;
  int c = memcmp(str + i, str + j, m);
  if (c) return c;
  return li < lj ? -1 : li > lj;
}

static long filter_active(const group *src, long m, group *dst) {
  long c = 0;
  for (long i = 0; i < m; i++)
    if (src[i].len > 1) dst[c++] = src[i];
  return c;
}

int main(int argc, char **argv) {
  n = argc > 1 ? atol(argv[1]) : 10000000;
  long sigma = argc > 2 ? atol(argv[2]) : 256;
  int naive = argc > 3;
  printf("N %ld\n", n);
  str = malloc(n);
  for (long i = 0; i < n; i++) str[i] = (unsigned char)(hash32((uint32_t)i) % (uint32_t)sigma);

  // initSampleSort: words (4-byte prefix, index), sorted
  uint64_t *words = malloc(n * sizeof(uint64_t));
  for (long i = 0; i < n; i++) {
    uint64_t v = 0;
    for (long d = 0; d < 4; d++) v = (v << 8) | (i + d < n ? str[i + d] : 0);
    words[i] = (v << 32) | (uint64_t)i;
  }
  qsort(words, n, sizeof(uint64_t), cmp_word);
  long *sa = malloc(n * sizeof(long));
  long *groupNum = malloc(n * sizeof(long));
  long *offsets = malloc(n * sizeof(long));
  group *groups = malloc(n * sizeof(group));
  for (long i = 0; i < n; i++) sa[i] = (long)(words[i] & 0xffffffffu);
  for (long i = 0; i < n; i++) {
    long f = (i > 0 && (words[i] >> 32) == (words[i - 1] >> 32)) ? 0 : i;
    offsets[i] = i > 0 && offsets[i - 1] > f ? offsets[i - 1] : f;
  }
  long maxOffset = offsets[n - 1];
  for (long i = 0; i < n; i++) groups[i] = (group){0, 0};
  for (long i = 1; i < n; i++) {
    long off1 = offsets[i - 1], off2 = offsets[i];
    groupNum[sa[i]] = off2;
    if (off1 != off2) groups[i - 1] = (group){off1, off2 - off1};
  }
  groupNum[sa[0]] = offsets[0];
  groups[n - 1] = (group){maxOffset, n - maxOffset};
  free(words);
  free(offsets);

  // makeSuffixArray's rounds
  group *active = malloc(n * sizeof(group));
  group *aux = groups;  // newGroups
  long numActive = filter_active(groups, n, active);
  long *starts = malloc(n * sizeof(long));
  ranks = malloc(n * sizeof(long));
  for (long k = 4; numActive > 0 && k <= n; k *= 2) {
    long maxGroups = 0;
    for (long g = 0; g < numActive; g++) { starts[g] = maxGroups; maxGroups += active[g].len; }
    long avgLen = maxGroups / numActive;
    long grain = avgLen >= 256 ? 1 : avgLen >= 64 ? 32 : avgLen >= 16 ? 64 : 4096;
    printf("grain is %ld\navgLen is %ld\nnumGroups is %ld\n", grain, avgLen, numActive);
    for (long i = 0; i < n; i++) ranks[i] = i + k >= n ? -1 : groupNum[i + k];
    for (long g = 0; g < numActive; g++) {
      long off = active[g].off, len = active[g].len;
      group *s = aux + starts[g];
      qsort(sa + off, len, sizeof(long), cmp_rank);
      // expandGroupSeq
      long t = 0, start = off;
      for (long i = off + 1; i < off + len; i++) {
        if (ranks[sa[i]] != ranks[sa[i - 1]]) {
          groupNum[sa[i]] = i;
          s[t++] = (group){start, i - start};
          start = i;
        } else groupNum[sa[i]] = start;
      }
      s[t++] = (group){start, off + len - start};
      groupNum[sa[off]] = off;
      for (; t < len; t++) s[t] = (group){0, 0};
    }
    numActive = filter_active(aux, maxGroups, active);
  }

  uint32_t h = 0;
  for (long i = 0; i < n; i++) h = h * 31 + (uint32_t)sa[i];
  printf("check %u\n", h);

  if (naive) {
    long *b = malloc(n * sizeof(long));
    for (long i = 0; i < n; i++) b[i] = i;
    qsort(b, n, sizeof(long), cmp_suffix);
    long bad = 0;
    for (long i = 0; i < n; i++) bad += b[i] != sa[i];
    fprintf(stderr, "naive check: %s\n", bad ? "MISMATCH" : "ok");
  }
  return 0;
}
