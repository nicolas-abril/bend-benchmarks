# Origin: written for this repository (nicolas-abril/bend-benchmarks).
# A Bend port of TACLeBench's quicksort (tacle/tacle-bench @ c6a0d73e47,
# bench/kernel/quicksort/quicksort.c and quicksortstdlib.c, MiBench's qsort
# by Matthew R. Guthaus); deviations in tacle/README.md.
# Licence: GPL, as quicksort is (its header, kept in
# tacle/reference/quicksort/quicksort.c, says "GPL" with no version).
#
# quicksort: TACLeBench's two sorts, RUNS times: 681 words (TACLeBench's
# strings, up to 19 chars in 20-byte slots, ordered by its reversed strcmp)
# and 1000 3-D vectors of unsigned ints (ordered by their distance from the
# origin, a float). Both are quicksort.c's own quicksort (median of three
# above 10 elements, a partition loop, a recursive call on one side and a
# loop on the other), one copy per element kind as in the C, swapping
# elements slot by slot. Run k sorts the input rotated by k: word
# (i + k) mod 681 in slot i, vector (i + k) mod 1000 in slot i, copied as
# quicksort_init copies them. The words are an Array<U32> of 681 x 20 chars,
# a char a slot; the vectors an Array<U32> of 1000 x 4 slots (x, y, z, the
# distance's float bits). Prints the run count and a hash of every run's
# sorted words (each one's chars up to its 0) and vectors (x, y, z),
# h = h * 31 + value. RUNS is 8500 times the number of command-line words.

import Base

# a < b as C ints (two's complement in a U32)
def I32.is_lt(+a: U32, +b: U32) -> Bool:
  U32.is_lt(U32.xor(a, 2147483648), U32.xor(b, 2147483648))

def I32.is_gt(+a: U32, +b: U32) -> Bool:
  U32.is_gt(U32.xor(a, 2147483648), U32.xor(b, 2147483648))

# a float from its IEEE bits
def F32.of_bits(u: U32) -> F32:
  U32{w} = u
  F32{w}

# quicksort_swapi: swap es slots from i and j, one at a time (C: bytes)
@unsafe def swapi(+i: U32, +j: U32, +es: U32, a: Array<U32>) -> Array<U32>:
  swapi.c(i, j, es, a[i])

@unsafe def swapi.c(+i: U32, +j: U32, +es: U32, r: Array<U32> & U32) -> Array<U32>:
  (a, +c) = r
  swapi.d(i, j, es, Array.swap(U32, a, j, c))

@unsafe def swapi.d(+i: U32, +j: U32, +es: U32, r: Array<U32> & U32) -> Array<U32>:
  (a, +d) = r
  swapi.next(U32.is_ne((es - 1 : U32), 0), (i + 1 : U32), (j + 1 : U32), (es - 1 : U32), a[i] <- d)

@unsafe def swapi.next(more: Bool, +i: U32, +j: U32, +es: U32, a: Array<U32>) -> Array<U32>:
  match more:
    case True{}:
      swapi(i, j, es, a)
    case False{}:
      a

# quicksort_strcmp: the chars from p1 and p2 up to the first difference or 0
@unsafe def strcmp(+p1: U32, +p2: U32, a: Array<U32>) -> Array<U32> & U32:
  strcmp.c1(p1, p2, a[p1])

@unsafe def strcmp.c1(+p1: U32, +p2: U32, r: Array<U32> & U32) -> Array<U32> & U32:
  (a, +c1) = r
  strcmp.c2(p1, p2, c1, a[p2])

@unsafe def strcmp.c2(+p1: U32, +p2: U32, +c1: U32, r: Array<U32> & U32) -> Array<U32> & U32:
  (a, +c2) = r
  strcmp.at(U32.is_ne(c1, 0) && U32.is_eq(c1, c2), p1, p2, c1, c2, a)

@unsafe def strcmp.at(same: Bool, +p1: U32, +p2: U32, +c1: U32, +c2: U32, a: Array<U32>) -> Array<U32> & U32:
  match same:
    case True{}:
      strcmp((p1 + 1 : U32), (p2 + 1 : U32), a)
    case False{}:
      (a, (c1 - c2 : U32))

def sign3(+lt: Bool, +eq: Bool) -> U32:
  Bool.pick(U32, lt, 1, Bool.pick(U32, eq, 0, 4294967295))

# quicksort_compare_strings: 1 if the word at p1 is less than the one at p2
# (strcmp), 0 if equal, -1 if greater
def s.cmp.at(r: Array<U32> & U32) -> Array<U32> & U32:
  (a, +res) = r
  (a, sign3(I32.is_lt(res, 0), U32.is_eq(res, 0)))

def s.cmp(+p1: U32, +p2: U32, a: Array<U32>) -> Array<U32> & U32:
  s.cmp.at(strcmp(p1, p2, a))

# quicksort_compare_vectors: 1 if the vector at p1 is farther than the one
# at p2, 0 if as far, -1 if nearer
def v.cmp.b2(+b1: U32, r: Array<U32> & U32) -> Array<U32> & U32:
  (a, +b2) = r
  +d1 = F32.of_bits(b1)
  +d2 = F32.of_bits(b2)
  (a, Bool.pick(U32, F32.is_gt(d1, d2), 1, Bool.pick(U32, F32.is_eq(d1, d2), 0, 4294967295)))

def v.cmp.b1(+p2: U32, r: Array<U32> & U32) -> Array<U32> & U32:
  (a, +b1) = r
  v.cmp.b2(b1, a[(p2 + 3 : U32)])

def v.cmp(+p1: U32, +p2: U32, a: Array<U32>) -> Array<U32> & U32:
  v.cmp.b1(p2, a[(p1 + 3 : U32)])

# quicksort_pivot_strs: the median of the elements at 1/6, 1/2 and 5/6
def s.pivot.sel(+lt: Bool, +x: U32, +y: U32, r: Array<U32> & U32) -> Array<U32> & U32:
  (a, +c) = r
  (a, Bool.pick(U32, I32.is_lt(c, 0), x, y))

def s.pivot.ik(lt: Bool, +pi: U32, +pj: U32, +pk: U32, a: Array<U32>) -> Array<U32> & U32:
  match lt:
    case True{}:
      s.pivot.sel(True{}, pj, pk, s.cmp(pj, pk, a))
    case False{}:
      (a, pi)

def s.pivot.ge(lt: Bool, +pi: U32, +pj: U32, +pk: U32, a: Array<U32>) -> Array<U32> & U32:
  match lt:
    case True{}:
      s.pivot.sel(True{}, pi, pk, s.cmp(pi, pk, a))
    case False{}:
      (a, pj)

def s.pivot.ik.at(r: Array<U32> & U32, +pi: U32, +pj: U32, +pk: U32) -> Array<U32> & U32:
  (a, +c) = r
  s.pivot.ik(I32.is_lt(c, 0), pi, pj, pk, a)

def s.pivot.ge.at(r: Array<U32> & U32, +pi: U32, +pj: U32, +pk: U32) -> Array<U32> & U32:
  (a, +c) = r
  s.pivot.ge(I32.is_lt(c, 0), pi, pj, pk, a)

def s.pivot.lt.at(lt: Bool, +pi: U32, +pj: U32, +pk: U32, a: Array<U32>) -> Array<U32> & U32:
  match lt:
    case True{}:
      s.pivot.ik.at(s.cmp(pi, pk, a), pi, pj, pk)
    case False{}:
      s.pivot.ge.at(s.cmp(pj, pk, a), pi, pj, pk)

def s.pivot.lt(r: Array<U32> & U32, +pi: U32, +pj: U32, +pk: U32) -> Array<U32> & U32:
  (a, +c) = r
  s.pivot.lt.at(I32.is_lt(c, 0), pi, pj, pk, a)

def s.pivot(+base: U32, +n: U32, +es: U32, a: Array<U32>) -> Array<U32> & U32:
  +j = (n / 6 * es : U32)
  +pi = (base + j : U32)
  +pj = (pi + j + j : U32)
  +pk = (pj + j + j : U32)
  s.pivot.lt(s.cmp(pi, pj, a), pi, pj, pk)

# do pi += es while (pi < pn && compare(pi, a) < 0)
@unsafe def s.up(+p: U32, +base: U32, +pn: U32, +es: U32, a: Array<U32>) -> Array<U32> & U32:
  s.up.in(U32.is_lt(p, pn), p, base, pn, es, a)

@unsafe def s.up.in(inside: Bool, +p: U32, +base: U32, +pn: U32, +es: U32, a: Array<U32>) -> Array<U32> & U32:
  match inside:
    case True{}:
      s.up.cmp(p, base, pn, es, s.cmp(p, base, a))
    case False{}:
      (a, p)

@unsafe def s.up.cmp(+p: U32, +base: U32, +pn: U32, +es: U32, r: Array<U32> & U32) -> Array<U32> & U32:
  (a, +c) = r
  s.up.at(I32.is_lt(c, 0), p, base, pn, es, a)

@unsafe def s.up.at(go: Bool, +p: U32, +base: U32, +pn: U32, +es: U32, a: Array<U32>) -> Array<U32> & U32:
  match go:
    case True{}:
      s.up((p + es : U32), base, pn, es, a)
    case False{}:
      (a, p)

# do pj -= es while (pj > a && compare(pj, a) > 0)
@unsafe def s.down(+p: U32, +base: U32, +es: U32, a: Array<U32>) -> Array<U32> & U32:
  s.down.in(U32.is_gt(p, base), p, base, es, a)

@unsafe def s.down.in(inside: Bool, +p: U32, +base: U32, +es: U32, a: Array<U32>) -> Array<U32> & U32:
  match inside:
    case True{}:
      s.down.cmp(p, base, es, s.cmp(p, base, a))
    case False{}:
      (a, p)

