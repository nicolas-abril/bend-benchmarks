# Origin: written for this repository (nicolas-abril/bend-benchmarks).
# A Python transcription of koka-lang/koka @ b66091b2a5,
# test/fip/src/rbtree/rbtree-fip.kk, to check the Bend port's output (Koka is
# not installed here). Trees are tuples (color, left, key, value, right),
# None for Leaf; the zipper is a list of frames, the innermost last.
# Licence: Apache-2.0 (LICENSES/koka-Apache-2.0, for the program it transcribes).
# Run: python3 rbtree-fip-check.py 100000 (prints "total: 1000000"; about a
# minute). With "shape" as a second argument it prints instead, for one tree
# of n keys, the sum over its nodes of key * depth (root depth 1) mod 2^32,
# which depends on the rebalancing.
import sys
R, B = 'R', 'B'

def rebuild(z, t):
    while z:
        f = z.pop()
        if f[0] == 'R':
            _, c, l, k, v = f
            t = (c, l, k, v, t)
        else:
            _, c, k, v, r = f
            t = (c, t, k, v, r)
    return t

def balance(z, t):
    _, l, k, v, r = t
    while True:
        if not z:
            return (B, l, k, v, r)
        f = z.pop()
        if f[1] == B:
            if f[0] == 'R':
                _, _, l1, k1, v1 = f
                return rebuild(z, (B, l1, k1, v1, (R, l, k, v, r)))
            _, _, k1, v1, r1 = f
            return rebuild(z, (B, (R, l, k, v, r), k1, v1, r1))
        if f[0] == 'R':
            _, _, l1, k1, v1 = f
            if not z:
                return (B, l1, k1, v1, (R, l, k, v, r))
            g = z.pop()
            if g[0] == 'R':
                _, _, l2, k2, v2 = g
                l, k, v, r = (B, l2, k2, v2, l1), k1, v1, (B, l, k, v, r)
            else:
                _, _, k2, v2, r2 = g
                l, k, v, r = (B, l1, k1, v1, l), k, v, (B, r, k2, v2, r2)
        else:
            _, _, k1, v1, r1 = f
            if not z:
                return (B, (R, l, k, v, r), k1, v1, r1)
            g = z.pop()
            if g[0] == 'R':
                _, _, l2, k2, v2 = g
                l, k, v, r = (B, l2, k2, v2, l), k, v, (B, r, k1, v1, r1)
            else:
                _, _, k2, v2, r2 = g
                l, k, v, r = (B, l, k, v, r), k1, v1, (B, r1, k2, v2, r2)

def insert(t, k, v):
    z = []
    while True:
        if t is None:
            return balance(z, (B, None, k, v, None))
        c, l, kx, vx, r = t
        if k < kx:
            z.append(('L', c, kx, vx, r)); t = l
        elif k > kx:
            z.append(('R', c, l, kx, vx)); t = r
        else:
            return rebuild(z, (c, l, k, v, r))

def make_tree(n):
    t = None
    for n1 in range(n - 1, -1, -1):
        t = insert(t, n1, n1 % 10 == 0)
    return t

def count(t):
    c, st = 0, [t]
    while st:
        x = st.pop()
        if x is not None:
            c += x[3]; st.append(x[1]); st.append(x[4])
    return c

def shape(t):
    s, st = 0, [(t, 1)]
    while st:
        x, d = st.pop()
        if x is not None:
            s = (s + x[2] * d) % 2**32; st.append((x[1], d + 1)); st.append((x[4], d + 1))
    return s

n = int(sys.argv[1]) if len(sys.argv) > 1 else 100
if len(sys.argv) > 2:
    print("shape:", shape(make_tree(n)))
else:
    print("total: %d" % sum(count(make_tree(n)) for _ in range(10000000 // max(n, 1))))
