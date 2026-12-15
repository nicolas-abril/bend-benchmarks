# Origin: written for this repository (nicolas-abril/bend-benchmarks).
# A Bend port of TACLeBench's anagram (tacle/tacle-bench @ c6a0d73e47,
# bench/sequential/anagram/anagram.c and anagram_stdlib.c), Raymond Chen's
# anagram program (1991), inspired by one of Brian Scearce's.
# Licence: MIT for this port. The program it ports is Copyright 1991 by
# Raymond Chen, "This program may be freely distributed provided all
# alterations to the original are clearly indicated as such" (anagram.c's
# header, kept in tacle/reference/anagram/anagram.c).
# ALTERATIONS: this is a translation of the original into Bend, altered as
# tacle/README.md lists: the dictionary walk starts at a run-dependent word,
# every anagram written is hashed, the program runs many times, and arrays
# of structs and pointers are Arrays of records (see below).
#
# anagram: find the anagrams of TACLeBench's three 11-character phrases
# among its 2279-word dictionary, RUNS times. Per phrase, as anagram.c: count
# its letters and pack each letter's count into a bit field of a 32-bit Quad
# with a sign bit above it; walk the dictionary and keep the words whose
# letters fit as candidates (each with its own bit field); sort the letters
# by how often the candidates use them (anagram.c's own quicksort); then a
# depth-first search that subtracts a fitting word's field from what is left
# (a set sign bit means it does not fit), only goes down words with the
# rarest letter left, and defers the others to the end of the list. The
# dictionary is an Array<U32> in ReadDict's layout, a byte a slot; the
# phrase's letters an Array of Letter records, the candidates and the
# solution Arrays of Cand records (C: arrays of pointers to Word structs).
# Run k walks the dictionary from word k mod 2279 to its end, then from its
# start up to that word, so the candidates come in another order. Prints the
# run count, the number of anagrams written and a hash of each (C:
# anagram_DumpWords's buffer up to its 0), h = h * 31 + char. RUNS is 12000
# times the number of command-line words.

import Base

# anagram_ctype.h, on chars as U32s
def isupper(+c: U32) -> Bool:
  U32.is_le(65, c) && U32.is_le(c, 90)

def islower(+c: U32) -> Bool:
  U32.is_le(97, c) && U32.is_le(c, 122)

def isalpha(+c: U32) -> Bool:
  isupper(c) || islower(c)

def tolower(+c: U32) -> U32:
  Bool.pick(U32, isupper(c), (c + 32 : U32), c)

def shl(+x: U32, +n: U32) -> U32:
  U32.shln(x, U32.to_nat(n))

# Types (C: anagram_Letter, anagram_Word, the Quad pairs)
# ------------------------------------------------------

# a letter of the phrase: how many times it appears, its field's shift and
# mask, and which Quad holds it
type Letter is Data:
  Letter{freq: U32, shift: U32, bits: U32, iq: U32}

# a candidate word: where its chars are in the dictionary (C: pchWord), its
# two mask Quads, its letter count
type Cand is Data:
  Cand{at: U32, m0: U32, m1: U32, len: U32}

# two Quads (C: anagram_Quad[anagram_MAX_QUADS])
type Q2 is Data:
  Q2{q0: U32, q1: U32}

def qget(+iq: U32, q: Q2) -> U32:
  Q2{+a, +b} = q
  Bool.pick(U32, U32.is_eq(iq, 0), a, b)

# q[iq] |= v
def qor(+iq: U32, +v: U32, q: Q2) -> Q2:
  Q2{+a, +b} = q
  Bool.pick(Q2, U32.is_eq(iq, 0), Q2{U32.or(a, v), b}, Q2{a, U32.or(b, v)})

def lget(a: Array<Letter>, +i: U32) -> Array<Letter> & Letter:
  Array.get(Letter, a, i)

def wget(a: Array<Cand>, +i: U32) -> Array<Cand> & Cand:
  Array.get(Cand, a, i)

# anagram_Reset and anagram_bzero
# -------------------------------

def zero(c: Nat, +i: U32, a: Array<U32>) -> Array<U32>:
  match c:
    case 0n:
      a
    case 1n+p:
      zero(p, (i + 1 : U32), a[i] <- 0)

def zerol(c: Nat, +i: U32, a: Array<Letter>) -> Array<Letter>:
  match c:
    case 0n:
      a
    case 1n+p:
      zerol(p, (i + 1 : U32), Array.set(Letter, a, i, Letter{0, 0, 0, 0}))

def zerow(c: Nat, +i: U32, a: Array<Cand>) -> Array<Cand>:
  match c:
    case 0n:
      a
    case 1n+p:
      zerow(p, (i + 1 : U32), Array.set(Cand, a, i, Cand{0, 0, 0, 0}))

# anagram_BuildMask
# -----------------

# the letter frequencies of the phrase, and its letter count
@unsafe def tab(s: String, +len: U32, al: Array<Letter>) -> Array<Letter> & U32:
  match s:
    case SNil{}:
      (al, len)
    case SCon{+c, t}:
      tab.at(isalpha(Char.to_u32(c)), Char.to_u32(c), t, len, al)

@unsafe def tab.at(alpha: Bool, +c: U32, t: String, +len: U32, al: Array<Letter>) -> Array<Letter> & U32:
  match alpha:
    case True{}:
      tab.inc(t, len, (tolower(c) - 97 : U32), lget(al, (tolower(c) - 97 : U32)))
    case False{}:
      tab(t, len, al)

@unsafe def tab.inc(t: String, +len: U32, +i: U32, r: Array<Letter> & Letter) -> Array<Letter> & U32:
  (al, l) = r
  Letter{+f, +sh, +b, +q} = l
  tab(t, (len + 1 : U32), Array.set(Letter, al, i, Letter{(f + 1 : U32), sh, b, q}))

# for (cbtNeed = 1, qNeed = 1; uFrequency >= qNeed; cbtNeed++, qNeed <<= 1)
@unsafe def need(+f: U32, +n: U32, +q: U32) -> Q2:
  need.at(U32.is_ge(f, q), f, n, q)

@unsafe def need.at(more: Bool, +f: U32, +n: U32, +q: U32) -> Q2:
  match more:
    case True{}:
      need(f, (n + 1 : U32), U32.shl(q))
    case False{}:
      Q2{n, q}

# the masks: the state of the letter loop
type BM is Type:
  BM{al: Array<Letter>, gf: Array<U32>, mask: Q2, sign: Q2}

@unsafe def masks(c: Nat, +i: U32, +iq: U32, +used: U32, s: BM) -> BM:
  match c:
    case 0n:
      s
    case 1n+p:
      BM{al, gf, mask, sign} = s
      masks.at(p, i, iq, used, gf, mask, sign, lget(al, i))

@unsafe def masks.at(p: Nat, +i: U32, +iq: U32, +used: U32, gf: Array<U32>, mask: Q2, sign: Q2, r: Array<Letter> & Letter) -> BM:
  (al, l) = r
  Letter{+f, _, _, _} = l
  masks.f(U32.is_eq(f, 0), p, i, iq, used, f, al, gf, mask, sign)

@unsafe def masks.f(none: Bool, p: Nat, +i: U32, +iq: U32, +used: U32, +f: U32, al: Array<Letter>, gf: Array<U32>, mask: Q2, sign: Q2) -> BM:
  match none:
    case True{}:
      masks(p, (i + 1 : U32), iq, used, BM{al, gf[i] <- 4294967295, mask, sign})
    case False{}:
      masks.need(p, i, iq, used, f, al, gf[i] <- 0, mask, sign, need(f, 1, 1))

@unsafe def masks.need(p: Nat, +i: U32, +iq: U32, +used: U32, +f: U32, al: Array<Letter>, gf: Array<U32>, mask: Q2, sign: Q2, nq: Q2) -> BM:
  Q2{+n, +q} = nq
  +u = Bool.pick(U32, U32.is_gt((used + n : U32), 32), 0, used)
  +qs = Bool.pick(U32, U32.is_ne(u, 0), shl(q, u), q)
  masks(p, (i + 1 : U32), iq, (u + n : U32),
    BM{Array.set(Letter, al, i, Letter{f, u, (q - 1 : U32), iq}), gf, qor(iq, shl(f, u), mask), qor(iq, qs, sign)})

