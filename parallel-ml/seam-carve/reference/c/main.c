// Origin: written for this repository (nicolas-abril/bend-benchmarks).
// A second, sequential implementation of MPLLang/parallel-ml-bench @ 3831357ad8,
// mpl/bench/seam-carve (main.sml, SC.sml), written from the SML to check the Bend
// port: the same generated image, energies and seams in float. The DP is
// SC.sml's row-wise version (rowWiseAllMinSeams), which fills every cell from the
// same three cells as the triangular blocked one, so the values are the same.
// expected.txt is its output. Licence: MIT (LICENSES/this-repo-MIT).
// usage: main [seams]   (default 100); build with -ffp-contract=off -lm
#include <math.h>
#include <stdio.h>
#include <stdlib.h>
#include "../../../common/hash32.h"

typedef uint32_t u32;
static float chan(u32 p, int s) { return (float)((p >> s) & 255) / 255.0f; }
static float sq(float x) { return x * x; }
static float diff(u32 p1, u32 p2) {
  float r = sq(chan(p2, 0) - chan(p1, 0)), g = sq(chan(p2, 8) - chan(p1, 8)), b = sq(chan(p2, 16) - chan(p1, 16));
  return (r + g) + b;
}
static float fmin_(float a, float b) { return a < b ? a : b; }

int main(int argc, char **argv) {
  int s = argc > 1 ? atoi(argv[1]) : 100;
  u32 w = 2658, h = 593;
  u32 *a = malloc(w * h * 4), *out = malloc(w * h * 4), *seam = malloc(h * 4);
  float *e = malloc(w * h * 4), *m = malloc(w * h * 4);
  for (u32 k = 0; k < w * h; k++) a[k] = hash32(k) & 0xffffff;
  for (int n = 0; n < s; n++) {
    for (u32 i = 0; i < h; i++)
      for (u32 j = 0; j < w; j++) {
        u32 k = i * w + j;
        e[k] = j == w - 1 ? INFINITY : i == h - 1 ? 0.0f
             : (float)sqrt((double)(diff(a[k], a[k + 1]) + diff(a[k], a[k + w])));
      }
    #define M(i, j) ((j) < w ? m[(i) * w + (j)] : INFINITY)
    for (u32 j = 0; j < w; j++) m[j] = 0.0f;
    for (u32 i = 1; i < h; i++)
      for (u32 j = 0; j < w; j++)
        m[i * w + j] = e[i * w + j] + fmin_(M(i - 1, j), fmin_(M(i - 1, j - 1), M(i - 1, j + 1)));
    // idxMin2 keeps the first unless the second is strictly less
    u32 jm = 0xffffffffu; float mm = INFINITY;
    for (u32 j = 0; j < w; j++) if (mm > M(h - 1, j)) { jm = j; mm = M(h - 1, j); }
    for (u32 i = h - 1;; i--) {
      seam[i] = jm;
      if (i == 0) break;
      u32 j = jm;
      u32 bj = j + 1; float bm = M(i - 1, j + 1);           // idxMin2 (b, c)
      if (!(M(i - 1, j - 1) > bm)) { bj = j - 1; bm = M(i - 1, j - 1); }
      if (M(i - 1, j) > bm) jm = bj; else jm = j;          // idxMin2 (a, _)
    }
    for (u32 k = 0; k < (w - 1) * h; k++) {
      u32 i = k / (w - 1), j = k % (w - 1);
      out[k] = a[i * w + j + (j >= seam[i])];
    }
    u32 *t = a; a = out; out = t;
    w--;
  }
  u32 c = 0;
  for (u32 k = 0; k < w * h; k++) c = c * 31 + a[k];
  printf("num-seams %d\nblock-width 80\nwidth %u height %u\ncheck %u\n", s, w, h, c);
  return 0;
}