@unsafe def s.down.cmp(+p: U32, +base: U32, +es: U32, r: Array<U32> & U32) -> Array<U32> & U32:
  (a, +c) = r
  s.down.at(I32.is_gt(c, 0), p, base, es, a)

@unsafe def s.down.at(go: Bool, +p: U32, +base: U32, +es: U32, a: Array<U32>) -> Array<U32> & U32:
  match go:
    case True{}:
      s.down((p - es : U32), base, es, a)
    case False{}:
      (a, p)

# quicksort_str: while (n > 1) { pivot to the front; partition; recurse
# on one side, loop on the other }
@unsafe def s.sort(+base: U32, +n: U32, +es: U32, a: Array<U32>) -> Array<U32>:
  s.sort.go(U32.is_gt(n, 1), base, n, es, a)

@unsafe def s.sort.go(more: Bool, +base: U32, +n: U32, +es: U32, a: Array<U32>) -> Array<U32>:
  match more:
    case True{}:
      s.sort.piv(base, n, es, s.sort.pick(U32.is_gt(n, 10), base, n, es, a))
    case False{}:
      a

def s.sort.pick(big: Bool, +base: U32, +n: U32, +es: U32, a: Array<U32>) -> Array<U32> & U32:
  match big:
    case True{}:
      s.pivot(base, n, es, a)
    case False{}:
      (a, (base + U32.shrn(n, 1n) * es : U32))

@unsafe def s.sort.piv(+base: U32, +n: U32, +es: U32, r: Array<U32> & U32) -> Array<U32>:
  (a, +pi) = r
  +pn = (base + n * es : U32)
  s.part(base, base, pn, pn, n, es, swapi(base, pi, es, a))

# the partition loop (C: while (1))
@unsafe def s.part(+base: U32, +pi: U32, +pj: U32, +pn: U32, +n: U32, +es: U32, a: Array<U32>) -> Array<U32>:
  s.part.up(base, pj, pn, n, es, s.up((pi + es : U32), base, pn, es, a))

@unsafe def s.part.up(+base: U32, +pj: U32, +pn: U32, +n: U32, +es: U32, r: Array<U32> & U32) -> Array<U32>:
  (a, +pi) = r
  s.part.down(base, pi, pn, n, es, s.down((pj - es : U32), base, es, a))

@unsafe def s.part.down(+base: U32, +pi: U32, +pn: U32, +n: U32, +es: U32, r: Array<U32> & U32) -> Array<U32>:
  (a, +pj) = r
  s.part.at(U32.is_lt(pj, pi), base, pi, pj, pn, n, es, a)

@unsafe def s.part.at(done: Bool, +base: U32, +pi: U32, +pj: U32, +pn: U32, +n: U32, +es: U32, a: Array<U32>) -> Array<U32>:
  match done:
    case True{}:
      s.sort.split(base, pj, n, es, swapi(base, pj, es, a))
    case False{}:
      s.part(base, pi, pj, pn, n, es, swapi(pi, pj, es, a))

# j = (pj - a) / es; n = n - j - 1; recurse on the left part when it is the
# larger one, else on the right one, and loop on the other
@unsafe def s.sort.split(+base: U32, +pj: U32, +n: U32, +es: U32, a: Array<U32>) -> Array<U32>:
  +j = ((pj - base) / es : U32)
  s.sort.side(U32.is_ge(j, (n - j - 1 : U32)), base, j, (n - j - 1 : U32), es, a)

@unsafe def s.sort.side(left: Bool, +base: U32, +j: U32, +n: U32, +es: U32, a: Array<U32>) -> Array<U32>:
  match left:
    case True{}:
      s.sort((base + (j + 1) * es : U32), n, es, s.sort(base, j, es, a))
    case False{}:
      s.sort(base, j, es, s.sort((base + (j + 1) * es : U32), n, es, a))

# quicksort_pivot_vecs: the median of the elements at 1/6, 1/2 and 5/6
def v.pivot.sel(+lt: Bool, +x: U32, +y: U32, r: Array<U32> & U32) -> Array<U32> & U32:
  (a, +c) = r
  (a, Bool.pick(U32, I32.is_lt(c, 0), x, y))

def v.pivot.ik(lt: Bool, +pi: U32, +pj: U32, +pk: U32, a: Array<U32>) -> Array<U32> & U32:
  match lt:
    case True{}:
      v.pivot.sel(True{}, pj, pk, v.cmp(pj, pk, a))
    case False{}:
      (a, pi)

def v.pivot.ge(lt: Bool, +pi: U32, +pj: U32, +pk: U32, a: Array<U32>) -> Array<U32> & U32:
  match lt:
    case True{}:
      v.pivot.sel(True{}, pi, pk, v.cmp(pi, pk, a))
    case False{}:
      (a, pj)

def v.pivot.ik.at(r: Array<U32> & U32, +pi: U32, +pj: U32, +pk: U32) -> Array<U32> & U32:
  (a, +c) = r
  v.pivot.ik(I32.is_lt(c, 0), pi, pj, pk, a)

def v.pivot.ge.at(r: Array<U32> & U32, +pi: U32, +pj: U32, +pk: U32) -> Array<U32> & U32:
  (a, +c) = r
  v.pivot.ge(I32.is_lt(c, 0), pi, pj, pk, a)

def v.pivot.lt.at(lt: Bool, +pi: U32, +pj: U32, +pk: U32, a: Array<U32>) -> Array<U32> & U32:
  match lt:
    case True{}:
      v.pivot.ik.at(v.cmp(pi, pk, a), pi, pj, pk)
    case False{}:
      v.pivot.ge.at(v.cmp(pj, pk, a), pi, pj, pk)

def v.pivot.lt(r: Array<U32> & U32, +pi: U32, +pj: U32, +pk: U32) -> Array<U32> & U32:
  (a, +c) = r
  v.pivot.lt.at(I32.is_lt(c, 0), pi, pj, pk, a)

def v.pivot(+base: U32, +n: U32, +es: U32, a: Array<U32>) -> Array<U32> & U32:
  +j = (n / 6 * es : U32)
  +pi = (base + j : U32)
  +pj = (pi + j + j : U32)
  +pk = (pj + j + j : U32)
  v.pivot.lt(v.cmp(pi, pj, a), pi, pj, pk)

# do pi += es while (pi < pn && compare(pi, a) < 0)
@unsafe def v.up(+p: U32, +base: U32, +pn: U32, +es: U32, a: Array<U32>) -> Array<U32> & U32:
  v.up.in(U32.is_lt(p, pn), p, base, pn, es, a)

@unsafe def v.up.in(inside: Bool, +p: U32, +base: U32, +pn: U32, +es: U32, a: Array<U32>) -> Array<U32> & U32:
  match inside:
    case True{}:
      v.up.cmp(p, base, pn, es, v.cmp(p, base, a))
    case False{}:
      (a, p)

@unsafe def v.up.cmp(+p: U32, +base: U32, +pn: U32, +es: U32, r: Array<U32> & U32) -> Array<U32> & U32:
  (a, +c) = r
  v.up.at(I32.is_lt(c, 0), p, base, pn, es, a)

@unsafe def v.up.at(go: Bool, +p: U32, +base: U32, +pn: U32, +es: U32, a: Array<U32>) -> Array<U32> & U32:
  match go:
    case True{}:
      v.up((p + es : U32), base, pn, es, a)
    case False{}:
      (a, p)

# do pj -= es while (pj > a && compare(pj, a) > 0)
@unsafe def v.down(+p: U32, +base: U32, +es: U32, a: Array<U32>) -> Array<U32> & U32:
  v.down.in(U32.is_gt(p, base), p, base, es, a)

@unsafe def v.down.in(inside: Bool, +p: U32, +base: U32, +es: U32, a: Array<U32>) -> Array<U32> & U32:
  match inside:
    case True{}:
      v.down.cmp(p, base, es, v.cmp(p, base, a))
    case False{}:
      (a, p)

@unsafe def v.down.cmp(+p: U32, +base: U32, +es: U32, r: Array<U32> & U32) -> Array<U32> & U32:
  (a, +c) = r
  v.down.at(I32.is_gt(c, 0), p, base, es, a)

@unsafe def v.down.at(go: Bool, +p: U32, +base: U32, +es: U32, a: Array<U32>) -> Array<U32> & U32:
  match go:
    case True{}:
      v.down((p - es : U32), base, es, a)
    case False{}:
      (a, p)

# quicksort_vec: while (n > 1) { pivot to the front; partition; recurse
# on one side, loop on the other }
@unsafe def v.sort(+base: U32, +n: U32, +es: U32, a: Array<U32>) -> Array<U32>:
  v.sort.go(U32.is_gt(n, 1), base, n, es, a)

@unsafe def v.sort.go(more: Bool, +base: U32, +n: U32, +es: U32, a: Array<U32>) -> Array<U32>:
  match more:
    case True{}:
      v.sort.piv(base, n, es, v.sort.pick(U32.is_gt(n, 10), base, n, es, a))
    case False{}:
      a

def v.sort.pick(big: Bool, +base: U32, +n: U32, +es: U32, a: Array<U32>) -> Array<U32> & U32:
  match big:
    case True{}:
      v.pivot(base, n, es, a)
    case False{}:
      (a, (base + U32.shrn(n, 1n) * es : U32))

@unsafe def v.sort.piv(+base: U32, +n: U32, +es: U32, r: Array<U32> & U32) -> Array<U32>:
  (a, +pi) = r
  +pn = (base + n * es : U32)
  v.part(base, base, pn, pn, n, es, swapi(base, pi, es, a))

