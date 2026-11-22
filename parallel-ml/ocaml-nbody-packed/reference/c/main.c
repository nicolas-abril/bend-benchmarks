// Origin: written for this repository (nicolas-abril/bend-benchmarks).
// A second, sequential implementation of MPLLang/parallel-ml-bench @ 3831357ad8,
// mpl/bench/ocaml-nbody-packed/main.sml, written from the SML to check the
// Bend port: the same bodies (from the hash generator), steps and energy reduce
// tree, in float, in seven arrays rather than one packed array (the same
// numbers). expected.txt is its output. Licence: MIT (LICENSES/this-repo-MIT).
// usage: main [k]   (k * STEPS steps; default 1); build with -ffp-contract=off -lm
#include <math.h>
#include <stdio.h>
#include <stdlib.h>
#include "../../../common/hash32.h"
#include "../../../common/f32show.h"

#ifndef NB
#define NB 1024
#endif
#ifndef STEPS
#define STEPS 500
#endif

static float x[NB], y[NB], z[NB], vx[NB], vy[NB], vz[NB], mass[NB];
static const float pi = 3.141592653589793f;
static float solar_mass, days_per_year = 365.24f;

static float rnd(uint32_t seed, float bound) {
  return bound * ((float)(hash32(seed) % 1000000000u) / 1000000000.0f);
}
static float fsqrt(float v) { return (float)sqrt((double)v); }

static float body_energy(int i) {
  float e = 0.0f;
  e = e + 0.5f * mass[i] * (vx[i] * vx[i] + vy[i] * vy[i] + vz[i] * vz[i]);
  for (int j = i + 1; j < NB; j++) {
    float dx = x[i] - x[j], dy = y[i] - y[j], dz = z[i] - z[j];
    float d = fsqrt(dx * dx + dy * dy + dz * dz);
    e = e - (mass[i] * mass[j]) / d;
  }
  return e;
}
// SeqBasis.reduce 1 op+ 0.0 (0, NB): blocks of one, combined up a halving tree
static float red(int i, int j) {
  if (j - i == 0) return 0.0f;
  if (j - i == 1) return 0.0f + body_energy(i);
  int mid = i + (j - i) / 2;
  return red(i, mid) + red(mid, j);
}
static float energy(void) { return NB <= 1 ? (NB == 1 ? 0.0f + body_energy(0) : 0.0f) : red(0, NB); }

static void advance(float dt) {
  static float nvx[NB], nvy[NB], nvz[NB];
  for (int i = 0; i < NB; i++) {
    float ax = vx[i], ay = vy[i], az = vz[i];
    for (int j = 0; j < NB; j++) {
      if (i == j) continue;
      float dx = x[i] - x[j], dy = y[i] - y[j], dz = z[i] - z[j];
      float d2 = dx * dx + dy * dy + dz * dz;
      float mag = dt / (d2 * fsqrt(d2));
      ax = ax - dx * mass[j] * mag;
      ay = ay - dy * mass[j] * mag;
      az = az - dz * mass[j] * mag;
    }
    nvx[i] = ax; nvy[i] = ay; nvz[i] = az;
  }
  for (int i = 0; i < NB; i++) {
    vx[i] = nvx[i]; vy[i] = nvy[i]; vz[i] = nvz[i];
    x[i] = x[i] + dt * vx[i];
    y[i] = y[i] + dt * vy[i];
    z[i] = z[i] + dt * vz[i];
  }
}

int main(int argc, char **argv) {
  int k = argc > 1 ? atoi(argv[1]) : 1;
  int n = STEPS * k;
  solar_mass = 4.0f * pi * pi;
  printf("hello\ninitializing bodies...\n");

  for (int i = 0; i < NB; i++) {
    uint32_t s = 7 * i;
    x[i] = rnd(s, 10.0f); y[i] = rnd(s + 1, 10.0f); z[i] = rnd(s + 2, 10.0f);
    vx[i] = rnd(s + 3, 5.0f) * days_per_year;
    vy[i] = rnd(s + 4, 4.0f) * days_per_year;
    vz[i] = rnd(s + 5, 5.0f) * days_per_year;
    mass[i] = rnd(s + 6, 10.0f) * solar_mass;
  }

  float px = 0.0f, py = 0.0f, pz = 0.0f;
  for (int i = 0; i < NB; i++) {
    px = px + vx[i] * mass[i]; py = py + vy[i] * mass[i]; pz = pz + vz[i] * mass[i];
  }
  vx[0] = -px / solar_mass; vy[0] = -py / solar_mass; vz[0] = -pz / solar_mass;

  printf("offset momentum...\ncalculating initial energy...\n");
  printf("initial energy: %s\n", f32_show(energy()));
  for (int s = 0; s < n; s++) advance(0.01f);
  printf("final energy: %s\n", f32_show(energy()));
  return 0;
}
