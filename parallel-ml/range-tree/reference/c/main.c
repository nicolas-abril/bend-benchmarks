// Origin: written for this repository (nicolas-abril/bend-benchmarks).
// A second, sequential implementation of MPLLang/parallel-ml-bench @ 3831357ad8,
// mpl/bench/range-tree/main.sml and RangeTree.sml, written from the SML to check
// the Bend port: the same points and queries (mpllib's Util.hash32 for
// Util.hash64), the indices sorted by x with mpllib's Mergesort (followed step
// by step, as in collect's check: points of equal x keep its order), and each
// query walked as the outer tree's aug_project walks: build_sorted's tree is
// the midpoint tree of the sorted points (its joins only compose), and a
// subtree's inner tree answers the sum (mod 2^32) of its weights with y in
// [y1, y2] (inner keys are unique, equal y merged by union), here taken from a
// merge-sort tree over the sorted order. The walk matters: an x equal to a
// query's bound can sit on the side aug_project leaves out. expected.txt is
// its output.
// Licence: MIT (LICENSES/this-repo-MIT).
// usage: main [n [q]]   (default 1000000, q = n / 20)
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include "../../../common/hash32.h"

#define M 2147483647u
#define D 26
static uint32_t rnd(uint32_t s) { return hash32(s) % M; }
static uint32_t *Y[D], *W[D], *PS[D];  // per depth: y sorted within nodes, weights, prefix sums
static long n;

typedef struct { uint32_t k, v; } P;  // a key (x) and its index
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
static void quicksort(P *s, long len) { A = s; qsort_(0, len); }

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

static void build(long a, long b, int d) {
  if (b - a == 1) return;
  long m = (a + b) / 2;
  build(a, m, d + 1); build(m, b, d + 1);
  long i = a, j = m, k = a;
  while (k < b) {
    if (j == b || (i < m && Y[d + 1][i] <= Y[d + 1][j])) { Y[d][k] = Y[d + 1][i]; W[d][k++] = W[d + 1][i++]; }
    else { Y[d][k] = Y[d + 1][j]; W[d][k++] = W[d + 1][j++]; }
  }
}
static long lb(uint32_t *a, long lo, long hi, uint32_t x) {  // first index with a[i] >= x
  while (lo < hi) { long m = (lo + hi) / 2; if (a[m] < x) lo = m + 1; else hi = m; }
  return lo;
}
static long ub(uint32_t *a, long lo, long hi, uint32_t x) {  // first index with a[i] > x
  while (lo < hi) { long m = (lo + hi) / 2; if (a[m] <= x) lo = m + 1; else hi = m; }
  return lo;
}
static uint32_t query(long a, long b, int d, long lo, long hi, uint32_t y1, uint32_t y2) {
  if (hi <= a || b <= lo) return 0;
  if (lo <= a && b <= hi) {
    long i = lb(Y[d], a, b, y1), j = ub(Y[d], a, b, y2);
    return PS[d][j] - PS[d][i];
  }
  long m = (a + b) / 2;
  return query(a, m, d + 1, lo, hi, y1, y2) + query(m, b, d + 1, lo, hi, y1, y2);
}
static uint32_t *xs, *ys, *ws, Y1, Y2;
// ga (aug of the subtree [a, b)): the weights with y in [y1, y2]
static uint32_t G(long a, long b) { return a < b ? query(0, n, 0, a, b, Y1, Y2) : 0; }
static uint32_t g1(long m) { return ys[m] >= Y1 && ys[m] <= Y2 ? ws[m] : 0; }
// aug_proj_left (keys <= k) over the midpoint tree of [i, j)
static uint32_t pleft(long i, long j, uint32_t k, uint32_t acc) {
  while (i < j) {
    long m = i + (j - i) / 2;
    if (k < xs[m]) j = m;
    else if (k == xs[m]) return acc + (G(i, m) + g1(m));
    else { acc = acc + (G(i, m) + g1(m)); i = m + 1; }
  }
  return acc;
}
// aug_proj_right (keys >= k)
static uint32_t pright(long i, long j, uint32_t k, uint32_t acc) {
  while (i < j) {
    long m = i + (j - i) / 2;
    if (k < xs[m]) { acc = acc + (g1(m) + G(m + 1, j)); j = m; }
    else if (k == xs[m]) return acc + (g1(m) + G(m + 1, j));
    else i = m + 1;
  }
  return acc;
}
static uint32_t proj(uint32_t x1, uint32_t x2) {
  long i = 0, j = n;
  while (i < j) {
    long m = i + (j - i) / 2;
    if (xs[m] < x1) i = m + 1;
    else if (xs[m] > x2) j = m;
    else return (pright(i, m, x1, 0) + g1(m)) + pleft(m + 1, j, x2, 0);
  }
  return 0;
}
int main(int argc, char **argv) {
  n = argc > 1 ? atol(argv[1]) : 1000000;
  long q = argc > 2 ? atol(argv[2]) : n / 20;
  uint32_t *r = malloc(12 * n);
  for (long i = 0; i < 3 * n; i++) r[i] = rnd((uint32_t)i);
  P *pr = malloc(n * sizeof(P)), *tmp = malloc(n * sizeof(P));
  for (long i = 0; i < n; i++) { pr[i].k = r[i]; pr[i].v = (uint32_t)i; }
  sort_in_place(pr, tmp, n);
  xs = malloc(4 * n); ys = malloc(4 * n); ws = malloc(4 * n);
  for (int d = 0; d < D; d++) { Y[d] = malloc(4 * n); W[d] = malloc(4 * n); PS[d] = malloc(4 * (n + 1)); }
  for (long i = 0; i < n; i++) {
    long j = pr[i].v;
    xs[i] = r[j]; ys[i] = r[j + n]; ws[i] = r[j + 2 * n];
    for (int d = 0; d < D; d++) { Y[d][i] = ys[i]; W[d][i] = ws[i]; }
  }
  build(0, n, 0);
  for (int d = 0; d < D; d++) { PS[d][0] = 0; for (long i = 0; i < n; i++) PS[d][i + 1] = PS[d][i] + W[d][i]; }
  uint32_t *res = malloc(4 * q), h = 0;
  for (long i = 0; i < q; i++) {
    uint32_t x1 = rnd(4 * i), y1 = rnd(4 * i + 1), x2 = rnd(4 * i + 2), y2 = rnd(4 * i + 3);
    Y1 = y1; Y2 = y2;
    res[i] = y1 > y2 ? 0 : proj(x1, x2);
  }
  printf("n %ld\nq %ld\nresult [", n, q);
  for (int i = 0; i < 9; i++) printf("%u, ", res[i]);
  printf("..., %u]\n", res[q - 1]);
  for (long i = 0; i < q; i++) h = h * 31 + res[i];
  printf("check %u\n", h);
  return 0;
}