# anagram_BuildWord: from p, the word's chars at w; cl letters so far
# -------------------------------------------------------------------

# the words' state: the phrase's letters, auGlobalFrequency, the word's
# frequency table (C: cchFrequency), the candidates (C: anagram_apwCand)
type WS is Type:
  WS{al: Array<Letter>, gf: Array<U32>, cf: Array<U32>, cand: Array<Cand>}

@unsafe def bw(+p: U32, +w: U32, +cl: U32, +nc: U32, dict: Array<U32>, s: WS) -> Array<U32> & WS & U32:
  bw.ch(p, w, cl, nc, s, dict[p])

@unsafe def bw.ch(+p: U32, +w: U32, +cl: U32, +nc: U32, s: WS, r: Array<U32> & U32) -> Array<U32> & WS & U32:
  (dict, +i) = r
  bw.end(U32.is_eq(i, 0), p, w, cl, nc, i, dict, s)

@unsafe def bw.end(end: Bool, +p: U32, +w: U32, +cl: U32, +nc: U32, +i: U32, dict: Array<U32>, s: WS) -> Array<U32> & WS & U32:
  match end:
    case True{}:
      bw.fits(w, cl, nc, dict, s)
    case False{}:
      bw.alpha(isalpha(i), p, w, cl, nc, (tolower(i) - 97 : U32), dict, s)

@unsafe def bw.alpha(alpha: Bool, +p: U32, +w: U32, +cl: U32, +nc: U32, +j: U32, dict: Array<U32>, s: WS) -> Array<U32> & WS & U32:
  match alpha:
    case True{}:
      WS{al, gf, cf, cand} = s
      bw.cf(p, w, cl, nc, j, dict, al, gf, cand, cf[j])
    case False{}:
      bw((p + 1 : U32), w, cl, nc, dict, s)

@unsafe def bw.cf(+p: U32, +w: U32, +cl: U32, +nc: U32, +j: U32, dict: Array<U32>, al: Array<Letter>, gf: Array<U32>, cand: Array<Cand>, r: Array<U32> & U32) -> Array<U32> & WS & U32:
  (cf, +x) = r
  bw.al(p, w, cl, nc, j, (x + 1 : U32), dict, gf, cf[j] <- (x + 1 : U32), cand, lget(al, j))

# if (++cchFrequency[i] > alPhrase[i].uFrequency) return
@unsafe def bw.al(+p: U32, +w: U32, +cl: U32, +nc: U32, +j: U32, +x: U32, dict: Array<U32>, gf: Array<U32>, cf: Array<U32>, cand: Array<Cand>, r: Array<Letter> & Letter) -> Array<U32> & WS & U32:
  (al, l) = r
  Letter{+f, _, _, _} = l
  bw.over(U32.is_gt(x, f), p, w, cl, nc, dict, WS{al, gf, cf, cand})

@unsafe def bw.over(over: Bool, +p: U32, +w: U32, +cl: U32, +nc: U32, dict: Array<U32>, s: WS) -> Array<U32> & WS & U32:
  match over:
    case True{}:
      (dict, s, nc)
    case False{}:
      bw((p + 1 : U32), w, (cl + 1 : U32), nc, dict, s)

# auGlobalFrequency[i] += cchFrequency[i]
@unsafe def bw.glob(c: Nat, +i: U32, gf: Array<U32>, cf: Array<U32>) -> Array<U32> & Array<U32>:
  match c:
    case 0n:
      (gf, cf)
    case 1n+p:
      bw.glob.a(p, i, gf, cf[i])

@unsafe def bw.glob.a(p: Nat, +i: U32, gf: Array<U32>, r: Array<U32> & U32) -> Array<U32> & Array<U32>:
  (cf, +x) = r
  bw.glob.b(p, i, x, cf, gf[i])

@unsafe def bw.glob.b(p: Nat, +i: U32, +x: U32, cf: Array<U32>, r: Array<U32> & U32) -> Array<U32> & Array<U32>:
  (gf, +y) = r
  bw.glob(p, (i + 1 : U32), gf[i] <- (y + x : U32), cf)

# pw->aqMask[alPhrase[i].iq] |= cchFrequency[i] << alPhrase[i].uShift
@unsafe def bw.mask(c: Nat, +i: U32, m: Q2, al: Array<Letter>, cf: Array<U32>) -> Array<Letter> & Array<U32> & Q2:
  match c:
    case 0n:
      (al, cf, m)
    case 1n+p:
      bw.mask.a(p, i, m, al, cf[i])

@unsafe def bw.mask.a(p: Nat, +i: U32, m: Q2, al: Array<Letter>, r: Array<U32> & U32) -> Array<Letter> & Array<U32> & Q2:
  (cf, +x) = r
  bw.mask.b(p, i, x, m, cf, lget(al, i))

@unsafe def bw.mask.b(p: Nat, +i: U32, +x: U32, m: Q2, cf: Array<U32>, r: Array<Letter> & Letter) -> Array<Letter> & Array<U32> & Q2:
  (al, l) = r
  Letter{_, +sh, _, +q} = l
  bw.mask((p), (i + 1 : U32), qor(q, shl(x, sh), m), al, cf)

# the word fits: update the global count, then fill candidate nc
@unsafe def bw.fits(+w: U32, +cl: U32, +nc: U32, dict: Array<U32>, s: WS) -> Array<U32> & WS & U32:
  WS{al, gf, cf, cand} = s
  bw.fits.g(w, cl, nc, dict, al, cand, bw.glob(26n, 0, gf, cf))

@unsafe def bw.fits.g(+w: U32, +cl: U32, +nc: U32, dict: Array<U32>, al: Array<Letter>, cand: Array<Cand>, r: Array<U32> & Array<U32>) -> Array<U32> & WS & U32:
  (gf, cf) = r
  bw.fits.m(w, cl, nc, dict, gf, cand, bw.mask(26n, 0, Q2{0, 0}, al, cf))

@unsafe def bw.fits.m(+w: U32, +cl: U32, +nc: U32, dict: Array<U32>, gf: Array<U32>, cand: Array<Cand>, r: Array<Letter> & Array<U32> & Q2) -> Array<U32> & WS & U32:
  (al, cf, m) = r
  Q2{+m0, +m1} = m
  (dict, WS{al, gf, cf, Array.set(Cand, cand, nc, Cand{w, m0, m1, cl})}, (nc + 1 : U32))

# BuildWord(pch + 2): the bzero of cchFrequency, then the char loop
@unsafe def buildword(+w: U32, +nc: U32, dict: Array<U32>, s: WS) -> Array<U32> & WS & U32:
  WS{al, gf, cf, cand} = s
  bw(w, w, 0, nc, dict, WS{al, gf, zero(26n, 0, cf), cand})

# anagram_AddWords(s): from word s's offset to the end of the dictionary
# (first), then from its start up to word s's offset
# ----------------------------------------------------------------------

@unsafe def walk(first: Bool, +p: U32, +s: U32, +len: U32, +nc: U32, dict: Array<U32>, ws: WS) -> Array<U32> & WS & U32:
  match first:
    case True{}:
      walk.b(True{}, p, s, len, nc, ws, dict[p])
    case False{}:
      walk.go(U32.is_ne(p, s), False{}, p, s, len, nc, dict, ws)

@unsafe def walk.b(first: Bool, +p: U32, +s: U32, +len: U32, +nc: U32, ws: WS, r: Array<U32> & U32) -> Array<U32> & WS & U32:
  (dict, +b) = r
  walk.go(U32.is_ne(b, 0), True{}, p, s, len, nc, dict, ws)

@unsafe def walk.go(more: Bool, first: Bool, +p: U32, +s: U32, +len: U32, +nc: U32, dict: Array<U32>, ws: WS) -> Array<U32> & WS & U32:
  match more:
    case True{}:
      walk.c1(first, p, s, len, nc, ws, dict[(p + 1 : U32)])
    case False{}:
      walk.end(first, s, len, nc, dict, ws)

