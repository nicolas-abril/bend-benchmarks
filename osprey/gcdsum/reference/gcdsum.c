// Origin: Nimblesite/osprey @ 79989f2131, benchmarks/ (vendored by
// korulang/koru-benchmarks @ f849143, suites/osprey-compute-kernels/reference/cases/gcdsum/gcdsum.c)
// Licence: MIT (LICENSES/osprey-MIT)
// Copied unchanged apart from this header.

/* Sum of gcd(i, K) for i in 1..N — Euclidean-algorithm recursion (modulo heavy). */
#include <stdio.h>
#include <stdint.h>

static int64_t gcd(int64_t a, int64_t b) {
    return b == 0 ? a : gcd(b, a % b);
}

int main(void) {
    int64_t acc = 0;
    for (int64_t i = 1; i < 2000000; i++) {
        acc += gcd(i, 1234567);
    }
    printf("%lld\n", (long long)acc);
    return 0;
}
