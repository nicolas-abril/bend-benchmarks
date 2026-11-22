-- Origin: Nimblesite/osprey @ 79989f2131, benchmarks/ (vendored by
-- korulang/koru-benchmarks @ f849143, suites/osprey-compute-kernels/reference/cases/hanoi/hanoi.hs)
-- Licence: MIT (LICENSES/osprey-MIT)
-- Copied unchanged apart from this header.

hanoi :: Int -> Int -> Int
hanoi 0 acc = acc
hanoi n acc = hanoi (n - 1) (hanoi (n - 1) acc + 1)

main :: IO ()
main = print (hanoi 25 0)