# the partition loop (C: while (1))
@unsafe def v.part(+base: U32, +pi: U32, +pj: U32, +pn: U32, +n: U32, +es: U32, a: Array<U32>) -> Array<U32>:
  v.part.up(base, pj, pn, n, es, v.up((pi + es : U32), base, pn, es, a))

@unsafe def v.part.up(+base: U32, +pj: U32, +pn: U32, +n: U32, +es: U32, r: Array<U32> & U32) -> Array<U32>:
  (a, +pi) = r
  v.part.down(base, pi, pn, n, es, v.down((pj - es : U32), base, es, a))

@unsafe def v.part.down(+base: U32, +pi: U32, +pn: U32, +n: U32, +es: U32, r: Array<U32> & U32) -> Array<U32>:
  (a, +pj) = r
  v.part.at(U32.is_lt(pj, pi), base, pi, pj, pn, n, es, a)

@unsafe def v.part.at(done: Bool, +base: U32, +pi: U32, +pj: U32, +pn: U32, +n: U32, +es: U32, a: Array<U32>) -> Array<U32>:
  match done:
    case True{}:
      v.sort.split(base, pj, n, es, swapi(base, pj, es, a))
    case False{}:
      v.part(base, pi, pj, pn, n, es, swapi(pi, pj, es, a))

# j = (pj - a) / es; n = n - j - 1; recurse on the left part when it is the
# larger one, else on the right one, and loop on the other
@unsafe def v.sort.split(+base: U32, +pj: U32, +n: U32, +es: U32, a: Array<U32>) -> Array<U32>:
  +j = ((pj - base) / es : U32)
  v.sort.side(U32.is_ge(j, (n - j - 1 : U32)), base, j, (n - j - 1 : U32), es, a)

@unsafe def v.sort.side(left: Bool, +base: U32, +j: U32, +n: U32, +es: U32, a: Array<U32>) -> Array<U32>:
  match left:
    case True{}:
      v.sort((base + (j + 1) * es : U32), n, es, v.sort(base, j, es, a))
    case False{}:
      v.sort(base, j, es, v.sort((base + (j + 1) * es : U32), n, es, a))

# quicksort_init(k)
# -----------------

# word i from input word r: its chars up to and with its 0, at most 19, then
# a 0 in its last slot
@unsafe def wcopy(c: Nat, +d: U32, +s: U32, src: Array<U32>, a: Array<U32>) -> Array<U32> & Array<U32>:
  match c:
    case 0n:
      (src, a)
    case 1n+p:
      wcopy.at(p, d, s, a, src[s])

@unsafe def wcopy.at(p: Nat, +d: U32, +s: U32, a: Array<U32>, r: Array<U32> & U32) -> Array<U32> & Array<U32>:
  (src, +ch) = r
  wcopy.next(p, U32.is_eq(ch, 0), d, s, src, a[d] <- ch)

@unsafe def wcopy.next(p: Nat, stop: Bool, +d: U32, +s: U32, src: Array<U32>, a: Array<U32>) -> Array<U32> & Array<U32>:
  match stop:
    case True{}:
      (src, a)
    case False{}:
      wcopy(p, (d + 1 : U32), (s + 1 : U32), src, a)

@unsafe def winit(c: Nat, +i: U32, +k: U32, src: Array<U32>, a: Array<U32>) -> Array<U32> & Array<U32>:
  match c:
    case 0n:
      (src, a)
    case 1n+p:
      winit.next(p, i, k, wcopy(19n, (i * 20 : U32), ((i + k) % 681 * 20 : U32), src, a))

@unsafe def winit.next(p: Nat, +i: U32, +k: U32, r: Array<U32> & Array<U32>) -> Array<U32> & Array<U32>:
  (src, a) = r
  winit(p, (i + 1 : U32), k, src, a[(i * 20 + 19 : U32)] <- 0)

# vector i from input vector r: x, y, z and the distance
@unsafe def copyn(c: Nat, +d: U32, +s: U32, src: Array<U32>, a: Array<U32>) -> Array<U32> & Array<U32>:
  match c:
    case 0n:
      (src, a)
    case 1n+p:
      copyn.at(p, d, s, a, src[s])

@unsafe def copyn.at(p: Nat, +d: U32, +s: U32, a: Array<U32>, r: Array<U32> & U32) -> Array<U32> & Array<U32>:
  (src, +x) = r
  copyn(p, (d + 1 : U32), (s + 1 : U32), src, a[d] <- x)

@unsafe def vinit(c: Nat, +i: U32, +k: U32, src: Array<U32>, a: Array<U32>) -> Array<U32> & Array<U32>:
  match c:
    case 0n:
      (src, a)
    case 1n+p:
      vinit.next(p, i, k, copyn(4n, (i * 4 : U32), ((i + k) % 1000 * 4 : U32), src, a))

@unsafe def vinit.next(p: Nat, +i: U32, +k: U32, r: Array<U32> & Array<U32>) -> Array<U32> & Array<U32>:
  (src, a) = r
  vinit(p, (i + 1 : U32), k, src, a)

# The hash of a run's output
# --------------------------

@unsafe def hword(c: Nat, +p: U32, +h: U32, a: Array<U32>) -> Array<U32> & U32:
  match c:
    case 0n:
      (a, h)
    case 1n+q:
      hword.at(q, p, h, a[p])

@unsafe def hword.at(q: Nat, +p: U32, +h: U32, r: Array<U32> & U32) -> Array<U32> & U32:
  (a, +ch) = r
  hword.next(q, U32.is_eq(ch, 0), p, (h * 31 + ch : U32), h, a)

@unsafe def hword.next(q: Nat, stop: Bool, +p: U32, +h2: U32, +h: U32, a: Array<U32>) -> Array<U32> & U32:
  match stop:
    case True{}:
      (a, h)
    case False{}:
      hword(q, (p + 1 : U32), h2, a)

@unsafe def hwords(c: Nat, +i: U32, +h: U32, a: Array<U32>) -> Array<U32> & U32:
  match c:
    case 0n:
      (a, h)
    case 1n+p:
      hwords.next(p, i, hword(20n, (i * 20 : U32), h, a))

@unsafe def hwords.next(p: Nat, +i: U32, r: Array<U32> & U32) -> Array<U32> & U32:
  (a, +h) = r
  hwords(p, (i + 1 : U32), h, a)

# h = h * 31 + each of the 3 * 1000 slots x, y, z (not the distance)
@unsafe def hvecs(c: Nat, +p: U32, +h: U32, a: Array<U32>) -> Array<U32> & U32:
  match c:
    case 0n:
      (a, h)
    case 1n+q:
      hvecs.at(q, p, h, a[p])

@unsafe def hvecs.at(q: Nat, +p: U32, +h: U32, r: Array<U32> & U32) -> Array<U32> & U32:
  (a, +x) = r
  hvecs(q, Bool.pick(U32, U32.is_eq(U32.and(p, 3), 2), (p + 2 : U32), (p + 1 : U32)), (h * 31 + x : U32), a)

# The runs
# --------

# one run: quicksort_init(k), quicksort_main, then the hash
@unsafe def run1(+k: U32, +h: U32, wsrc: Array<U32>, vsrc: Array<U32>, ws: Array<U32>, vs: Array<U32>) -> U32 & Array<U32> & Array<U32> & Array<U32> & Array<U32>:
  run1.w(k, h, vsrc, vs, winit(681n, 0, k, wsrc, ws))

@unsafe def run1.w(+k: U32, +h: U32, vsrc: Array<U32>, vs: Array<U32>, r: Array<U32> & Array<U32>) -> U32 & Array<U32> & Array<U32> & Array<U32> & Array<U32>:
  (wsrc, ws) = r
  run1.v(h, wsrc, s.sort(0, 681, 20, ws), vinit(1000n, 0, k, vsrc, vs))

@unsafe def run1.v(+h: U32, wsrc: Array<U32>, ws: Array<U32>, r: Array<U32> & Array<U32>) -> U32 & Array<U32> & Array<U32> & Array<U32> & Array<U32>:
  (vsrc, vs) = r
  run1.hw(wsrc, vsrc, v.sort(0, 1000, 4, vs), hwords(681n, 0, h, ws))

@unsafe def run1.hw(wsrc: Array<U32>, vsrc: Array<U32>, vs: Array<U32>, r: Array<U32> & U32) -> U32 & Array<U32> & Array<U32> & Array<U32> & Array<U32>:
  (ws, +h) = r
  run1.hv(wsrc, vsrc, ws, hvecs(3000n, 0, h, vs))

@unsafe def run1.hv(wsrc: Array<U32>, vsrc: Array<U32>, ws: Array<U32>, r: Array<U32> & U32) -> U32 & Array<U32> & Array<U32> & Array<U32> & Array<U32>:
  (vs, +h) = r
  (h, wsrc, vsrc, ws, vs)

@unsafe def runs(n: Nat, +k: U32, +h: U32, wsrc: Array<U32>, vsrc: Array<U32>, ws: Array<U32>, vs: Array<U32>) -> U32:
  match n:
    case 0n:
      h
    case 1n+p:
      runs.at(p, k, run1(k, h, wsrc, vsrc, ws, vs))

@unsafe def runs.at(p: Nat, +k: U32, r: U32 & Array<U32> & Array<U32> & Array<U32> & Array<U32>) -> U32:
  (+h, wsrc, vsrc, ws, vs) = r
  runs(p, (k + 1 : U32), h, wsrc, vsrc, ws, vs)

# The input (C: quicksort_input_string, quicksort_input_vector)
# -------------------------------------------------------------

