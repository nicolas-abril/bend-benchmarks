# Origin: written for this repository (nicolas-abril/bend-benchmarks).
# A Bend port of kostya/benchmarks @ 5bc68b3705, json/test.js (and the input of
# json/generate_json.rb); deviations in kostya/README.md.
# Licence: MIT (LICENSES/kostya-benchmarks-MIT, for the program it ports).
#
# json: read the JSON document named by the first argument (the reference
# reads /tmp/1.json; kostya/inputs.sh writes it with generate.py), parse it
# into a tree of values (JSON.parse), then average the x, y and z of its
# "coordinates". The text is read with byte-words into an Array<U32>, four
# bytes a word, and parsed from its bytes. The values follow V8's JSON.parse:
# an array's (and an object's) values are pushed on a value stack while it is
# read, and at its end moved into storage of their own, one contiguous run of
# slots (V8: a FixedArray of exactly that size); here every run is cut from
# one growing arena, an Array<JV>, and an array value is the run's start and
# length. An object's run holds its members as (key, value) pairs. A string
# is the start and length of its bytes in the text. Numbers become F32 as
# they are read (Bend has no 64-bit float). The averages print to four
# significant digits, as JavaScript's toExponential(3) prints the
# reference's doubles.
# Usage: json FILE (kostya: /tmp/1.json, generate_json.rb's 524,288
# coordinates; here generate.py's 262,144, 57.6 MB).

import Base
import ../../tools/lib/byte-words/words.bend as W
import ../../tools/lib/byte-words/io.bend as WIO

# Values
# ------
# a parsed value, a few words in a slot of the stack or the arena: an
# array's values are the run of len slots from at in the arena, an
# object's members the run of 2 * len slots from at (key, value, ...); a
# string (or key) is len bytes from at in the text

type JV is Data:
  JNull{}
  JTrue{}
  JFalse{}
  JNum{v: F32}
  JStr{at: U32, len: U32}
  JArr{at: U32, len: U32}
  JObj{at: U32, len: U32}

# The parser's state: the text and the position; the value stack (st, sp
# values on it, sc slots) and the arena (ar, ap slots used, ac slots); or
# a SyntaxError's message, which every reader passes up
type P is Type:
  P{tx: Array<U32>, i: U32, st: Array<JV>, sp: U32, sc: U32, ar: Array<JV>, ap: U32, ac: U32}
  PFail{message: String}

# twice the slots: a copy of a and as many empty ones after it
def grow(a: Array<JV>, +cap: U32) -> Array<JV>:
  ANode{a, Array.new(JV, W.depth_for(cap), JNull{})}

def push.at(tx: Array<U32>, +i: U32, st: Array<JV>, +sp: U32, +sc: U32, ar: Array<JV>, +ap: U32, +ac: U32, v: JV, full: Bool) -> P:
  match full:
    case True{}:
      P{tx, i, Array.set(JV, grow(st, sc), sp, v), (sp + 1 : U32), (sc * 2 : U32), ar, ap, ac}
    case False{}:
      P{tx, i, Array.set(JV, st, sp, v), (sp + 1 : U32), sc, ar, ap, ac}

# push v on the value stack, the position now i
def push(p: P, +i: U32, v: JV) -> P:
  match p:
    case P{tx, _, st, +sp, +sc, ar, ap, ac}:
      push.at(tx, i, st, sp, sc, ar, ap, ac, v, U32.is_eq(sp, sc))
    case PFail{m}:
      PFail{m}

def fail(p: P, m: String) -> P:
  match p:
    case P{tx, i, st, sp, sc, ar, ap, ac}:
      PFail{m}
    case PFail{m0}:
      PFail{m0}

# the arena with room for need slots
def room(n: Nat, ar: Array<JV>, +ac: U32, +need: U32, ok: Bool) -> Array<JV> & U32:
  match n ok:
    case _ True{}:
      (ar, ac)
    case 0n False{}:
      (ar, ac)
    case 1n+q False{}:
      room(q, grow(ar, ac), (ac * 2 : U32), need, U32.is_le(need, (ac * 2 : U32)))

type SA is Type:
  SA{st: Array<JV>, ar: Array<JV>}

def mv.put(ar: Array<JV>, +j: U32, r: Array<JV> & JV) -> SA:
  (st, v) = r
  SA{st, Array.set(JV, ar, j, v)}

# the n stack slots from s to the arena from j
def mv(n: Nat, +s: U32, +j: U32, sa: SA) -> SA:
  match n sa:
    case 0n sa:
      sa
    case 1n+q SA{st, ar}:
      mv(q, (s + 1 : U32), (j + 1 : U32), mv.put(ar, j, Array.get(JV, st, s)))

