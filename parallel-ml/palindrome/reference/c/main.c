// Origin: written for this repository (nicolas-abril/bend-benchmarks).
// A second, sequential implementation of MPLLang/parallel-ml-bench @ 3831357ad8,
// mpl/bench/palindrome (main.sml, Pal.sml), written from the SML to check the
// Bend port: the same hashes (in int64, as the reference), searches and
// maximum. expected.txt is its output. Licence: MIT (LICENSES/this-repo-MIT).
// usage: main [n]   (default 1000000)
#include <stdio.h>
#include <stdlib.h>
#include <stdint.h>

#define P 1045678717LL
static long n; static char *s; static int64_t *bp, *pf, *pb;
static int64_t modp(int64_t v) { int64_t r = v % P; return r < 0 ? r + P : r; }  // SML mod
static int64_t H(int64_t *pr, long i, long j) { return modp((pr[j] - pr[i]) * bp[n - i - 1]); }
static int perhaps(long i, long j) { return H(pf, i, j) == H(pb, n - j, n - i); }
static int check(int odd, long i, long j) {
  return odd ? (i - j >= 0 && i + j < n && perhaps(i - j, i + j + 1))
             : (i - j + 1 >= 0 && i + j < n && perhaps(i - j + 1, i + j + 1));
}
static long search(int odd, long c) {  // binarySearch (check c)
  if (!check(odd, c, 1)) return 0;
  long i = 1;
  while (check(odd, c, 2 * i)) i *= 2;
  long lo = i, hi = 2 * i;
  while (hi - lo != 1) { long mid = (lo + hi) / 2; if (check(odd, c, mid)) lo = mid; else hi = mid; }
  return lo;
}
static void best(int odd, long *bi, long *bl) {  // SeqBasis.reduce 1000 maxval: max over blocks, ties right
  long ai = 0, al = 0;
  for (long i = 0; i < n; i++) { long l = search(odd, i); if (!(al > l)) { ai = i; al = l; } }
  *bi = ai; *bl = al;
}
int main(int argc, char **argv) {
  n = argc > 1 ? atol(argv[1]) : 1000000;
  s = malloc(n); bp = malloc((n + 1) * 8); pf = malloc((n + 1) * 8); pb = malloc((n + 1) * 8);
  for (long i = 0; i < n; i++) s[i] = i % 2 == 0 ? 'a' : 'b';
  bp[0] = 1; for (long i = 0; i < n; i++) bp[i + 1] = modp(bp[i] * 500000000LL);
  pf[0] = 0; for (long i = 0; i < n; i++) pf[i + 1] = modp(pf[i] + modp(s[i] * bp[i]));
  pb[0] = 0; for (long i = 0; i < n; i++) pb[i + 1] = modp(pb[i] + modp(s[n - i - 1] * bp[i]));
  long io, lo, ie, le, i, l;
  best(1, &io, &lo); best(0, &ie, &le);
  if (le > lo) { i = ie - le + 1; l = 2 * le; } else { i = io - lo; l = 2 * lo + 1; }
  int ok = 1;
  for (long k = i; k < i + l / 2; k++) ok &= s[k] == s[i + (i + l - k - 1)];
  if (!ok) printf("Failed!\n");
  int correct = n % 2 == 0 ? (i == 1 && l == n - 1) : (i == 0 && l == n);
  printf("result (%ld, %ld)\ncorrect? %s\n", i, l, correct ? "yes" : "no");
  return 0;
}
