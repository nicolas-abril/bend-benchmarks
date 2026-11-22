// Origin: written for this repository (nicolas-abril/bend-benchmarks).
// A second, sequential implementation of MPLLang/parallel-ml-bench @ 3831357ad8,
// mpl/bench/bfs-det-dedup (main.sml, DedupBFS.sml), on mpllib @ 06b8a55d60's
// AdjacencyGraph.randSymmGraph, written from the SML to check the Bend port. The
// graph is built as randSymmGraph does (both directions of every edge, sorted,
// duplicates dropped); the search runs DedupBFS's topDown rounds sequentially (the
// unvisited pairs deduplicated by keeping the first), and the report is main.sml's plus the port's check line
// (hop counts do not depend on which claim wins). expected.txt is its output.
// Licence: MIT (LICENSES/this-repo-MIT).
// usage: main [n]   (default 4000000)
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
#define NONE 0xFFFFFFFFu

// numHops P hops v (-1 as NONE, -2 as NONE - 1)
static u32 hops(u32 *P, u32 n, u32 v) {
  for (u32 h = 0;; h++) {
    if (h > n) return NONE - 1;
    if (P[v] == NONE) return NONE;
    if (P[v] == v) return h;
    v = P[v];
  }
}

int main(int argc, char **argv) {
  u32 n = argc > 1 ? (u32)atol(argv[1]) : 4000000, src = 0;
  graph(n, 10);
  u32 *P = malloc(n * 4), *fr = malloc(n * 4), *nx = malloc(2 * (u64)n * 4);
  for (u32 i = 0; i < n; i++) P[i] = NONE;
  P[src] = src; fr[0] = src; u32 nf = 1;
  // topDown rounds: every out-edge (v, u) of the frontier, the pairs whose u
  // is unvisited, deduplicated by u (the first pair kept), then the parents set
  u32 *seen = calloc(n, 4), round = 0;
  while (nf > 0) {
    u32 k = 0; round++;
    for (u32 i = 0; i < nf; i++) {
      u32 v = fr[i];
      for (u32 j = off[v]; j < off[v + 1]; j++) {
        u32 u = nb[j];
        if (P[u] == NONE && seen[u] != round) { seen[u] = round; nx[2 * k] = v; nx[2 * k + 1] = u; k++; }
      }
    }
    for (u32 i = 0; i < k; i++) { P[nx[2 * i + 1]] = nx[2 * i]; nx[i] = nx[2 * i + 1]; }
    u32 *t = fr; fr = nx; nx = t; nf = k;
  }
  u32 vis = 0, mx = 0, ck = 0;
  for (u32 v = 0; v < n; v++) vis += P[v] != NONE;
  for (u32 v = 0; v < n; v++) {
    u32 h = hops(P, n, v);
    if (h + 3 > mx) mx = h + 3;
    ck += hash32(v) * (h + 1);
  }
  printf("num vertices: %u\nnum edges: %u\nvisited %u\nmax dist %u\ncheck %u\n", n, M, vis, mx - 3, ck);
  return 0;
}
