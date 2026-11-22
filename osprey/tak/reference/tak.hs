-- Origin: Nimblesite/osprey @ 79989f2131, benchmarks/ (vendored by
-- korulang/koru-benchmarks @ f849143, suites/osprey-compute-kernels/reference/cases/tak/tak.hs)
-- Licence: MIT (LICENSES/osprey-MIT)
-- Copied unchanged apart from this header.

sub :: Int -> Int -> Int
sub a b = a - b

tak :: Int -> Int -> Int -> Int
tak x y z =
  if x > y
    then tak (tak (sub x 1) y z) (tak (sub y 1) z x) (tak (sub z 1) x y)
    else z

main :: IO ()
main = print (tak 32 16 8)