# words separated by spaces, into 20-slot rows from row i; the next row
@unsafe def wload(s: String, +i: U32, +j: U32, a: Array<U32>) -> Array<U32> & U32:
  match s:
    case SNil{}:
      (a, i)
    case SCon{+c, t}:
      wload.at(U32.is_eq(Char.to_u32(c), 32), Char.to_u32(c), t, i, j, a)

@unsafe def wload.at(space: Bool, +u: U32, t: String, +i: U32, +j: U32, a: Array<U32>) -> Array<U32> & U32:
  match space:
    case True{}:
      wload(t, (i + 1 : U32), 0, a)
    case False{}:
      wload(t, i, (j + 1 : U32), a[(i * 20 + j : U32)] <- u)

def hex(+c: U32) -> U32:
  Bool.pick(U32, U32.is_le(c, 57), (c - 48 : U32), (c - 87 : U32))

# a number of 8 hex digits
def vload.num(c: Nat, s: String, +v: U32) -> String & U32:
  match c:
    case 0n:
      (s, v)
    case 1n+p:
      match s:
        case SCon{ch, t}:
          vload.num(p, t, (v * 16 + hex(Char.to_u32(ch)) : U32))
        case SNil{}:
          (SNil{}, v)

# C: quicksort_pow(x, 2), which is x * x in TACLeBench's powf
def sq(+x: U32) -> F32:
  +f = U32.to_f32(x)
  F32.mul(f, f)

# C: quicksort_sqrt(pow(x, 2) + pow(y, 2) + pow(z, 2)), the float's bits
def dist(+x: U32, +y: U32, +z: U32) -> U32:
  F32.bits(F32.sqrt(F32.add(F32.add(sq(x), sq(y)), sq(z))))

# x, y, z of vector r into slots 4r .. 4r + 2, its distance into slot 4r + 3
@unsafe def vload(c: Nat, s: String, +r: U32, a: Array<U32>) -> Array<U32>:
  match c:
    case 0n:
      a
    case 1n+p:
      vload.x(p, r, a, vload.num(8n, s, 0))

@unsafe def vload.x(p: Nat, +r: U32, a: Array<U32>, q: String & U32) -> Array<U32>:
  (s, +x) = q
  vload.y(p, r, x, a, vload.num(8n, s, 0))

@unsafe def vload.y(p: Nat, +r: U32, +x: U32, a: Array<U32>, q: String & U32) -> Array<U32>:
  (s, +y) = q
  vload.z(p, r, x, y, a, vload.num(8n, s, 0))

@unsafe def vload.z(p: Nat, +r: U32, +x: U32, +y: U32, a: Array<U32>, q: String & U32) -> Array<U32>:
  (s, +z) = q
  a = a[(r * 4 : U32)] <- x
  a = a[(r * 4 + 1 : U32)] <- y
  a = a[(r * 4 + 2 : U32)] <- z
  vload(p, s, (r + 1 : U32), a[(r * 4 + 3 : U32)] <- dist(x, y, z))

def words0() -> String:
  "Kurt Vonneguts Commencement Address at MIT Ladies and gentlemen of the class of 97 Wear sunscreen If I could offer you only one tip for the future sunscreen would be it The longterm benefits of sunscreen have been proved by scientists whereas the rest of my advice has no basis more reliable than my own "

def words1() -> String:
  "meandering experience I will dispense this advice now Enjoy the power and beauty of your youth Oh never mind You will not understand the power and beauty of your youth until theyve faded But trust me in 20 years youll look back at photos of yourself and recall in a way you cant grasp now how much possibility "

def words2() -> String:
  "lay before you and how fabulous you really looked You are not as fat as you imagine Dont worry about the future Or worry but know that worrying is as effective as trying to solve an algebra equation by chewing bubble gum The real troubles in your life are apt to be things that never crossed your worried "

def words3() -> String:
  "mind the kind that blindside you at 4 pm on some idle Tuesday Do one thing every day that scares you Sing Dont be reckless with other peoples hearts Dont put up with people who are reckless with yours Floss Dont waste your time on jealousy Sometimes youre ahead sometimes youre behind The race is long "

def words4() -> String:
  "and in the end its only with yourself Remember compliments you receive Forget the insults If you succeed in doing this tell me how Keep your old love letters Throw away your old bank statements Stretch Dont feel guilty if you dont know what you want to do with your life The most interesting people I know "

def words5() -> String:
  "didnt know at 22 what they wanted to do with their lives Some of the most interesting 40yearolds I know still dont Get plenty of calcium Be kind to your knees Youll miss them when theyre gone Maybe youll marry maybe you wont Maybe youll have children maybe you wont Maybe youll divorce at 40 maybe youll "

def words6() -> String:
  "dance the funky chicken on your 75th wedding anniversary Whatever you do dont congratulate yourself too much or berate yourself either Your choices are half chance So are everybody elses Enjoy your body Use it every way you can Dont be afraid of it or of what other people think of it Its the greatest "

def words7() -> String:
  "instrument youll ever own Dance even if you have nowhere to do it but your living room Read the directions even if you dont follow them Do not read beauty magazines They will only make you feel ugly Get to know your parents You never know when theyll be gone for good Be nice to your siblings Theyre your "

def words8() -> String:
  "best link to your past and the people most likely to stick with you in the future Understand that friends come and go but with a precious few you should hold on Work hard to bridge the gaps in geography and lifestyle because the older you get the more you need the people who knew you when you were young "

def words9() -> String:
  "Live in New York City once but leave before it makes you hard Live in Northern California once but leave before it makes you soft Travel Accept certain inalienable truths Prices will rise Politicians will philander You too will get old And when you do youll fantasize that when you were young prices were "

def words10() -> String:
  "reasonable politicians were noble and children respected their elders Respect your elders Dont expect anyone else to support you Maybe you have a trust fund Maybe youll have a wealthy spouse But you never know when either one might run out Dont mess too much with your hair or by the time youre 40 it will "

def words11() -> String:
  "look 85 Be careful whose advice you buy but be patient with those who supply it Advice is a form of nostalgia Dispensing it is a way of fishing the past from the disposal wiping it off painting over the ugly parts and recycling it for more than its worth But trust me on the sunscreen "

def words.w1(r: Array<U32> & U32) -> Array<U32> & U32:
  (a, +i) = r
  wload(words1(), i, 0, a)

def words.w2(r: Array<U32> & U32) -> Array<U32> & U32:
  (a, +i) = r
  wload(words2(), i, 0, a)

def words.w3(r: Array<U32> & U32) -> Array<U32> & U32:
  (a, +i) = r
  wload(words3(), i, 0, a)

def words.w4(r: Array<U32> & U32) -> Array<U32> & U32:
  (a, +i) = r
  wload(words4(), i, 0, a)

def words.w5(r: Array<U32> & U32) -> Array<U32> & U32:
  (a, +i) = r
  wload(words5(), i, 0, a)

def words.w6(r: Array<U32> & U32) -> Array<U32> & U32:
  (a, +i) = r
  wload(words6(), i, 0, a)

def words.w7(r: Array<U32> & U32) -> Array<U32> & U32:
  (a, +i) = r
  wload(words7(), i, 0, a)

def words.w8(r: Array<U32> & U32) -> Array<U32> & U32:
  (a, +i) = r
  wload(words8(), i, 0, a)

def words.w9(r: Array<U32> & U32) -> Array<U32> & U32:
  (a, +i) = r
  wload(words9(), i, 0, a)

def words.w10(r: Array<U32> & U32) -> Array<U32> & U32:
  (a, +i) = r
  wload(words10(), i, 0, a)

def words.w11(r: Array<U32> & U32) -> Array<U32> & U32:
  (a, +i) = r
  wload(words11(), i, 0, a)

def words.fin(r: Array<U32> & U32) -> Array<U32>:
  (a, _) = r
  a

def words(a: Array<U32>) -> Array<U32>:
  words.fin(words.w11(words.w10(words.w9(words.w8(words.w7(words.w6(words.w5(words.w4(words.w3(words.w2(words.w1(wload(words0(), 0, 0, a)))))))))))))

def vecs0() -> String:
  "643c9869327b23c66b8b456719495cff74b0dc5166334873238e1f29625558ec2ae8944a507ed7ab3d1b58ba46e87ccd79e2a9e341b71efb2eb141f25bd062c2515f007c7545e1460216231b4db127f81220085466ef438d1190cde71f16e9e8109cf92e3352255a140e0f761befd79f7fdcc2330ded72634e6afb666b68079a41a7c4c9431bd7b7519b500d25e45d32257130a37c83e4583f2dba31628c895d436c612562bbd95a2443a858721da317333ab10575a2a8d46763845e2d1d5ae94353d0cd79838cb208edbdab54e49eb4189a769b0b03e0c60836c40e2ca8861171f32454081386413a95f87402901d82737b8ddc7c3dbd3d1e7ff5214516dde922221a706ceaf087419ac241614fd4a13006c83e05072367440badfc5577f8e17724c67e77465f013804823e5e884adc2463b9ea5c482a97580bd78f2d51779651ead36b70a64e2a3855585c153ea4381d4ed43b2a487cb06a2342ec57e4ccaf2cd89a32725a06fb542289ec4b588f547a6d8d3c7644a45c38437fdb6de91b18579478fe684a481a32fff902"

