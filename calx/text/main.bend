# Origin: written for this repository (nicolas-abril/bend-benchmarks).
# A Bend port of ellipog/calx @ 662de4a008, bench/suite/text/text.c (the
# workload of text.calx and text.py); deviations in calx/README.md.
# Licence: MIT (LICENSES/calx-MIT, for the program it ports).
#
# text: building and taking apart text. n CSV-like lines
# "i,user<i % 1000>,<i * 7 % 10007>.<i % 100, two digits>,<word i % 5>\n"
# are formatted onto one byte buffer; each line is split at its commas, and
# the fourth field upper-cased, the second and the third joined with " | "
# onto a second buffer; the lines whose second field is "user42" are
# counted; and every "user" in the second buffer is replaced by "u" in a
# third. Prints the lengths of the three buffers and the count. As in
# text.c, a buffer is an array of bytes (an Array<U32>, a byte a slot), its
# length and its capacity, grown by doubling (copied into an array twice as
# deep) when a write would pass the capacity. n = 1,000,000 times the number
# of command-line words (calx's size).

import Base

# A buffer: bytes p[0 .. len), capacity cap (a power of two, or 0 at first)
type Buf is Type:
  Buf{p: Array<U32>, len: U32, cap: U32}

# Two arrays handed back together: one read from, one written to
type P2 is Type:
  P2{src: Array<U32>, dst: Array<U32>}

# A buffer and the array read into it
type X is Type:
  X{src: Array<U32>, b: Buf}

def buf.new() -> Buf:
  Buf{Array.new(U32, 0n, 0), 0, 0}

# reserve(): the capacity doubled (from 64) until need fits
def cap.for(f: Nat, +cap: U32, +need: U32) -> U32:
  match f:
    case 0n:
      cap
    case 1n+q:
      Bool.pick(U32, (need > cap : U32),
        cap.for(q, Bool.pick(U32, U32.is_zero(cap), 64, (cap * 2 : U32)), need),
        cap)

# k bytes of src from i copied to dst from j; up: upper-case a .. z; r:
# src and its byte at i
def cp(k: Nat, +up: Bool, +i: U32, dst: Array<U32>, +j: U32,
       r: Array<U32> & U32) -> P2:
  match k:
    case 0n:
      (src, c) = r
      P2{src, dst}
    case 1n+q:
      (src, +c) = r
      +v = Bool.pick(U32, up && (c >= 97 : U32) && (c <= 122 : U32),
        (c - 32 : U32), c)
      cp(q, up, (i + 1 : U32), (dst[j] <- v), (j + 1 : U32),
        src[(i + 1 : U32)])

def realloc(+len: U32, +nc: U32, p: P2) -> Buf:
  P2{old, dst} = p
  Buf{dst, len, nc}

def reserve.to(p: Array<U32>, +len: U32, +nc: U32) -> Buf:
  realloc(len, nc, cp(U32.to_nat(len), False{}, 0,
    Array.new(U32, U32.log2(nc), 0), 0, p[0]))

def reserve.if(big: Bool, p: Array<U32>, +len: U32, +cap: U32, +need: U32) -> Buf:
  match big:
    case True{}:
      reserve.to(p, len, cap.for(32n, cap, need))
    case False{}:
      Buf{p, len, cap}

def reserve(b: Buf, +more: U32) -> Buf:
  Buf{p, +len, +cap} = b
  reserve.if((len + more > cap : U32), p, len, cap, (len + more : U32))

# The literal s's bytes written at at
def wstr(s: String, a: Array<U32>, +at: U32) -> Array<U32>:
  match s:
    case SNil{}:
      a
    case SCon{Chr{+c}, t}:
      wstr(t, (a[at] <- c), (at + 1 : U32))

# append(): n bytes of src from i, upper-cased if up
def append.fin(+cap: U32, +len: U32, p: P2) -> X:
  P2{src, dst} = p
  X{src, Buf{dst, len, cap}}

def append.r(+up: Bool, src: Array<U32>, +i: U32, +n: U32, b: Buf) -> X:
  Buf{p, +len, +cap} = b
  append.fin(cap, (len + n : U32), cp(U32.to_nat(n), up, i, p, len, src[i]))

def append(b: Buf, +up: Bool, src: Array<U32>, +i: U32, +n: U32) -> X:
  append.r(up, src, i, n, reserve(b, n))

# append() of a literal of n bytes
def lit.r(s: String, +n: U32, b: Buf) -> Buf:
  Buf{p, +len, +cap} = b
  Buf{wstr(s, p, len), (len + n : U32), cap}

def lit(b: Buf, s: String, +n: U32) -> Buf:
  lit.r(s, n, reserve(b, n))

