// Origin: written for this repository (nicolas-abril/bend-benchmarks).
// Licence: MIT (LICENSES/this-repo-MIT).
// Included by each polybench/<name>/reference/c/check.c before the unchanged
// PolyBench kernel source: it turns the kernel's print_array (built with
// -DPOLYBENCH_DUMP_ARRAYS) into one line per dumped array,
//   <name> <count> <hash>
// where count is the number of values dumped and hash is h = h * 31 + bits
// (wrapping, 32-bit) over the values in dump order, bits being a float's IEEE
// bits or an int's two's complement. This is what the Bend ports print.
#include <stdio.h>
#include <stdarg.h>
#include <stdint.h>
#include <string.h>

static uint32_t pb_hash, pb_count;

static int pb_dump(FILE *f, const char *fmt, ...) {
  va_list ap;
  va_start(ap, fmt);
  if (!strcmp(fmt, "begin dump: %s")) {
    printf("%s ", va_arg(ap, const char *));
    pb_hash = 0;
    pb_count = 0;
  } else if (!strcmp(fmt, "\nend   dump: %s\n")) {
    printf("%u %u\n", pb_count, pb_hash);
  } else if (!strcmp(fmt, "%0.2f ")) {
    float x = (float)va_arg(ap, double);
    uint32_t b;
    memcpy(&b, &x, 4);
    pb_hash = pb_hash * 31 + b;
    pb_count += 1;
  } else if (!strcmp(fmt, "%d ")) {
    pb_hash = pb_hash * 31 + (uint32_t)va_arg(ap, int);
    pb_count += 1;
  }
  va_end(ap);
  return 0;
}

#define fprintf pb_dump