def close.fin(tx: Array<U32>, +i: U32, +base: U32, +sc: U32, +ap: U32, +ac: U32, +k: U32, obj: Bool, sa: SA) -> P:
  SA{st, ar} = sa
  push(P{tx, i, st, base, sc, ar, (ap + k : U32), ac}, i,
    Bool.pick(JV, obj, JObj{ap, (k >> 1n : U32)}, JArr{ap, k}))

def close.room(tx: Array<U32>, +i: U32, st: Array<JV>, +base: U32, +sc: U32, +ap: U32, +k: U32, obj: Bool, r: Array<JV> & U32) -> P:
  (ar, +ac) = r
  close.fin(tx, i, base, sc, ap, ac, k, obj, mv(U32.to_nat(k), base, ap, SA{st, ar}))

# the values from base on the stack move to the arena: they become the
# array's (or the object's) run, and the array (object) takes their place;
# i is past its closing bracket
def close(p: P, +i: U32, +base: U32, obj: Bool) -> P:
  match p:
    case P{tx, _, st, +sp, sc, ar, +ap, +ac}:
      +k = (sp - base : U32)
      close.room(tx, i, st, base, sc, ap, k, obj, room(32n, ar, ac, (ap + k : U32), U32.is_le((ap + k : U32), ac)))
    case PFail{m}:
      PFail{m}

# Bytes
# -----

# the text from i, past white space: (text, i, its byte)
type TI is Type:
  TI{tx: Array<U32>, i: U32, c: U32}

@unsafe def ws.on(+c: U32, tx: Array<U32>, +i: U32) -> TI:
  match c:
    case 32:
      ws.go((i + 1 : U32), W.byte_at(tx, (i + 1 : U32)))
    case 10:
      ws.go((i + 1 : U32), W.byte_at(tx, (i + 1 : U32)))
    case 13:
      ws.go((i + 1 : U32), W.byte_at(tx, (i + 1 : U32)))
    case 9:
      ws.go((i + 1 : U32), W.byte_at(tx, (i + 1 : U32)))
    case _:
      TI{tx, i, c}

@unsafe def ws.go(+i: U32, r: Array<U32> & U32) -> TI:
  (tx, +c) = r
  ws.on(c, tx, i)

def ws(tx: Array<U32>, +i: U32) -> TI:
  ws.go(i, W.byte_at(tx, i))

def is_digit(+c: U32) -> Bool:
  U32.is_lt((c - 48 : U32), 10)

# Strings
# -------
# a string's bytes after the opening quote, up to the closing one: escapes
# are checked (\u is not needed by this document and fails) but stay in the
# text, which the value points into

type SR is Type:
  SR{tx: Array<U32>, i: U32, len: U32}
  SF{message: String}

@unsafe def esc.on(+c: U32, tx: Array<U32>, +s: U32, +j: U32) -> SR:
  match c:
    case 34:
      str.go(s, (j + 1 : U32), W.byte_at(tx, (j + 1 : U32)))
    case 47:
      str.go(s, (j + 1 : U32), W.byte_at(tx, (j + 1 : U32)))
    case 92:
      str.go(s, (j + 1 : U32), W.byte_at(tx, (j + 1 : U32)))
    case 98:
      str.go(s, (j + 1 : U32), W.byte_at(tx, (j + 1 : U32)))
    case 102:
      str.go(s, (j + 1 : U32), W.byte_at(tx, (j + 1 : U32)))
    case 110:
      str.go(s, (j + 1 : U32), W.byte_at(tx, (j + 1 : U32)))
    case 114:
      str.go(s, (j + 1 : U32), W.byte_at(tx, (j + 1 : U32)))
    case 116:
      str.go(s, (j + 1 : U32), W.byte_at(tx, (j + 1 : U32)))
    case _:
      SF{"Bad escaped character"}

def esc(+s: U32, +j: U32, r: Array<U32> & U32) -> SR:
  (tx, +c) = r
  esc.on(c, tx, s, j)

@unsafe def str.on(+c: U32, tx: Array<U32>, +s: U32, +j: U32) -> SR:
  match c:
    case 34:
      SR{tx, (j + 1 : U32), (j - s : U32)}
    case 92:
      esc(s, (j + 1 : U32), W.byte_at(tx, (j + 1 : U32)))
    case 0:
      SF{"Unterminated string"}
    case _:
      str.go(s, (j + 1 : U32), W.byte_at(tx, (j + 1 : U32)))

@unsafe def str.go(+s: U32, +j: U32, r: Array<U32> & U32) -> SR:
  (tx, +c) = r
  str.on(c, tx, s, j)