# memchr(): the first index from p, below p + f, whose byte is c; p + f if
# none. A step looks at one byte.
type FS is Type:
  FHit{a: Array<U32>, p: U32}
  FGo{a: Array<U32>, p: U32}

def fstep.if(hit: Bool, a: Array<U32>, +p: U32) -> FS:
  match hit:
    case True{}:
      FHit{a, p}
    case False{}:
      FGo{a, p}

def fstep.at(+p: U32, +c: U32, r: Array<U32> & U32) -> FS:
  (a, +x) = r
  fstep.if(U32.is_eq(x, c), a, p)

def fstep(a: Array<U32>, +p: U32, +c: U32) -> FS:
  fstep.at(p, c, a[p])

# st: the step at p; f: the bytes left after p
def find.go(f: Nat, +c: U32, st: FS) -> Array<U32> & U32:
  match f st:
    case _ FHit{a, p}:
      (a, p)
    case 0n FGo{a, +p}:
      (a, (p + 1 : U32))
    case 1n+q FGo{a, +p}:
      find.go(q, c, fstep(a, (p + 1 : U32), c))

def find(f: Nat, a: Array<U32>, +p: U32, +c: U32) -> Array<U32> & U32:
  match f:
    case 0n:
      (a, p)
    case 1n+q:
      find.go(q, c, fstep(a, p, c))

# memcmp() with a literal: whether the bytes of a from i are s's; r: a
# and its byte at i
def meq.go(s: String, +ok: Bool, +i: U32, r: Array<U32> & U32) ->
  Array<U32> & Bool:
  match s:
    case SNil{}:
      (a, x) = r
      (a, ok)
    case SCon{Chr{+c}, t}:
      (a, +x) = r
      meq.go(t, ok && U32.is_eq(x, c), (i + 1 : U32), a[(i + 1 : U32)])

def meq(s: String, a: Array<U32>, +i: U32) -> Array<U32> & Bool:
  meq.go(s, True{}, i, a[i])

# len == n && memcmp(...): the bytes compared only if the lengths are
def meq.if(eq: Bool, s: String, a: Array<U32>, +i: U32) -> Array<U32> & Bool:
  match eq:
    case True{}:
      meq(s, a, i)
    case False{}:
      (a, False{})

# Building
# --------

def word(+k: U32) -> String:
  Bool.pick(String, U32.is_eq(k, 0), "alpha",
  Bool.pick(String, U32.is_eq(k, 1), "beta",
  Bool.pick(String, U32.is_eq(k, 2), "gamma",
  Bool.pick(String, U32.is_eq(k, 3), "delta", "epsilon"))))

def word.len(+k: U32) -> U32:
  Bool.pick(U32, U32.is_eq(k, 1), 4, Bool.pick(U32, U32.is_eq(k, 4), 7, 5))

# the number of decimal digits of x
def ndig(+x: U32) -> U32:
  Bool.pick(U32, (x < 10 : U32), 1, Bool.pick(U32, (x < 100 : U32), 2,
  Bool.pick(U32, (x < 1000 : U32), 3, Bool.pick(U32, (x < 10000 : U32), 4,
  Bool.pick(U32, (x < 100000 : U32), 5, Bool.pick(U32, (x < 1000000 : U32), 6,
  Bool.pick(U32, (x < 10000000 : U32), 7, Bool.pick(U32, (x < 100000000 : U32), 8,
  Bool.pick(U32, (x < 1000000000 : U32), 9, 10)))))))))

# x's k digits written at j - k + 1 .. j, the last first
def wnum.go(k: Nat, a: Array<U32>, +j: U32, +x: U32) -> Array<U32>:
  match k:
    case 0n:
      a
    case 1n+q:
      wnum.go(q, (a[j] <- (48 + x % 10 : U32)), (j - 1 : U32), (x / 10 : U32))

# x in k digits at at
def wnum(a: Array<U32>, +at: U32, +k: U32, +x: U32) -> Array<U32>:
  wnum.go(U32.to_nat(k), a, (at + k - 1 : U32), x)

