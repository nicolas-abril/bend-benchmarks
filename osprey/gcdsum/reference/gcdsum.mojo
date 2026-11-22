# Origin: korulang/koru-benchmarks @ f849143, suites/osprey-compute-kernels/reference/cases/gcdsum/gcdsum.mojo
# Licence: MIT (LICENSES/koru-benchmarks-MIT)
# Copied unchanged apart from this header.

# Sum of gcd(i, K) for i in 1..N — Euclidean-algorithm recursion (modulo heavy).
def gcd(a: Int, b: Int) -> Int:
    if b == 0:
        return a
    return gcd(b, a % b)

def main():
    var acc: Int = 0
    var i: Int = 1
    while i < 2000000:
        acc += gcd(i, 1234567)
        i += 1
    print(acc)
