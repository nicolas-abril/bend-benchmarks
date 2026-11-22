// Origin: written for this repository (nicolas-abril/bend-benchmarks).
// Licence: MIT (LICENSES/this-repo-MIT).
// Prints a float as Bend's F32.show does: the fewest digits (up to 9 after the
// first) that read back as the same float, in fixed notation for exponents from
// -6 to 20 and as d.ddde+N outside that range; "nan" for a NaN.
#include <stdio.h>
#include <stdlib.h>
#include <string.h>

static int f32_text(char *buf, float v) {
  int n = 0, p = 0;
  if (v != v) return sprintf(buf, "nan");
  for (; p < 9; p += 1) {
    n = snprintf(buf, 40, "%.*e", p, (double)v);
    if (strtof(buf, NULL) == v) break;
  }
  char *ep = strchr(buf, 'e');
  if (ep == NULL) return n;
  int ex = atoi(ep + 1);
  if (ex >= 21 || ex <= -7) return (int)(ep - buf) + sprintf(ep, "e%+d", ex);
  if (ex <= p) return snprintf(buf, 40, "%.*f", p - ex, (double)v);
  int s = *buf == '-';
  memmove(buf + s + 1, buf + s + 2, p);
  memset(buf + s + 1 + p, '0', ex - p);
  buf[s + 1 + ex] = 0;
  return s + 1 + ex;
}

static const char *f32_show(float v) {
  static char buf[4][40];
  static int k = 0;
  k = (k + 1) & 3;
  f32_text(buf[k], v);
  return buf[k];
}
