// Origin: written for this repository (nicolas-abril/bend-benchmarks).
// A second, sequential implementation of MPLLang/parallel-ml-bench @ 3831357ad8,
// mpl/bench/seam-carve-index (main.sml, SCI.sml, VerticalSeamIndexMap.sml),
// written from the SML to check the Bend port: the same generated image as
// ../seam-carve, energies computed through the displacement map, seams and
// index, in float. The DP is row-wise (as ../seam-carve's check), which fills
// every cell from the same three cells as the triangular blocked one, so the
// values are the same. expected.txt is its output. Licence: MIT
// (LICENSES/this-repo-MIT).
// usage: main [seams]   (default 200); build with -ffp-contract=off -lm
#include <math.h>
#include <stdio.h>
#include <stdlib.h>
#include "../../../common/hash32.h"

typedef uint32_t u32;
static u32 w0 = 2658, h = 593;
static u32 *img, *disp;

// Color.distance: the root of the summed squared byte differences
static float dist(u32 p, u32 q) {
  int s = 0;
  for (int c = 0; c < 24; c += 8) { int d = (int)((q >> c) & 255) - (int)((p >> c) & 255); s += d * d; }
  return (float)sqrt((double)(float)s);
}
// pixel idx (i, j): the image at (i, j + displacement (i, j))
static u32 px(u32 i, u32 j) { return img[i * w0 + j + disp[i * w0 + j]]; }
static float fmin_(float a, float b) { return a < b ? a : b; }

int main(int argc, char **argv) {
  int s = argc > 1 ? atoi(argv[1]) : 200;
  img = malloc(w0 * h * 4); disp = calloc(w0 * h, 4);
  u32 *X = malloc(w0 * h * 4), *seam = malloc(h * 4);
  float *m = malloc(w0 * h * 4);
  for (u32 k = 0; k < w0 * h; k++) { img[k] = hash32(k) & 0xffffff; X[k] = 0xffffffffu; }
  printf("block-width 80\nnum-seams %d\nheight %u\nwidth %u\n", s, h, w0);
  for (int r = 0; r < s; r++) {
    u32 w = w0 - r;
    #define M(i, j) ((j) < w ? m[(i) * w + (j)] : INFINITY)
    for (u32 j = 0; j < w; j++) m[j] = 0.0f;
    for (u32 i = 1; i < h; i++)
      for (u32 j = 0; j < w; j++) {
        float e = j == w - 1 ? INFINITY : i == h - 1 ? 0.0f
                : (float)sqrt((double)(dist(px(i, j), px(i, j + 1)) + dist(px(i, j), px(i + 1, j))));
        m[i * w + j] = e + fmin_(M(i - 1, j), fmin_(M(i - 1, j - 1), M(i - 1, j + 1)));
      }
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
    // setX (remap idx (i, seam[i])) r, then VSIM.carve
    for (u32 i = 0; i < h; i++) X[i * w0 + seam[i] + disp[i * w0 + seam[i]]] = r;
    for (u32 i = 0; i < h; i++)
      for (u32 j = seam[i] + 1; j < w; j++) disp[i * w0 + j - 1] = 1 + disp[i * w0 + j];
  }
  u32 c = 0;
  for (u32 k = 0; k < w0 * h; k++) c = c * 31 + X[k];
  printf("use -output XXX.gif to see result\ncheck %u\n", c);
  return 0;
}
