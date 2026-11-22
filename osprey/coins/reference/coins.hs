-- Origin: Nimblesite/osprey @ 79989f2131, benchmarks/ (vendored by
-- korulang/koru-benchmarks @ f849143, suites/osprey-compute-kernels/reference/cases/coins/coins.hs)
-- Licence: MIT (LICENSES/osprey-MIT)
-- Copied unchanged apart from this header.

coin :: Int -> Int
coin k = case k of
    1 -> 1
    2 -> 5
    3 -> 10
    4 -> 25
    _ -> 50

ways :: Int -> Int -> Int
ways amount kind
    | amount == 0 = 1
    | amount < 0  = 0
    | kind == 0   = 0
    | otherwise   = ways (amount - coin kind) kind + ways amount (kind - 1)

main :: IO ()
main = print (ways 600 5)