def str(tx: Array<U32>, +s: U32) -> SR:
  str.go(s, s, W.byte_at(tx, s))

# Numbers
# -------
# A number is read to an F32 as it is scanned: the first nine significant
# digits are kept exactly in a U32 (m, k of them); pt counts the integer
# digits from the first significant one, lz the fraction's zeros before it,
# e the exponent. The value is m / 10^(k-1) * 10^(pt - lz - 1 +- e).

type Num is Data:
  Num{m: U32, k: U32, pt: U32, lz: U32, started: Bool, e: U32, eneg: Bool}

type NR is Type:
  NR{tx: Array<U32>, i: U32, v: F32}
  NF{message: String}

def num.keep.if(+m: U32, +k: U32, +d: U32, room: Bool) -> U32 & U32:
  match room:
    case True{}:
      (U32.add(U32.mul(m, 10), d), U32.inc(k))
    case False{}:
      (m, k)

# keep the digit while fewer than nine are kept
def num.keep(+m: U32, +k: U32, +d: U32) -> U32 & U32:
  num.keep.if(m, k, d, U32.is_lt(k, 9))

def num.int.go(+d: U32, mk: U32 & U32, pt: U32, lz: U32, e: U32, en: Bool) -> Num:
  (m, k) = mk
  Num{m, k, U32.inc(pt), lz, True{}, e, en}

# an integer digit
def num.int(x: Num, +d: U32) -> Num:
  match x:
    case Num{+m, +k, pt, lz, started, e, en}:
      num.int.go(d, num.keep(m, k, d), pt, lz, e, en)

def num.frac.fin(mk: U32 & U32, pt: U32, lz: U32, e: U32, en: Bool) -> Num:
  (m, k) = mk
  Num{m, k, pt, lz, True{}, e, en}

def num.frac.go(+d: U32, x: Num, zero: Bool) -> Num:
  match x zero:
    case Num{m, k, pt, lz, False{}, e, en} True{}:
      Num{m, k, pt, U32.inc(lz), False{}, e, en}
    case Num{+m, +k, pt, lz, st, e, en} _:
      num.frac.fin(num.keep(m, k, d), pt, lz, e, en)

# a fraction digit
def num.frac(x: Num, +d: U32) -> Num:
  num.frac.go(d, x, U32.is_zero(d))

# an exponent digit
def num.exp(x: Num, +d: U32) -> Num:
  match x:
    case Num{m, k, pt, lz, st, +e, en}:
      Num{m, k, pt, lz, st, U32.add(U32.mul(e, 10), d), en}

def num.eneg(x: Num) -> Num:
  match x:
    case Num{m, k, pt, lz, st, e, en}:
      Num{m, k, pt, lz, st, e, True{}}

def num.zero() -> Num:
  Num{0, 0, 0, 0, False{}, 0, False{}}

def num.f32(x: Num) -> F32:
  match x:
    case Num{m, +k, pt, lz, False{}, e, en}:
      0.0
    case Num{m, +k, pt, lz, True{}, e, True{}}:
      F32.mul(F32.div(U32.to_f32(m), F32.pow(10.0, U32.to_f32(U32.sub(k, 1)))),
        F32.pow(10.0, F32.sub(F32.sub(F32.sub(U32.to_f32(pt), U32.to_f32(lz)), 1.0), U32.to_f32(e))))
    case Num{m, +k, pt, lz, True{}, e, False{}}:
      F32.mul(F32.div(U32.to_f32(m), F32.pow(10.0, U32.to_f32(U32.sub(k, 1)))),
        F32.pow(10.0, F32.add(F32.sub(F32.sub(U32.to_f32(pt), U32.to_f32(lz)), 1.0), U32.to_f32(e))))

def num.bad(+c: U32) -> NR:
  match c:
    case 0:
      NF{"Unexpected end of JSON input"}
    case _:
      NF{"Unexpected token in number"}

# a run of digits: each read into x by the stage's step, then the next
# stage on the first byte that is not a digit; a stage's one variant asks
# for a first digit

@unsafe def int.on(digit: Bool, tx: Array<U32>, +i: U32, +c: U32, x: Num) -> NR:
  match digit:
    case True{}:
      int.go((i + 1 : U32), num.int(x, (c - 48 : U32)), W.byte_at(tx, (i + 1 : U32)))
    case False{}:
      num.fraction(tx, i, c, x)

@unsafe def int.go(+i: U32, x: Num, r: Array<U32> & U32) -> NR:
  (tx, +c) = r
  int.on(is_digit(c), tx, i, c, x)

