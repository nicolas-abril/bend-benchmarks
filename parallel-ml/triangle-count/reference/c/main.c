// Origin: written for this repository (nicolas-abril/bend-benchmarks).
// A second, sequential implementation of MPLLang/parallel-ml-bench @ 3831357ad8,
// mpl/bench/triangle-count (main.sml, TriangleCount.sml), on mpllib @ 06b8a55d60's
// AdjacencyGraph.randSymmGraph, written from the SML to check the Bend port. The
// graph is built as randSymmGraph does (both directions of every edge, sorted,
// duplicates dropped); the count follows TriangleCount, every `par` in order.
// expected.txt is its output. Licence: MIT (LICENSES/this-repo-MIT).
// usage: main [n]   (default 1000000)
#include <stdio.h>
#include <stdlib.h>
#include "../../../common/hash32.h"

typedef uint32_t u32;
typedef uint64_t u64;
static u32 *off, *nb;

static int cmp64(const void *a, const void *b) {
  u64 x = *(const u64 *)a, y = *(const u64 *)b;
  return x < y ? -1 : x > y;
}

// bin_search k s (l, r): (index, found)
static u32 bs(u32 k, u32 l, u32 r, int *found) {
  for (;;) {
    if (l == r) { *found = 0; return l; }
    if (r - l == 1) { *found = nb[l] == k; return l; }
    u32 mid = l + (r - l - 1) / 2;
    if (k == nb[mid]) { *found = 1; return mid; }
    if (k < nb[mid]) r = mid; else l = mid + 1;
  }
}
static u32 seq1(u32 i1, u32 e1, u32 i2, u32 e2) {
  u32 acc = 0;
  while (i1 < e1 && i2 < e2) {
    if (nb[i1] == nb[i2]) { i1++; i2++; acc++; }
    else if (nb[i1] < nb[i2]) i1++;
    else i2++;
  }
  return acc;
}
static u32 seq2(u32 i1, u32 e1, u32 i2, u32 e2) {
  u32 acc = 0; int f;
  if (e2 == i2) return 0;
  for (u32 l = i1; l < e1; l++) { bs(nb[l], i2, e2, &f); acc += f; }
  return acc;
}
static u32 cpar(u32 i1, u32 e1, u32 i2, u32 e2) {
  u32 n1 = e1 - i1, n2 = e2 - i2;
  if (n1 + n2 < 10000) return seq1(i1, e1, i2, e2);
  if (n2 < n1) return cpar(i2, e2, i1, e1);
  if (n1 < 10000 / 64) return seq2(i1, e1, i2, e2);
  u32 mid1 = n1 / 2; int f;
  u32 mid2 = bs(nb[i1 + mid1], i2, e2, &f);
  u32 bump = f;
  u32 l = cpar(i1, i1 + mid1, i2, mid2 + 1 - bump);
  u32 r = cpar(i1 + mid1 + 1, e1, mid2 + bump, e2);
  return l + bump + r;
}
static u32 thresh(u32 i1, u32 e1, u32 i2, u32 e2, u32 v) {
  int f;
  u32 k1 = bs(v, i1, e1, &f), k2 = bs(v, i2, e2, &f);
  if (k1 == e1 || k2 == e2) return 0;
  return cpar(k1, e1, k2, e2);
}
int main(int argc, char **argv) {
  u32 n = argc > 1 ? (u32)atol(argv[1]) : 1000000, d = 10;
  u32 m = (u32)(((u64)n * d + 1) / 2);
  u64 *e = malloc(2 * (u64)m * 8);
  for (u32 i = 0; i < m; i++) {
    u32 u = 2 * i / d, v = hash32(i) % (n - 1);
    if (!(v < u)) v++;
    e[2 * i] = (u64)u << 32 | v; e[2 * i + 1] = (u64)v << 32 | u;
  }
  qsort(e, 2 * (u64)m, 8, cmp64);
  u32 M = 0;
  for (u64 i = 0; i < 2 * (u64)m; i++) if (i == 0 || e[i] != e[i - 1]) e[M++] = e[i];
  off = calloc(n + 1, 4); nb = malloc(M * 4);
  for (u32 i = 0; i < M; i++) { off[(e[i] >> 32) + 1]++; nb[i] = (u32)e[i]; }
  for (u32 u = 0; u < n; u++) off[u + 1] += off[u];
  u64 tri = 0; int f;
  for (u32 u = 0; u < n; u++) {
    u32 lo = off[u], hi = off[u + 1];
    u32 i1 = bs(u, lo, hi, &f);
    for (u32 t = i1; t < hi; t++) {
      u32 v = nb[t];
      if (u < v) tri += thresh(i1, hi, off[v], off[v + 1], v);
    }
  }
  printf("num vertices: %u\nnum edges: %u\nnum-triangles = %u\n", n, M, (u32)tri);
  return 0;
}
