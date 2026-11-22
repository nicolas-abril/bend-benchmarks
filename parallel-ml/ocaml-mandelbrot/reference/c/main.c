// Origin: written for this repository (nicolas-abril/bend-benchmarks).
// A second, sequential implementation of MPLLang/parallel-ml-bench @ 3831357ad8,
// mpl/bench/ocaml-mandelbrot/main.sml, written from the SML to check the Bend
// port: the same workers, one after the other, in float. expected.txt is its
// output. Licence: MIT (LICENSES/this-repo-MIT).
// usage: main [k]   (w = k * W; default 1); build with -ffp-contract=off
#include <stdint.h>
#include <stdio.h>
#include <stdlib.h>

#ifndef W
#define W 8000
#endif
typedef uint32_t u32;

static u32 h = 0;
static void worker(int w, int lo, int hi) {
  float fw = (float)w / 2.0f, fh = fw;
  u32 byte = 0;
  for (int y = lo; y < hi; y++) {
    float ci = (float)y / fh - 1.0f;
    for (int x = 0; x < w; x++) {
      float cr = (float)x / fw - 1.5f, zr = 0.0f, zi = 0.0f, trmti = 0.0f;
      int n = 0;
      for (;;) {
        zi = 2.0f * zr * zi + ci;
        zr = trmti + cr;
        float tr = zr * zr, ti = zi * zi;
        if (tr + ti > 4.0f) { byte = byte << 1; break; }
        n++;
        if (n == 50) { byte = (byte << 1) | 1; break; }
        trmti = tr - ti;
      }
      if (x % 8 == 7) { h = h * 31 + byte; byte = 0; }
    }
    int rem = w % 8;
    if (rem != 0) { h = h * 31 + ((byte << (8 - rem)) & 255); byte = 0; }
  }
}

int main(int argc, char **argv) {
  int k = argc > 1 ? atoi(argv[1]) : 1;
  int w = W * k;
  printf("w %d\n", w);
  long ww = (long)w * w;
  long nd = 500; if (w < nd) nd = w; if ((ww + 999) / 1000 < nd) nd = (ww + 999) / 1000;
  int rows = w / nd, rem = w % nd;
  char hdr[64];
  int hl = sprintf(hdr, "P4\n%d %d\n", w, w);
  for (int i = 0; i < hl; i++) h = h * 31 + (unsigned char)hdr[i];
  for (int i = 0; i < nd; i++)
    worker(w, i * rows + (i < rem ? i : rem), (i + 1) * rows + (i + 1 < rem ? i + 1 : rem));
  printf("use -output XXX to see result\np4 %u\n", h);
  return 0;
}
