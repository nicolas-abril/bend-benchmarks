// Origin: written for this repository (nicolas-abril/bend-benchmarks).
// A second, sequential implementation of MPLLang/parallel-ml-bench @ 3831357ad8,
// mpl/bench/to-gif/main.sml with mpllib's GIF.write (Palette.summarize [] 128,
// its remap, LZW.codeStream, LZW.packCodeStream and writeMany), written from
// the SML to check the Bend port: the same generated image (../seam-carve's),
// palette, codes and bytes, every parallel loop run in order. expected.txt is
// its output. Licence: MIT (LICENSES/this-repo-MIT).
// usage: main [k]   (a W x (k * H) image, 2658 x 2372 by default)
#include <stdio.h>
#include <stdlib.h>
#include "../../../common/hash32.h"

#ifndef W
#define W 2658
#endif
#ifndef H
#define H 2372
#endif
typedef uint32_t u32;

static u32 *data; static u32 n;
static u32 chan(u32 p, int s) { return (p >> s) & 255; }
static u32 sqd(u32 p, u32 q) {
  u32 s = 0;
  for (int c = 0; c < 24; c += 8) { int d = (int)chan(q, c) - (int)chan(p, c); s += d * d; }
  return s;
}
static u32 cidx(u32 c, int s) { return chan(c, s) >> 5; }
static u32 pack(u32 r, u32 g, u32 b) { return 64 * r + 8 * g + b; }
static u32 lo(u32 x) { return x > 0 ? x - 1 : 0; }
static u32 hi(u32 x) { return x + 2 < 8 ? x + 2 : 8; }

// the palette's table: 512 buckets, each a list (newest first)
static u32 tab[512][256], tlen[512], sz = 0;
static void insert(u32 c) { u32 i = pack(cidx(c, 0), cidx(c, 8), cidx(c, 16)); tab[i][tlen[i]++] = c; sz++; }
static u32 minDist(u32 c) {
  u32 md = 0xffffffffu, r = cidx(c, 0), g = cidx(c, 8), b = cidx(c, 16);
  for (u32 x = lo(r); x < hi(r); x++)
    for (u32 y = lo(g); y < hi(g); y++)
      for (u32 z = lo(b); z < hi(b); z++) {
        u32 k = pack(x, y, z);
        for (u32 t = tlen[k]; t-- > 0;) { u32 d = sqd(tab[k][t], c); if (d < md) md = d; }
      }
  return md;
}
static u32 sample(u32 i) { return data[hash32(i) % n]; }

static u32 *codes; static u32 nc = 0;
// CodeTable: 4096 lists of (idx, code), newest first
static u32 ct_idx[4096][256], ct_code[4096][256], ct_len[4096], nextCode;

