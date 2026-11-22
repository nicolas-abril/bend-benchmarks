// Origin: written for this repository (nicolas-abril/bend-benchmarks).
// A second, sequential implementation of MPLLang/parallel-ml-bench @ 3831357ad8,
// mpl/bench/centrality (main.sml, BC.sml), on mpllib @ 06b8a55d60's
// AdjacencyGraph.randSymmGraph, written from the SML to check the Bend port:
// the forwards rounds switch between sparse and dense as BC.edgeMap does (the
// sparse claims in order), the backwards rounds are dense, as in the port, and
// the float sums run in the port's order (the final reduce in SeqBasis.reduce's
// tree of blocks of 10000). Floats are float (cc -ffp-contract=off).
// expected.txt is its output. Licence: MIT (LICENSES/this-repo-MIT).
// usage: main [n]   (default 4000000)
#include "../../../common/hash32.h"
#include "../../../common/f32show.h"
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

static float *res;
typedef struct { float mx, tot; u32 c; } MS;
static MS red(u32 i, u32 j, u32 n) {
  if (j - i == 1) {
    MS s = {0.0f, 0.0f, 0};
    u32 lo = i * 10000, hi = lo + 10000 < n ? lo + 10000 : n;
    for (u32 k = lo; k < hi; k++) { float x = res[k]; s.mx = s.mx < x ? x : s.mx; s.tot = s.tot + x; s.c += x >= 0.0f; }
    return s;
  }
  u32 mid = i + (j - i) / 2;
  MS a = red(i, mid, n), b = red(mid, j, n);
  return (MS){a.mx < b.mx ? b.mx : a.mx, a.tot + b.tot, a.c + b.c};
}

int main(int argc, char **argv) {
  u32 n = argc > 1 ? (u32)atol(argv[1]) : 4000000;
  graph(n, 10);
  u32 *vr = malloc(n * 4), *np = calloc(n, 4), *fl = malloc(n * 4);
  for (u32 i = 0; i < n; i++) vr[i] = NONE;
  // the frontiers, in order, and where each starts
  u32 *all = malloc(n * 4), *start = malloc((n + 2) * 4), nfr = 0, tot = 0;
  vr[0] = 0; np[0] = 1; all[0] = 0; start[0] = 0; start[1] = 1; nfr = 1; tot = 1;
  for (u32 rn = 1;; rn++) {
    u32 *fr = all + start[nfr - 1], nf = start[nfr] - start[nfr - 1];
    u64 sd = 0;
    for (u32 i = 0; i < nf; i++) sd += off[fr[i] + 1] - off[fr[i]];
    u32 k = 0, *nx = all + tot;
    if (nf + sd > M / 20) {
      memset(fl, 0, n * 4);
      for (u32 i = 0; i < nf; i++) fl[fr[i]] = 1;
      for (u32 v = 0; v < n; v++) {
        if (vr[v] != NONE) continue;
        u32 sv = np[v], vis = 0;
        for (u32 j = off[v]; j < off[v + 1]; j++) if (fl[nb[j]]) { sv += np[nb[j]]; vis = 1; }
        if (vis) { np[v] = sv; vr[v] = rn; nx[k++] = v; }
      }
    } else {
      for (u32 i = 0; i < nf; i++) {
        u32 u = fr[i];
        for (u32 j = off[u]; j < off[u + 1]; j++) {
          u32 v = nb[j], r = vr[v];
          if (r != NONE && r < rn) continue;
          if (r == NONE) { vr[v] = rn; nx[k++] = v; }
          np[v] += np[u];
        }
      }
    }
    if (k == 0) break;
    tot += k; start[++nfr] = tot;
  }
  u32 mnp = 0;
  for (u32 i = 0; i < n; i++) if (np[i] > mnp) mnp = np[i];
  float *inv = malloc(n * 4), *dp = calloc(n, 4);
  for (u32 i = 0; i < n; i++) inv[i] = 1.0f / (float)np[i];
  for (u32 i = 0; i < n; i++) vr[i] = NONE;
  for (u32 r = 0; r < nfr; r++) {
    u32 f = nfr - 1 - r, *fr = all + start[f], nf = start[f + 1] - start[f];
    for (u32 i = 0; i < nf; i++) vr[fr[i]] = r;
    memset(fl, 0, n * 4);
    for (u32 i = 0; i < nf; i++) fl[fr[i]] = 1;
    for (u32 v = 0; v < n; v++) {
      if (vr[v] != NONE) continue;
      float sv = dp[v]; int vis = 0;
      for (u32 j = off[v]; j < off[v + 1]; j++) { u32 u = nb[j]; if (fl[u]) { sv = (sv + dp[u]) + inv[u]; vis = 1; } }
      if (vis) { dp[v] = sv; vr[v] = r + 1; }
    }
  }
  res = malloc(n * 4);
  for (u32 i = 0; i < n; i++) res[i] = dp[i] / inv[i];
  MS s = red(0, 1 + (n - 1) / 10000, n);
  printf("num vertices: %u\nnum edges: %u\nmax-num-paths %u\nmaxdep %s\n", n, M, mnp, f32_show(s.mx));
  printf("avgdep %s\nvisited %u\nuse -outfile XXX to see result\n", f32_show(s.tot / (float)n), s.c);
  return 0;
}