@unsafe def walk.end(first: Bool, +s: U32, +len: U32, +nc: U32, dict: Array<U32>, ws: WS) -> Array<U32> & WS & U32:
  match first:
    case True{}:
      walk(False{}, 0, s, len, nc, dict, ws)
    case False{}:
      (dict, ws, nc)

# if ((pch[1] >= 3 && pch[1] + 3 <= cchPhraseLength) || pch[1] == cchPhraseLength)
@unsafe def walk.c1(first: Bool, +p: U32, +s: U32, +len: U32, +nc: U32, ws: WS, r: Array<U32> & U32) -> Array<U32> & WS & U32:
  (dict, +c1) = r
  walk.if((U32.is_ge(c1, 3) && U32.is_le((c1 + 3 : U32), len)) || U32.is_eq(c1, len), first, p, s, len, nc, dict, ws)

@unsafe def walk.if(fit: Bool, first: Bool, +p: U32, +s: U32, +len: U32, +nc: U32, dict: Array<U32>, ws: WS) -> Array<U32> & WS & U32:
  match fit:
    case True{}:
      walk.step(first, p, s, len, buildword((p + 2 : U32), nc, dict, ws))
    case False{}:
      walk.next(first, p, s, len, nc, ws, dict[p])

@unsafe def walk.step(first: Bool, +p: U32, +s: U32, +len: U32, r: Array<U32> & WS & U32) -> Array<U32> & WS & U32:
  (dict, ws, nc0) = r
  +nc = nc0
  walk.next(first, p, s, len, nc, ws, dict[p])

# pch += *pch
@unsafe def walk.next(first: Bool, +p: U32, +s: U32, +len: U32, +nc: U32, ws: WS, r: Array<U32> & U32) -> Array<U32> & WS & U32:
  (dict, +b) = r
  walk(first, (p + b : U32), s, len, nc, dict, ws)

# anagram_qsort on achByFrequency, by auGlobalFrequency (C: anagram_qsorts,
# its elements ints of 4 bytes; here a slot each)
# -------------------------------------------------------------------------

type QS is Type:
  QS{a: Array<U32>, f: Array<U32>}

# anagram_CompareFrequency(p1, p2): -1, 0 or 1 as the letters' frequencies
def cmp.f2(+g1: U32, a: Array<U32>, r: Array<U32> & U32) -> QS & U32:
  (f, +g2) = r
  (QS{a, f}, Bool.pick(U32, U32.is_lt(g1, g2), 4294967295, Bool.pick(U32, U32.is_eq(g1, g2), 0, 1)))

def cmp.f1(+l2: U32, a: Array<U32>, r: Array<U32> & U32) -> QS & U32:
  (f, +g1) = r
  cmp.f2(g1, a, f[l2])

def cmp.l2(+l1: U32, f: Array<U32>, r: Array<U32> & U32) -> QS & U32:
  (a, +l2) = r
  cmp.f1(l2, a, f[l1])

def cmp.l1(+p2: U32, f: Array<U32>, r: Array<U32> & U32) -> QS & U32:
  (a, +l1) = r
  cmp.l2(l1, f, a[p2])

def cmp(+p1: U32, +p2: U32, s: QS) -> QS & U32:
  QS{a, f} = s
  cmp.l1(p2, f, a[p1])

def I32.is_lt(+a: U32, +b: U32) -> Bool:
  U32.is_lt(U32.xor(a, 2147483648), U32.xor(b, 2147483648))

def I32.is_gt(+a: U32, +b: U32) -> Bool:
  U32.is_gt(U32.xor(a, 2147483648), U32.xor(b, 2147483648))

# anagram_swapi: es slots from i and j (C: bytes)
@unsafe def swapi(+i: U32, +j: U32, +es: U32, s: QS) -> QS:
  QS{a, f} = s
  swapi.c(i, j, es, f, a[i])

@unsafe def swapi.c(+i: U32, +j: U32, +es: U32, f: Array<U32>, r: Array<U32> & U32) -> QS:
  (a, +c) = r
  swapi.d(i, j, es, f, Array.swap(U32, a, j, c))

@unsafe def swapi.d(+i: U32, +j: U32, +es: U32, f: Array<U32>, r: Array<U32> & U32) -> QS:
  (a, +d) = r
  swapi.next(U32.is_ne((es - 1 : U32), 0), (i + 1 : U32), (j + 1 : U32), (es - 1 : U32), QS{a[i] <- d, f})

@unsafe def swapi.next(more: Bool, +i: U32, +j: U32, +es: U32, s: QS) -> QS:
  match more:
    case True{}:
      swapi(i, j, es, s)
    case False{}:
      s

# anagram_pivot: the median of the elements at 1/6, 1/2 and 5/6
def q.pivot.sel(+lt: Bool, +x: U32, +y: U32, r: QS & U32) -> QS & U32:
  (a, +c) = r
  (a, Bool.pick(U32, I32.is_lt(c, 0), x, y))

def q.pivot.ik(lt: Bool, +pi: U32, +pj: U32, +pk: U32, a: QS) -> QS & U32:
  match lt:
    case True{}:
      q.pivot.sel(True{}, pj, pk, cmp(pj, pk, a))
    case False{}:
      (a, pi)

def q.pivot.ge(lt: Bool, +pi: U32, +pj: U32, +pk: U32, a: QS) -> QS & U32:
  match lt:
    case True{}:
      q.pivot.sel(True{}, pi, pk, cmp(pi, pk, a))
    case False{}:
      (a, pj)

def q.pivot.ik.at(r: QS & U32, +pi: U32, +pj: U32, +pk: U32) -> QS & U32:
  (a, +c) = r
  q.pivot.ik(I32.is_lt(c, 0), pi, pj, pk, a)

def q.pivot.ge.at(r: QS & U32, +pi: U32, +pj: U32, +pk: U32) -> QS & U32:
  (a, +c) = r
  q.pivot.ge(I32.is_lt(c, 0), pi, pj, pk, a)

def q.pivot.lt.at(lt: Bool, +pi: U32, +pj: U32, +pk: U32, a: QS) -> QS & U32:
  match lt:
    case True{}:
      q.pivot.ik.at(cmp(pi, pk, a), pi, pj, pk)
    case False{}:
      q.pivot.ge.at(cmp(pj, pk, a), pi, pj, pk)

def q.pivot.lt(r: QS & U32, +pi: U32, +pj: U32, +pk: U32) -> QS & U32:
  (a, +c) = r
  q.pivot.lt.at(I32.is_lt(c, 0), pi, pj, pk, a)

def q.pivot(+base: U32, +n: U32, +es: U32, a: QS) -> QS & U32:
  +j = (n / 6 * es : U32)
  +pi = (base + j : U32)
  +pj = (pi + j + j : U32)
  +pk = (pj + j + j : U32)
  q.pivot.lt(cmp(pi, pj, a), pi, pj, pk)

# do pi += es while (pi < pn && compare(pi, a) < 0)
@unsafe def q.up(+p: U32, +base: U32, +pn: U32, +es: U32, a: QS) -> QS & U32:
  q.up.in(U32.is_lt(p, pn), p, base, pn, es, a)

@unsafe def q.up.in(inside: Bool, +p: U32, +base: U32, +pn: U32, +es: U32, a: QS) -> QS & U32:
  match inside:
    case True{}:
      q.up.cmp(p, base, pn, es, cmp(p, base, a))
    case False{}:
      (a, p)

@unsafe def q.up.cmp(+p: U32, +base: U32, +pn: U32, +es: U32, r: QS & U32) -> QS & U32:
  (a, +c) = r
  q.up.at(I32.is_lt(c, 0), p, base, pn, es, a)

@unsafe def q.up.at(go: Bool, +p: U32, +base: U32, +pn: U32, +es: U32, a: QS) -> QS & U32:
  match go:
    case True{}:
      q.up((p + es : U32), base, pn, es, a)
    case False{}:
      (a, p)

# do pj -= es while (pj > a && compare(pj, a) > 0)
@unsafe def q.down(+p: U32, +base: U32, +es: U32, a: QS) -> QS & U32:
  q.down.in(U32.is_gt(p, base), p, base, es, a)

@unsafe def q.down.in(inside: Bool, +p: U32, +base: U32, +es: U32, a: QS) -> QS & U32:
  match inside:
    case True{}:
      q.down.cmp(p, base, es, cmp(p, base, a))
    case False{}:
      (a, p)

