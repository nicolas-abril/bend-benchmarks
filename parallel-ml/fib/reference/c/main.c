// Origin: written for this repository (nicolas-abril/bend-benchmarks).
// A second, sequential implementation of MPLLang/parallel-ml-bench @ 3831357ad8,
// mpl/bench/fib/fib.sml, written from the SML to check the Bend port (every
// ForkJoin.par run in order). expected.txt is its output.
// Licence: MIT (LICENSES/this-repo-MIT).
// usage: main [n]   (default 42)
#include <stdio.h>
#include <stdlib.h>
#include <stdint.h>

static uint32_t sfib(long n) { return n <= 1 ? (uint32_t)n : sfib(n - 1) + sfib(n - 2); }
static uint32_t fib(long n) {
  if (n <= 20) return sfib(n);
  uint32_t x = fib(n - 1);
  return x + fib(n - 2);
}
int main(int argc, char **argv) {
  long n = argc > 1 ? atol(argv[1]) : 42;
  printf("N %ld\n", n);
  printf("result %u\n", fib(n));
  printf("do --check to check correctness\n");
  return 0;
}
