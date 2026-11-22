-- Origin: Nimblesite/osprey @ 79989f2131, benchmarks/ (vendored by
-- korulang/koru-benchmarks @ f849143, suites/osprey-compute-kernels/reference/cases/fib/fib.hs)
-- Licence: MIT (LICENSES/osprey-MIT)
-- Copied unchanged apart from this header.

-- Naive recursive Fibonacci — exercises raw function-call + recursion overhead.
add :: Int -> Int -> Int
add a b = a + b

sub :: Int -> Int -> Int
sub a b = a - b

fib :: Int -> Int
fib 0 = 0
fib 1 = 1
fib n = add (fib (sub n 1)) (fib (sub n 2))

main :: IO ()
main = print (fib 35)
