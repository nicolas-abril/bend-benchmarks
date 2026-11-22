// Origin: benchmarksgame-team/benchmarksgame @ 40296663ed, public/download/benchmarksgame-sourcecode.zip, nbody/nbody.gcc, changed for this repository:
// every double is a float, the initial state is the double one rounded to
// float once (the literals below), the arithmetic of the Bend port. Prints
// the float energies with %.9f (-0.169075117 and -0.169065177 at 5000000).
// Licence: BSD-3-Clause (LICENSES/benchmarksgame-BSD-3-Clause), copyright Brent Fulgham, Isaac Gouy and contributors
// Build: cc -O3 -ffp-contract=off nbody-f32.c -lm; run: ./a.out 5000000

/* The Computer Language Benchmarks Game
 * https://salsa.debian.org/benchmarksgame-team/benchmarksgame/
 *
 * contributed by Christoph Bauer
 *  
 */

#include <math.h>
#include <stdio.h>
#include <stdlib.h>

#define solar_mass 39.4784164f

struct planet {
  float x, y, z;
  float vx, vy, vz;
  float mass;
};

void advance(int nbodies, struct planet * bodies, float dt)
{
  int i, j;

  for (i = 0; i < nbodies; i++) {
    struct planet * b = &(bodies[i]);
    for (j = i + 1; j < nbodies; j++) {
      struct planet * b2 = &(bodies[j]);
      float dx = b->x - b2->x;
      float dy = b->y - b2->y;
      float dz = b->z - b2->z;
      float distance = sqrtf(dx * dx + dy * dy + dz * dz);
      float mag = dt / (distance * distance * distance);
      b->vx -= dx * b2->mass * mag;
      b->vy -= dy * b2->mass * mag;
      b->vz -= dz * b2->mass * mag;
      b2->vx += dx * b->mass * mag;
      b2->vy += dy * b->mass * mag;
      b2->vz += dz * b->mass * mag;
    }
  }
  for (i = 0; i < nbodies; i++) {
    struct planet * b = &(bodies[i]);
    b->x += dt * b->vx;
    b->y += dt * b->vy;
    b->z += dt * b->vz;
  }
}

float energy(int nbodies, struct planet * bodies)
{
  float e;
  int i, j;

  e = 0.0;
  for (i = 0; i < nbodies; i++) {
    struct planet * b = &(bodies[i]);
    e += 0.5f * b->mass * (b->vx * b->vx + b->vy * b->vy + b->vz * b->vz);
    for (j = i + 1; j < nbodies; j++) {
      struct planet * b2 = &(bodies[j]);
      float dx = b->x - b2->x;
      float dy = b->y - b2->y;
      float dz = b->z - b2->z;
      float distance = sqrtf(dx * dx + dy * dy + dz * dz);
      e -= (b->mass * b2->mass) / distance;
    }
  }
  return e;
}

void offset_momentum(int nbodies, struct planet * bodies)
{
  float px = 0.0, py = 0.0, pz = 0.0;
  int i;
  for (i = 0; i < nbodies; i++) {
    px += bodies[i].vx * bodies[i].mass;
    py += bodies[i].vy * bodies[i].mass;
    pz += bodies[i].vz * bodies[i].mass;
  }
  bodies[0].vx = - px / solar_mass;
  bodies[0].vy = - py / solar_mass;
  bodies[0].vz = - pz / solar_mass;
}

#define NBODIES 5
struct planet bodies[NBODIES] = {  /* the double initial state, each value rounded to float */
  { 0, 0, 0, 0, 0, 0, 39.4784164f },
  { 4.84143162f, -1.16032004f, -0.103622042f, 0.606326401f, 2.81198692f, -0.025218362f, 0.0376936756f },
  { 8.34336662f, 4.12479877f, -0.403523415f, -1.01077437f, 1.82566237f, 0.0084157614f, 0.0112863258f },
  { 12.8943691f, -15.1111517f, -0.22330758f, 1.08279097f, 0.868713021f, -0.0108326375f, 0.00172372407f },
  { 15.3796968f, -25.9193153f, 0.179258779f, 0.97909075f, 0.594699025f, -0.0347559564f, 0.00203368696f }
};

int main(int argc, char ** argv)
{
  int n = atoi(argv[1]);
  int i;

  offset_momentum(NBODIES, bodies);
  printf ("%.9f\n", (double)energy(NBODIES, bodies));
  for (i = 1; i <= n; i++)
    advance(NBODIES, bodies, 0.01f);
  printf ("%.9f\n", (double)energy(NBODIES, bodies));
  return 0;
}