@unsafe def frac.on(digit: Bool, tx: Array<U32>, +i: U32, +c: U32, x: Num) -> NR:
  match digit:
    case True{}:
      frac.go((i + 1 : U32), num.frac(x, (c - 48 : U32)), W.byte_at(tx, (i + 1 : U32)))
    case False{}:
      num.exponent(tx, i, c, x)

@unsafe def frac.go(+i: U32, x: Num, r: Array<U32> & U32) -> NR:
  (tx, +c) = r
  frac.on(is_digit(c), tx, i, c, x)

@unsafe def exp.on(digit: Bool, tx: Array<U32>, +i: U32, +c: U32, x: Num) -> NR:
  match digit:
    case True{}:
      exp.go((i + 1 : U32), num.exp(x, (c - 48 : U32)), W.byte_at(tx, (i + 1 : U32)))
    case False{}:
      NR{tx, i, num.f32(x)}

@unsafe def exp.go(+i: U32, x: Num, r: Array<U32> & U32) -> NR:
  (tx, +c) = r
  exp.on(is_digit(c), tx, i, c, x)

@unsafe def one.on(+stage: U32, digit: Bool, tx: Array<U32>, +i: U32, +c: U32, x: Num) -> NR:
  match stage digit:
    case _ False{}:
      num.bad(c)
    case 0 True{}:
      int.on(True{}, tx, i, c, x)
    case 1 True{}:
      frac.on(True{}, tx, i, c, x)
    case _ True{}:
      exp.on(True{}, tx, i, c, x)

# a stage's run (0 the integer part, 1 the fraction, 2 the exponent) from
# i, with a first digit required
@unsafe def one(+stage: U32, +i: U32, x: Num, r: Array<U32> & U32) -> NR:
  (tx, +c) = r
  one.on(stage, is_digit(c), tx, i, c, x)

@unsafe def num.sign(+i: U32, x: Num, r: Array<U32> & U32) -> NR:
  (tx, +c) = r
  num.sign.on(c, tx, i, x)

# the exponent's sign or first digit, at i
@unsafe def num.sign.on(+c: U32, tx: Array<U32>, +i: U32, x: Num) -> NR:
  match c:
    case 43:
      one(2, (i + 1 : U32), x, W.byte_at(tx, (i + 1 : U32)))
    case 45:
      one(2, (i + 1 : U32), num.eneg(x), W.byte_at(tx, (i + 1 : U32)))
    case _:
      one(2, i, x, (tx, c))

# after the fraction: an exponent or the end
@unsafe def num.exponent(tx: Array<U32>, +i: U32, +c: U32, x: Num) -> NR:
  match c:
    case 101:
      num.sign((i + 1 : U32), x, W.byte_at(tx, (i + 1 : U32)))
    case 69:
      num.sign((i + 1 : U32), x, W.byte_at(tx, (i + 1 : U32)))
    case _:
      NR{tx, i, num.f32(x)}

# after the integer part: a fraction or the exponent
@unsafe def num.fraction(tx: Array<U32>, +i: U32, +c: U32, x: Num) -> NR:
  match c:
    case 46:
      one(1, (i + 1 : U32), x, W.byte_at(tx, (i + 1 : U32)))
    case _:
      num.exponent(tx, i, c, x)

# the integer part, from its first byte c at i: a 0 stands alone, any
# other digit starts a run
@unsafe def num.first(+c: U32, tx: Array<U32>, +i: U32) -> NR:
  match c:
    case 48:
      num.fraction.at((i + 1 : U32), W.byte_at(tx, (i + 1 : U32)))
    case _:
      one(0, i, num.zero(), (tx, c))

@unsafe def num.fraction.at(+i: U32, r: Array<U32> & U32) -> NR:
  (tx, +c) = r
  num.fraction(tx, i, c, num.zero())

@unsafe def num.first.at(+i: U32, r: Array<U32> & U32) -> NR:
  (tx, +c) = r
  num.first(c, tx, i)

# The recursive descent
# ---------------------
# readers call each other on the rest of the input, which is not a
# structural part of their argument, so they are @unsafe

def got.num(st: Array<JV>, +sp: U32, +sc: U32, ar: Array<JV>, +ap: U32, +ac: U32, neg: Bool, r: NR) -> P:
  match r:
    case NR{tx, +i, +v}:
      push(P{tx, i, st, sp, sc, ar, ap, ac}, i, JNum{Bool.pick(F32, neg, F32.neg(v), v)})
    case NF{m}:
      PFail{m}

def got.str(st: Array<JV>, +sp: U32, +sc: U32, ar: Array<JV>, +ap: U32, +ac: U32, +s: U32, r: SR) -> P:
  match r:
    case SR{tx, +i, +n}:
      push(P{tx, i, st, sp, sc, ar, ap, ac}, i, JStr{s, n})
    case SF{m}:
      PFail{m}