int main(int argc, char **argv) {
  int k = argc > 1 ? atoi(argv[1]) : 1;
  u32 w = W, h = H * k;
  n = w * h;
  data = malloc(n * 4);
  for (u32 i = 0; i < n; i++) data[i] = hash32(i) & 0xffffff;
  // Palette.summarize [] 128 image
  for (u32 i = 0; sz < 128; i += 20) {
    u32 best = sample(i), bd = minDist(best);
    for (u32 j = 1; j < 20; j++) { u32 c = sample(i + j), d = minDist(c); if (!(bd > d)) { best = c; bd = d; } }
    insert(best);
  }
  u32 off[513], pal[128];
  off[0] = 0;
  for (u32 i = 0; i < 512; i++) off[i + 1] = off[i] + tlen[i];
  for (u32 i = 0; i < 512; i++) for (u32 t = 0; t < tlen[i]; t++) pal[off[i] + t] = tab[i][tlen[i] - 1 - t];
  // remap
  u32 *idx = malloc(n * 4);
  for (u32 p = 0; p < n; p++) {
    u32 c = data[p], r = cidx(c, 0), g = cidx(c, 8), b = cidx(c, 16), bi = 0xffffffffu, bd = 0xffffffffu;
    for (u32 x = lo(r); x < hi(r); x++)
      for (u32 y = lo(g); y < hi(g); y++)
        for (u32 z = lo(b); z < hi(b); z++) {
          u32 q = pack(x, y, z);
          for (u32 i = off[q]; i < off[q + 1]; i++) { u32 d = sqd(c, pal[i]); if (!(bd <= d)) { bi = i; bd = d; } }
        }
    idx[p] = bi == 0xffffffffu ? 0 : bi;
  }
  // LZW.codeStream 128
  codes = malloc((2 * n + 8) * 4);
  u32 clear = 128, eoi = 129;
  nextCode = 130;
  codes[nc++] = clear;
  u32 cur = idx[0];
  for (u32 i = 1; i < n; i++) {
    u32 x = idx[i], found = 0, code = 0;
    for (u32 t = ct_len[cur]; t-- > 0;) if (ct_idx[cur][t] == x) { found = 1; code = ct_code[cur][t]; break; }
    if (found) { cur = code; continue; }
    if (nextCode != 4095) {
      ct_idx[cur][ct_len[cur]] = x; ct_code[cur][ct_len[cur]++] = nextCode++;
      codes[nc++] = cur;
    } else {
      for (u32 t = 0; t < 4096; t++) ct_len[t] = 0;
      nextCode = 130;
      codes[nc++] = cur; codes[nc++] = clear;
    }
    cur = x;
  }
  codes[nc++] = cur; codes[nc++] = eoi;
  // LZW.packCodeStream 128
  u32 *widths = malloc(nc * 4), total = 0;
  widths[0] = 8;
  for (u32 s = 0; s < nc; s++) {
    if (codes[s] != clear) continue;
    u32 i = s + 1, j = i;
    while (j < nc && codes[j] != clear) j++;
    if (j < nc) j++;                       // the next segment starts after its clear
    u32 cw = 8, cp = 256;
    for (u32 kk = i; kk < j; kk++) {
      widths[kk] = cw;
      if (kk + 1 - i + eoi == cp) { cw++; cp *= 2; }
    }
  }
  for (u32 i = 0; i < nc; i++) total += widths[i];
  u32 psize = 1 + (total - 1) / 8, oi = 0, buf = 0, used = 0;
  unsigned char *packed = malloc(psize);
  for (u32 ci = 0; ci < nc; ci++) {
    buf |= codes[ci] << used; used += widths[ci];
    while (used >= 8) { packed[oi++] = buf & 255; buf >>= 8; used -= 8; }
  }
  if (oi == psize - 1) packed[oi] = buf & 255;
  u32 nb = 1 + (psize - 1) / 255, osize = psize + nb + 1;
  unsigned char *out = malloc(osize);
  for (u32 i = 0; i < nb; i++) {
    u32 size = i < nb - 1 ? 255 : psize - 255 * i;
    out[256 * i] = size;
    for (u32 j = 0; j < size; j++) out[256 * i + 1 + j] = packed[255 * i + j];
  }
  out[psize + nb] = 0;
  // the file
  u32 hsh = 0, len = 0;
  #define B(x) (hsh = hsh * 31 + ((x) & 255), len++)
  const char *sig = "GIF89a";
  for (int i = 0; i < 6; i++) B(sig[i]);
  B(w); B(w >> 8); B(h); B(h >> 8);
  B(0x80 | 0x10 | 6); B(0); B(0);
  for (u32 i = 0; i < 128; i++) { B(chan(pal[i], 0)); B(chan(pal[i], 8)); B(chan(pal[i], 16)); }
  B(0x2C); B(0); B(0); B(0); B(0); B(w); B(w >> 8); B(h); B(h >> 8); B(0);
  B(7);
  for (u32 i = 0; i < osize; i++) B(out[i]);
  B(0x3B);
  printf("gif %u bytes\ncheck %u\n", len, hsh);
  return 0;
}