def vecs1() -> String:
  "1ba026fa3dc240fb749abb4312e685fb75c6c33a79a1deaa374a3fe6520eedd170c6a529649bb77c23f9c13c4f4ef0051cf10fd839386575275ac79447398c89235ba861180115be741226bb15b5af5c354fe9f93f6ab60f10233c990d34b6a877ae35eb7e0c57b1615740955ff87e05310c50b3579be4f11dbabf0025a70bf72f305def1381823a1f48eaa14ad084e96590700b100f8fca5db70ae5098a31485f5e7fd015014acb42c296bd06b94764799d0247661e3f1e1eba5d23168e121f7bd3ee7b540a471c5dc79ea80bf72b14613efdc551d9c5640a0382c542963e5a11447b733b0fd3791a32234b08f2b15e60b6df704962813b68eb2f637fffca111433062406a5ee64100f59dc71ea11091a27709e6f6dd9ac06eb5bd47fb7e0aa7627211000885e1b094211f214e17e331716703b4c04a8af68ebc55074de0ee33222e7cd4a2ac31546b7d4472df6d6480cc1016f57fc4fbb39ee015c26f324ba60ef011943f184227055a5f549da307d7f01579b0488ac1a50801ee15fb8370b7672bd236aa78f7f5fb8011c"

def vecs2() -> String:
  "7d5e18f86a5f70296fc75af87de6771373a1821b5f3534a414fce74e3fa62aca555c55b509daf63271c912986a3dd3e85092ca791fbfe8e053299938288f1a3459adea3d1d545c4d097e1b4e1d9f6e5f2a155dbc53584bcb1ca0c5fa5108827723d86aac7c58fd05415e286c0e7ffa2b5c10fe2145e6d48678df6a554bd8591a3c5991aa6c80ec702b0d8dbe39b7aaa22c27173b0069e373379e21b51df029d36aa7b75c4c9b09043db012b33dd150945675ff36175dfcf05b25ace22708c9af34fd6b4f053b0a9e4f97e3e4519e314956438d155915ff324df72e4e17a1b5822c6e4afd2a082c705d888a085046b5a975e0858a19e21bb25ec6afd420ee13485399c65457a61a292157f6bc0b37e80a4427069a0bffae1857d2f10e704e1dd549d0feac2e48f0440e3e47a824f6ab8e5551b9f34bee5a5b2a31b62d24e99dd7634c574c007543427dff9d091849c29b1816f8c42a6de80669e7f3e5759f82cd7ab49daf37df22330f819e7f597b4d8461e74ea3631b64d4312167ad57c7d42d6e534cde75486e4778b5e776"

def vecs3() -> String:
  "46263dec65968c1c1a0dde32746f2e3073d4d3c4260d8c4a49c0e8233fc32e206fde8af66eaa85fb230f856c14d536856caa23043b5948073f06ecb217180b0b25413bec3f7c2ff411cca8ba5d205e20579328b96b47f63e3f07acc34d32ab861c695dec16cf80f15cb44a0511b1cc330f8568673fcfaed977485850299346992e22fbb76b1d2c144fa0d2e3744939a32ae05a343f7f5dd968b867d34defdfa05454945e32794ff7094927a8135b81102123d5f22e8a639452d7b1050dcdf8f60baac1b42a6ad9be24e604014ab26e78779d854436b2acbc6181ef695451cf4921faa2fa710757d014217e233e6400e61a9a9e69424479da5015cd1a6a3b714c368db37e475e256a29bacf251f461b51327b517e7e0f638451bf6b485d5babb3116ae49472e3413a2b4b8b536442959900b13a313494b2fb0ead6f5725973e32631f1690064af49b5c49eaee6ec9d8445a9cc3e57e448de9397c46bc6ebe42083ca88ecf1afe36253102bbe20cbe5be90c058df567906f60541c815326a02c5e06d68ab20697d2d210db9daa"

def vecs4() -> String:
  "5895f5fa63f37e853a966cd04b7937350f3f09d838a5d0544c2a716643d3bcd44a10b4e871c1af9826f2d3642e534a824e0b9a8715bcaba83d00b9d94c5028704f38f265434bae7508f8b73f6a37288a1de8725a15b71329763cb6800ca6b46269d3947c1cdce2de3da97044706b674e2db880892539dfa5545ee5d3684eed592c106a57639defac20f4bdad04a660512771ac806b057295501f97864e647fe41958bd171c4a08ec64212b8c565976f10e0bb885335a1df119a525665c17530c1d91467c378d97c028677b7c13cdfcfc44344c22316032bb30aadfda01ddbc66471745e45e63606327179c0b30eada6146b24dbc53280662215641af67a70b6957ce66b475b5278352ac7dff27edfe3a5953172f6c053b164438072700c4c3af425eb2075243bfac4f2943935c03d76d2e5b12b8334a6f1f13916f2d56c28e3466a48d1157c5bb4f0822c0ef0435d38d59a377b64f3a06d41803d08900bb13c10024e13548aeb06353e31a24217b22e4271210c72bb180d817304a676dc45e83539f7f1270836196556b69ed"

def vecs5() -> String:
  "17d78639714825452817e7ec6a1b45e5407168d8141d23021876589d73bbd7f8567bd50a6f38e6d15a606509327fac77775ba7c15e96389646111ba54695ae95769a091f1dd6d6f446ba8fca3f48b982777a4eaa6835b2ae665aca497835626c7f65fd16541f28cd4c187c906fe95eac298a92ba77c9fd68613183f251a27aa64b697c7a21a2ecca65bf9da8634102b4155ec4c23c3b72b24d5c48996fbf29cb6ebb1f2a65d2a1374e55626134cc3acf550b880844ef6b8052a311c34c672fc9043825034a1d606e12fcde5e6a92ef4c4252c2da59b76e283eb218190e6b3f6a41ed20d7683caad306353cd241531ded39df2579519eb94c313c7c991f9ec32234dfbc00126e008b5bda35d4023c049a3410ed564a9554fe680ea5d1496fb2187f618fcd3d1a2dd9392edbe45204a19109815da307843e451c2201ff1c7e3c014c73a9c65e74c4d97635aa2a50abcec96ce004433822cb013b3ebe15731541157975e8ee79f0d62f44b3fa612ab26587622d81027993b6623d2066131c0ca67c7bcfbafc713153693bab699e"

def vecs6() -> String:
  "63de60cd3aa1058117859f7220f88ea673cfe165621af4712a79ec497b541fab617c843e46f8284b47c7c971338125cf3d2dd2751873983a4fa327ce75509d7653b2564f2e17eca76ec686644da32c7e1af7f0ea1978ebeb2fd0ad810e0d31ff569951fe4bdd53fd52c12c6147caa5670788bd9b4c54e2c3026baae91f0e5d0d48249dbf763b8c4e0129517e2c02fe8c718fabf962a5d5bd4cfb8d323957756a1626fb8c7775797c51cb0da465ca235b3e6da1c7257d63f413e210027b9b743c732090722eda00ed70ec11b222f13df33ce732ec5fb298166ece91f00fa85f4d792b840176574f8b5bfd42104fc4d6001565ac992421dfcf178f7b67168efe175024de5b19fb26507934d3d41d206b8e1036b29f0f5bcf611495e50a01c65e987525f2bc530386d13b1dd403090802be4e9efb0d0ce8e1a737e203ab3f8b0cbf3266459b74c936981f3da4d52586d60e047195e5186928d648781401606ed7f6682dfed63746a5f20490b7c57fbd7a3e2d9df57d54b5962119b8a08e4303a21671d601af29ef532d5992a02e"

def vecs7() -> String:
  "066be6b92bb5b1c652c77402596f6d8a66d385c962234363280e689773bc67705749361f679975562622ad0c605138de06d71a2b4ba9831a18333c891f4043011421971b0cfc7321076e41d84b683d0d116e0907072bbc167906328b71dce0fd20e45ca43c09d4a1766d98c24ad3afd2159c74cf4b232ee3768961986863e8d23cf930925d5ce7614a872c354365174b51194ed121d062551cd484d5773bfbdd02219b3344e2ed6c42e57ef71a54d7bc2c7c62c25707161327514ade33537ced226f532038bf53e55293bfef1b7585ab2a9c34e25a0201c7577f5a4d2109cda4612dbddd6d1bcf1c6c2cfc8802121a81557fb7ee29262d1a4ce5ca532006e4246c8b4466436f2beb41d74679095fc93b20cc134c43f8e1ac4e42b6a871e5621e5e4db9687abf196a69215dfb059f04462e1296582c06dcf33e5e582b00a65647030df30668fa8d0d5aa8580e257d46260a045ab23bd615eb40f2cbd27631573a3de8306c1872261f1f5784540acdfac0058df53b0be2c8ba4e3d26ab5b0dad2a154291f66f0939f87b14914e"

def vecs8() -> String:
  "6385489e60ee9c163cebd7c75e4462084a0ffa1100e4b9730c56f8607616d7045f3272db0cfd4ea77924ca0a64d1772267a5a6b51ea21031232fcf4d237bbca05f94dc030c2a5c5b6163ed0d78070222162eb70d6c31e7cd7d94f75d0c600e473a6f0e7858a2a4872bb7929b2978487053b735d5379a5b560a66e48610a30d9c4cdced4c5476de981187c70f306235ea4a8db59c70ba39eb0ea697f243b27fa7558bb10d1afd905362548fd878bb805a27fadefa41e96bdb04e5dcb50fa085b039f06dfd1b1493c2331c42503785655a2774a20914802f5d102809e2532c34a500b2172a63df3fb70ac68ffb3b2125a374824d5457a37d4764996e13060a14630805b3316f00529a76c44e4e16ac4b23437731324c4fff5b31a9db760e04e6ce450b7fb659a4ba7151b7667549f15c6b69454021340bf64d6505f02e1c61827175f562280c7a923730e1b1cf2fe5d0255fa6c6dc3193c8f9676b35806a6d56d76cb4ee9c77933f624210d41e514e5cb05b727f194a16874f404eaf4a4ff4cc6d60c2d27303c5e07c55fee0d1"