# a literal: the four bytes at i are w, then v (the position past them)
@unsafe def lit.got(st: Array<JV>, +sp: U32, +sc: U32, ar: Array<JV>, +ap: U32, +ac: U32, +i: U32, +w: U32, +n: U32, v: JV, r: Array<U32> & U32) -> P:
  (tx, +x) = r
  lit.ok(P{tx, i, st, sp, sc, ar, ap, ac}, (i + n : U32), v, U32.is_eq(x, w))

def lit.ok(p: P, +i: U32, v: JV, ok: Bool) -> P:
  match ok:
    case True{}:
      push(p, i, v)
    case False{}:
      fail(p, "Unexpected token")

@unsafe def value.on(+c: U32, tx: Array<U32>, +i: U32, st: Array<JV>, +sp: U32, +sc: U32, ar: Array<JV>, +ap: U32, +ac: U32) -> P:
  match c:
    case 123:
      object(P{tx, i, st, sp, sc, ar, ap, ac}, (i + 1 : U32))
    case 91:
      array(P{tx, i, st, sp, sc, ar, ap, ac}, (i + 1 : U32))
    case 34:
      got.str(st, sp, sc, ar, ap, ac, (i + 1 : U32), str(tx, (i + 1 : U32)))
    case 45:
      got.num(st, sp, sc, ar, ap, ac, True{}, num.first.at((i + 1 : U32), W.byte_at(tx, (i + 1 : U32))))
    case 116:
      lit.got(st, sp, sc, ar, ap, ac, i, 1702195828, 4, JTrue{}, W.le32_at(tx, i))
    case 110:
      lit.got(st, sp, sc, ar, ap, ac, i, 1819047278, 4, JNull{}, W.le32_at(tx, i))
    case 102:
      lit.got(st, sp, sc, ar, ap, ac, i, 1702063201, 5, JFalse{}, W.le32_at(tx, (i + 1 : U32)))
    case 0:
      PFail{"Unexpected end of JSON input"}
    case _:
      got.num(st, sp, sc, ar, ap, ac, False{}, num.first(c, tx, i))

@unsafe def value.at(st: Array<JV>, +sp: U32, +sc: U32, ar: Array<JV>, +ap: U32, +ac: U32, t: TI) -> P:
  TI{tx, +i, +c} = t
  value.on(c, tx, i, st, sp, sc, ar, ap, ac)

# readValue: white space, then one value, pushed on the stack
@unsafe def value(p: P) -> P:
  match p:
    case P{tx, +i, st, sp, sc, ar, ap, ac}:
      value.at(st, sp, sc, ar, ap, ac, ws(tx, i))
    case PFail{m}:
      PFail{m}

# the byte after white space, then k
type PC is Type:
  PC{p: P, i: U32, c: U32}

def next.at(st: Array<JV>, +sp: U32, +sc: U32, ar: Array<JV>, +ap: U32, +ac: U32, t: TI) -> PC:
  TI{tx, +i, +c} = t
  PC{P{tx, i, st, sp, sc, ar, ap, ac}, i, c}

def next(p: P) -> PC:
  match p:
    case P{tx, +i, st, sp, sc, ar, ap, ac}:
      next.at(st, sp, sc, ar, ap, ac, ws(tx, i))
    case PFail{m}:
      PC{PFail{m}, 0, 0}

def at(p: P, +i: U32) -> P:
  match p:
    case P{tx, _, st, sp, sc, ar, ap, ac}:
      P{tx, i, st, sp, sc, ar, ap, ac}
    case PFail{m}:
      PFail{m}

# Arrays: after the [, the values are pushed from base; at the ] they move
# to the arena

@unsafe def array.sep(+base: U32, n: PC) -> P:
  match n:
    case PC{PFail{m}, i, c}:
      PFail{m}
    case PC{p, +i, 44}:
      array.items(base, value(at(p, (i + 1 : U32))))
    case PC{p, +i, 93}:
      close(p, (i + 1 : U32), base, False{})
    case PC{p, i, c}:
      fail(p, "Expected ',' or ']'")

@unsafe def array.items(+base: U32, p: P) -> P:
  array.sep(base, next(p))

@unsafe def array.open(+base: U32, n: PC) -> P:
  match n:
    case PC{p, +i, 93}:
      close(p, (i + 1 : U32), base, False{})
    case PC{p, i, c}:
      array.items(base, value(p))

