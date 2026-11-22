// Origin: written for this repository (nicolas-abril/bend-benchmarks).
// A second, sequential implementation of MPLLang/parallel-ml-bench @ 3831357ad8,
// mpl/bench/ocaml-game-of-life/main.sml, written from the SML to check the Bend
// port: the same seeded boards and steps (the neighbourhood sums the 3 x 3
// square around a cell, the cell included, cells off the board counting 0).
// expected.txt is its output. Licence: MIT (LICENSES/this-repo-MIT).
// usage: main [k]   (k * N_TIMES steps; default 1)
#include <stdio.h>
#include <stdlib.h>
#include "../../../common/hash32.h"

#ifndef BS
#define BS 1024
#endif
#ifndef N_TIMES
#define N_TIMES 100
#endif
typedef uint32_t u32;

static u32 get(u32 *g, u32 x, u32 y) { return x < BS && y < BS ? g[x * BS + y] : 0; }

int main(int argc, char **argv) {
  int k = argc > 1 ? atoi(argv[1]) : 1;
  int n = N_TIMES * k;
  printf("n_times %d\nboard_size %d\n", n, BS);
  u32 *g = malloc(BS * BS * 4), *ng = malloc(BS * BS * 4);
  for (u32 i = 0; i < BS * BS; i++) { g[i] = hash32(i) % 2; ng[i] = hash32(BS * BS + i) % 2; }
  for (int t = 0; t < n; t++) {
    for (u32 x = 0; x < BS; x++)
      for (u32 y = 0; y < BS; y++) {
        u32 s = 0;
        for (u32 dx = 0; dx < 3; dx++)
          for (u32 dy = 0; dy < 3; dy++) s += get(g, x + dx - 1, y + dy - 1);
        u32 c = g[x * BS + y];
        ng[x * BS + y] = c == 1 ? (s == 2 || s == 3) : s == 3;
      }
    u32 *tmp = g; g = ng; ng = tmp;
  }
  // the bytes PPM.write writes with -output: header, then white for 0, black else
  char hdr[64];
  int hl = sprintf(hdr, "P6 %d %d 255 ", BS, BS);
  u32 h = 0;
  for (int i = 0; i < hl; i++) h = h * 31 + (unsigned char)hdr[i];
  for (u32 i = 0; i < BS * BS; i++) { u32 b = g[i] == 0 ? 255 : 0; h = ((h * 31 + b) * 31 + b) * 31 + b; }
  printf("use -output XXX to see result\nppm %u\n", h);
  return 0;
}
