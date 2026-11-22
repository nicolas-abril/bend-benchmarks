// Origin: Nimblesite/osprey @ 79989f2131, benchmarks/ (vendored by
// korulang/koru-benchmarks @ f849143, suites/osprey-compute-kernels/reference/cases/tak/tak.rs)
// Licence: MIT (LICENSES/osprey-MIT)
// Copied unchanged apart from this header.

fn sub(a: i64, b: i64) -> i64 {
    a - b
}

fn tak(x: i64, y: i64, z: i64) -> i64 {
    if x > y {
        tak(
            tak(sub(x, 1), y, z),
            tak(sub(y, 1), z, x),
            tak(sub(z, 1), x, y),
        )
    } else {
        z
    }
}

fn main() {
    println!("{}", tak(32, 16, 8));
}
