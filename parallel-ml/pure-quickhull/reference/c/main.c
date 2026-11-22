// Origin: written for this repository (nicolas-abril/bend-benchmarks).
// A second, sequential implementation of MPLLang/parallel-ml-bench @ 3831357ad8,
// mpl/bench/pure-quickhull (main.sml, Quickhull.sml, Split.sml, TreeSeq.sml;
// mpllib @ 06b8a55d60's PureSeq, SeqBasis.reduce and Geometry2D), written from
// the SML to check the Bend port: same points (in float), same reductions (blocks
// of 10000), same splits, the hull in TreeSeq order. expected.txt is its output.
// Licence: MIT (LICENSES/this-repo-MIT).
// usage: main [n]   (default 20000000); build with -ffp-contract=off -lm
#include <math.h>
#include <stdio.h>
#include <stdlib.h>
#include "../../../common/hash32.h"

typedef uint32_t u32;
static float *X, *Y;
static long N;

static float rand_(u32 s) { return (float)(hash32(s) % 1000000u) / (float)1000000u; }
static float tri(float ax, float ay, float bx, float by, float cx, float cy) {
  float a = (bx - ax) * (cy - ay);
  float b = (by - ay) * (cx - ax);
  return a - b;
}

// the hull, appended in TreeSeq order
static u32 *out; static long nout;

// Split.parSplit: flags 0 left, 1 right, 2 throwaway; order kept
static void split(u32 *idxs, long n, unsigned char *fl, u32 **left, long *nl, u32 **right, long *nr) {
  long cl = 0, cr = 0;
  for (long i = 0; i < n; i++) { cl += fl[i] == 0; cr += fl[i] == 1; }
  *left = malloc((cl + 1) * 4); *right = malloc((cr + 1) * 4);
  long l = 0, r = 0;
  for (long i = 0; i < n; i++) {
    if (fl[i] == 0) (*left)[l++] = idxs[i];
    else if (fl[i] == 1) (*right)[r++] = idxs[i];
  }
  *nl = cl; *nr = cr;
}

static void hull(u32 *idxs, long n, u32 l, u32 r) {
  if (n < 2) { if (n == 1) out[nout++] = idxs[0]; free(idxs); return; }
  float lx = X[l], ly = Y[l], rx = X[r], ry = Y[r];
  // SeqBasis.reduce 10000 max (~1, negInf): blocks of 10000 folded from the identity,
  // combined at the middle block; the rightmost of equal maxima wins either way.
  u32 mid = 0xffffffffu; float md = -INFINITY;
  long nb = 1 + (n - 1) / 10000;
  for (long b = 0; b < nb; b++) {
    u32 bi = 0xffffffffu; float bd = -INFINITY;
    long hi = (b + 1) * 10000 < n ? (b + 1) * 10000 : n;
    for (long k = b * 10000; k < hi; k++) {
      u32 i = idxs[k]; float d = tri(lx, ly, rx, ry, X[i], Y[i]);
      if (!(bd > d)) { bi = i; bd = d; }
    }
    if (!(md > bd)) { mid = bi; md = bd; }
  }
  float mx = X[mid], my = Y[mid];
  unsigned char *fl = malloc(n);
  for (long k = 0; k < n; k++) {
    u32 i = idxs[k];
    fl[k] = tri(lx, ly, mx, my, X[i], Y[i]) > 0.0f ? 0 : tri(mx, my, rx, ry, X[i], Y[i]) > 0.0f ? 1 : 2;
  }
  u32 *left, *right; long nl, nr;
  split(idxs, n, fl, &left, &nl, &right, &nr);
  free(fl); free(idxs);
  hull(left, nl, l, mid);
  out[nout++] = mid;
  hull(right, nr, mid, r);
}

int main(int argc, char **argv) {
  N = argc > 1 ? atol(argv[1]) : 20000000;
  printf("input size %ld\n", N);
  X = malloc(N * 4); Y = malloc(N * 4); out = malloc((N + 2) * 4);
  float pi = 3.14159265f;
  for (long i = 0; i < N; i++) {
    float r = (float)sqrt((double)rand_((u32)(2 * i)));
    float t = rand_((u32)(2 * i + 1)) * 2.0f * pi;
    X[i] = 1.0f + r * (float)cos((double)t);
    Y[i] = 1.0f + r * (float)sin((double)t);
  }
  // the endpoints: SeqBasis.reduce 10000 over (i, i) from (0, 0)
  u32 l = 0, r = 0;
  long nb = 1 + (N - 1) / 10000;
  for (long b = 0; b < nb; b++) {
    u32 bl = 0, br = 0;
    long hi = (b + 1) * 10000 < N ? (b + 1) * 10000 : N;
    for (long i = b * 10000; i < hi; i++) {
      bl = X[bl] < X[i] ? bl : (u32)i;
      br = X[br] > X[i] ? br : (u32)i;
    }
    l = X[l] < X[bl] ? l : bl;
    r = X[r] > X[br] ? r : br;
  }
  u32 *all = malloc(N * 4); unsigned char *fl = malloc(N);
  for (long i = 0; i < N; i++) {
    all[i] = (u32)i;
    float d = tri(X[l], Y[l], X[r], Y[r], X[i], Y[i]);
    fl[i] = d > 0.0f ? 0 : d < 0.0f ? 1 : 2;
  }
  u32 *above, *below; long na, nbw;
  split(all, N, fl, &above, &na, &below, &nbw);
  out[nout++] = l;
  hull(above, na, l, r);
  out[nout++] = r;
  hull(below, nbw, r, l);
  u32 h = 0;
  for (long i = 0; i < nout; i++) h = h * 31 + out[i];
  printf("hull size %ld\nuse -outfile XXX to see result\ncheck %u\n", nout, h);
  return 0;
}
