// Origin: written for this repository (nicolas-abril/bend-benchmarks).
// A C transcription of koka-lang/koka @ b66091b2a5, test/fip/src/qsort/qsort-std.kk,
// to check the Bend port's output (Koka is not installed here): the same
// list quicksort on cons cells, partition building two lists, int32 elements.
// Cells are malloc'd one by one; a list the sort owns (not the input, which
// every iteration shares) is freed as it is partitioned, as Koka's reference
// counting frees it.
// Licence: Apache-2.0 (LICENSES/koka-Apache-2.0, for the program it transcribes).
// Build: cc -O2 qsort-std-check.c; run: ./a.out 100000 (prints "total: -1490400").
#include <stdio.h>
#include <stdlib.h>
#include <stdint.h>

typedef struct cell { int32_t x; struct cell *t; } cell;
static cell *cons(int32_t x, cell *t) { cell *c = malloc(sizeof *c); c->x = x; c->t = t; return c; }

static void partition(int32_t x, cell *ys, cell **lo, cell **hi, int owned) {
  if (!ys) { *lo = *hi = NULL; return; }
  cell *l, *h;
  int32_t y = ys->x;
  cell *t = ys->t;
  if (owned) free(ys);
  partition(x, t, &l, &h, owned);
  if (y < x) { *lo = cons(y, l); *hi = h; }
  else { *lo = l; *hi = cons(y, h); }
}

static cell *quicksort(cell *xs, cell *res, int owned) {
  if (!xs) return res;
  cell *lo, *hi;
  int32_t x = xs->x;
  cell *t = xs->t;
  if (owned) free(xs);
  partition(x, t, &lo, &hi, owned);
  return quicksort(lo, cons(x, quicksort(hi, res, 1)), 1);
}

static cell *rand_list(int32_t n, int32_t seed) {
  int32_t next = (int32_t)((uint32_t)22695477 * (uint32_t)seed + 1u);
  if (n >= 0) return cons(next, rand_list(n - 1, next));
  return NULL;
}

int main(int argc, char **argv) {
  int32_t n = argc > 1 ? atoi(argv[1]) : 100;
  cell *xs = rand_list(n, 13);
  int32_t iters = 10000000 / (n > 1 ? n : 1), acc = 0;
  for (int32_t i = 0; i < iters; i++) {
    cell *ys = quicksort(xs, NULL, 0);
    int32_t last = 0;
    while (ys) { cell *t = ys->t; last = ys->x; free(ys); ys = t; }
    acc = (int32_t)((uint32_t)acc + (uint32_t)last);
  }
  printf("total: %d\n", acc);
  return 0;
}