def vecs9() -> String:
  "126cade911cac74a4cc32f1f6c11685a63822dc019132e7b5556a87b178e240d5e1eae3171b82aed0d83863628100a9c2299dcbc3d69565b0d15faca542da5b524d48bdb19908d0240e294521c67cb3d793753de1230f10277da4a5763a4aab6527fa04c47cf16c425b57ed4564580c81dcdf7956fcc0624681048126a9126b5508ed8974b9275d203a4553062fb8680632099e061c303614f0ceedb70a4201609d30dfd246397562e0d767116e908c8161bc24352e2024d307995ca38b59eff6f49cd8a29b0e9a80ce344b5672417e10d55945e4dc5d9072ef32ea6330b13335ff6ca094cc1263b22d7195732766a5537524cf07365f1ee08bbeb1d3af6a2205661786e70cc332f1cb9a581256e67493c5ea902268cb37f49d1fea01f7f42e23d75bc475fedc0e3102362f86def521118a35fe33e30d96917a03bb92586a4981112dbb624f5d018734c7d9f005ca9415800e34b534347a86780c1227ad7fca205b9b1fd1673efc86e3dee900e759d1a63351604449f66fe7f41d0491a8762f46a0dce483ba0794b557e0515"

def vecs10() -> String:
  "33dfcce85b1fbc2d7237aa9613cd8dcb6b431f2518c45e152c70edae2973f88f563a1a5c51f792463a86d44544296c6d45440fe53ae37d865bc9a8271887578d22643ea900bf783f1e41098a38d82e7158c05b8a2cb6a6a41c0d44755398582c2bf876ee3694a76a41d646bc6798f0390c12ac7f0675adba42b8ac677e4a571570837c022dfbcb8c170eb52b246348ea576fc41b6d48cf873830d6b611f6986131723bf564a1c4644cda15e70d3be41c369956ab6f3e54900dfb5c5b7bdd66902816830266bbb7e51464be1e4423c7773a54101132a5c7a87ab86ee17c2a56cd5f5c6e4d06cb1b6002a004870b54e53b051572767323808a72edd5741c2427a11786c97435a681db096cf7284fb7a02a63a24d683adf331d3459648f3b121183481b17396af2bb3a4d08a9e45616739466d021ca19e2bfcc3cd22b797b34dfe80921145c77263b8a2ddaa7913137975e735092570d3715de755b5ed675f096df188bfb197013cdb7691417690b79d08d76dee918009ae0dd412052697bf45b8e5052810824c29fd11818832f"

def vecs11() -> String:
  "04abe5975fd4b15421857a576f9ea0d12cdd5b395c64ad75566ec29b46c01b05247fc4ae51a3a2844fe12f617a9638437f7e4a150118c6c0376863bc0cb55ff3767425962e8e9f4725415b0c6687f34d21df319e30bb2b995d66dc6517cfc87d71db7e02595b37f300e3dfe6169e1dd37173bb22017ec0c47672cf2812f9357a51d141cc23502a616f5de2ef567d27636a10456613dda79d461bc83439f174c70e73dfe01c8a8acf3b0a3b8745dc439d6e2e2d53317e611d746ae2e46dac77681806546b164a14827a61d75b756d30d02e19dd001fa332674ec868c42efdbce6505e5e01403c23e6307c7daa4239dc0353355960024dbf7658d7f9d742933c4f58cae6d94f4ac8ff5670e3ed1ee6af0d729af36064e4c3cd3b7139dd5cab38c62ac1076a299f6730169cad8d1f2bea4e174bde9951a6e9153575fed111adb5f403254a32638fdbd13150e85c1b2b9e9d128d98b701af465d1098cf6e430a166243e922605f6138324557d5d81cc11c371f9d5c181e22bcb26c0be53672d2b5793d096bbf5ea6d8963565f1c8"

def vecs12() -> String:
  "787aa59c3b52115c0bd6d5b5221a0ccd51eebeea70bb99833965eb662395a7ff1b7ca0ed4b13a15a26baf2313aa88b3c7c6489b641e690cf701e8a0d7e13d013527f603d53ae65de41fcf27431e0986f663bfe955ebe0eab517df487294614f74ac9f3e24450aa006e9dead02970cc7879b69bc90cc0a78264c2ddd5058d717e49ca134136b19cbf76490b014244b8de5a4744be11c5abef645ec5ab010236ef4c6e372b1dc4b11142e8c7be3c8cc13868d8526b156827fb103b2716653cdc224748c06a767725ab6350ac3518c6b4f21fbd3aa3254d9ea95d175ef20e5b2573040bad5556cdfabb1b1bccf54ed5a1375c5b6c3a64e5e03678466daf52a4773b272a99145d094b84646a232a0b895ebf13bae84330d85a55294e0fd06e022d016d651b8d1226623c6f0463f17da042a377633e5e31ed2baf7417684f5ab3ea93475553ab13d4a2f20001893d0e9e1415222fc865040d36922764c9073d4b955a52e2d7c9047c27fa223175904b2945785b4a22b5495c0ea5283290fd37a58eef54e56d643bed79400a4a062b"

def vecs13() -> String:
  "7e337d3529efa6426eb429551059df7118f40a331f8c83ab07bd1dcf4ae135e20cf19f38627108621236898d0a91e1dc6272919f20d49da37ea94a2b667fc831483966aa127ded1d39629ffa4cb58ea434adb582048be57327ffb15a71f94adc2cbe76705fa54049142ac06c68abefb069ef46745d86cf11129b95f258a36fca326c3c762b8fa025782ff375309fb9ab7670d608052192ad40f9991c08a75f950fb3748948b6b6eb297bfd380e5cbeb42b27bf4d71b563e320daabd10d9a50ed3e6af28755886153741a191e666aa3e14781ac2f2d7cb919460fe42b5bac6c9c32089e8c2fff2a9f39333bad5ec714fc08a29a696b9f7823477304ac00d28dde1c3f31ce5a0e9a9f05f4208c5d38caea059e3ac415a7951525ef81d57c0f10cc240453ca5117412304b6706244deff9b5eb192102e326d9a1a6760ef52cbab2e1fe7d17d61e90d1e004864475e52c4053d9579ba325102d344bd67e676c8b568111817cf0acd4c1162682d8b588b1c7c3acc76b17ea75f5a3299b71b436f111a5be02a443837f1df44419ef9"

def vecs14() -> String:
  "01cfac1a344702ac4a35bf8552e6ed3d38fd730e5fdd549a31987f4d672fe0a803e1a86404642a7b0717b22648c0a80004ac8ec3656a762b632808ef36fd91962a27de114511160d4815a96634f52a2302a68fc820a0c5e26fc1a0d4796f4530533a7cfd3330b1ee5bd772bb0b726edc777250e75a7ed2153fb9718841a8106c365efc5a78b6e49621856507382ea8745fe6c53f25670d6b0b1595b166fe77656e27b56b3cae14fe4c68ed90514fbe5a41123f797690cba11660d46845bece3c2b85f5c4190764307cbc5fd31b4796981276a96044d209394e7848876e4e1c1b6572cf1b45ea996e48ccee3138ad4c180792a9db7f2bea8b441fbaf429180ee2375a92ff03d92c7d4e7f1c4d427028b07c9011133ca6d1b97f1e3dae5c76d6520df6901340307d2743754db72457647b05ef4b640fde3b473d5ec8ab02abab37066f06e94fd5720b477db47031f4fcad3e238e272cf0838b4d3c934606f07c58659dcfa31bb4dbcd061c66e329bd8a97619f753b3d76f9e22d96b71469321f167fe722922a26c828124a2df8"

def vecs15() -> String:
  "7f056040069d9e7a60c94a463f35dd674a12ec321d701bff452528cb59f127792b66ac1247d0d40260602e624fbe108e0f4e887212552b100d1cd9393c3f0bfd5f91be565cf24b4521dcdba07b469a231b15d96c4b9a66385ce60f5e220655c479311d4c46182e752822bca72357e57458625c6d6599b68929f583ef392ba6b36580d91b74087021569bc2b26486395b4df9979a02026ec523bc16c22e59c5fd51c07f5368e13f8e40aef10d5edd588c30b213902040af633bcfa3d140009c031b87498656e57d3d7c3fa800786d58e478ebd3011e1c83a13e858759210e8fa869b6e9d916e7e3c706a8463162e8072550138a7a6c291f4c063fec9a26af4d2d50af58a73035708928b1bbf2746b6f6a243de0aa7a723b455d4caef872377844594f93d10dfec28820913e41151f37a34dff5e8b61402f4e6c04b4e04a3f068c0180deb164f087e2685b8a2d1d08283705ff178a521274061575811c0ca75dbc34fa7b2b53fb087578d07d083b3a67c56ae2ec3c497fd5b06b6fd84e3af676b73deb451a0fadb8f861a5c3e4"

def vecs16() -> String:
  "1b37f41201e5313d0a577fd62936b69a22766f7e04c9bb1b7736152603b69ecd5e194eec41751bb205377d7e7338868f29d0a5df223fa5b65f3d3b707be319e537b526d2442dc35230dd95100bb02f474a2cdadc6c17fcd676931b8456d438985787d5243189923b4fa4b5a167358e1d132f561f19248b51691abf5a1d86d5f5570fd06b0b912ed8225091107247c47d0f47cda50069dffc1b7e7b17147f4b2473a2668c12b4903d36bef0da52dfa1fc5429abef6e7417ac170d654e7dfa51ce7a2446f3613a402a79dd6bb370b76277380e78c32abb00c42240f4b207b32e6416d2fd9a35704ad120d7b9b56e5ad2be52f720c677e78a20559060db7547b1d66a2f4e9d3eab203575b191d305adc9b44a3c4f0e6953f85f186259f259841cb33c339a5b6c8c05e16e0367d75340ffa96a8657b024c258b1347b3fd36463c3631336705d6c89b8960f1ec4270d5ab751743ce6fa25f1c1c17e1219c81514a0af144c948020530e7b0cfc2acf69dcf55b55c3594c772b796c2888159128ba7a137cd9432172c4649f1e022be9"

