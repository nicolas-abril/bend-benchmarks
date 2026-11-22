-- Origin: Nimblesite/osprey @ 79989f2131, benchmarks/ (vendored by
-- korulang/koru-benchmarks @ f849143, suites/osprey-compute-kernels/reference/cases/mutual/mutual.hs)
-- Licence: MIT (LICENSES/osprey-MIT)
-- Copied unchanged apart from this header.

isEven :: Int -> Bool
isEven 0 = True
isEven n = isOdd (n - 1)

isOdd :: Int -> Bool
isOdd 0 = False
isOdd n = isEven (n - 1)

step :: Int -> Int -> Int
step acc i = if isEven (i `mod` 1000) then acc + 1 else acc

main :: IO ()
main = print (foldl step 0 [1 .. 129999])
