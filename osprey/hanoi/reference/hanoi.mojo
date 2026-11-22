# Origin: korulang/koru-benchmarks @ f849143, suites/osprey-compute-kernels/reference/cases/hanoi/hanoi.mojo
# Licence: MIT (LICENSES/koru-benchmarks-MIT)
# Copied unchanged apart from this header.

def hanoi(n: Int, acc: Int) -> Int:
    if n == 0:
        return acc
    return hanoi(n - 1, hanoi(n - 1, acc) + 1)

def main():
    print(hanoi(25, 0))