@unsafe def array(p: P, +i: U32) -> P:
  match p:
    case P{tx, _, st, +sp, sc, ar, ap, ac}:
      array.open(sp, next(P{tx, i, st, sp, sc, ar, ap, ac}))
    case PFail{m}:
      PFail{m}

# Objects: each member pushes its key, then its value

@unsafe def object.colon(+base: U32, n: PC) -> P:
  match n:
    case PC{PFail{m}, i, c}:
      PFail{m}
    case PC{p, +i, 58}:
      object.items(base, value(at(p, (i + 1 : U32))))
    case PC{p, i, c}:
      fail(p, "Expected ':'")

@unsafe def object.got(+base: U32, +s: U32, p: P, r: SR) -> P:
  match r:
    case SR{tx, +i, +n}:
      object.colon(base, next(push(at.tx(p, tx), i, JStr{s, n})))
    case SF{m}:
      fail(p, m)

def at.tx(p: P, tx: Array<U32>) -> P:
  match p:
    case P{t0, i, st, sp, sc, ar, ap, ac}:
      P{tx, i, st, sp, sc, ar, ap, ac}
    case PFail{m}:
      PFail{m}

type PT is Type:
  PT{p: P, tx: Array<U32>}

def take.tx(p: P) -> PT:
  match p:
    case P{tx, i, st, sp, sc, ar, ap, ac}:
      PT{P{[0 : U32*1n], i, st, sp, sc, ar, ap, ac}, tx}
    case PFail{m}:
      PT{PFail{m}, [0 : U32*1n]}

@unsafe def object.key.at(+base: U32, +s: U32, pt: PT) -> P:
  PT{p, tx} = pt
  object.got(base, s, p, str(tx, s))

@unsafe def object.key(+base: U32, n: PC) -> P:
  match n:
    case PC{PFail{m}, i, c}:
      PFail{m}
    case PC{p, +i, 34}:
      object.key.at(base, (i + 1 : U32), take.tx(p))
    case PC{p, i, c}:
      fail(p, "Expected property name")

@unsafe def object.sep(+base: U32, n: PC) -> P:
  match n:
    case PC{PFail{m}, i, c}:
      PFail{m}
    case PC{p, +i, 44}:
      object.key(base, next(at(p, (i + 1 : U32))))
    case PC{p, +i, 125}:
      close(p, (i + 1 : U32), base, True{})
    case PC{p, i, c}:
      fail(p, "Expected ',' or '}'")

@unsafe def object.items(+base: U32, p: P) -> P:
  object.sep(base, next(p))

@unsafe def object.open(+base: U32, n: PC) -> P:
  match n:
    case PC{p, +i, 125}:
      close(p, (i + 1 : U32), base, True{})
    case n:
      object.key(base, n)

@unsafe def object(p: P, +i: U32) -> P:
  match p:
    case P{tx, _, st, +sp, sc, ar, ap, ac}:
      object.open(sp, next(P{tx, i, st, sp, sc, ar, ap, ac}))
    case PFail{m}:
      PFail{m}

def parse.end(n: PC) -> P:
  match n:
    case PC{p, i, 0}:
      p
    case PC{p, i, c}:
      fail(p, "Unexpected non-whitespace character after JSON")

# JSON.parse: the value is the one left on the stack
@unsafe def parse(tx: Array<U32>) -> P:
  parse.end(next(value(P{tx, 0, [JNull{} : JV*1024n], 0, 1024, [JNull{} : JV*1024n], 0, 1024})))

# calc
# ----

# the three sums, the count, or an error
type Sums is Data:
  Sums{x: F32, y: F32, z: F32, len: U32}
  SFail{message: String}

def nan() -> F32:
  F32.div(0.0, 0.0)

def num.of(v: JV) -> F32:
  match v:
    case JNum{x}:
      x
    case v:
      nan()

type XYZ is Data:
  XYZ{x: F32, y: F32, z: F32}

# the text and the arena, read together
type TA is Type:
  TA{tx: Array<U32>, ar: Array<JV>}

type TX is Type:
  TX{ta: TA, xyz: XYZ}

def xyz.set(+c: U32, v: JV, acc: XYZ) -> XYZ:
  match c acc:
    case 120 XYZ{x, y, z}:
      XYZ{num.of(v), y, z}
    case 121 XYZ{x, y, z}:
      XYZ{x, num.of(v), z}
    case 122 XYZ{x, y, z}:
      XYZ{x, y, num.of(v)}
    case _ acc:
      acc

@unsafe def xyz.key(ar: Array<JV>, +j: U32, acc: XYZ, r: Array<U32> & U32) -> TX:
  (tx, +c) = r
  xyz.val(tx, c, acc, Array.get(JV, ar, (j + 1 : U32)))