@unsafe def q.down.cmp(+p: U32, +base: U32, +es: U32, r: QS & U32) -> QS & U32:
  (a, +c) = r
  q.down.at(I32.is_gt(c, 0), p, base, es, a)

@unsafe def q.down.at(go: Bool, +p: U32, +base: U32, +es: U32, a: QS) -> QS & U32:
  match go:
    case True{}:
      q.down((p - es : U32), base, es, a)
    case False{}:
      (a, p)

# anagram_qsorts: while (n > 1) { pivot to the front; partition; recurse
# on one side, loop on the other }
@unsafe def q.sort(+base: U32, +n: U32, +es: U32, a: QS) -> QS:
  q.sort.go(U32.is_gt(n, 1), base, n, es, a)

@unsafe def q.sort.go(more: Bool, +base: U32, +n: U32, +es: U32, a: QS) -> QS:
  match more:
    case True{}:
      q.sort.piv(base, n, es, q.sort.pick(U32.is_gt(n, 10), base, n, es, a))
    case False{}:
      a

def q.sort.pick(big: Bool, +base: U32, +n: U32, +es: U32, a: QS) -> QS & U32:
  match big:
    case True{}:
      q.pivot(base, n, es, a)
    case False{}:
      (a, (base + U32.shrn(n, 1n) * es : U32))

@unsafe def q.sort.piv(+base: U32, +n: U32, +es: U32, r: QS & U32) -> QS:
  (a, +pi) = r
  +pn = (base + n * es : U32)
  q.part(base, base, pn, pn, n, es, swapi(base, pi, es, a))

# the partition loop (C: while (1))
@unsafe def q.part(+base: U32, +pi: U32, +pj: U32, +pn: U32, +n: U32, +es: U32, a: QS) -> QS:
  q.part.up(base, pj, pn, n, es, q.up((pi + es : U32), base, pn, es, a))

@unsafe def q.part.up(+base: U32, +pj: U32, +pn: U32, +n: U32, +es: U32, r: QS & U32) -> QS:
  (a, +pi) = r
  q.part.down(base, pi, pn, n, es, q.down((pj - es : U32), base, es, a))

@unsafe def q.part.down(+base: U32, +pi: U32, +pn: U32, +n: U32, +es: U32, r: QS & U32) -> QS:
  (a, +pj) = r
  q.part.at(U32.is_lt(pj, pi), base, pi, pj, pn, n, es, a)

@unsafe def q.part.at(done: Bool, +base: U32, +pi: U32, +pj: U32, +pn: U32, +n: U32, +es: U32, a: QS) -> QS:
  match done:
    case True{}:
      q.sort.split(base, pj, n, es, swapi(base, pj, es, a))
    case False{}:
      q.part(base, pi, pj, pn, n, es, swapi(pi, pj, es, a))

# j = (pj - a) / es; n = n - j - 1; recurse on the left part when it is the
# larger one, else on the right one, and loop on the other
@unsafe def q.sort.split(+base: U32, +pj: U32, +n: U32, +es: U32, a: QS) -> QS:
  +j = ((pj - base) / es : U32)
  q.sort.side(U32.is_ge(j, (n - j - 1 : U32)), base, j, (n - j - 1 : U32), es, a)

@unsafe def q.sort.side(left: Bool, +base: U32, +j: U32, +n: U32, +es: U32, a: QS) -> QS:
  match left:
    case True{}:
      q.sort((base + (j + 1) * es : U32), n, es, q.sort(base, j, es, a))
    case False{}:
      q.sort(base, j, es, q.sort((base + (j + 1) * es : U32), n, es, a))

# anagram_FindAnagram
# -------------------

# the search's state: the phrase's letters, achByFrequency, the dictionary,
# the candidates, the solution (C: anagram_apwSol) and the answer buffer
type F is Type:
  F{al: Array<Letter>, byf: Array<U32>, dict: Array<U32>, cand: Array<Cand>, sol: Array<Cand>, buf: Array<U32>}

# the phrase's sign Quads and candidate count (C: anagram_aqMainSign,
# anagram_cpwCand)
type K is Data:
  K{s0: U32, s1: U32, nc: U32}

# cchPhraseLength, cpwLast, and the hash and count of the anagrams written
type V is Data:
  V{len: U32, last: U32, h: U32, n: U32}

# the pivot letter: its rank in achByFrequency, its Quad and its mask
type L3 is Data:
  L3{il: U32, iq: U32, qm: U32}

# while (1): the rarest letter (from iLetter on) left in pqMask
@unsafe def letter(+il: U32, +m: Q2, f: F) -> F & L3:
  F{al, byf, dict, cand, sol, buf} = f
  letter.l(il, m, al, dict, cand, sol, buf, byf[il])

@unsafe def letter.l(+il: U32, +m: Q2, al: Array<Letter>, dict: Array<U32>, cand: Array<Cand>, sol: Array<Cand>, buf: Array<U32>, r: Array<U32> & U32) -> F & L3:
  (byf, +i) = r
  letter.at(il, m, byf, dict, cand, sol, buf, lget(al, i))

@unsafe def letter.at(+il: U32, +m: Q2, byf: Array<U32>, dict: Array<U32>, cand: Array<Cand>, sol: Array<Cand>, buf: Array<U32>, r: Array<Letter> & Letter) -> F & L3:
  (al, l) = r
  Letter{_, +sh, +bits, +iq} = l
  +qm = shl(bits, sh)
  letter.hit(U32.is_ne(U32.and(qget(iq, m), qm), 0), il, iq, qm, m, F{al, byf, dict, cand, sol, buf})

@unsafe def letter.hit(hit: Bool, +il: U32, +iq: U32, +qm: U32, +m: Q2, f: F) -> F & L3:
  match hit:
    case True{}:
      (f, L3{il, iq, qm})
    case False{}:
      letter((il + 1 : U32), m, f)

# FindAnagram(pqMask, ppwStart, iLetter): ppwEnd from the candidate count
@unsafe def find(+m: Q2, +start: U32, +il: U32, +k: K, v: V, f: F) -> F & V:
  find.l(m, start, k, v, letter(il, m, f))

@unsafe def find.l(+m: Q2, +start: U32, +k: K, v: V, r: F & L3) -> F & V:
  K{_, _, +nc} = k
  (f, l) = r
  floop(start, nc, l, m, k, v, f)

# while (ppwStart < ppwEnd)
@unsafe def floop(+start: U32, +end: U32, +l: L3, +m: Q2, +k: K, v: V, f: F) -> F & V:
  floop.go(U32.is_lt(start, end), start, end, l, m, k, v, f)

@unsafe def floop.go(more: Bool, +start: U32, +end: U32, +l: L3, +m: Q2, +k: K, v: V, f: F) -> F & V:
  match more:
    case True{}:
      F{al, byf, dict, cand, sol, buf} = f
      floop.pw(start, end, l, m, k, v, al, byf, dict, sol, buf, wget(cand, start))
    case False{}:
      (f, v)

# anagram_OneStep(0): aqNext[0] = pqMask[0] - pw->aqMask[0]; a sign bit
# set means the word does not fit
@unsafe def floop.pw(+start: U32, +end: U32, +l: L3, +m: Q2, +k: K, v: V, al: Array<Letter>, byf: Array<U32>, dict: Array<U32>, sol: Array<Cand>, buf: Array<U32>, r: Array<Cand> & Cand) -> F & V:
  Q2{+m0, _} = m
  K{+s0, _, _} = k
  (cand, pw) = r
  Cand{+at, +w0, +w1, +wl} = pw
  floop.s0(U32.is_ne(U32.and((m0 - w0 : U32), s0), 0), start, end, l, m, k, v, Cand{at, w0, w1, wl}, F{al, byf, dict, cand, sol, buf})

@unsafe def floop.s0(skip: Bool, +start: U32, +end: U32, +l: L3, +m: Q2, +k: K, v: V, +pw: Cand, f: F) -> F & V:
  match skip:
    case True{}:
      floop((start + 1 : U32), end, l, m, k, v, f)
    case False{}:
      Q2{_, +m1} = m
      K{_, +s1, _} = k
      Cand{_, _, +w1, _} = pw
      floop.s1(U32.is_ne(U32.and((m1 - w1 : U32), s1), 0), start, end, l, m, k, v, pw, f)

