// Origin: Nimblesite/osprey @ 79989f2131, benchmarks/ (vendored by
// korulang/koru-benchmarks @ f849143, suites/osprey-compute-kernels/reference/cases/hanoi/hanoi.rs)
// Licence: MIT (LICENSES/osprey-MIT)
// Copied unchanged apart from this header.

fn hanoi(n: i64, acc: i64) -> i64 {
    if n == 0 {
        acc
    } else {
        hanoi(n - 1, hanoi(n - 1, acc) + 1)
    }
}

fn main() {
    println!("{}", hanoi(25, 0));
}