def xyz.val(tx: Array<U32>, +c: U32, acc: XYZ, r: Array<JV> & JV) -> TX:
  (ar, v) = r
  TX{TA{tx, ar}, xyz.set(c, v, acc)}

def xyz.mem(tx: Array<U32>, +j: U32, acc: XYZ, r: Array<JV> & JV) -> TX:
  (ar, k) = r
  match k:
    case JStr{+ka, 1}:
      xyz.key(ar, j, acc, W.byte_at(tx, ka))
    case k:
      TX{TA{tx, ar}, acc}

# coord['x'], coord['y'], coord['z']: one walk over the members (key,
# value) from j, the last member of each name wins, as in JSON.parse; a
# missing one is NaN
def xyz(n: Nat, +j: U32, t: TX) -> TX:
  match n t:
    case 0n t:
      t
    case 1n+q TX{TA{tx, ar}, acc}:
      xyz(q, (j + 2 : U32), xyz.mem(tx, j, acc, Array.get(JV, ar, j)))

type TS is Type:
  TS{ta: TA, s: Sums}

def add(s: Sums, p: XYZ) -> Sums:
  match s p:
    case Sums{x, y, z, n} XYZ{a, b, c}:
      Sums{F32.add(x, a), F32.add(y, b), F32.add(z, c), U32.inc(n)}
    case s _:
      s

def sum.add(s: Sums, t: TX) -> TS:
  TX{ta, p} = t
  TS{ta, add(s, p)}

def sum.coord(tx: Array<U32>, s: Sums, r: Array<JV> & JV) -> TS:
  (ar, v) = r
  match v:
    case JObj{+ma, +ml}:
      sum.add(s, xyz(U32.to_nat(ml), ma, TX{TA{tx, ar}, XYZ{nan(), nan(), nan()}}))
    case v:
      TS{TA{tx, ar}, add(s, XYZ{nan(), nan(), nan()})}

# for (coord of coordinates) { x += coord['x']; ... }: the run from j
def sum(n: Nat, +j: U32, t: TS) -> TS:
  match n t:
    case 0n t:
      t
    case 1n+q TS{TA{tx, ar}, s}:
      sum(q, (j + 1 : U32), sum.coord(tx, s, Array.get(JV, ar, j)))

def sums(t: TS) -> Sums:
  TS{ta, s} = t
  s

def coords.of(tx: Array<U32>, r: Array<JV> & JV) -> Sums:
  (ar, v) = r
  match v:
    case JArr{+ca, +cl}:
      sums(sum(U32.to_nat(cl), ca, TS{TA{tx, ar}, Sums{0.0, 0.0, 0.0, 0}}))
    case v:
      SFail{"coordinates is not an array"}

# whether the key's bytes from ka are "coordinates" (11 bytes: three
# four-byte windows, the last masked to three)
@unsafe def key.w3(ar: Array<JV>, +j: U32, +ml: U32, +ma: U32, +rest: Nat, ok: Bool, r: Array<U32> & U32) -> Sums:
  (tx, +w) = r
  coords.found(tx, ar, j, ml, ma, rest, ok && U32.is_eq((w .&. 16777215 : U32), 7562612))

@unsafe def key.w2(ar: Array<JV>, +j: U32, +ml: U32, +ma: U32, +rest: Nat, +ka: U32, ok: Bool, r: Array<U32> & U32) -> Sums:
  (tx, +w) = r
  key.w3(ar, j, ml, ma, rest, ok && U32.is_eq(w, 1634625892), W.le32_at(tx, (ka + 8 : U32)))

@unsafe def key.w1(ar: Array<JV>, +j: U32, +ml: U32, +ma: U32, +rest: Nat, +ka: U32, r: Array<U32> & U32) -> Sums:
  (tx, +w) = r
  key.w2(ar, j, ml, ma, rest, ka, U32.is_eq(w, 1919905635), W.le32_at(tx, (ka + 4 : U32)))

@unsafe def coords.key(tx: Array<U32>, +j: U32, +ml: U32, +ma: U32, +rest: Nat, r: Array<JV> & JV) -> Sums:
  (ar, k) = r
  match k:
    case JStr{+ka, 11}:
      key.w1(ar, j, ml, ma, rest, ka, W.le32_at(tx, ka))
    case k:
      coords.found(tx, ar, j, ml, ma, rest, False{})

# jobj['coordinates']: the members (key, value) from j, n of them left
@unsafe def coords.found(tx: Array<U32>, ar: Array<JV>, +j: U32, +ml: U32, +ma: U32, +rest: Nat, here: Bool) -> Sums:
  match rest here:
    case _ True{}:
      coords.of(tx, Array.get(JV, ar, (j + 1 : U32)))
    case 0n False{}:
      SFail{"no coordinates"}
    case 1n+q False{}:
      coords.key(tx, (j + 2 : U32), ml, ma, q, Array.get(JV, ar, (j + 2 : U32)))