# anagram_OneStep(1), then: if the pivot letter is not in the word, defer it
@unsafe def floop.s1(skip: Bool, +start: U32, +end: U32, +l: L3, +m: Q2, +k: K, v: V, +pw: Cand, f: F) -> F & V:
  match skip:
    case True{}:
      floop((start + 1 : U32), end, l, m, k, v, f)
    case False{}:
      L3{_, +iq, +qm} = l
      Cand{_, +w0, +w1, _} = pw
      floop.piv(U32.is_eq(U32.and(qget(iq, Q2{w0, w1}), qm), 0), start, end, l, m, k, v, pw, f)

@unsafe def floop.piv(defer: Bool, +start: U32, +end: U32, +l: L3, +m: Q2, +k: K, v: V, +pw: Cand, f: F) -> F & V:
  match defer:
    case True{}:
      F{al, byf, dict, cand, sol, buf} = f
      floop.defer(start, (end - 1 : U32), l, m, k, v, pw, al, byf, dict, sol, buf, wget(cand, (end - 1 : U32)))
    case False{}:
      floop.fits(start, end, l, m, k, v, pw, f)

# *ppwStart = *(--ppwEnd); *ppwEnd = pw
@unsafe def floop.defer(+start: U32, +end: U32, +l: L3, +m: Q2, +k: K, v: V, +pw: Cand, al: Array<Letter>, byf: Array<U32>, dict: Array<U32>, sol: Array<Cand>, buf: Array<U32>, r: Array<Cand> & Cand) -> F & V:
  (cand, x) = r
  floop(start, end, l, m, k, v, F{al, byf, dict, Array.set(Cand, Array.set(Cand, cand, start, x), end, pw), sol, buf})

# the word fits: apwSol[cpwLast++] = pw; then recurse on what is left of the
# phrase, or write the anagram when nothing is
@unsafe def floop.fits(+start: U32, +end: U32, +l: L3, +m: Q2, +k: K, v: V, +pw: Cand, f: F) -> F & V:
  V{+len, +last, +h, +n} = v
  Cand{_, _, _, +wl} = pw
  F{al, byf, dict, cand, sol, buf} = f
  floop.rec(U32.is_ne((len - wl : U32), 0), start, end, l, m, k, V{(len - wl : U32), (last + 1 : U32), h, n}, pw,
    F{al, byf, dict, cand, Array.set(Cand, sol, last, pw), buf})

@unsafe def floop.rec(more: Bool, +start: U32, +end: U32, +l: L3, +m: Q2, +k: K, v: V, +pw: Cand, f: F) -> F & V:
  match more:
    case True{}:
      L3{+il, _, _} = l
      Q2{+m0, +m1} = m
      K{_, _, +nc} = k
      Cand{_, +w0, +w1, _} = pw
      floop.back(start, nc, l, m, k, pw, find(Q2{(m0 - w0 : U32), (m1 - w1 : U32)}, start, il, k, v, f))
    case False{}:
      floop.back(start, end, l, m, k, pw, dump(v, f))

# cchPhraseLength += pw->cchLength; --cpwLast; ppwStart++
@unsafe def floop.back(+start: U32, +end: U32, +l: L3, +m: Q2, +k: K, +pw: Cand, r: F & V) -> F & V:
  Cand{_, _, _, +wl} = pw
  (f, v) = r
  V{+len, +last, +h, +n} = v
  floop((start + 1 : U32), end, l, m, k, V{(len + wl : U32), (last - 1 : U32), h, n}, f)

# anagram_DumpWords: the solution's words into the buffer, each followed by
# a space, then a 0; then the buffer up to its 0 into the hash
# ---------------------------------------------------------------------------

@unsafe def dump(v: V, f: F) -> F & V:
  V{+len, +last, +h, +n} = v
  dump.fin(len, last, h, n, dw(0, last, 0, f))

@unsafe def dump.fin(+len: U32, +last: U32, +h: U32, +n: U32, r: F & U32) -> F & V:
  (f, +off) = r
  F{al, byf, dict, cand, sol, buf} = f
  dump.h(len, last, n, al, byf, dict, cand, sol, hb(0, (off - 1 : U32), h, buf))

@unsafe def dump.h(+len: U32, +last: U32, +n: U32, al: Array<Letter>, byf: Array<U32>, dict: Array<U32>, cand: Array<Cand>, sol: Array<Cand>, r: Array<U32> & U32) -> F & V:
  (buf, +h) = r
  (F{al, byf, dict, cand, sol, buf}, V{len, last, h, (n + 1 : U32)})

# for (i = 0; i < cpwLast; i++): word i, then a space
@unsafe def dw(+i: U32, +last: U32, +off: U32, f: F) -> F & U32:
  dw.go(U32.is_lt(i, last), i, last, off, f)

@unsafe def dw.go(more: Bool, +i: U32, +last: U32, +off: U32, f: F) -> F & U32:
  match more:
    case True{}:
      F{al, byf, dict, cand, sol, buf} = f
      dw.pw(i, last, off, al, byf, dict, cand, buf, wget(sol, i))
    case False{}:
      F{al, byf, dict, cand, sol, buf} = f
      (F{al, byf, dict, cand, sol, buf[off] <- 0}, (off + 1 : U32))

@unsafe def dw.pw(+i: U32, +last: U32, +off: U32, al: Array<Letter>, byf: Array<U32>, dict: Array<U32>, cand: Array<Cand>, buf: Array<U32>, r: Array<Cand> & Cand) -> F & U32:
  (sol, pw) = r
  Cand{+at, _, _, _} = pw
  dw.cp(i, last, off, at, 0, al, byf, cand, sol, buf, dict[at])

# for (j = 0; pchWord[j] != '\0'; j++) buffer[offset + j] = pchWord[j]
@unsafe def dw.cp(+i: U32, +last: U32, +off: U32, +at: U32, +j: U32, al: Array<Letter>, byf: Array<U32>, cand: Array<Cand>, sol: Array<Cand>, buf: Array<U32>, r: Array<U32> & U32) -> F & U32:
  (dict, +c) = r
  dw.ch(U32.is_ne(c, 0), i, last, off, at, j, c, al, byf, dict, cand, sol, buf)

@unsafe def dw.ch(more: Bool, +i: U32, +last: U32, +off: U32, +at: U32, +j: U32, +c: U32, al: Array<Letter>, byf: Array<U32>, dict: Array<U32>, cand: Array<Cand>, sol: Array<Cand>, buf: Array<U32>) -> F & U32:
  match more:
    case True{}:
      dw.cp(i, last, off, at, (j + 1 : U32), al, byf, cand, sol, buf[(off + j : U32)] <- c, dict[(at + j + 1 : U32)])
    case False{}:
      dw((i + 1 : U32), last, (off + j + 1 : U32), F{al, byf, dict, cand, sol, buf[(off + j : U32)] <- 32})

# h = h * 31 + buffer[i] for i from i to e
@unsafe def hb(+i: U32, +e: U32, +h: U32, buf: Array<U32>) -> Array<U32> & U32:
  hb.go(U32.is_lt(i, e), i, e, h, buf)

@unsafe def hb.go(more: Bool, +i: U32, +e: U32, +h: U32, buf: Array<U32>) -> Array<U32> & U32:
  match more:
    case True{}:
      hb.at(i, e, h, buf[i])
    case False{}:
      (buf, h)

@unsafe def hb.at(+i: U32, +e: U32, +h: U32, r: Array<U32> & U32) -> Array<U32> & U32:
  (buf, +c) = r
  hb((i + 1 : U32), e, (h * 31 + c : U32), buf)

# anagram_main: per phrase, anagram_Reset, anagram_BuildMask,
# anagram_AddWords, anagram_SortCandidates and anagram_FindAnagram
# ------------------------------------------------------------------