# snprintf(p + len, 64, "%lld,user%lld,%lld.%02lld,%s\n", ...)
def line(+i: U32, b: Buf) -> Buf:
  Buf{p, +len, +cap} = b
  +u = (i % 1000 : U32)
  +v = (i * 7 % 10007 : U32)
  +w = (i % 5 : U32)
  +a1 = (len + ndig(i) : U32)
  +a2 = (a1 + 5 + ndig(u) : U32)
  +a3 = (a2 + 1 + ndig(v) : U32)
  +a4 = (a3 + 4 + word.len(w) : U32)
  p = wnum(p, len, ndig(i), i)
  p = wstr(",user", p, a1)
  p = wnum(p, (a1 + 5 : U32), ndig(u), u)
  p = (p[a2] <- 44)
  p = wnum(p, (a2 + 1 : U32), ndig(v), v)
  p = (p[a3] <- 46)
  p = wnum(p, (a3 + 1 : U32), 2, (i % 100 : U32))
  p = (p[(a3 + 3 : U32)] <- 44)
  p = wstr(word(w), p, (a3 + 4 : U32))
  Buf{(p[a4] <- 10), (a4 + 1 : U32), cap}

# lines i .. i + k - 1, each after reserve(64)
def build(k: Nat, +i: U32, b: Buf) -> Buf:
  match k:
    case 0n:
      b
    case 1n+q:
      build(q, (i + 1 : U32), line(i, reserve(b, 64)))

# Splitting
# ---------

# The split so far: the built bytes and their length, where the next line
# starts, the second buffer, the matches
type S is Type:
  S{bt: Array<U32>, blen: U32, at: U32, out: Buf, m: U32}

def sp.fin(+blen: U32, +e: U32, +m: U32, b: Buf, r: Array<U32> & Bool) -> S:
  (bt, +hit) = r
  S{bt, blen, (e + 1 : U32), lit(b, "\n", 1),
    Bool.pick(U32, hit, (m + 1 : U32), m)}

def sp.f2(+blen: U32, +e: U32, +m: U32, +l1: U32, +c1: U32, x: X) -> S:
  X{bt, b} = x
  sp.fin(blen, e, m, b,
    meq.if(U32.is_eq(l1, 6), "user42", bt, (c1 + 1 : U32)))

def sp.f1(+blen: U32, +e: U32, +m: U32, +c1: U32, +c2: U32, +c3: U32, x: X) ->
  S:
  X{bt, b} = x
  sp.f2(blen, e, m, (c2 - c1 - 1 : U32), c1,
    append(lit(b, " | ", 3), False{}, bt, (c2 + 1 : U32), (c3 - c2 - 1 : U32)))

def sp.f3(+blen: U32, +e: U32, +m: U32, +c1: U32, +c2: U32, +c3: U32, x: X) ->
  S:
  X{bt, b} = x
  sp.f1(blen, e, m, c1, c2, c3,
    append(lit(b, " | ", 3), False{}, bt, (c1 + 1 : U32), (c2 - c1 - 1 : U32)))

def sp.c3(+blen: U32, +e: U32, +m: U32, +c1: U32, +c2: U32, out: Buf,
          r: Array<U32> & U32) -> S:
  (bt, +c3) = r
  sp.f3(blen, e, m, c1, c2, c3,
    append(out, True{}, bt, (c3 + 1 : U32), (e - c3 - 1 : U32)))

def sp.c2(+blen: U32, +e: U32, +m: U32, +c1: U32, out: Buf,
          r: Array<U32> & U32) -> S:
  (bt, +c2) = r
  sp.c3(blen, e, m, c1, c2, out,
    find(U32.to_nat((e - c2 - 1 : U32)), bt, (c2 + 1 : U32), 44))

def sp.c1(+blen: U32, +e: U32, +m: U32, out: Buf, r: Array<U32> & U32) -> S:
  (bt, +c1) = r
  sp.c2(blen, e, m, c1, out,
    find(U32.to_nat((e - c1 - 1 : U32)), bt, (c1 + 1 : U32), 44))

def sp.e(+blen: U32, +at: U32, +m: U32, out: Buf, r: Array<U32> & U32) -> S:
  (bt, +e) = r
  sp.c1(blen, e, m, out, find(U32.to_nat((e - at : U32)), bt, at, 44))

def sp.line(s: S) -> S:
  S{bt, +blen, +at, out, +m} = s
  sp.e(blen, at, m, out, find(U32.to_nat((blen - at : U32)), bt, at, 10))

type SSt is Type:
  SGo{s: S}
  SStop{s: S}

def sp.if(go: Bool, s: S) -> SSt:
  match go:
    case True{}:
      SGo{sp.line(s)}
    case False{}:
      SStop{s}

# the next line, if at < blen
def sp.next(s: S) -> SSt:
  S{bt, +blen, +at, out, +m} = s
  sp.if((at < blen : U32), S{bt, blen, at, out, m})

# lines while at < blen (f bounds the count)
def split(f: Nat, st: SSt) -> S:
  match f st:
    case _ SStop{s}:
      s
    case 0n SGo{s}:
      s
    case 1n+q SGo{s}:
      split(q, sp.next(s))