@unsafe def calc.root(tx: Array<U32>, ar: Array<JV>, r: Array<JV> & JV) -> Sums:
  (st, v) = r
  match v:
    case JObj{+ma, ml}:
      coords.start(tx, ar, ma, U32.to_nat(ml))
    case v:
      SFail{"not an object"}

@unsafe def coords.start(tx: Array<U32>, ar: Array<JV>, +ma: U32, n: Nat) -> Sums:
  match n:
    case 0n:
      SFail{"no coordinates"}
    case 1n+q:
      coords.key(tx, ma, 0, ma, q, Array.get(JV, ar, ma))

@unsafe def calc.of(p: P) -> Sums:
  match p:
    case P{tx, i, st, sp, sc, ar, ap, ac}:
      calc.root(tx, ar, Array.get(JV, st, 0))
    case PFail{m}:
      SFail{m}

def calc.avg(s: Sums) -> Sums:
  match s:
    case Sums{x, y, z, +n}:
      Sums{F32.div(x, U32.to_f32(n)), F32.div(y, U32.to_f32(n)), F32.div(z, U32.to_f32(n)), n}
    case s:
      s

# Output
# ------

# calc: the averages
@unsafe def calc(text: Array<U32>) -> Sums:
  calc.avg(calc.of(parse(text)))

def digit(+x: U32) -> Char:
  Chr{U32.add(48, U32.mod(x, 10))}

def pad3(+r: U32) -> String:
  +h = U32.div(r, 100)
  +t = U32.mod(U32.div(r, 10), 10)
  SCon{digit(h), SCon{digit(t), SCon{digit(U32.mod(r, 10)), SNil{}}}}

def sci.at(+neg: Bool, +r: U32, +e: F32) -> String:
  Bool.pick(String, neg, "-", "") ++ SCon{digit(U32.div(r, 1000)), "." ++ pad3(U32.mod(r, 1000))} ++ "e" ++
    Bool.pick(String, F32.is_lt(e, 0.0), "-", "+") ++ U32.show(F32.to_u32(F32.abs(e)))

def sci.round(+neg: Bool, +r: U32, +e: F32) -> String:
  Bool.pick(String, U32.is_ge(r, 10000), sci.at(neg, U32.div(r, 10), F32.add(e, 1.0)), sci.at(neg, r, e))

# v.toExponential(3): four significant digits
def sci(+v: F32) -> String:
  +a = F32.abs(v)
  +e = F32.floor(F32.log10(a))
  sci.round(F32.is_lt(v, 0.0), F32.to_u32(F32.round(F32.mul(F32.div(a, F32.pow(10.0, e)), 1000.0))), e)

def show(s: Sums) -> String:
  match s:
    case Sums{+x, +y, +z, n}:
      "x: " ++ sci(x) ++ ", y: " ++ sci(y) ++ ", z: " ++ sci(z)
    case SFail{m}:
      "error: " ++ m

# the reference's two checks of calc before the run
def selftest(s: Sums) -> Bool:
  match s:
    case Sums{+x, +y, +z, n}:
      F32.is_eq(x, 2.0) && F32.is_eq(y, 0.5) && F32.is_eq(z, 0.25)
    case SFail{m}:
      False{}

# a string literal's bytes, packed as byte-words reads a file
def packed.of(st: W.Sink) -> Array<U32>:
  match st:
    case W.Sink{a, cap, pos}:
      a

# argv[i]: IO.args() starts with the program's own path
def arg(i: Nat, args: List<String>) -> String:
  match i args:
    case 0n x <> t:
      x
    case 1n+k x <> t:
      arg(k, t)
    case _ Nil{}:
      ""

def fst(r: Array<U32> & U32) -> Array<U32>:
  (tx, n) = r
  tx

def main() -> IO(Unit):
  do IO<Unit>:
    args : List<String> <- IO.args()
    ok : Bool = selftest(calc(packed.of(W.put_str("{\"coordinates\":[{\"x\":2.0,\"y\":0.5,\"z\":0.25}]}", W.sink_new())))) && selftest(calc(packed.of(W.put_str("{\"coordinates\":[{\"y\":0.5,\"x\":2.0,\"z\":0.25}]}", W.sink_new()))))
    text : Array<U32> & U32 <- WIO.read(arg(1n, args))
    IO.print(Bool.pick(String, ok, show(calc(fst(text))), "calc failed its self-test"))