# all the arrays: the dictionary (C: anagram_pchDictionary, its own layout),
# each word's offset (C: the driver's anagram_wordAt), the phrase's letters,
# auGlobalFrequency, achByFrequency, BuildWord's cchFrequency, the
# candidates, the solution and the answer buffer
type G is Type:
  G{dict: Array<U32>, wat: Array<U32>, al: Array<Letter>, gf: Array<U32>, byf: Array<U32>, cf: Array<U32>,
    cand: Array<Cand>, sol: Array<Cand>, buf: Array<U32>}

# achByFrequency[i] = i
def iota(c: Nat, +i: U32, a: Array<U32>) -> Array<U32>:
  match c:
    case 0n:
      a
    case 1n+p:
      iota(p, (i + 1 : U32), a[i] <- i)

# Reset, then the phrase's letter counts
@unsafe def phrase(s: String, +w: U32, g: G, v: V) -> G & V:
  G{dict, wat, al, gf, byf, cf, cand, sol, buf} = g
  phrase.tab(w, v, dict, wat, zero(26n, 0, gf), zero(26n, 0, byf), cf, zerow(100n, 0, cand), sol, buf, tab(s, 0, zerol(26n, 0, al)))

@unsafe def phrase.tab(+w: U32, v: V, dict: Array<U32>, wat: Array<U32>, gf: Array<U32>, byf: Array<U32>, cf: Array<U32>, cand: Array<Cand>, sol: Array<Cand>, buf: Array<U32>, r: Array<Letter> & U32) -> G & V:
  (al, +len) = r
  phrase.mask(len, v, dict, byf, cf, cand, sol, buf, masks(26n, 0, 0, 0, BM{al, gf, Q2{0, 0}, Q2{0, 0}}), wat[w])

# AddWords from word w's offset
@unsafe def phrase.mask(+len: U32, v: V, dict: Array<U32>, byf: Array<U32>, cf: Array<U32>, cand: Array<Cand>, sol: Array<Cand>, buf: Array<U32>, bm: BM, r: Array<U32> & U32) -> G & V:
  BM{al, gf, mask, sign} = bm
  (wat, +o) = r
  phrase.add(len, v, mask, sign, wat, byf, sol, buf, walk(True{}, o, o, len, 0, dict, WS{al, gf, cf, cand}))

@unsafe def phrase.add(+len: U32, v: V, +mask: Q2, +sign: Q2, wat: Array<U32>, byf: Array<U32>, sol: Array<Cand>, buf: Array<U32>, r: Array<U32> & WS & U32) -> G & V:
  (dict, ws, nc0) = r
  WS{al, gf, cf, cand} = ws
  +nc = nc0
  phrase.go(U32.is_eq(nc, 0) || U32.is_eq(len, 0), len, nc, v, mask, sign, dict, wat, al, gf, byf, cf, cand, sol, buf)

@unsafe def phrase.go(skip: Bool, +len: U32, +nc: U32, v: V, +mask: Q2, +sign: Q2, dict: Array<U32>, wat: Array<U32>, al: Array<Letter>, gf: Array<U32>, byf: Array<U32>, cf: Array<U32>, cand: Array<Cand>, sol: Array<Cand>, buf: Array<U32>) -> G & V:
  match skip:
    case True{}:
      (G{dict, wat, al, gf, byf, cf, cand, sol, buf}, v)
    case False{}:
      phrase.sort(len, nc, v, mask, sign, dict, wat, al, cf, cand, sol, buf, q.sort(0, 26, 1, QS{iota(26n, 0, byf), gf}))

# cpwLast = 0; FindAnagram(aqMainMask, apwCand, 0)
@unsafe def phrase.sort(+len: U32, +nc: U32, v: V, +mask: Q2, +sign: Q2, dict: Array<U32>, wat: Array<U32>, al: Array<Letter>, cf: Array<U32>, cand: Array<Cand>, sol: Array<Cand>, buf: Array<U32>, qs: QS) -> G & V:
  V{_, _, +h, +n} = v
  Q2{+s0, +s1} = sign
  QS{byf, gf} = qs
  phrase.fin(wat, gf, cf, find(mask, 0, 0, K{s0, s1, nc}, V{len, 0, h, n}, F{al, byf, dict, cand, sol, buf}))

@unsafe def phrase.fin(wat: Array<U32>, gf: Array<U32>, cf: Array<U32>, r: F & V) -> G & V:
  (f, v) = r
  F{al, byf, dict, cand, sol, buf} = f
  (G{dict, wat, al, gf, byf, cf, cand, sol, buf}, v)

def P0() -> String:
  "todd austin"

def P1() -> String:
  "john alledy"

def P2() -> String:
  "mary updike"

# anagram_main(k): the three phrases, AddWords from word k mod 2279
@unsafe def run1(+k: U32, g: G, v: V) -> G & V:
  run1.b((k % 2279 : U32), phrase(P0(), (k % 2279 : U32), g, v))

@unsafe def run1.b(+w: U32, r: G & V) -> G & V:
  (g, v) = r
  run1.c(w, phrase(P1(), w, g, v))

@unsafe def run1.c(+w: U32, r: G & V) -> G & V:
  (g, v) = r
  phrase(P2(), w, g, v)

@unsafe def runs(n: Nat, +k: U32, g: G, v: V) -> V:
  match n:
    case 0n:
      v
    case 1n+p:
      runs.at(p, k, run1(k, g, v))

@unsafe def runs.at(p: Nat, +k: U32, r: G & V) -> V:
  (g, v) = r
  runs(p, (k + 1 : U32), g, v)

# anagram_ReadDict: the words, separated by spaces, into the dictionary's
# layout (C: byte 0 the entry's size, its letter count, the word and a 0),
# each entry's offset into wat
# ------------------------------------------------------------------------

type RD is Type:
  RD{dict: Array<U32>, wat: Array<U32>, base: U32, wi: U32}

@unsafe def rd(s: String, +p: U32, +cl: U32, st: RD) -> RD:
  match s:
    case SNil{}:
      st
    case SCon{+c, t}:
      rd.at(U32.is_eq(Char.to_u32(c), 32), Char.to_u32(c), t, p, cl, st)

@unsafe def rd.at(space: Bool, +c: U32, t: String, +p: U32, +cl: U32, st: RD) -> RD:
  match space:
    case True{}:
      RD{dict, wat, +base, +wi} = st
      +e = (p + 1 : U32)
      dict[p] <- 0
      dict[base] <- (e - base : U32)
      rd(t, (e + 2 : U32), 0, RD{dict[(base + 1 : U32)] <- cl, wat[wi] <- base, e, (wi + 1 : U32)})
    case False{}:
      RD{dict, wat, +base, +wi} = st
      rd(t, (p + 1 : U32), Bool.pick(U32, isalpha(c), (cl + 1 : U32), cl), RD{dict[p] <- c, wat, base, wi})

# the next chunk of words, from the current base
@unsafe def rd.chunk(s: String, st: RD) -> RD:
  RD{dict, wat, +base, +wi} = st
  rd(s, (base + 2 : U32), 0, RD{dict, wat, base, wi})

# the final 0
def rd.fin(st: RD) -> Array<U32> & Array<U32>:
  RD{dict, wat, +base, _} = st
  (dict[base] <- 0, wat)

# The dictionary (C: anagram_dictionary), a chunk a def
# ------------------------------------------------------

def dict0() -> String:
  "2nd 4th 8th a ABA aback abash abbas abbey abed abet abort abut Accra ACM acorn Acts Ada adapt added addle Adele Aden admix adore adult affix afire aft agate agave Agee agent agile Agnew agone ahoy Aida aim Ainu airy Ajax Alamo alarm alb Alcoa alder Aleck alert algae alia alike alive allay alley Allis "

def dict1() -> String:
  "allow ally Allyn aloe aloha along aloud also alter Alton Alva amaze amber ami amigo amiss Amman Amoco amok Amos ample amra amy Andes angel Angie angry Angus Anne annex annoy annul ante any apex apple apron apt arch argue Aries arm army aroma array arrow Artie arty arum a's ash ashen ashy askew assai Assam "

def dict2() -> String:
  "Astor ate atlas atone audit Aug augur auk aural avid avoid avow awash awe awn awry axe axial axis axon Ayers Aztec b babe Bach bad bait baldy balm balsa bam ban bane banjo barb barn baron basal Basel basil bassi baste batch Bates batik Bator bawd bay bayed bayou be beak bean beard beat beck Becky bed "

