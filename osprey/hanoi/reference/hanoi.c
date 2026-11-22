// Origin: Nimblesite/osprey @ 79989f2131, benchmarks/ (vendored by
// korulang/koru-benchmarks @ f849143, suites/osprey-compute-kernels/reference/cases/hanoi/hanoi.c)
// Licence: MIT (LICENSES/osprey-MIT)
// Copied unchanged apart from this header.

#include <stdint.h>
#include <stdio.h>

int64_t hanoi(int64_t n, int64_t acc) {
    if (n == 0) {
        return acc;
    }
    return hanoi(n - 1, hanoi(n - 1, acc) + 1);
}

int main(void) {
    printf("%lld\n", (long long)hanoi(25, 0));
    return 0;
}
