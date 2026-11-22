// Origin: written for this repository (nicolas-abril/bend-benchmarks).
// A second, sequential implementation of MPLLang/parallel-ml-bench @ 3831357ad8,
// mpl/bench/msort-strings/msort.sml (with mpllib @ 06b8a55d60's Mergesort,
// Merge, BinarySearch and Quicksort), written from the SML to check the Bend
// port: the same generated words (16-character slots of one text, ended by a
// newline; a string is its offset), String.compare character by character,
// the same algorithm, every `par` run in order. expected.txt is its output.
// Licence: MIT (LICENSES/this-repo-MIT).
// usage: main [N]   (default 4129984 words)
#include <stdio.h>
#include <stdlib.h>
#include <stdint.h>

typedef uint32_t u32;
// mpllib's Util.hash32 (Util.hash on 32-bit ints)
static u32 hash(u32 a) {
  a = (a + 0x7ed55d16u) + (a << 12);
  a = (a ^ 0xc761c23cu) ^ (a >> 19);
  a = (a + 0x165667b1u) + (a << 5);
  a = (a + 0xd3a2646cu) ^ (a << 9);
  a = (a + 0xfd7046c5u) + (a << 3);
  a = (a ^ 0xb55a4f09u) ^ (a >> 16);
  return a;
}

static u32 *W; // the text
// String.compare of the words at offsets x and y: <0, 0, >0
static int scmp(u32 x, u32 y) {
  for (;; x++, y++) {
    u32 a = W[x], b = W[y];
    if (a != b) return a < b ? -1 : 1;
    if (a == 10) return 0;
  }
}
#define GT(x, y) (scmp((x), (y)) > 0)
#define LT(x, y) (scmp((x), (y)) < 0)

// Quicksort.sortRange, sequential (n <= 1024 < grainsize)
static u32 *A;
static void swap(long i, long j) { u32 t = A[i]; A[i] = A[j]; A[j] = t; }
static void rotate(long i, long j, long k) { u32 t = A[k]; A[k] = A[j]; A[j] = A[i]; A[i] = t; }
static void insertSort(long start, long n) {
  long limit = start + n;
  for (long i = start + 1; i < limit; i++)
    for (long j = i; j != start && GT(A[j - 1], A[j]); j--) swap(j, j - 1);
}
static void twoPivots(long a, long n) {
  if (n < 80) { if (GT(A[a], A[a + n - 1])) swap(a, a + n - 1); }
  else {
    long m = n / 6;
    for (long i = 0; i < 5; i++) swap(a + i, a + m * (i + 1));
    insertSort(a, 5);
    swap(a + 1, a); swap(a + 3, a + n - 1);
  }
}
static void qsort_(long a, long n) {
  if (n < 16) { insertSort(a, n); return; }
  twoPivots(a, n);
  u32 p1 = A[a], p2 = A[a + n - 1];
  #define RIGHT(r) ({ long r_ = (r); while (GT(A[r_], p2)) r_--; r_; })
  long l = a + 1, m = a + 1, r = RIGHT(a + n - 2);
  while (m <= r) {
    if (LT(A[m], p1)) { swap(m, l); l++; m++; }
    else if (GT(A[m], p2)) {
      if (LT(A[r], p1)) { rotate(l, m, r); l++; m++; r = RIGHT(r - 1); }
      else { swap(m, r); m++; r = RIGHT(r - 1); }
    } else m++;
  }
  qsort_(a, l - a);
  if (LT(p1, p2)) qsort_(l, m - l);
  qsort_(m, a + n - m);
}
static void quicksort(u32 *base, long n) { A = base; qsort_(0, n); }

static long search(u32 *s, long n, u32 x) {
  long lo = 0, hi = n;
  while (hi != lo) {
    long mid = lo + (hi - lo) / 2;
    int c = scmp(x, s[mid]); if (c < 0) hi = mid; else if (c == 0) return mid; else lo = mid + 1;
  }
  return lo;
}
static void mergeSerial(u32 *s1, long n1, u32 *s2, long n2, u32 *t) {
  long i1 = 0, i2 = 0, j = 0;
  while (i1 != n1 && i2 != n2) { if (LT(s1[i1], s2[i2])) t[j++] = s1[i1++]; else t[j++] = s2[i2++]; }
  while (i2 != n2) t[j++] = s2[i2++];
  while (i1 != n1) t[j++] = s1[i1++];
}
static void writeMerge(u32 *s1, long n1, u32 *s2, long n2, u32 *t) {
  if (n1 + n2 <= 4000) { mergeSerial(s1, n1, s2, n2, t); return; }
  if (n1 == 0) { for (long i = 0; i < n2; i++) t[i] = s2[i]; return; }
  long mid1 = n1 / 2; u32 pivot = s1[mid1]; long mid2 = search(s2, n2, pivot);
  t[mid1 + mid2] = pivot;
  writeMerge(s1, mid1, s2, mid2, t);
  writeMerge(s1 + mid1 + 1, n1 - mid1 - 1, s2 + mid2, n2 - mid2, t + mid1 + mid2 + 1);
}
static void writeSort(u32 *s, u32 *t, long n);
static void sortInPlace(u32 *s, u32 *t, long n) {
  if (n <= 1024) { quicksort(s, n); return; }
  long h = n / 2;
  writeSort(s, t, h); writeSort(s + h, t + h, n - h);
  writeMerge(t, h, t + h, n - h, s);
}
static void writeSort(u32 *s, u32 *t, long n) {
  if (n <= 1024) { for (long i = 0; i < n; i++) t[i] = s[i]; quicksort(t, n); return; }
  long h = n / 2;
  sortInPlace(s, t, h); sortInPlace(s + h, t + h, n - h);
  writeMerge(s, h, s + h, n - h, t);
}
static void pword(u32 x) { for (; W[x] != 10; x++) putchar((int)W[x]); }
int main(int argc, char **argv) {
  long n = argc > 1 ? atol(argv[1]) : 4129984;
  W = calloc(16 * n, 4);
  u32 *in = malloc(n * 4), *res = malloc(n * 4), *tmp = malloc(n * 4);
  for (long t = 0; t < n; t++) {
    u32 u = (u32)t % 64531u, len = 1 + hash(16 * u) % 15, o = 16 * (u32)t;
    for (u32 k = 0; k < len; k++) W[o + k] = 65 + hash(16 * u + 1 + k) % 26;
    W[o + len] = 10;
  }
  for (long t = 0; t < n; t++) in[t] = 16 * (u32)t;
  for (long i = 0; i < n; i++) res[i] = in[i];
  sortInPlace(res, tmp, n);
  printf("result [");
  for (int i = 0; i < 7; i++) { pword(res[i]); printf(", "); }
  printf("..., "); pword(res[n - 1]); printf("]\n");
  u32 h = 0;
  for (long i = 0; i < n; i++) { u32 x = res[i]; for (; W[x] != 10; x++) h = h * 31 + W[x]; h = h * 31 + 10; }
  printf("check %u\n", h);
  return 0;
}