def vecs17() -> String:
  "153b9d134c48815213b3bdbc01c7a2f43a4be92a7d07b61b6c4dfaa45f0e41db393b507650b1be087244b2390c7c501f5fd0822f7f9f698a40f78ff305c243f17db183522d8148891a0ed8711e0491cd21be2f8403ebcdcc73c7eb1a36d2d0332c73e35d1c82652d43cefb031f3847fc3a8491163afa746f6b80c94f4e384ed337d3b79025ccb2794b4004ee4d0f54a304daf454047b55654ed6f798771fa68d10f7a5843b24f23c76bf101751ef35770bd6b0447470936a7f707e016ba7327412752537212ead8571697665063d105158017db80b784ed622bf757e1bd078bb0f641ca25d44069556caed2b3bd800002b7c55680e9ea4bb5b1047fc76bc5a565badf95f4691114b7b37afbb2a84f0f76c5dc3c40c2f554065a9e3337138b8195e1e8ab77180937868585ea65d8f08b85d27c5ec5f176ebe7ebdb63d4e913c515388022856bf33f65a098b2765fd275f728facb1696da7c96c3a37b1495a99dc2545a7c90ef9ad2f57f93e980055efc66c3db3c433a737f746e7011117ba092c5e2c28ee3344c4d60e766383"

def vecs18() -> String:
  "43d60c21247d7cef09ae133e35569f990cd5db9515dd687e127e65856bed4a5373fbf336610fa1d63f754c7b518afbee3b192cfd257273db5048b22c2486d4c711acab8c2707e62249cc7c9020a658bb199792d34a226c560ce40c8062f22cb011096d68249e15ac3aeb6b48444e323e3314792f6e92a33f68cbaf2d3cc28c6e4cbecc2d75a18ac2529ff4ec1094d84e618ed516469be82245eb77e8210421911826e4115869dd6d4676956c686f963d39797f44582340f80f777c5f7492ac4178c999b4290f0f321919810805ada6340c013be262e5fd992a4bbbe046eca72a2d0869ef5d603510357f4a693e11d7571a22c17e023e1696026009956cc2b66a12d2eee56b2bb8c2335e9e8d58be66cd60cd43854b85829e3128443a425c189b33f518db6aa1c37e63603a2c436c953a5f346fc029d6cf996c7ba46c784df0c801fa1091787ce04f5b33ee617ac3aa453f698779083c58510071507974e8d1e3464e2fa82abd0c5a7726e87948ae393e081d416a09f9d75e33d9f200224002e862b83e2b14a735850f02b952"

def vecs19() -> String:
  "13e0826657034e20426157df7e8245e43a63884d0de6da7d5db6b5a4643a57e641dbf3585604a66d6634687705488892313894ce60f812bd71c42cff3974ed1f616963366a410d4e7fc31cc80c266f9029aa94c7487156061443b0fa1e9366aa7c4b48063683b3e215ba4f2410f27d8c45866d351fb4268267f5cbac07e7c514026c64ae225953f915ce9f92164ce7140693abdf57aa92ea14cf2cf86cc814575cf31b7d7285e29d4dc027144eb7487c488a890a2f298a4a38f855ca79c31dd83b4ff9db62a2ea9133380af84f93aad50136513c32fb27c006175eb816f0a0607b6c7dc64b9dcbed36a4c6e277b7c5cc5385910139112b9008aa4358695430934f5e12a470a00f0540fec37e642d3f9d12f962fe1df1defb56b3223a198d0ede6ca927771f3dab440655233525a17d411900c91c54154a49084467d24c38d414033ed493097ab90e7f33fbd43e8ece6e206b596e7aa0799a0e2279445710205172583f671439d7fc10214be17b0282bf5fd7a3e95f7f5e866ba291c4335d34ea43ac9e237e9bf4c31cb1657e"

def vecs20() -> String:
  "1a5fc05d182903a15db028fc399d6ba11e7e26d67ba207f7529e34bd7293711f684b2f6e1ed708d275d245b20decacaf1e0b04a6346114211631148118ab7e4142838d651fabcd900b03bda856bd6561401726fe060640673695094a1727474f71a8d22c69f23e34274893317044c6ef06a3a3b206c7f1b7086dca906453ccae4a748fda26ebf1665ff5d4a564d45037197f6285484104131e71bbd80f51a837562db0c2710ff09543b2bc586c5ec5440fe6f967063649bd0c0a92d42df1fe0e5cf3af1e4c21b9d2469d7c4f1388b8686349012251a139f77d7af69d0a91945357a77a5e041e9a4f1159860a49504c8a687266fe5bce15e43995137948683ba340a2661b4202de0910a93fb75f1421f368eecf6f66d6f07950241288026e31f45335b5bd600b0bf011bfda2c5f4048910dfd09fe557296842b620264549a864d5ba8e0420eab0386263bc044389c8f60193c97d97de33aa24c2547c92a961de34733872d49a03e66066433c700c89aa64dbed8b5470699e242cb78b036313fb3261abbd52bba481f7e997b57"

def vecs21() -> String:
  "763ece5d2e287a140f42bb0e5649da4d3fe854407619ab876446e44b155aeac4494f614538e16a987103cb06288fa9d65f1d2adc29a05a6753f1ac3a5d00657f75c5a230629cafc02433ecac3f65e0967bd9479924fc87520d24b94b266f657c67c800024355f8ff2cd399431382482241ef745673da332541aac23651322f6419f4eefa01931676474bdaeb1033bd5816ee013a109b3c30667d97a507f1cc41392ae6074ac47bf1319226a80d1c924103a5e6892757c8d86fb9420262c3116666bda96e6b92899b3fc376e573e262b91201ef1863f7639137385bb83ed5885b08f3eae37927d00e32afbb8170bbeae64a59ff724ca4aa7b043e330811a5da5e5cd867d345e8f53e2241168e4355ff79477c0bb45b6bfc950e1a7b6a5e6a0cee68888ed711c061f3665bd92f5841d0d97483735917edffd743d45a743446ea3e3f45c8af55d6498c183e4dcf2603721d14abd1e8213238b319e5d4d7475b8d6911ee2399511e308f140037e4162c56a14a46009e70d89fb85c154bdf14a00010342e9f31239157932645da6e"

def vecs22() -> String:
  "42491a9b01fb64814886f0fd54097c8e68573db123f2ed92488cefe800453d880c7b7c697cd3da263f8b063864bd4d42151227f6658e78552891a7b7364460a97f744d2c7e67f1434832844250927dbc1313c32b5e5edae31ad87e5a5a6f50943a7426c22f787e6a6e6f88795e057e5555be58d95f4828316000e2d61e4549d61376c762485820874238376855bfe1fd489d5e104eb3b3d229c95e8b082864483371011472564e736db6dc9d5c02a8cb6f2a289a6d2b29ca5a6a9a0f043c50903dbda7866d7e5d3a3a80b139589625e047edadcf02b3357b080ea44a365d36486112105e5dccfd2315a55e791b8637207c1246f9291c25db798bb5753e4a7e627edc07d8598c984b0cfe323428a5666321e4b8d3406f33481afbb4d76a8216e31c71dc140a25dd7172aa7b2b76dc76230e622e01606157c8645ad35d48e2df3a4d8c81922c48812c4b9614b50b4a291862a5b7742ca8251363e04ef8784b15ed482e5c336beef34321673bc841ba11a849bbf066204343a01b46a9f345ce376048e8aa043d2b62c60418b5c2"

def vecs23() -> String:
  "63e45edb27ad79a91116e7f66e0a3c4c1a57f4d451861b3e7c6c6a4d7ab94c9d6df7f752454f49874845ce2f64d46d7510e55e3c538ff748492f40d33d8d834f377046407577c1ff05bbdf82235f3983581d79744775f12a6d1b29ea50688f6162bc9b1d32e9614a71cfcb2a1fe7fde43702170c12130eca4795778d4818ff025afbb8ce61ed6c62199f1a403ee017a95ca6b8ff079711932cea53f524ec872e6c6b7f082956be42787c7e76359abfdb6ea607c92fecc4b72b1281db7f8b6605534bfe3a032ffb4f3d18e9544067282453988ab042d4c8d67350896e456855da0a4aba002a52a07a577b64a56d07551e726b9f7c32771d730cef53020c0ab9bd7157351d5484ca8f13a1cb501e418912367236f1000d4a58479847551318eff035a80a34363e4f1e3805771f60ba8c0f35c9b5243081f59563ea875e72e29e78606eba4c3783120e35b7674f33bab8877ceb67e94002214f7421e0ab5466cc8e2d09766d67726a1a06ddea0139f8c96f11c50a9478351f1e0e7d93ff0430aa111676a83144efcaf0103b63ce"

