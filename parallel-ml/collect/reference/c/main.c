// Origin: written for this repository (nicolas-abril/bend-benchmarks).
// A second, sequential implementation of MPLLang/parallel-ml-bench @ 3831357ad8,
// mpl/bench/collect/main.sml with CollectSort.sml (-impl sort, the default),
// written from the SML to check the Bend port: the same input (mpllib's
// Util.hash32 for Util.hash), sorted by mpllib's Mergesort.sort (its
// dual-pivot quicksort, serial and parallel merges and binary search followed
// step by step, in order, since the sort is not stable and the sums are
// float sums), and each key's values summed in SeqBasis.reduce 5000's tree.
// expected.txt is its output.
// Licence: MIT (LICENSES/this-repo-MIT).
// usage: main [n]   (default 10000000)
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include "../../../common/hash32.h"
#include "../../../common/f32show.h"

typedef struct { uint32_t k, v; } P;  // a key and its value's numerator
static P *A;                           // the array quicksort works on

static void swap(long i, long j) { P t = A[i]; A[i] = A[j]; A[j] = t; }
static void rotate(long i, long j, long k) { P t = A[k]; A[k] = A[j]; A[j] = A[i]; A[i] = t; }
static void insert_sort(long s, long n) {
  for (long i = s + 1; i < s + n; i++)
    for (long j = i; j != s; j--) {
      if (A[j - 1].k > A[j].k) swap(j, j - 1); else break;
    }
}
static void two_pivots(long a, long n) {
  if (n < 80) { if (A[a].k > A[a + n - 1].k) swap(a, a + n - 1); }
  else {
    long m = n / 6;
    for (long i = 0; i < 5; i++) swap(a + i, a + m * (i + 1));
    insert_sort(a, 5);
    swap(a + 1, a);
    swap(a + 3, a + n - 1);
  }
}
static long right(long r, long p2) { while (A[r].k > A[p2].k) r--; return r; }
static void qsort_(long a, long n) {
  if (n < 16) { insert_sort(a, n); return; }
  two_pivots(a, n);
  long p1 = a, p2 = a + n - 1;
  long l = a + 1, m = a + 1, r = right(a + n - 2, p2);
  while (m <= r) {
    if (A[m].k < A[p1].k) { swap(m, l); l++; m++; }
    else if (A[m].k > A[p2].k) {
      if (A[r].k < A[p1].k) { rotate(l, m, r); l++; m++; r = right(r - 1, p2); }
      else { swap(m, r); m++; r = right(r - 1, p2); }
    } else m++;
  }
  int domid = A[p1].k < A[p2].k;
  qsort_(a, l - a);
  if (domid) qsort_(l, m - l);
  qsort_(m, a + n - m);
}
static void quicksort(P *s, long n) { A = s; qsort_(0, n); }

static void merge_serial(P *s1, long n1, P *s2, long n2, P *t) {
  long i1 = 0, i2 = 0, j = 0;
  while (i1 < n1 && i2 < n2) t[j++] = s1[i1].k < s2[i2].k ? s1[i1++] : s2[i2++];
  while (i2 < n2) t[j++] = s2[i2++];
  while (i1 < n1) t[j++] = s1[i1++];
}
static long search(P *s, long n, uint32_t x) {
  long lo = 0, hi = n;
  while (hi > lo) {
    long mid = lo + (hi - lo) / 2;
    if (x < s[mid].k) hi = mid; else if (x == s[mid].k) return mid; else lo = mid + 1;
  }
  return lo;
}
static void merge(P *s1, long n1, P *s2, long n2, P *t) {
  if (n1 + n2 <= 4000) { merge_serial(s1, n1, s2, n2, t); return; }
  if (n1 == 0) { memcpy(t, s2, n2 * sizeof(P)); return; }
  long mid1 = n1 / 2;
  P pivot = s1[mid1];
  long mid2 = search(s2, n2, pivot.k);
  t[mid1 + mid2] = pivot;
  merge(s1, mid1, s2, mid2, t);
  merge(s1 + mid1 + 1, n1 - mid1 - 1, s2 + mid2, n2 - mid2, t + mid1 + mid2 + 1);
}
static void write_sort(P *s, P *t, long n);
static void sort_in_place(P *s, P *t, long n) {
  if (n <= 1024) { quicksort(s, n); return; }
  long h = n / 2;
  write_sort(s, t, h);
  write_sort(s + h, t + h, n - h);
  merge(t, h, t + h, n - h, s);
}
static void write_sort(P *s, P *t, long n) {
  if (n <= 1024) { memcpy(t, s, n * sizeof(P)); quicksort(t, n); return; }
  long h = n / 2;
  sort_in_place(s, t, h);
  sort_in_place(s + h, t + h, n - h);
  merge(s, h, s + h, n - h, t);
}

static P *S;
static float val(long j) { return (float)S[j].v / 100000000.0f; }
static float fold(long lo, long hi) { float b = 0.0f; for (long j = lo; j < hi; j++) b = b + val(j); return b; }
// SeqBasis.reduce 5000 op+ 0.0 (lo, hi)
static float red(long lo, long hi, long i, long j) {
  if (j - i == 1) return fold(lo + i * 5000, lo + (i + 1) * 5000 < hi ? lo + (i + 1) * 5000 : hi);
  long mid = i + (j - i) / 2;
  float a = red(lo, hi, i, mid), b = red(lo, hi, mid, j);
  return a + b;
}
static float reduce(long lo, long hi) {
  if (hi - lo <= 5000) return fold(lo, hi);
  return red(lo, hi, 0, 1 + (hi - lo - 1) / 5000);
}

int main(int argc, char **argv) {
  long n = argc > 1 ? atol(argv[1]) : 10000000;
  const uint32_t k = 1000, seed = 15210;
  P *in = malloc(n * sizeof(P)), *res = malloc(n * sizeof(P)), *tmp = malloc(n * sizeof(P));
  for (long i = 0; i < n; i++) {
    in[i].k = hash32(seed + 2 * (uint32_t)i) % k;
    in[i].v = hash32(seed + 2 * (uint32_t)i + 1) % 100000000u;
  }
  memcpy(res, in, n * sizeof(P));
  sort_in_place(res, tmp, n);
  S = res;
  long *ids = malloc(n * sizeof(long)), nb = 0;
  for (long i = 0; i < n; i++) if (i == 0 || res[i - 1].k != res[i].k) ids[nb++] = i;
  uint32_t *ok = malloc(nb * 4), h = 0;
  float *ov = malloc(nb * 4);
  for (long i = 0; i < nb; i++) {
    long st = ids[i], en = i + 1 == nb ? n : ids[i + 1];
    ok[i] = res[st].k;
    ov[i] = reduce(st, en);
  }
  printf("n    %ld\nk    %u\nseed %u\nimpl sort\n", n, k, seed);
  printf("num unique keys: %ld\nresult: [", nb);
  for (long i = 0; i < nb; i++) {
    if (nb > 10 && i == 9) { printf("..., "); i = nb - 1; }
    printf("(%u,%s)%s", ok[i], f32_show(ov[i]), i + 1 < nb ? ", " : "");
  }
  printf("]\n");
  for (long i = 0; i < nb; i++) { uint32_t b; memcpy(&b, &ov[i], 4); h = h * 31 + ok[i]; h = h * 31 + b; }
  printf("check %u\n", h);
  return 0;
}
