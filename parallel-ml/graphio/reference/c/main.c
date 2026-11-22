// Origin: written for this repository (nicolas-abril/bend-benchmarks).
// A second, sequential implementation of MPLLang/parallel-ml-bench @ 3831357ad8,
// mpl/bench/graphio (main.sml), with mpllib @ 06b8a55d60's AdjacencyGraph.parse,
// written from the SML to check the Bend port: the text of the AdjacencyGraph
// format of randSymmGraph n 10 is written to memory, then parsed as parse does
// (the newline positions, the header, the offset and neighbour lines,
// computeDegrees). expected.txt is its output. Licence: MIT (LICENSES/this-repo-MIT).
// usage: main [n]   (default 1000000)
#include "../../../common/hash32.h"
// randSymmGraph n d as mpllib builds it: both directions of every edge, sorted,
// duplicates dropped (the same graph as the Bend port's counting build).
#include <stdio.h>
#include <stdlib.h>
#include <string.h>

typedef uint32_t u32;
typedef uint64_t u64;
static u32 *off, *nb, N, M;

static int cmp64(const void *a, const void *b) {
  u64 x = *(const u64 *)a, y = *(const u64 *)b;
  return x < y ? -1 : x > y;
}

static void graph(u32 n, u32 d) {
  u32 m = (u32)(((u64)n * d + 1) / 2);
  u64 *e = malloc(2 * (u64)m * 8);
  for (u32 i = 0; i < m; i++) {
    u32 u = 2 * i / d, v = hash32(i) % (n - 1);
    if (!(v < u)) v++;
    e[2 * i] = (u64)u << 32 | v; e[2 * i + 1] = (u64)v << 32 | u;
  }
  qsort(e, 2 * (u64)m, 8, cmp64);
  M = 0;
  for (u64 i = 0; i < 2 * (u64)m; i++) if (i == 0 || e[i] != e[i - 1]) e[M++] = e[i];
  off = calloc(n + 1, 4); nb = malloc(M * 4);
  for (u32 i = 0; i < M; i++) { off[(e[i] >> 32) + 1]++; nb[i] = (u32)e[i]; }
  for (u32 u = 0; u < n; u++) off[u + 1] += off[u];
  free(e); N = n;
}

static u32 put(char *t, u32 p, u32 x) {
  char b[12]; int k = 0;
  do { b[k++] = '0' + x % 10; x /= 10; } while (x);
  while (k) t[p++] = b[--k];
  t[p++] = '\n';
  return p;
}
static u32 pint(const char *t, u32 s, u32 e) {
  u32 x = 0;
  for (u32 j = s; j < e; j++) if (t[j] != ',' && t[j] != '_') x = x * 10 + (u32)(t[j] - '0');
  return x;
}
int main(int argc, char **argv) {
  u32 n = argc > 1 ? (u32)atol(argv[1]) : 1000000;
  graph(n, 10);
  char *t = malloc(15 + ((u64)n + M + 2) * 11);
  memcpy(t, "AdjacencyGraph\n", 15);
  u32 p = 15;
  p = put(t, p, n); p = put(t, p, M);
  for (u32 i = 0; i < n; i++) p = put(t, p, off[i]);
  for (u32 i = 0; i < M; i++) p = put(t, p, nb[i]);
  u32 len = p, nnl = 0;
  u32 *nl = malloc(((u64)n + M + 3) * 4);
  for (u32 i = 0; i < len; i++) if (t[i] == '\n') nl[nnl++] = i;
  // line i is [lineStart i, lineEnd i)
  #define LS(i) ((i) == 0 ? 0 : nl[(i) - 1] + 1)
  #define LE(i) ((i) == nnl ? len : nl[i])
  if (memcmp(t, "AdjacencyGraph", 14) != 0 || LE(0) != 14) { printf("expected AdjacencyGraph header\n"); return 0; }
  u32 nv = pint(t, LS(1), LE(1)), ne = pint(t, LS(2), LE(2));
  u32 *po = malloc(nv * 4), *pn = malloc(ne * 4), *dg = malloc(nv * 4);
  for (u32 i = 0; i < nv; i++) po[i] = pint(t, LS(3 + i), LE(3 + i));
  for (u32 i = 0; i < ne; i++) pn[i] = pint(t, LS(3 + nv + i), LE(3 + nv + i));
  for (u32 i = 0; i < nv; i++) dg[i] = (i + 1 < nv ? po[i + 1] : ne) - po[i];
  u32 ck = 0;
  for (u32 i = 0; i < nv; i++) ck += hash32(i) * (dg[i] + 1);
  for (u32 i = 0; i < ne; i++) ck += hash32(i) * (pn[i] + 1);
  printf("num vertices: %u\nnum edges: %u\ncheck %u\n", nv, ne, ck);
  return 0;
}