def vecs24() -> String:
  "5e0eef865808bae123dd2f1e144d3ea4100e320023ea79764a16f3c840902795599283aa3cf9924120fee1e23a4d0fb972b0f99054b99a691e37971732b31adf48db7b1455baa9265fbc914d304de52e52a6110f19b55abc4212efc3270cdd9d2832eebb464399d42deac79e6d22b9ac567efda2261fe6bd452b748d7a5c2cc03c968eee5539a68d1e46a6361aa57e7415c9ce2277d929e12ef2bd1836c8b0043226399a7909b0e10b824a6d505dd0b236034322545dc582261879d828b43cb204abaab078be8ae75b67579146be9a731fcb68843b23e8de0d0234474db6302254d9439b638131e973d616df7d0c32565ddd5ea9306ca5cd6a2eec027c2404e04b1224412f5a608f73fd2ec17a04e15a0494071c2623685b730e923b1a5dd53f7681390d2911d55d512685431c99b2e551c6120f5ca8cfb115583dcc2d2d69a0310695333523a6506851527f35b23fe302d9d6733d2a961a7c70da5776afed523a36c87009730e9e271c93202465b4736cf44088722eb76153c015024ad19f316c3398bb58541c1f46f5a411"

def vecs25() -> String:
  "5f422af672b1f15e3af2d2d20854005343d876a161163b2e5a1a1262208146525797743b07477c035187db85743127216f98ce82073a1b69098964ed2cc3649c03aaf5c03ead0b3e66fa2d0c0d1e045e4186e1b10b5fe17f7a1244e63836cf035f1ff68244e3e4185f536223377412a10bd98829518219852a2603ff46cc5afc3db5b2406dfe7aa027e2962a1cf7dd370e7fc0f37f7a0a65254bdd8a60079c7873ab31867f65efed6741b7e17d34967406ad6bf06aecada13be1a1b276463a72780ab2007d68836323099f0e721cf6e6359f52660a03cc1a3700dafe14f2b48a1563ad9a42da63286674ce0f7483a41c09a6be24242a804f2bf7b6bd3189544e41225d86561dbabc31035eb3666e3b11441c355c24ae903a65d42afe529bf64f21e326ae6c8196ee32a392c85dc4c86062c7d16019e54aa95b2d4bc305d1706e04d1f84b10cc9e290fd53c887cdcaa4b25bf52b32538ea226ef9a1310c3420c219bc8e3e25fa7c30305ea11245b444fb68d4df587180fe981bd1ffb7727b9d7c57ef39a95fee35142404f1ca"

def vecs26() -> String:
  "3dc364a7328a2b635508507d2a44fb95652dbe2b79b6e0b70d0cccf57f1308d51b9a076512de3d6303e50120795ecfc522b379ec00c1ab6b548c1b8847ec640e6fbb4c9c6558b9b261a8f24d15b5c8cc0b180c65275d37487e8aa824174c2d28432f3700710645a047aace3a231d6c14150b376a392bccd255a797776a1387e8111b067c3ad555a363ca689f4ede6b2339e85e787f647005792366b93dcd5f9878c33fca063033ae3e8f0b034d4f5b53190e71122e4a579f32a815053bc1eafe4400206c3dc0216a03ae4f0c428ac890550c4e926557415933910e311cb71ccc0cb478a2489c459b55e2e99f4fe3afa232afcd8366fdf01b73011bb6167a362335dc5b3e48a8b32d15dea6282effc1f7037e08d00ea1e5f2352ff5a63d6667485bf141454e3e66b87b33c6e00e99564a0a0051b639c2d1e34c5977b50daea0c2680d29832165c6477305e21c2c0d49ef3e1ce3147fba5abe6e98127f13ffccb34f9e0a60222920b07afdbcce429f26166ac5664c30da180c0b47d9431d7533cf5fd9da040ec5e21433ef69f2"

def vecs27() -> String:
  "1509cfaa4c2c495c49ce101a634836624760103d586ff60d6d4888180122e220346137527af728da69300ba342fa8d9d6dfd0af6153d55920f5405526db765b403d5681230b9cb993d55701425fe88c26ed6aead7ff4962a10c3ef0e02d67b600b3c6f6e2e3922de7dd4382e1a02518262288cd02eae503b662e9ade2bf69ceb0e882a3f2d8eab1b046692f82391f9e92eb18d3c38c7ca4a06da304b17e198df7bc257e77422b8632d1eee720b165d396f19e13d30f456843bd028d35d16ec3456f2df462aa6d7804ace51e867b6ce552d7d52e10823c1fd15eff1332b518b0f0818582778187e0359ffdb4a1354c795240f1aee688805892d5719172875ade60c19ff721385b3f6613d783112f42fbd41145f115cffd0180716e8206fc5ec4d68162d527630c95e07a7852d23e656255347b59234c6739f4e8d2da51e16077a65baca237c0a80862639c9773cada969275c0b962e52219f246477be015be6e041a6e9343a5468f169e3ec6a6efe024c326ce6f575fdebdc0283b642567c01e308f21b9a439815537ef1afca"

def vecs28() -> String:
  "100903ba335e01a1602f27fb0639cd183b0586ce3d2ef813598182aa6fcbfa6d2545256577978a255586c490492b7b8a1dd1539c12346df917b8a9304c23753b3698e5b813c329b60dca5e7070ed4ea93b1f354c7cc860bc235a359e3c7b1c2d7f4c16fe79d63782265f089742e42c5178c7e74c1c5cf47376422df258f70f47254f100d3147b4c01626075a355813c82113af2d3b6b2cc03b91e0e0769a73bd0496a84a1513638b08cee1b71c4f517a0caaedb03f67c76f30127b312a7c414c305516186b31b07d769fb68853af4bb727acccaa046a14f84d8583394e0bd541013275b4464d6a856a68c9b5007e8cb21f4479cc0fb7d9c24362b903356a8126450fed8a39a4e6f670d5ade600a1ce6b6aec9bb6756c563115b531f60c004ae411bba7ab22601fa6029abea141ce22dc4cdc60f20b69a0582cffd35a437c177a4ad167c754aca00447e62c727b267de022b875464918a2264ed5c9970d213efb49972ed81c5b4cd01cd918bd0cf9e7dc62a8b75561e90648469eced201ed3121628ad4b3318b6a883757b247"

def vecs29() -> String:
  "784006a93d8bb56c282d602e1aa0264f4026740e1d99b65f677c87414b9014662f555e0a2af89ebc16617c2e712380e772decb2e1187fa0e1e2354413bf76d55605dc3a572cff445058e9c2d7cb910751588698b128884095f61c7ca22a9a886592752db614ef8eb3f82c1440ab2bd6418a6ab32216bc78c483e72d040d40b6003f69c3f0864e6de5e6dc1bf7c36a2e853f4fb450dc31fca16d6c9376a5677737ee6a0b17e5350787bde71811d09f4f2294bef345c3c35260fd9e9371c2aba6358f5459b256252c3582227b838570d65480bfb495db0c3e519a60650078ebc8d703947ef324cb18228fa841949609aca7320bce32cf120585413582e518e7ea22927c3401c51caff5f519e6c3ffe8c7724b6b1dd5e383f1d3e51dcf078abad227b42340f679dcc24630224950b1c1d4703c886875ee09616307e700a5beaae3f3b1ccb3c788a6b53399b7225141210d7001927e129d4ba144c691e3c2913abfa733554de660f248c5604cc534748ad0d185bd60f7f2c8f93639a780c0b7c92f23f2b1c0b085129e95d0b1194"

def vecs30() -> String:
  "7d7cf8fb00fcd70c3c5cb001651ac51f63fefba11a94ef1e68e34ba742df91b815d7232e44cdf9e67dfc5cf420f340757e696c0b120e6dcc5171b07f283e261f5e778c0849fc1bd21b737afe4486b0954a1543b362bc280b5ce286a47328efae4656a017685f1996492dbc014ea7ca00456a2b2a485a4b94"

def vecs(a: Array<U32>) -> Array<U32>:
  a = vload(33n, vecs0(), 0, a)
  a = vload(33n, vecs1(), 33, a)
  a = vload(33n, vecs2(), 66, a)
  a = vload(33n, vecs3(), 99, a)
  a = vload(33n, vecs4(), 132, a)
  a = vload(33n, vecs5(), 165, a)
  a = vload(33n, vecs6(), 198, a)
  a = vload(33n, vecs7(), 231, a)
  a = vload(33n, vecs8(), 264, a)
  a = vload(33n, vecs9(), 297, a)
  a = vload(33n, vecs10(), 330, a)
  a = vload(33n, vecs11(), 363, a)
  a = vload(33n, vecs12(), 396, a)
  a = vload(33n, vecs13(), 429, a)
  a = vload(33n, vecs14(), 462, a)
  a = vload(33n, vecs15(), 495, a)
  a = vload(33n, vecs16(), 528, a)
  a = vload(33n, vecs17(), 561, a)
  a = vload(33n, vecs18(), 594, a)
  a = vload(33n, vecs19(), 627, a)
  a = vload(33n, vecs20(), 660, a)
  a = vload(33n, vecs21(), 693, a)
  a = vload(33n, vecs22(), 726, a)
  a = vload(33n, vecs23(), 759, a)
  a = vload(33n, vecs24(), 792, a)
  a = vload(33n, vecs25(), 825, a)
  a = vload(33n, vecs26(), 858, a)
  a = vload(33n, vecs27(), 891, a)
  a = vload(33n, vecs28(), 924, a)
  a = vload(33n, vecs29(), 957, a)
  a = vload(10n, vecs30(), 990, a)
  a

def run(+n: Nat) -> String:
  wsrc = words(Array.new(U32, 14n, 0))
  vsrc = vecs(Array.new(U32, 12n, 0))
  "runs " ++ Nat.show(n) ++ " hash " ++ U32.show(runs(n, 0, 0, wsrc, vsrc, Array.new(U32, 14n, 0), Array.new(U32, 12n, 0)))

def main() -> IO(Unit):
  do IO<Unit>:
    args : List<String> <- IO.args()
    IO.print(run(Nat.mul(8500n, List.length(&1, String, args))))
