# Origin: written for this repository (nicolas-abril/bend-benchmarks).
# A Python transcription of the driver of koka-lang/koka @ b66091b2a5,
# test/bench/koka/binarytrees-fbip.kk, to check the Bend port's output (Koka
# is not installed here). It counts the trees the way Koka's sum-count
# (fold(count + 1, ...): count + 1 trees) and psum-count (eight parts of
# count / 8 and one of count mod 8) make them; a perfect tree of depth d,
# built by make-fbip, has 2^(d + 1) - 1 nodes, which is what checkv counts.
# Licence: Apache-2.0 (LICENSES/koka-Apache-2.0, for the program it transcribes).
# Run: python3 binarytrees-check.py 21
import sys

def check_make(d):
    return 2 ** (d + 1) - 1

def sum_count(count, depth):
    return sum(check_make(depth) for _ in range(count + 1))

def psum_count(count, depth):
    n = 8
    partc, rest = count // n, count % n
    return sum_count(rest, depth) + sum(sum_count(partc, depth) for _ in range(n))

def show(msg, depth, check):
    print(msg + " of depth " + str(depth) + "\t check: " + str(check))

n = int(sys.argv[1]) if len(sys.argv) > 1 else 21
min_depth = 4
max_depth = max(min_depth + 2, n)
show("stretch tree", max_depth + 1, check_make(max_depth + 1))
for d in range(min_depth, max_depth + 1, 2):
    count = 2 ** (max_depth + min_depth - d)
    show(str(count) + "\t trees", d, psum_count(count, d))
show("long lived tree", max_depth, check_make(max_depth))
