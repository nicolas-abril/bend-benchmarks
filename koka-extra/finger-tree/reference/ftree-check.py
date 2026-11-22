# Origin: written for this repository (nicolas-abril/bend-benchmarks).
# A Python transcription of koka-lang/koka @ b66091b2a5,
# test/fip/src/ftree/ftree-std.kk (snoc, uncons, more0, head, iterate, build,
# test), to check the Bend port's output (Koka is not installed here).
# Constructors are tuples tagged by their Koka name; cons, append and glue,
# which the benchmark does not call, are left out.
# Licence: Apache-2.0 (LICENSES/koka-Apache-2.0, for the program it transcribes).
# Run: python3 ftree-check.py 100000 (prints "total: 10000000"; about a minute).
# With "trace" as a second argument it also prints, for the first iteration,
# the sum over the 3n rotations of x * (i + 1) mod 2^32, x the i-th element
# taken off the front (i from 0), as a check of the order.
import sys

EMPTY = ('Empty',)

def head(s):
    if s[0] == 'Unit':
        return s[1]
    return s[1][1]          # More(One/Two/Three(x, ..), _, _)

def snoc(s, x):
    if s[0] == 'Empty':
        return ('Unit', x)
    if s[0] == 'Unit':
        return ('More', ('One', s[1]), EMPTY, ('One', x))
    _, u, q, r = s
    if r[0] == 'One':
        return ('More', u, q, ('Two', r[1], x))
    if r[0] == 'Two':
        return ('More', u, q, ('Three', r[1], r[2], x))
    _, y, z, w = r
    return ('More', u, snoc(q, ('Pair', y, z)), ('Two', w, x))

def more0(q, u):
    if q[0] == 'Empty':
        if u[0] == 'One':
            return ('Unit', u[1])
        if u[0] == 'Two':
            return ('More', ('One', u[1]), EMPTY, ('One', u[2]))
        return ('More', ('One', u[1]), EMPTY, ('Two', u[2], u[3]))
    if q[0] == 'Unit':
        p = q[1]
        if p[0] == 'Pair':
            return ('More', ('Two', p[1], p[2]), EMPTY, u)
        return ('More', ('One', p[1]), ('Unit', ('Pair', p[2], p[3])), u)
    _, f, q1, u1 = q
    p = f[1]
    if f[0] == 'One':
        if p[0] == 'Pair':
            return ('More', ('Two', p[1], p[2]), more0(q1, u1), u)
        return ('More', ('One', p[1]), ('More', ('One', ('Pair', p[2], p[3])), q1, u1), u)
    if f[0] == 'Two':
        y1 = f[2]
        if p[0] == 'Pair':
            return ('More', ('Two', p[1], p[2]), ('More', ('One', y1), q1, u1), u)
        return ('More', ('One', p[1]), ('More', ('Two', ('Pair', p[2], p[3]), y1), q1, u1), u)
    y1, z1 = f[2], f[3]
    if p[0] == 'Pair':
        return ('More', ('Two', p[1], p[2]), ('More', ('Two', y1, z1), q1, u1), u)
    return ('More', ('One', p[1]), ('More', ('Three', ('Pair', p[2], p[3]), y1, z1), q1, u1), u)

def uncons(s):
    if s[0] == 'Unit':
        return s[1], EMPTY
    _, f, q, u = s
    if f[0] == 'Three':
        return f[1], ('More', ('Two', f[2], f[3]), q, u)
    if f[0] == 'Two':
        return f[1], ('More', ('One', f[2]), q, u)
    return f[1], more0(q, u)

def main(n, trace):
    acc = 0
    for it in range(10000000 // max(n, 1)):
        s = EMPTY
        for k in range(n, 0, -1):
            s = snoc(s, k)
        tr = 0
        for i in range(n * 3):
            x, s = uncons(s)
            if trace and it == 0:
                tr = (tr + x * (i + 1)) % 2**32
            s = snoc(s, x)
        if trace and it == 0:
            print("trace:", tr)
        acc = (acc + head(s)) % 2**32
    print("total: %d" % (acc - 2**32 if acc >= 2**31 else acc))

main(int(sys.argv[1]) if len(sys.argv) > 1 else 100, len(sys.argv) > 2)
