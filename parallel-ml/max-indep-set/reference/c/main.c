// Origin: written for this repository (nicolas-abril/bend-benchmarks).
// A second, sequential implementation of MPLLang/parallel-ml-bench @ 3831357ad8,
// mpl/bench/max-indep-set (main.sml, MIS.sml), on mpllib @ 06b8a55d60's
// AdjacencyGraph.randSymmGraph, Shuffle and AdjInt, written from the SML to check
// the Bend port: the same shuffle, priorities and rounds, with the same switch
// between sparse and dense vertex subsets (the dense updates are the sequential
// ones, as in AdjInt.edge_map). The round sizes go to stderr. expected.txt is
// its output. Licence: MIT (LICENSES/this-repo-MIT).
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
#include <math.h>

// Shuffle.shuffle (tabulate id n) seed: a stable counting sort by
// hash(seed + i) & mask, then a Knuth shuffle of each bucket
static u32 *shuffle(u32 n, u32 seed) {
  u32 *s = malloc(n * 4);
  for (u32 i = 0; i < n; i++) s[i] = i;
  if (n < 1000) {
    for (u32 li = 0; li + 2 <= n; li++) { u32 j = hash32(seed + li) % (li + 1); u32 t = s[li]; s[li] = s[j]; s[j] = t; }
    return s;
  }
  int l = (int)ceil(log10((double)n) / log10(2.0));
  int bits = n < 134217728u ? (l - 7) / 2 : l - 17;
  u32 nb = 1u << bits, mask = nb - 1;
  u32 *cnt = calloc(nb + 1, 4), *o = malloc(n * 4);
  for (u32 i = 0; i < n; i++) cnt[(hash32(seed + i) & mask) + 1]++;
  for (u32 b = 0; b < nb; b++) cnt[b + 1] += cnt[b];
  u32 *pos = malloc(nb * 4); memcpy(pos, cnt, nb * 4);
  for (u32 i = 0; i < n; i++) o[pos[hash32(seed + i) & mask]++] = s[i];
  for (u32 b = 0; b < nb; b++) {
    u32 lo = cnt[b], hi = cnt[b + 1];
    for (u32 li = lo; hi - li >= 2 && li < hi; li++) {
      u32 j = hash32(seed + li) % (li - lo + 1) + lo;
      u32 t = o[li]; o[li] = o[j]; o[j] = t;
    }
  }
  free(s); free(cnt); free(pos);
  return o;
}

// a vertex subset: sparse (a list) or dense (n flags)
typedef struct { int dense; u32 *a; u32 len; } VS;
static u32 *P, *pr, thr;

static VS from_sparse(u32 *s, u32 len) {
  if (len < thr) return (VS){0, s, len};
  u32 *d = calloc(N, 4);
  for (u32 i = 0; i < len; i++) d[s[i]] = 1;
  free(s);
  return (VS){1, d, 0};
}
static VS from_dense(u32 *d, u32 count) {
  if (count >= thr) return (VS){1, d, 0};
  u32 *s = malloc((count ? count : 1) * 4), k = 0;
  for (u32 i = 0; i < N; i++) if (d[i] == 1) s[k++] = i;
  free(d);
  return (VS){0, s, k};
}
static u32 vs_size(VS v) {
  if (!v.dense) return v.len;
  u32 c = 0; for (u32 i = 0; i < N; i++) c += v.a[i];
  return c;
}
#define NONE 0xFFFFFFFFu
// the update functions: 0 zero_out (both), 1 decrement_priority_par, 2 decrement_priority_seq
static u32 f(int mode, u32 s, u32 d) {
  if (mode == 0) { u32 v = pr[d]; if (v == 0) return NONE; pr[d] = 0; return d; }
  if (mode == 1) { if (P[s] >= P[d]) return NONE; u32 old = pr[d]--; return old == 1 ? d : NONE; }
  u32 prio = pr[d];
  if (!(prio == 0 || P[s] >= P[d])) pr[d] = prio - 1;
  return prio == 1 ? d : NONE;
}
static int h(u32 d) { return pr[d] > 0; }

