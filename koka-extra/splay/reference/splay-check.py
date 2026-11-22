# Origin: written for this repository (nicolas-abril/bend-benchmarks).
# A Python transcription of koka-lang/koka @ b66091b2a5,
# test/perf/sets/splay-trees-fbip.kk (count-splay-trees-fbip) and of the
# input of test/perf/sets/testsuite.kk (rand-list, Wichmann-Hill in float64),
# to check the Bend port's output (Koka is not installed here). The tail calls
# are loops; the trees are tuples (left, here, right), None for Leaf.
# Licence: Apache-2.0 (LICENSES/koka-Apache-2.0, for the program it transcribes).
# Run: python3 splay-check.py 1000000 (prints 95312, in about 7 s).
import sys

def rand_list(n, mx):
    s1, s2, s3 = 19379, 17844, 5912
    l = []
    for _ in range(n):
        s1 = (171 * s1) % 30269
        s2 = (172 * s2) % 30307
        s3 = (170 * s3) % 30323
        r = (s1 / 30269.0 + s2 / 30307.0 + s3 / 30323.0) % 1.0
        l.append(int(float(mx) * r))
    return l[::-1]          # go conses each draw onto the list

ROOT = None                 # zipper: None, ('L', parent, up, right), ('R', parent, up, left)

def splay(c, z):
    e, f, g = c
    while True:
        if z is None:
            return (e, f, g)
        if z[0] == 'L':
            _, h, up, i = z
            if up is None:
                return (e, f, (g, h, i))
            if up[0] == 'R':
                _, d, z2, cc = up
                e, f, g, z = (cc, d, e), f, (g, h, i), z2
            else:
                _, j, z2, k = up
                e, f, g, z = e, f, (g, h, (i, j, k)), z2
        else:
            _, d, up, cc = z
            if up is None:
                return ((cc, d, e), f, g)
            if up[0] == 'R':
                _, b, z2, a = up
                e, f, g, z = ((a, b, cc), d, e), f, g, z2
            else:
                _, h, z2, i = up
                e, f, g, z = (cc, d, e), f, (g, h, i), z2

def splay_(z):
    if z is None:
        return None
    if z[0] == 'L':
        _, b, up, c = z
        return splay((None, b, c), up)
    _, b, up, a = z
    return splay((a, b, None), up)

def insert(v, t):
    z, k, left = ROOT, None, False
    while True:
        if t is None:
            if left and v == k:
                return splay_(z)
            return splay((None, v, None), z)
        a, b, c = t
        if v <= b:
            t, z, k, left = a, ('L', b, z, c), b, True
        else:
            t, z = c, ('R', b, z, a)

def member(v, t):
    z = ROOT
    while True:
        if t is None:
            return False, splay_(z)
        a, b, c = t
        if v <= b:
            if v == b:
                return True, splay((a, b, c), z)
            t, z = a, ('L', b, z, c)
        else:
            t, z = c, ('R', b, z, a)

def main(n):
    t = None
    for x in rand_list(n, 10 * n):
        t = insert(x, t)
    acc = 0
    for i in range(1, n + 1):
        found, t = member(i, t)
        acc += found
    print(acc)

main(int(sys.argv[1]) if len(sys.argv) > 1 else 1000000)