def dict3() -> String:
  "bedim bee beech beep beet befit beg begin beige Bela belch belt beman bench Benny bent Benz berth beset bet betel Bette bevy Bible bide big bile bilk binge bit bite black blanc bland blare blat blaze bled blest blind Blinn bliss blitz blob blond blood bloom blot blown blue bluff Blum blur board boat bock "

def dict4() -> String:
  "bog bogy boil Boise bomb bon bong bonus bonze booby book booky boon booze bore Boris boron Bosch bosom bound bourn bowel boy Boyce bract Brady brag brake brant brass Braun bravo bread bream breve brew briar Brice brief bring briny broad broth brunt BSTJ bub buck Budd buddy Buick built bulge bulky bum "

def dict5() -> String:
  "bump bunch bundy bunk Burch burg burl Burma burnt Burr bury bush bushy bust busy butte butyl buyer by bylaw Byrd byte cab cable cacao cacti Cairo Caleb call calm canal canoe canon can't cap caper capo card Carey Carib Carla carol carve cash caste catch cater caulk cause CBS cedar cent Cetus Chad chaff "

def dict6() -> String:
  "chair champ char chasm chaw cheat cheer chef Chen chew chick chief Chile chill chine chip chock choir chomp chose Chris chuff chum chump CIA cinch cite city clad clan clank Clara Claus claw clean cleat clerk clime cling clink Clio clod clomp cloth clove cluck clump clung Clyde cobra coco coda Cody Cohn "

def dict7() -> String:
  "coin col Colby coney Congo cony cool coon copra copy Corey corn corps cos cosy couch cough count coup cove cowry coy CPA crack craft Craig crank crash crate crawl craze creak cream credo creek Creon crept crest crew crib crime crimp crisp crock croft crone crook crowd CRT crumb crump crush crux cub cube "

def dict8() -> String:
  "cuff cup Cupid cur curb curie cusp cute cycad cynic d daffy dairy daisy dally dame Damon Dan dance Dane dank Dante Dar darn dart dash davit day De deaf deal death debit Dec decal Dee Deere deify deity Della delta demur den Denny dense deny depth desk deus devil dewar Dhabi diary dick dicta did die Diego "

def dict9() -> String:
  "diety dill din dine dirty disc ditch dive DNA dock Dodd doff dogma dolce doll dolly done door dope Doric dose dote doubt Doug dove dowel doze Dr Draco drama drape drawl dread dreg dress drew drib drier drill drip dross drown druid drunk dry du Duane ducat duct duel duff Duffy Dugan duke dull dulse duly "

def dict10() -> String:
  "dump dumpy dunce dunk dupe dusky dwarf dwelt Dwyer dyer Dyke dyne each eager ear earn ease eat eater Eben Ecole Eden edge edgy edict Edith EDT eel eft egg Egypt eject el elan elate elect elfin elide elk Ella Ellis Elmer else Elton elude elves ember Emile Emory Eng Engle Enid Enos enter envoy epoxy equal "

def dict11() -> String:
  "erase ere erg Erich Ernst Eros err Errol Ervin e's essay ester Ethan Ethel ethic ethos etude Eva Evans event evict exact exam excel exit eye f Faber fable facet fad faery fag fail faint fairy fake fang fare faro fatal fatty fault faun Faust fay FBI fee feed feign Felix Fermi ferry fest fetch fetus few "

def dict12() -> String:
  "fiend fiery fifth fig fight filet film finch fine finny fire first fish Fisk fist Fitch flack flak flaky flame flank flare flat flax flea fled flee fleet flint flit flock flog flow Floyd flub fluke flute Flynn FM foal focal Foley folk fond food foot fop fore forge form fort forth forty Foss foul fowl "

def dict13() -> String:
  "FPC frame Franz Frau fray freed fresh friar fro frog from frost frown fry fuel full fun fur furry fussy g gaff gag Gail Galen gall game gamma gap gar garb gas gasp gate gauge gaur gavel gawk gay gecko gel gem Gemma gene genie genre genus germ Gerry get giant gibby gig gild gilt gin Gino given glare gleam "

def dict14() -> String:
  "glee glib glint gloat glow glut GMT gnaw gnome GNP god Goff gogo golf Goode goof goose gore gory got gourd GPO grace Graff grape grasp grate gravy graze grebe greed Greek Gregg grew grid grime Grimm gripe grit groan gross grout grow grown grub grunt GSA guano guess guide guile guise gules gull gulp gumbo "

def dict15() -> String:
  "gun gunky guru gush gust gusto guy Gwyn gyp gyro Habib hack had Hades Hagen Hahn haiku hale halma ham Haney Hans hard hare hark harm harsh haste hasty hatch hater hawk Haydn hazel he Healy hear heart heave heavy hedge heel hefty Heinz held he'll hemp hertz hew hex hi hick Hicks hike hilum hind hip hippy "

def dict16() -> String:
  "hire his hive hobby hoc Hoff hogan Hokan hole Holm holt home homo hondo hood hook hoop hoot hope horn hose hot hound hovel how howdy hub hubby hue huff huge huh hull human Hun hung hunk hurt hurty hutch hydra hyena hymen i ibid IBM icon I'd Idaho ideal idiot idol IEEE iffy igloo iii ileum Iliad ill Ilona "

def dict17() -> String:
  "image in inapt Inca incur India inert infer infra Inman inn input ionic Iowa ipso IR Iran irate Irene Irish Irma is Ising Islam isle Italy it'd Ito iv ivy j JACM jag James Jane Janos Japan Jason jaw jean jeep Jeres jerky jess jet jewel jig jilt Jo job jog join joke jolt Jonas joule joust joy Juan judge "

def dict18() -> String:
  "judo Judy juju juke julep jump junco junky junta jure jut Kafka kapok Karp Kathy Kay Keats keel keg kelly Kemp Kent Kenya kerry Kevin keyed khaki Khmer kick Kiev kin Kiowa kirk kiss kite kiva Klan Kline knee Knott Knox koala Kong Korea kraft kraut Kuhn Kurd lac lack lad ladle lag lain laity lam lame lamp "

def dict19() -> String:
  "lance lane Lange Laos lapel lard Lares Lars last late Latin latus law lay layup lazy leach leafy leak leapt learn leash leave ledge leech left leg leggy Leila lemma Lena lens Leo Leona lest level levy lewd liar lice lick lie lien life lift liken lilac Lilly lily limb limit line lingo link Linus Lise lisp "

def dict20() -> String:
  "live livre load loam loan lob lobby local lock Loeb Logan logic loin Loki loll Lomb long loon loose loot lope lord Loren lose lossy Lotte loud lousy low Lowe loy l's LTV Lucas lucky luge Luis lumen lumpy lunar Lund Lura lure lurk lusty Lydia lying Lynn Lyon Lyra m Mabel mace macho macro madam magi magna "

def dict21() -> String:
  "mail main make Malay male mall malt mamma mane mania manic manna Mans Mao map mar Mardi maria Marin Mario Mars Mary mask mast mat mate mater matte maul Mavis maxim Maya Mayer Mayo mayst maze me meal meaty media meet meld melt men Menlo merge Merle merry mesh messy metro mew Meyer mezzo mica midst mien "

def dict22() -> String:
  "mig mila milk Mills milt Mimi mince mine mini mink minor minot minus Mira mire mirth Missy misty mite mitre mixup mob Mobil mock model Moen Mohr moist molar mole month moody Moore moral Moran morn Moser moss most motel moth motif motor motto mousy Moyer Mrs m's mud muggy Muir mulch mule mull mum mummy "

def dict23() -> String:
  "muon mural murre mushy musk must Muzo my Myers mynah Myra NAACP Nagy naive name Nancy nap nary nasal natal NATO navy Nazi NBC NCR ne near neath Ned need needy Nehru Nell neon Nero net Neva neve new nice niche Niger night Nikko Nile Niobe nitty NJ no Noah Nobel nodal noise Nolan nolo noon nor nose notch "

def dict24() -> String:
  "Nov now n's NTIS nude numb nurse NY oaf oaken oar oasis oath obey objet ocean Oct ode o'er off often ogle Okay old oldy olive Olson omit once only onset onus onyx ooze opera opium opt opus orb Orin Orion osier ought our out ovate over Ovid owing ox oxeye oxide Ozark p Pablo pace pack pact padre pagan "