static VS edge_map(VS vs, int fpar, int fseq) {
  if (!vs.dense) {
    u32 *res = malloc(((u64)vs.len * 10 + 64) * 4), k = 0;
    for (u32 i = 0; i < vs.len; i++) {
      u32 u = vs.a[i];
      for (u32 j = off[u]; j < off[u + 1]; j++) {
        u32 v = nb[j];
        if (h(v)) { u32 x = f(fpar, u, v); if (x != NONE) res[k++] = x; }
      }
    }
    free(vs.a);
    return from_sparse(res, k);
  }
  u32 *res = calloc(N, 4), count = 0;
  for (u32 v = 0; v < N; v++) {
    if (!h(v)) continue;
    for (u32 j = off[v]; j < off[v + 1]; j++) {
      u32 u = nb[j];
      if (vs.a[u] != 1) continue;
      u32 x = f(fseq, u, v);
      if (x != NONE) { res[x] = 1; count++; break; }
    }
  }
  free(vs.a);
  return from_dense(res, count);
}

int main(int argc, char **argv) {
  u32 n = argc > 1 ? (u32)atol(argv[1]) : 4000000;
  graph(n, 10);
  u32 deg = M / n; thr = M / (20 * (1 + deg));
  P = shuffle(n, 0);
  pr = malloc(n * 4);
  for (u32 i = 0; i < n; i++) {
    u32 c = 0;
    for (u32 j = off[i]; j < off[i + 1]; j++) c += P[nb[j]] < P[i];
    pr[i] = c;
  }
  u32 *rs = malloc(n * 4), k = 0;
  for (u32 i = 0; i < n; i++) if (pr[i] == 0) rs[k++] = i;
  VS roots = from_sparse(rs, k);
  unsigned char *ind = calloc(n, 1);
  u32 finished = 0, rounds = 0;
  while (finished < n) {
    if (!roots.dense) for (u32 i = 0; i < roots.len; i++) ind[roots.a[i]] = 1;
    else for (u32 i = 0; i < n; i++) if (roots.a[i] == 1) ind[i] = 1;
    u32 sr = vs_size(roots);
    u32 *keep = roots.dense ? memcpy(malloc(n * 4), roots.a, n * 4) : memcpy(malloc((roots.len + 1) * 4), roots.a, roots.len * 4);
    VS rcopy = {roots.dense, keep, roots.len};
    VS removed = edge_map(rcopy, 0, 0);
    u32 sm = vs_size(removed);
    VS removed2 = removed;
    u32 *k2 = removed.dense ? memcpy(malloc(n * 4), removed.a, n * 4) : memcpy(malloc((removed.len + 1) * 4), removed.a, removed.len * 4);
    removed2.a = k2;
    VS nr = edge_map(removed2, 1, 2);
    fprintf(stderr, "round %u: roots %u (%s) removed %u (%s)\n", rounds, sr, roots.dense ? "dense" : "sparse", sm, removed.dense ? "dense" : "sparse");
    free(roots.a); free(removed.a);
    roots = nr; finished += sr + sm; rounds++;
  }
  u32 c = 0, ck = 0, ok = 1;
  for (u32 v = 0; v < n; v++) if (ind[v]) { c++; ck += hash32(v); }
  for (u32 u = 0; u < n; u++) {
    u32 cnt = 0;
    for (u32 j = off[u]; j < off[u + 1]; j++) cnt += ind[nb[j]];
    if (!(ind[u] || cnt != 0)) ok = 0;
  }
  printf("num vertices: %u\nnum edges: %u\nnum elements = %u\n%scheck %u\n", n, M, c, ok ? "" : "Invalid Independent Set\n", ck);
  return 0;
}
