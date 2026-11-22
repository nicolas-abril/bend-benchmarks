// Origin: written for this repository (nicolas-abril/bend-benchmarks).
// A second, sequential implementation of MPLLang/parallel-ml-bench @ 3831357ad8,
// mpl/bench/reverb/main.sml with mpllib's Signal.reverb (delay', allPass') and
// NewWaveIO (readSound's samples, compress, writeSound's bytes), written from
// the SML to check the Bend port: the same generated sound and the same
// blocked comb filter (every parallel loop run in order), in float.
// expected.txt is its output. Licence: MIT (LICENSES/this-repo-MIT).
// usage: main [k]   (k * N samples; default 1); build with -ffp-contract=off -lm
#include <math.h>
#include <stdio.h>
#include <stdlib.h>
#include "../../../common/hash32.h"

#ifndef N
#define N 32215071
#endif
typedef uint32_t u32;

static float powf_(float a, u32 n) {
  if (n <= 1) return a;
  if (n % 2 == 0) return powf_(a * a, n / 2);
  return a * powf_(a * a, n / 2);
}
static u32 cdiv(u32 n, u32 k) { return 1 + (n - 1) / k; }

// Signal.delay' D alpha data (n samples): a new array
static float *delay(u32 D, float alpha, const float *data, u32 n) {
  float *out = malloc((size_t)n * 4 + 4);
  if (n <= 10000) {
    for (u32 i = 0; i < n; i++) out[i] = i < D ? data[i] : data[i] + alpha * out[i - D];
    return out;
  }
  u32 cols = D, rows = cdiv(n, D), bw = 600, bh = 50;
  #define IN(i, j) ((u32)(i) * cols + (j) >= n ? 0.0f : data[(u32)(i) * cols + (j)])
  #define SET(i, j, x) do { u32 ix = (u32)(i) * cols + (j); if (ix < n) out[ix] = (x); } while (0)
  float pa = powf_(alpha, bh);
  u32 ncs = cdiv(cols, bw), nrs = cdiv(rows, bh);
  for (u32 c = 0; c < ncs; c++) {
    u32 jlo = bw * c, jhi = jlo + bw < cols ? jlo + bw : cols, w = jhi - jlo;
    float *sm = malloc((size_t)w * nrs * 4);
    for (u32 b = 0; b < nrs; b++) {
      u32 ilo = bh * b, ihi = ilo + bh < rows ? ilo + bh : rows;
      float *ss = sm + w * b;
      for (u32 j = 0; j < w; j++) ss[j] = IN(ilo, jlo + j);
      for (u32 i = ilo + 1; i < ihi; i++)
        for (u32 j = 0; j < w; j++) ss[j] = IN(i, jlo + j) + alpha * ss[j];
    }
    float *sm2 = delay(w, pa, sm, w * nrs);
    for (u32 b = 0; b < nrs; b++) {
      u32 ilo = bh * b, ihi = ilo + bh < rows ? ilo + bh : rows;
      if (b == 0) for (u32 j = jlo; j < jhi; j++) SET(0, j, IN(0, j));
      else for (u32 j = 0; j < w; j++) SET(ilo, jlo + j, IN(ilo, jlo + j) + alpha * sm2[w * (b - 1) + j]);
      for (u32 i = ilo + 1; i < ihi; i++)
        for (u32 j = jlo; j < jhi; j++) SET(i, j, IN(i, j) + alpha * out[(i - 1) * cols + j]);
    }
    free(sm); free(sm2);
  }
  return out;
}
static float *allpass(u32 D, float a, float *data, u32 n) {
  float *combed = delay(D, a, data, n), *out = malloc((size_t)n * 4);
  for (u32 j = 0; j < n; j++)
    out[j] = (1.0f - a * a) * (j < D ? 0.0f : combed[j - D]) - (a * data[j]);
  free(combed);
  return out;
}
static float shiftBy(u32 k, const float *s, u32 n, u32 i) { return i < k ? 0.0f : i < n + k ? s[i - k] : 0.0f; }

static u32 h = 0;
static void b8(u32 x) { h = h * 31 + (x & 255); }
static void w16l(u32 x) { b8(x); b8(x >> 8); }
static void w32l(u32 x) { w16l(x); w16l(x >> 16); }
static void w32b(u32 x) { b8(x >> 24); b8(x >> 16); b8(x >> 8); b8(x); }
// NewWaveIO.writeSound's bytes
static void wav(u32 sr, const float *d, u32 len) {
  w32b(0x52494646); w32l(44 + len * 2 - 8); w32b(0x57415645);
  w32b(0x666d7420); w32l(16); w16l(1); w16l(1); w32l(sr); w32l(sr * 2); w16l(2); w16l(16);
  w32b(0x64617461); w32l(2 * len);
  for (u32 i = 0; i < len; i++) {
    float s = d[i];
    s = s < -1.0f ? -1.0f : s > 1.0f ? 1.0f : s;
    int v = (int)rintf(s * 32767.0f);       // Real.round: ties to even
    if (v < 0) v += 65536;
    w16l((u32)v);
  }
}

int main(int argc, char **argv) {
  int k = argc > 1 ? atoi(argv[1]) : 1;
  u32 n = N * k, sr = 44100;
  float *dry = malloc((size_t)n * 4);
  for (u32 j = 0; j < n; j++) {
    u32 w = hash32(j) & 0xffff;
    dry[j] = 0.0f + ((float)w - (w >= 32768 ? 65536.0f : 0.0f)) / 32768.0f;
  }
  float *c1 = delay(1931, 0.7f, dry, n), *c2 = delay(2213, 0.7f, dry, n),
        *c3 = delay(1747, 0.7f, dry, n), *c4 = delay(1559, 0.7f, dry, n);
  float *fused = malloc((size_t)n * 4);
  for (u32 i = 0; i < n; i++) fused[i] = c1[i] + c2[i] + c3[i] + c4[i];
  float *f2 = allpass(167, 0.6f, fused, n), *f3 = allpass(191, 0.6f, f2, n);
  u32 m = n + 1500;
  float *wet = malloc((size_t)m * 4);
  for (u32 i = 0; i < m; i++)
    wet[i] = shiftBy(0, dry, n, i) + 0.6f * shiftBy(1013, dry, n, i) + 0.5f * shiftBy(1102, dry, n, i)
           + 0.4f * shiftBy(1300, dry, n, i) + 0.75f * shiftBy(1500, f3, n, i);
  // NewWaveIO.compress 2.0
  float maxA = 1.0f;
  for (u32 i = 0; i < m; i++) { float x = fabsf(wet[i]); if (maxA < x) maxA = x; }
  float maxA2 = 1.05f * maxA, scale = (float)log((double)(1.0f + 2.0f));
  for (u32 i = 0; i < m; i++) {
    float x = wet[i], x2 = fabsf(x / maxA2), v = (float)log((double)(1.0f + 2.0f * x2)) / scale;
    wet[i] = x < 0.0f ? -v : v;
  }
  wav(sr, wet, m);
  printf("use -output file.wav to hear results\nwav %u bytes\ncheck %u\n", 44 + 2 * m, h);
  return 0;
}