def dict25() -> String:
  "Paine pale palm pane pansy Paoli papa papaw pappy parch pare Paris park Parks parse Paso passe past path Patsy Paul Pauli pax PBS peace peak Pease peck pedal pee peek peep pen penny pep Pepsi Perez perk Perle Perth peste Pete petri petty pewee PhD phi phon phony phyla piano piece pilot pinch ping pink "

def dict26() -> String:
  "pinto pious pipe pique piss pithy pity pixy place plain plane plate Plato play plaza plead pluck plug plump plunk plus pod podia Poe poesy pogo poi poise poke polis Polk poll polo Ponce pond pool poop pop porch pork Porte Porto posh posse post pour pow Prado Pratt pray press prey price pride prig prime "

def dict27() -> String:
  "prior probe Prof prone p's psych pub puck puffy Pugh pull puma pun punky puny pupal puppy pure purl pus PVC Pyle Pyrex Qatar quack quaff quash queen quell query queue quick quill quint quirt quo quote rabat rabbi radar radio radix Rae rag rail rajah Ralph Ramo ran Rand randy Raoul rape rare rasp rata "

def dict28() -> String:
  "rater rave raven razor R&D reach ready real reb reck reedy reek Reese regal Reid relax reman Rena rend ret retch Rhea rheum rhino Rhoda rib rice rick rid rifle rig rigid rill rim rimy rink Rio rip ripen rise risk rite rival river road roar rob robe robin rodeo roe roil role Roman Rome romp roof room roost "

def dict29() -> String:
  "Rosen rot rouge round rout rove Roy Royce r's Ruben ruby rude Rudy rug rule rummy run rung runt rupee ruse rusk Russo rusty Ruth rutty Ryan rye sa sabra sad sag sage sake sale Salk salty salve Sam same Samoa sane sank Santa Sao sappy Sarah sari satyr Saudi Sault save savvy SC scald scalp scarf scat SCM "

def dict30() -> String:
  "scold scoot Scot scram scrub scud scull scum SD seal seamy sect sedge seedy seen seize semi sepal Sepoy septa serge serif servo set Seton setup sewn shad shag shah shaky shall shank shard Shari shaw Shea shed sheer shied shift shill shin shirk shish shoo shore shout shrew shrub shunt SIAM sib sibyl side "

def dict31() -> String:
  "sigh sigma silk silly silt Simon since sinew singe sinh Sioux sir siva sixty skeet skew skid skimp skulk Skye slab slag slake slap slay sleep sleet slick slim slimy slog slosh sloth slow slug slum slung slurp sly small smile smith smog smoky snack snark sneer snell snip snoop snore snow snub snug so soap "

def dict32() -> String:
  "soar soft soggy sold sole solid Solon solve some son sonny soon sorb sore sort south sow spa spade spare spark spasm spate spawn spear speed spell Spica spicy spiky spire Spiro splay spoil spook spool spore spout spree sprue spur spy squaw s's St stag staid stair stale stall stamp stand stark stash state "

def dict33() -> String:
  "stay stead steak steam steed Steen steer stern stew stile stilt stock stole stone stood stool stop storm story stove strap straw strip strum stud study stung stunt Sturm styli suave such sud sue Suez suit sulky sung sunny sup supra surge Sus sushi swank swap swear swelt swig swine swish swiss sword swung "

def dict34() -> String:
  "Syria syrup tab tabu tacit taffy Tahoe take tale talk tamp tang tango tanh Tanya tap tape tapir tappa tar tardy tarry task tasty tate tawny taxi teach tease tecum Telex tempt tenon tense tepid terry Tess Texas Thai than that Thea thee them then theta they thick thigh thin thing third three threw thug "

def dict35() -> String:
  "thus ti tibet tic tid tidy tied tift til tile tilt Timex Timon tinge tipsy tire tit tithe title TNT toad today tog Togo toil token told tome tommy tonal tong Toni tonk tony tool tooth top tor torch tori torr torso torus total totem tout tower town toxin track Tracy trag trail trait tramp trap tread tree "

def dict36() -> String:
  "trend tress trial tribe trill tripe troll troop trout truck Trudy trunk trust TRW t's TTL tub tube tuck Tudor tuft tulle tum tuna tune tunic Turin turk turn tusk tutu tweak twice twill twine twirl twit two tying ugly ultra umbra uncle union unite upend upper upset Upton urban urine us usage use USGS USIA "

def dict37() -> String:
  "usual usurp Utah utile v vade vague vain valid valve van vase vast Veda veer vein Vella venom Venus verb Verde versa vest vetch vex via vicar Vichy Vida vie Viet vigil viii villa vise visor vitae Vito viva vixen vocal voice Volta vowel v's w wack wacky wad wade wafer wag wah wail wait waive waken wale "

def dict38() -> String:
  "wally wan war ward ware warm warp warty was washy water watt Watts way Wayne weal wean wear web weber we'd wedge weed week Wei weird Welch well welsh wept were west wet wharf whee whelm when which whim whir whisk white whiz whoa whole whoop whop whose why widen widow wield Wier wile will Wilma wilt win "

def dict39() -> String:
  "winch wino wipe wise wispy witch withy witty woe wok wolve womb Wong Woods wool wop wordy work worm worse worst wove wow wreck wrest wrist Wu Wyatt Wylie Wyner x xenon x's yacht Yale yam yang yarn Yates year yeast Yeats Yemen yield yip yodel yoga yoke yore you'd y's Yves YWCA Zeiss zest zig zing zip Zoe "

def dict40() -> String:
  "zoo "

@unsafe def readdict() -> Array<U32> & Array<U32>:
  rd.fin(rd.chunk(dict40(), rd.chunk(dict39(), rd.chunk(dict38(), rd.chunk(dict37(), rd.chunk(dict36(), rd.chunk(dict35(), rd.chunk(dict34(), rd.chunk(dict33(), rd.chunk(dict32(), rd.chunk(dict31(), rd.chunk(dict30(), rd.chunk(dict29(), rd.chunk(dict28(), rd.chunk(dict27(), rd.chunk(dict26(), rd.chunk(dict25(), rd.chunk(dict24(), rd.chunk(dict23(), rd.chunk(dict22(), rd.chunk(dict21(), rd.chunk(dict20(), rd.chunk(dict19(), rd.chunk(dict18(), rd.chunk(dict17(), rd.chunk(dict16(), rd.chunk(dict15(), rd.chunk(dict14(), rd.chunk(dict13(), rd.chunk(dict12(), rd.chunk(dict11(), rd.chunk(dict10(), rd.chunk(dict9(), rd.chunk(dict8(), rd.chunk(dict7(), rd.chunk(dict6(), rd.chunk(dict5(), rd.chunk(dict4(), rd.chunk(dict3(), rd.chunk(dict2(), rd.chunk(dict1(), rd.chunk(dict0(), RD{Array.new(U32, 15n, 0), Array.new(U32, 12n, 0), 0, 0}))))))))))))))))))))))))))))))))))))))))))


def show(+r: Nat, v: V) -> String:
  V{_, _, +h, +n} = v
  "runs " ++ Nat.show(r) ++ " anagrams " ++ U32.show(n) ++ " hash " ++ U32.show(h)

@unsafe def run.go(+n: Nat, r: Array<U32> & Array<U32>) -> String:
  (dict, wat) = r
  show(n, runs(n, 0, G{dict, wat, Array.new(Letter, 5n, Letter{0, 0, 0, 0}), Array.new(U32, 5n, 0), Array.new(U32, 5n, 0),
    Array.new(U32, 5n, 0), Array.new(Cand, 7n, Cand{0, 0, 0, 0}), Array.new(Cand, 6n, Cand{0, 0, 0, 0}), Array.new(U32, 5n, 0)},
    V{0, 0, 0, 0}))

@unsafe def run(+n: Nat) -> String:
  run.go(n, readdict())

def main() -> IO(Unit):
  do IO<Unit>:
    args : List<String> <- IO.args()
    IO.print(run(Nat.mul(12000n, List.length(&1, String, args))))