# Replacing
# ---------

# The scan for "user" (text.c's loop: memchr for 'u', then memcmp): a step
# from s ends at the hit, or at n if there is none, or goes on after a 'u'
type HS is Type:
  HDone{a: Array<U32>, h: U32}
  HGo{a: Array<U32>, s: U32}

def hstep.eq(+u: U32, r: Array<U32> & Bool) -> HS:
  (a, hit) = r
  match hit:
    case True{}:
      HDone{a, u}
    case False{}:
      HGo{a, (u + 1 : U32)}

def hstep.room(over: Bool, a: Array<U32>, +u: U32, +n: U32) -> HS:
  match over:
    case True{}:
      HDone{a, n}
    case False{}:
      hstep.eq(u, meq("user", a, u))

def hstep.u(+n: U32, r: Array<U32> & U32) -> HS:
  (a, +u) = r
  hstep.room((u + 4 > n : U32), a, u, n)

def hstep(a: Array<U32>, +s: U32, +n: U32) -> HS:
  hstep.u(n, find(U32.to_nat((n - s : U32)), a, s, 117))

def hunt(f: Nat, +n: U32, st: HS) -> Array<U32> & U32:
  match f st:
    case _ HDone{a, h}:
      (a, h)
    case 0n HGo{a, s}:
      (a, n)
    case 1n+q HGo{a, +s}:
      hunt(q, n, hstep(a, s, n))

# The replacement so far: the second buffer's bytes and length, where the
# scan is, the third buffer
type R is Type:
  R{out: Array<U32>, n: U32, at: U32, rep: Buf}

def rp.rest(+n: U32, +at: U32, x: X) -> R:
  X{out, b} = x
  R{out, n, at, b}

def rp.lit(+n: U32, +h: U32, x: X) -> R:
  X{out, b} = x
  R{out, n, (h + 4 : U32), lit(b, "u", 1)}

def rp.hit.if(none: Bool, out: Array<U32>, +n: U32, +at: U32, +h: U32, rep: Buf) ->
  R:
  match none:
    case True{}:
      rp.rest(n, n, append(rep, False{}, out, at, (n - at : U32)))
    case False{}:
      rp.lit(n, h, append(rep, False{}, out, at, (h - at : U32)))

def rp.hit(+n: U32, +at: U32, rep: Buf, r: Array<U32> & U32) -> R:
  (out, +h) = r
  rp.hit.if(U32.is_eq(h, n), out, n, at, h, rep)

type RSt is Type:
  RGo{r: R}
  RStop{r: R}

def rp.if(go: Bool, out: Array<U32>, +n: U32, +at: U32, rep: Buf) -> RSt:
  match go:
    case True{}:
      RGo{rp.hit(n, at, rep, hunt(U32.to_nat(n), n, HGo{out, at}))}
    case False{}:
      RStop{R{out, n, at, rep}}

def rp.next(r: R) -> RSt:
  R{out, +n, +at, rep} = r
  rp.if((at < n : U32), out, n, at, rep)

# chunks while at < n (f bounds the count)
def replace(f: Nat, st: RSt) -> R:
  match f st:
    case _ RStop{r}:
      r
    case 0n RGo{r}:
      r
    case 1n+q RGo{r}:
      replace(q, rp.next(r))

# The report
# ----------

def report.rep(+blen: U32, +olen: U32, +m: U32, b: Buf) -> String:
  Buf{p, +len, cap} = b
  "built " ++ U32.show(blen) ++ "\nout " ++ U32.show(olen) ++ "\nmatches "
    ++ U32.show(m) ++ "\nreplaced " ++ U32.show(len) ++ "\n"

def report.r(+blen: U32, +olen: U32, +m: U32, r: R) -> String:
  R{out, n, at, rep} = r
  report.rep(blen, olen, m, rep)

def report.out(+blen: U32, +m: U32, b: Buf) -> String:
  Buf{p, +olen, cap} = b
  report.r(blen, olen, m, replace(U32.to_nat((olen + 1 : U32)),
    RGo{R{p, olen, 0, buf.new()}}))

def report.s(s: S) -> String:
  S{bt, +blen, at, out, +m} = s
  report.out(blen, m, out)

def report(b: Buf) -> String:
  Buf{p, +len, cap} = b
  report.s(split(U32.to_nat((len + 1 : U32)), SGo{S{p, len, 0, buf.new(), 0}}))

def main() -> IO(Unit):
  do IO<Unit>:
    args : List<String> <- IO.args()
    +n : Nat = (1000000n * List.length(&1, String, args) : Nat)
    IO.write(report(build(n, 0, buf.new())))
