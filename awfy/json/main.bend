# Origin: written for this repository (nicolas-abril/bend-benchmarks).
# A Bend port of smarr/are-we-fast-yet @ f35aed0a61, benchmarks/JavaScript/json.js
# (Are We Fast Yet, Json: a port of the minimal-json parser); deviations in
# awfy/README.md. The document at the end is json.js' RAP_BENCHMARK_MINIFIED,
# split into 200-character literals joined by ++.
# Licence: MIT (LICENSES/awfy-MIT, for the program it ports and its document).
#
# Json: parse a 25,820-character JSON document (a recorded RAP web-UI
# message) into JsonObject, JsonArray, JsonNumber, JsonString and literal
# values, then check that its "head" is an object and its "operations" an
# array of 156. The parser is the reference's recursive descent over the
# input, here its bytes packed four to a word in an Array<U32> (the
# reference's string), read at an index. The objects live in a heap: every
# som.Vector's storage (JsonArray's values, JsonObject's names and values)
# is a run of slots in one Array<JsonValue>, allocated at its top (10 slots
# at the first append, INITIAL_SIZE) and copied into a run twice as long
# when full, as Vector.append copies its storage; every HashIndexTable is 32
# slots of an Array<U32>. A JsonValue holds its vectors' runs (start,
# capacity, size); a string or a number is the start and length of its text
# in the input (substring). Each parse starts the heap empty again. A
# ParseException is a failure value that every reader passes up. The
# harness loop parses the document 2,000 x length(IO.args) times and prints
# what it verified.

import Base
import ../../tools/lib/byte-words/words.bend as W

# JsonValue: one constructor per class of the reference, each a few words.
# JsonObject keeps its names and values Vectors (each a run in the heap:
# start and capacity, and their common size) and its HashIndexTable (the
# start of its 32 slots); JsonArray its values Vector; JsonNumber and
# JsonString their text (start and length in the input). JsonLiteral's three
# shared instances are three constructors.
type JsonValue is Data:
  JObject{nat: U32, ncap: U32, vat: U32, vcap: U32, size: U32, table: U32}
  JArray{at: U32, cap: U32, size: U32}
  JNumber{at: U32, len: U32}
  JString{at: U32, len: U32}
  JNull{}
  JTrue{}
  JFalse{}

# The parser's state: the input and the index of `current`; the heap (hv,
# hp slots used of hc) and the tables (tb, tp of tc); the value just read.
# Or a ParseException's message, which every reader passes up untouched, as
# the reference's throw would.
type P is Type:
  P{tx: Array<U32>, i: U32, hv: Array<JsonValue>, hp: U32, hc: U32, tb: Array<U32>, tp: U32, tc: U32, v: JsonValue}
  PFail{message: String}

def fail(p: P, m: String) -> P:
  match p:
    case P{tx, i, hv, hp, hc, tb, tp, tc, v}:
      PFail{m}
    case PFail{m0}:
      PFail{m0}

def seek(p: P, +i: U32) -> P:
  match p:
    case P{tx, _, hv, hp, hc, tb, tp, tc, v}:
      P{tx, i, hv, hp, hc, tb, tp, tc, v}
    case PFail{m}:
      PFail{m}

# the value just read is v, the index now i
def ret(p: P, +i: U32, v: JsonValue) -> P:
  match p:
    case P{tx, _, hv, hp, hc, tb, tp, tc, _}:
      P{tx, i, hv, hp, hc, tb, tp, tc, v}
    case PFail{m}:
      PFail{m}

# The heap
# --------

# twice the slots: a copy of a and as many empty ones after it
def grow(a: Array<JsonValue>, +cap: U32) -> Array<JsonValue>:
  ANode{a, Array.new(JsonValue, W.depth_for(cap), JNull{})}

def growu(a: Array<U32>, +cap: U32) -> Array<U32>:
  ANode{a, Array.new(U32, W.depth_for(cap), 0)}

# the heap with room for need slots
def room(n: Nat, hv: Array<JsonValue>, +hc: U32, +need: U32, ok: Bool) -> Array<JsonValue> & U32:
  match n ok:
    case _ True{}:
      (hv, hc)
    case 0n False{}:
      (hv, hc)
    case 1n+q False{}:
      room(q, grow(hv, hc), (hc * 2 : U32), need, U32.is_le(need, (hc * 2 : U32)))

def roomu(n: Nat, tb: Array<U32>, +tc: U32, +need: U32, ok: Bool) -> Array<U32> & U32:
  match n ok:
    case _ True{}:
      (tb, tc)
    case 0n False{}:
      (tb, tc)
    case 1n+q False{}:
      roomu(q, growu(tb, tc), (tc * 2 : U32), need, U32.is_le(need, (tc * 2 : U32)))

def copy.put(+j: U32, r: Array<JsonValue> & JsonValue) -> Array<JsonValue>:
  (hv, x) = r
  Array.set(JsonValue, hv, j, x)

# the n slots from s to j (Vector's storage.slice())
def copy(n: Nat, +s: U32, +j: U32, hv: Array<JsonValue>) -> Array<JsonValue>:
  match n:
    case 0n:
      hv
    case 1n+q:
      copy(q, (s + 1 : U32), (j + 1 : U32), copy.put(j, Array.get(JsonValue, hv, s)))

# a Vector's storage after it makes room for one more: the run (start,
# capacity), new when it had none (INITIAL_SIZE, 10) or was full (twice as
# long, the old one copied in)
type VR is Type:
  VR{p: P, at: U32, cap: U32}

def vec.alloc(tx: Array<U32>, +i: U32, +hp: U32, tb: Array<U32>, +tp: U32, +tc: U32, v: JsonValue, +at: U32, +size: U32, +cap: U32, r: Array<JsonValue> & U32) -> VR:
  (hv, +hc) = r
  VR{P{tx, i, copy(U32.to_nat(size), at, hp, hv), (hp + cap : U32), hc, tb, tp, tc, v}, hp, cap}

def vec.new(+at: U32, +size: U32, +cap: U32, p: P) -> VR:
  match p:
    case P{tx, i, hv, +hp, +hc, tb, tp, tc, v}:
      vec.alloc(tx, i, hp, tb, tp, tc, v, at, size, cap, room(32n, hv, hc, (hp + cap : U32), U32.is_le((hp + cap : U32), hc)))
    case PFail{m}:
      VR{PFail{m}, at, cap}

def vec.room.go(empty: Bool, full: Bool, p: P, +at: U32, +cap: U32, +size: U32) -> VR:
  match empty full:
    case True{} _:
      vec.new(at, 0, 10, p)
    case False{} True{}:
      vec.new(at, size, (cap * 2 : U32), p)
    case False{} False{}:
      VR{p, at, cap}

# room for one more in the Vector (at, cap) of size elements
def vec.room(p: P, +at: U32, +cap: U32, +size: U32) -> VR:
  vec.room.go(U32.is_zero(cap), U32.is_ge(size, cap), p, at, cap, size)

# the heap's slot j is x
def put(p: P, +j: U32, x: JsonValue) -> P:
  match p:
    case P{tx, i, hv, hp, hc, tb, tp, tc, v}:
      P{tx, i, Array.set(JsonValue, hv, j, x), hp, hc, tb, tp, tc, v}
    case PFail{m}:
      PFail{m}

# HashIndexTable
# --------------

# stringHash(name) & 31: the name's length times 1402589
def hash_slot(+len: U32) -> U32:
  U32.and(U32.mul(len, 1402589), 31)

def zero(n: Nat, +j: U32, tb: Array<U32>) -> Array<U32>:
  match n:
    case 0n:
      tb
    case 1n+q:
      zero(q, (j + 1 : U32), Array.set(U32, tb, j, 0))

# the table just made (new Array(32).fill(0)): its 32 slots from t
type PT is Type:
  PT{p: P, t: U32}

def table.at(tx: Array<U32>, +i: U32, hv: Array<JsonValue>, +hp: U32, +hc: U32, +tp: U32, v: JsonValue, r: Array<U32> & U32) -> PT:
  (tb, +tc) = r
  PT{P{tx, i, hv, hp, hc, zero(32n, tp, tb), (tp + 32 : U32), tc, v}, tp}

def table.new(p: P) -> PT:
  match p:
    case P{tx, i, hv, hp, hc, tb, +tp, +tc, v}:
      table.at(tx, i, hv, hp, hc, tp, v, roomu(32n, tb, tc, (tp + 32 : U32), U32.is_le((tp + 32 : U32), tc)))
    case PFail{m}:
      PT{PFail{m}, 0}

# add(name, index): index + 1, or 0 (empty) past 254
def table.add(p: P, +t: U32, +len: U32, +index: U32) -> P:
  match p:
    case P{tx, i, hv, hp, hc, tb, tp, tc, v}:
      P{tx, i, hv, hp, hc, Array.set(U32, tb, (t + hash_slot(len) : U32), Bool.pick(U32, U32.is_lt(index, 255), U32.and(U32.inc(index), 255), 0)), tp, tc, v}
    case PFail{m}:
      PFail{m}

# Bytes
# -----

# the input from i, past white space: (input, i, its byte)
type TI is Type:
  TI{tx: Array<U32>, i: U32, c: U32}

@unsafe def ws.on(+c: U32, tx: Array<U32>, +i: U32) -> TI:
  match c:
    case 32:
      ws.go((i + 1 : U32), W.byte_at(tx, (i + 1 : U32)))
    case 9:
      ws.go((i + 1 : U32), W.byte_at(tx, (i + 1 : U32)))
    case 10:
      ws.go((i + 1 : U32), W.byte_at(tx, (i + 1 : U32)))
    case 13:
      ws.go((i + 1 : U32), W.byte_at(tx, (i + 1 : U32)))
    case _:
      TI{tx, i, c}

@unsafe def ws.go(+i: U32, r: Array<U32> & U32) -> TI:
  (tx, +c) = r
  ws.on(c, tx, i)

# skipWhiteSpace, then `current`: the state and the index and byte of current
type PC is Type:
  PC{p: P, i: U32, c: U32}

def next.at(hv: Array<JsonValue>, +hp: U32, +hc: U32, tb: Array<U32>, +tp: U32, +tc: U32, v: JsonValue, t: TI) -> PC:
  TI{tx, +i, +c} = t
  PC{P{tx, i, hv, hp, hc, tb, tp, tc, v}, i, c}

@unsafe def next(p: P) -> PC:
  match p:
    case P{tx, +i, hv, hp, hc, tb, tp, tc, v}:
      next.at(hv, hp, hc, tb, tp, tc, v, ws.go(i, W.byte_at(tx, i)))
    case PFail{m}:
      PC{PFail{m}, 0, 0}

def is_digit(+c: U32) -> Bool:
  U32.is_lt((c - 48 : U32), 10)

# Strings and numbers
# -------------------
# a capture: the input, the index past it, the captured length (the text is
# the input's from its start: substring)

type SR is Type:
  SR{tx: Array<U32>, i: U32, len: U32}
  SF{message: String}

def end(+c: U32, m: String) -> SR:
  match c:
    case 0:
      SF{"Unexpected end of input"}
    case _:
      SF{m}

# readEscape: one of the eight, read past (the document has none; the
# reference builds the unescaped string in captureBuffer, here the capture
# keeps the escape as written)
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
      end(c, "Expected valid escape sequence")

@unsafe def esc(+s: U32, +j: U32, r: Array<U32> & U32) -> SR:
  (tx, +c) = r
  esc.on(c, tx, s, j)

@unsafe def str.on(+c: U32, tx: Array<U32>, +s: U32, +j: U32) -> SR:
  match c:
    case 34:
      SR{tx, (j + 1 : U32), (j - s : U32)}
    case 92:
      esc(s, (j + 1 : U32), W.byte_at(tx, (j + 1 : U32)))
    case 0:
      SF{"Unexpected end of input"}
    case _:
      str.go(s, (j + 1 : U32), W.byte_at(tx, (j + 1 : U32)))

# readStringInternal, after the opening quote at s - 1
@unsafe def str.go(+s: U32, +j: U32, r: Array<U32> & U32) -> SR:
  (tx, +c) = r
  str.on(c, tx, s, j)

# readNumber, one def per stage: the sign, the first digit (a 0 stands
# alone), the integer's digits, the fraction, the exponent

@unsafe def num.ed.d(digit: Bool, tx: Array<U32>, +s: U32, +j: U32) -> SR:
  match digit:
    case True{}:
      num.ed(s, (j + 1 : U32), W.byte_at(tx, (j + 1 : U32)))
    case False{}:
      SR{tx, j, (j - s : U32)}

@unsafe def num.ed(+s: U32, +j: U32, r: Array<U32> & U32) -> SR:
  (tx, +c) = r
  num.ed.d(is_digit(c), tx, s, j)

# a digit required, then the run (`next` the run's def)
@unsafe def num.d1(digit: Bool, +next: U32, tx: Array<U32>, +s: U32, +j: U32, +c: U32) -> SR:
  match digit next:
    case False{} _:
      end(c, "Expected digit")
    case True{} 0:
      num.int(s, (j + 1 : U32), W.byte_at(tx, (j + 1 : U32)))
    case True{} 1:
      num.fd(s, (j + 1 : U32), W.byte_at(tx, (j + 1 : U32)))
    case True{} _:
      num.ed(s, (j + 1 : U32), W.byte_at(tx, (j + 1 : U32)))

@unsafe def num.esign.on(+c: U32, tx: Array<U32>, +s: U32, +j: U32) -> SR:
  match c:
    case 43:
      num.ed1(s, (j + 1 : U32), W.byte_at(tx, (j + 1 : U32)))
    case 45:
      num.ed1(s, (j + 1 : U32), W.byte_at(tx, (j + 1 : U32)))
    case _:
      num.d1(is_digit(c), 2, tx, s, j, c)

@unsafe def num.ed1(+s: U32, +j: U32, r: Array<U32> & U32) -> SR:
  (tx, +c) = r
  num.d1(is_digit(c), 2, tx, s, j, c)

@unsafe def num.esign(+s: U32, +j: U32, r: Array<U32> & U32) -> SR:
  (tx, +c) = r
  num.esign.on(c, tx, s, j)

# readExponent
@unsafe def num.exp.on(+c: U32, tx: Array<U32>, +s: U32, +j: U32) -> SR:
  match c:
    case 101:
      num.esign(s, (j + 1 : U32), W.byte_at(tx, (j + 1 : U32)))
    case 69:
      num.esign(s, (j + 1 : U32), W.byte_at(tx, (j + 1 : U32)))
    case _:
      SR{tx, j, (j - s : U32)}

@unsafe def num.fd.d(digit: Bool, tx: Array<U32>, +s: U32, +j: U32, +c: U32) -> SR:
  match digit:
    case True{}:
      num.fd(s, (j + 1 : U32), W.byte_at(tx, (j + 1 : U32)))
    case False{}:
      num.exp.on(c, tx, s, j)

@unsafe def num.fd(+s: U32, +j: U32, r: Array<U32> & U32) -> SR:
  (tx, +c) = r
  num.fd.d(is_digit(c), tx, s, j, c)

# readFraction, then readExponent
@unsafe def num.frac.on(+c: U32, tx: Array<U32>, +s: U32, +j: U32) -> SR:
  match c:
    case 46:
      num.fd1(s, (j + 1 : U32), W.byte_at(tx, (j + 1 : U32)))
    case _:
      num.exp.on(c, tx, s, j)

@unsafe def num.fd1(+s: U32, +j: U32, r: Array<U32> & U32) -> SR:
  (tx, +c) = r
  num.d1(is_digit(c), 1, tx, s, j, c)

@unsafe def num.int.d(digit: Bool, tx: Array<U32>, +s: U32, +j: U32, +c: U32) -> SR:
  match digit:
    case True{}:
      num.int(s, (j + 1 : U32), W.byte_at(tx, (j + 1 : U32)))
    case False{}:
      num.frac.on(c, tx, s, j)

# while (readDigit())
@unsafe def num.int(+s: U32, +j: U32, r: Array<U32> & U32) -> SR:
  (tx, +c) = r
  num.int.d(is_digit(c), tx, s, j, c)

@unsafe def num.first.on(+c: U32, tx: Array<U32>, +s: U32, +j: U32) -> SR:
  match c:
    case 48:
      num.zero(s, (j + 1 : U32), W.byte_at(tx, (j + 1 : U32)))
    case _:
      num.d1(is_digit(c), 0, tx, s, j, c)

@unsafe def num.zero(+s: U32, +j: U32, r: Array<U32> & U32) -> SR:
  (tx, +c) = r
  num.frac.on(c, tx, s, j)

@unsafe def num.first(+s: U32, +j: U32, r: Array<U32> & U32) -> SR:
  (tx, +c) = r
  num.first.on(c, tx, s, j)

# readNumber from s: readChar('-'), then the first digit
@unsafe def num.minus.on(+c: U32, tx: Array<U32>, +s: U32) -> SR:
  match c:
    case 45:
      num.first(s, (s + 1 : U32), W.byte_at(tx, (s + 1 : U32)))
    case _:
      num.first.on(c, tx, s, s)

# the captured text from s becomes v (a JsonString when str, else a
# JsonNumber), read on from past it
def cap.back(hv: Array<JsonValue>, +hp: U32, +hc: U32, tb: Array<U32>, +tp: U32, +tc: U32, +s: U32, str: Bool, r: SR) -> P:
  match r:
    case SR{tx, +i, +n}:
      P{tx, i, hv, hp, hc, tb, tp, tc, Bool.pick(JsonValue, str, JString{s, n}, JNumber{s, n})}
    case SF{m}:
      PFail{m}

# readString, after the opening quote: a JsonString from s
@unsafe def string(p: P, +s: U32) -> P:
  match p:
    case P{tx, i, hv, hp, hc, tb, tp, tc, v}:
      cap.back(hv, hp, hc, tb, tp, tc, s, True{}, str.go(s, s, W.byte_at(tx, s)))
    case PFail{m}:
      PFail{m}

# readNumber, from s
@unsafe def number(p: P, +s: U32, +c: U32) -> P:
  match p:
    case P{tx, i, hv, hp, hc, tb, tp, tc, v}:
      cap.back(hv, hp, hc, tb, tp, tc, s, False{}, num.minus.on(c, tx, s))
    case PFail{m}:
      PFail{m}

# readNull, readTrue, readFalse: the four bytes from off are w, then v
# from i + n
def lit.ok(p: P, +i: U32, v: JsonValue, ok: Bool, m: String) -> P:
  match ok:
    case True{}:
      ret(p, i, v)
    case False{}:
      fail(p, m)

def lit.got(hv: Array<JsonValue>, +hp: U32, +hc: U32, tb: Array<U32>, +tp: U32, +tc: U32, +i: U32, +w: U32, +n: U32, v: JsonValue, m: String, r: Array<U32> & U32) -> P:
  (tx, +x) = r
  lit.ok(P{tx, i, hv, hp, hc, tb, tp, tc, JNull{}}, (i + n : U32), v, U32.is_eq(x, w), m)

def lit(p: P, +i: U32, +off: U32, +w: U32, +n: U32, v: JsonValue, m: String) -> P:
  match p:
    case P{tx, i0, hv, hp, hc, tb, tp, tc, v0}:
      lit.got(hv, hp, hc, tb, tp, tc, i, w, n, v, m, W.le32_at(tx, (i + off : U32)))
    case PFail{m0}:
      PFail{m0}

# The recursive descent
# ---------------------
# readValue, readArray and readObject call each other on the rest of the
# input, which is not a structural part of their argument: @unsafe, as the
# reference's recursion is unbounded.

@unsafe def value.other(p: P, +i: U32, +c: U32, digit: Bool) -> P:
  match digit:
    case True{}:
      number(p, i, c)
    case False{}:
      value.bad(p, c)

def value.bad(p: P, +c: U32) -> P:
  match c:
    case 0:
      fail(p, "Unexpected end of input")
    case _:
      fail(p, "Expected value")

# readValue, at current
@unsafe def value.at(n: PC) -> P:
  match n:
    case PC{p, +i, 110}:
      lit(p, i, 0, 1819047278, 4, JNull{}, "Expected literal null")
    case PC{p, +i, 116}:
      lit(p, i, 0, 1702195828, 4, JTrue{}, "Expected literal true")
    case PC{p, +i, 102}:
      lit(p, i, 1, 1702063201, 5, JFalse{}, "Expected literal false")
    case PC{p, +i, 34}:
      string(p, (i + 1 : U32))
    case PC{p, +i, 91}:
      array(p, (i + 1 : U32))
    case PC{p, +i, 123}:
      object(p, (i + 1 : U32))
    case PC{p, +i, 45}:
      number(p, i, 45)
    case PC{p, +i, +c}:
      value.other(p, i, c, is_digit(c))

@unsafe def value(p: P) -> P:
  value.at(next(p))

# readArray: the values Vector (at, cap) of size, after each value, a comma
# and more or the ]

@unsafe def array.sep(+at: U32, +cap: U32, +size: U32, n: PC) -> P:
  match n:
    case PC{p, +i, 44}:
      array.add(at, cap, size, value(seek(p, (i + 1 : U32))))
    case PC{p, +i, 93}:
      ret(p, (i + 1 : U32), JArray{at, cap, size})
    case PC{p, i, 0}:
      fail(p, "Unexpected end of input")
    case PC{p, i, c}:
      fail(p, "Expected ',' or ']'")

@unsafe def array.put(+size: U32, v: JsonValue, r: VR) -> P:
  VR{p, +at, +cap} = r
  array.sep(at, cap, (size + 1 : U32), next(put(p, (at + size : U32), v)))

# array.add(readValue())
@unsafe def array.add(+at: U32, +cap: U32, +size: U32, p: P) -> P:
  match p:
    case P{tx, i, hv, hp, hc, tb, tp, tc, v}:
      array.put(size, v, vec.room(P{tx, i, hv, hp, hc, tb, tp, tc, JNull{}}, at, cap, size))
    case PFail{m}:
      PFail{m}

@unsafe def array.open(n: PC) -> P:
  match n:
    case PC{p, +i, 93}:
      ret(p, (i + 1 : U32), JArray{0, 0, 0})
    case PC{p, i, c}:
      array.add(0, 0, 0, value(p))

@unsafe def array(p: P, +i: U32) -> P:
  array.open(next(seek(p, i)))

# readObject: the names and values Vectors (nat, ncap; vat, vcap) of size,
# and the table from t

def name.len(v: JsonValue) -> U32:
  match v:
    case JString{a, n}:
      n
    case v:
      0

@unsafe def object.sep(+t: U32, +nat: U32, +ncap: U32, +vat: U32, +vcap: U32, +size: U32, n: PC) -> P:
  match n:
    case PC{p, +i, 44}:
      object.key(t, nat, ncap, vat, vcap, size, next(seek(p, (i + 1 : U32))))
    case PC{p, +i, 125}:
      ret(p, (i + 1 : U32), JObject{nat, ncap, vat, vcap, size, t})
    case PC{p, i, 0}:
      fail(p, "Unexpected end of input")
    case PC{p, i, c}:
      fail(p, "Expected ',' or '}'")

@unsafe def object.values(+t: U32, +nat: U32, +ncap: U32, +size: U32, v: JsonValue, r: VR) -> P:
  VR{p, +vat, +vcap} = r
  object.sep(t, nat, ncap, vat, vcap, (size + 1 : U32), next(put(p, (vat + size : U32), v)))

@unsafe def object.names(+t: U32, +vat: U32, +vcap: U32, +size: U32, name: JsonValue, v: JsonValue, r: VR) -> P:
  VR{p, +nat, +ncap} = r
  object.values(t, nat, ncap, size, v, vec.room(put(p, (nat + size : U32), name), vat, vcap, size))

# object.add(name, readValue()): table.add(name, names.size()), then
# names.append(name), values.append(value)
@unsafe def object.add(+t: U32, +nat: U32, +ncap: U32, +vat: U32, +vcap: U32, +size: U32, +name: JsonValue, p: P) -> P:
  match p:
    case P{tx, i, hv, hp, hc, tb, tp, tc, v}:
      object.names(t, vat, vcap, size, name, v,
        vec.room(table.add(P{tx, i, hv, hp, hc, tb, tp, tc, JNull{}}, t, name.len(name), size), nat, ncap, size))
    case PFail{m}:
      PFail{m}

@unsafe def object.colon(+t: U32, +nat: U32, +ncap: U32, +vat: U32, +vcap: U32, +size: U32, n: PC) -> P:
  match n:
    case PC{P{tx, i0, hv, hp, hc, tb, tp, tc, name}, +i, 58}:
      object.add(t, nat, ncap, vat, vcap, size, name, value(P{tx, (i + 1 : U32), hv, hp, hc, tb, tp, tc, JNull{}}))
    case PC{p, i, 0}:
      fail(p, "Unexpected end of input")
    case PC{p, i, c}:
      fail(p, "Expected ':'")

# readName, then ':'
@unsafe def object.key(+t: U32, +nat: U32, +ncap: U32, +vat: U32, +vcap: U32, +size: U32, n: PC) -> P:
  match n:
    case PC{p, +i, 34}:
      object.colon(t, nat, ncap, vat, vcap, size, next(string(p, (i + 1 : U32))))
    case PC{p, i, 0}:
      fail(p, "Unexpected end of input")
    case PC{p, i, c}:
      fail(p, "Expected name")

@unsafe def object.open(+t: U32, n: PC) -> P:
  match n:
    case PC{p, +i, 125}:
      ret(p, (i + 1 : U32), JObject{0, 0, 0, 0, 0, t})
    case n:
      object.key(t, 0, 0, 0, 0, 0, n)

@unsafe def object.made(r: PT) -> P:
  PT{p, +t} = r
  object.open(t, next(p))

@unsafe def object(p: P, +i: U32) -> P:
  object.made(table.new(seek(p, i)))

# parse: one value between white space, then the end of the text
def parse.end(n: PC) -> P:
  match n:
    case PC{p, i, 0}:
      p
    case PC{p, i, c}:
      fail(p, "Unexpected character")

@unsafe def parse(p: P) -> P:
  parse.end(next(value(p)))

# Json.verifyResult
# -----------------

# what verifyResult asks of a value: is it an object, an array of what size
type Shape is Data:
  KObject{}
  KArray{size: U32}
  KOther{}
  KAbsent{}

def kind(v: JsonValue) -> Shape:
  match v:
    case JObject{a, b, c, d, e, f}:
      KObject{}
    case JArray{a, b, +n}:
      KArray{n}
    case v:
      KOther{}

# the arrays the parse used, and an answer
type G is Type:
  G{tx: Array<U32>, hv: Array<JsonValue>, tb: Array<U32>, k: Shape}

type TB is Type:
  TB{tx: Array<U32>, eq: Bool}

@unsafe def same.b(t: String, +a: U32, +c: U32, r: Array<U32> & U32) -> TB:
  (tx, +b) = r
  same.go(t, (a + 1 : U32), U32.is_eq(b, c), tx)

# whether the bytes from a are the string's
def same.go(s: String, +a: U32, eq: Bool, tx: Array<U32>) -> TB:
  match s eq:
    case _ False{}:
      TB{tx, False{}}
    case SNil{} True{}:
      TB{tx, True{}}
    case SCon{Chr{c}, t} True{}:
      same.b(t, a, c, W.byte_at(tx, a))

def get.val(hv: Array<JsonValue>, tb: Array<U32>, k: Shape, r: TB) -> G:
  TB{tx, eq} = r
  G{tx, hv, tb, Bool.pick(Shape, eq, k, KAbsent{})}

@unsafe def get.name(tx: Array<U32>, tb: Array<U32>, +name: String, +vat: U32, +index: U32, r: Array<JsonValue> & JsonValue) -> G:
  (hv, n) = r
  match n:
    case JString{+a, +len}:
      get.of(tx, tb, name, a, len, U32.is_eq(len, U32.from_nat(String.length(name))), Array.get(JsonValue, hv, (vat + index : U32)))
    case n:
      G{tx, hv, tb, KAbsent{}}

def get.of(tx: Array<U32>, tb: Array<U32>, +name: String, +a: U32, +len: U32, eq: Bool, r: Array<JsonValue> & JsonValue) -> G:
  (hv, v) = r
  get.val(hv, tb, kind(v), same.go(name, a, eq, tx))

@unsafe def get.slot(tx: Array<U32>, hv: Array<JsonValue>, +name: String, +nat: U32, +vat: U32, +size: U32, r: Array<U32> & U32) -> G:
  (tb, +e) = r
  get.found(U32.is_zero(U32.and(e, 255)) || U32.is_ge(U32.sub(U32.and(e, 255), 1), size), tx, hv, tb, name, nat, vat, U32.sub(U32.and(e, 255), 1))

def get.found(absent: Bool, tx: Array<U32>, hv: Array<JsonValue>, tb: Array<U32>, +name: String, +nat: U32, +vat: U32, +index: U32) -> G:
  match absent:
    case True{}:
      G{tx, hv, tb, KAbsent{}}
    case False{}:
      get.name(tx, tb, name, vat, index, Array.get(JsonValue, hv, (nat + index : U32)))

# JsonObject.get(name), through indexOf and the HashIndexTable; the
# reference throws 'not implemented' where this answers KAbsent
def get(tx: Array<U32>, hv: Array<JsonValue>, tb: Array<U32>, +name: String, +nat: U32, +vat: U32, +size: U32, +t: U32) -> G:
  get.slot(tx, hv, name, nat, vat, size, Array.get(U32, tb, (t + hash_slot(U32.from_nat(String.length(name))) : U32)))

# the arrays back for the next parse, and whether the result verified
type V is Type:
  V{tx: Array<U32>, hv: Array<JsonValue>, hc: U32, tb: Array<U32>, tc: U32, ok: Bool}

def verify.ops(+hc: U32, +tc: U32, g: G) -> V:
  G{tx, hv, tb, k} = g
  match k:
    case KArray{+n}:
      V{tx, hv, hc, tb, tc, U32.is_eq(n, 156)}
    case k:
      V{tx, hv, hc, tb, tc, False{}}

def verify.head(+hc: U32, +tc: U32, +nat: U32, +vat: U32, +size: U32, +t: U32, g: G) -> V:
  G{tx, hv, tb, k} = g
  match k:
    case KObject{}:
      verify.ops(hc, tc, get(tx, hv, tb, "operations", nat, vat, size, t))
    case k:
      V{tx, hv, hc, tb, tc, False{}}

@unsafe def verify(p: P) -> V:
  match p:
    case P{tx, i, hv, hp, +hc, tb, tp, +tc, JObject{+nat, ncap, +vat, vcap, +size, +t}}:
      verify.head(hc, tc, nat, vat, size, t, get(tx, hv, tb, "head", nat, vat, size, t))
    case P{tx, i, hv, hp, hc, tb, tp, tc, v}:
      V{tx, hv, hc, tb, tc, False{}}
    case PFail{m}:
      V{packed(RAP_BENCHMARK_MINIFIED()), Array.new(JsonValue, 10n, JNull{}), 1024, Array.new(U32, 10n, 0), 1024, False{}}

# one parse on an empty heap, then its verification
@unsafe def bench(r: V) -> V:
  V{tx, hv, +hc, tb, +tc, ok} = r
  and(ok, verify(parse(P{tx, 0, hv, 0, hc, tb, 0, tc, JNull{}})))

def and(ok: Bool, r: V) -> V:
  V{tx, hv, hc, tb, tc, b} = r
  V{tx, hv, hc, tb, tc, ok && b}

@unsafe def run(n: Nat, r: V) -> V:
  match n:
    case 0n:
      r
    case 1n+p:
      run(p, bench(r))

def report(r: V) -> String:
  V{tx, hv, hc, tb, tc, ok} = r
  Bool.pick(String, ok, "head is an object, operations an array of 156", "incorrect result")

def packed.of(st: W.Sink) -> Array<U32>:
  match st:
    case W.Sink{a, cap, pos}:
      a

# the document's bytes, packed four to a word (byte-words' layout), with
# zero words after them
def packed(s: String) -> Array<U32>:
  packed.of(W.put_str(s, W.sink_new()))

# The document the reference parses, RAP_BENCHMARK_MINIFIED, as a literal
def RAP_BENCHMARK_MINIFIED() -> String:
  "{\"head\":{\"requestCounter\":4},\"operations\":[[\"destroy\",\"w54\"],[\"set\",\"w2\",{\"activeControl\":\"w99\"}],[\"set\",\"w21\",{\"customVariant\":\"variant_navigation\"}],[\"set\",\"w28\",{\"customVariant\":\"variant_selected\"}" ++
  "],[\"set\",\"w53\",{\"children\":[\"w95\"]}],[\"create\",\"w95\",\"rwt.widgets.Composite\",{\"parent\":\"w53\",\"style\":[\"NONE\"],\"bounds\":[0,0,1008,586],\"children\":[\"w96\",\"w97\"],\"tabIndex\":-1,\"clientArea\":[0,0,1008,586]" ++
  "}],[\"create\",\"w96\",\"rwt.widgets.Label\",{\"parent\":\"w95\",\"style\":[\"NONE\"],\"bounds\":[10,30,112,26],\"tabIndex\":-1,\"customVariant\":\"variant_pageHeadline\",\"text\":\"TableViewer\"}],[\"create\",\"w97\",\"rwt.widgets" ++
  ".Composite\",{\"parent\":\"w95\",\"style\":[\"NONE\"],\"bounds\":[0,61,1008,525],\"children\":[\"w98\",\"w99\",\"w226\",\"w228\"],\"tabIndex\":-1,\"clientArea\":[0,0,1008,525]}],[\"create\",\"w98\",\"rwt.widgets.Text\",{\"parent\":\"w" ++
  "97\",\"style\":[\"LEFT\",\"SINGLE\",\"BORDER\"],\"bounds\":[10,10,988,32],\"tabIndex\":22,\"activeKeys\":[\"#13\",\"#27\",\"#40\"]}],[\"listen\",\"w98\",{\"KeyDown\":true,\"Modify\":true}],[\"create\",\"w99\",\"rwt.widgets.Grid\",{\"par" ++
  "ent\":\"w97\",\"style\":[\"SINGLE\",\"BORDER\"],\"appearance\":\"table\",\"indentionWidth\":0,\"treeColumn\":-1,\"markupEnabled\":false}],[\"create\",\"w100\",\"rwt.widgets.ScrollBar\",{\"parent\":\"w99\",\"style\":[\"HORIZONTAL\"]}]" ++
  ",[\"create\",\"w101\",\"rwt.widgets.ScrollBar\",{\"parent\":\"w99\",\"style\":[\"VERTICAL\"]}],[\"set\",\"w99\",{\"bounds\":[10,52,988,402],\"children\":[],\"tabIndex\":23,\"activeKeys\":[\"CTRL+#70\",\"CTRL+#78\",\"CTRL+#82\",\"CTRL" ++
  "+#89\",\"CTRL+#83\",\"CTRL+#71\",\"CTRL+#69\"],\"cancelKeys\":[\"CTRL+#70\",\"CTRL+#78\",\"CTRL+#82\",\"CTRL+#89\",\"CTRL+#83\",\"CTRL+#71\",\"CTRL+#69\"]}],[\"listen\",\"w99\",{\"MouseDown\":true,\"MouseUp\":true,\"MouseDoubleClick" ++
  "\":true,\"KeyDown\":true}],[\"set\",\"w99\",{\"itemCount\":118,\"itemHeight\":28,\"itemMetrics\":[[0,0,50,3,0,3,44],[1,50,50,53,0,53,44],[2,100,140,103,0,103,134],[3,240,180,243,0,243,174],[4,420,50,423,0,423,44]," ++
  "[5,470,50,473,0,473,44]],\"columnCount\":6,\"headerHeight\":35,\"headerVisible\":true,\"linesVisible\":true,\"focusItem\":\"w108\",\"selection\":[\"w108\"]}],[\"listen\",\"w99\",{\"Selection\":true,\"DefaultSelection\":true}" ++
  "],[\"set\",\"w99\",{\"enableCellToolTip\":true}],[\"listen\",\"w100\",{\"Selection\":true}],[\"set\",\"w101\",{\"visibility\":true}],[\"listen\",\"w101\",{\"Selection\":true}],[\"create\",\"w102\",\"rwt.widgets.GridColumn\",{\"pare" ++
  "nt\":\"w99\",\"text\":\"Nr.\",\"width\":50,\"moveable\":true}],[\"listen\",\"w102\",{\"Selection\":true}],[\"create\",\"w103\",\"rwt.widgets.GridColumn\",{\"parent\":\"w99\",\"text\":\"Sym.\",\"index\":1,\"left\":50,\"width\":50,\"moveabl" ++
  "e\":true}],[\"listen\",\"w103\",{\"Selection\":true}],[\"create\",\"w104\",\"rwt.widgets.GridColumn\",{\"parent\":\"w99\",\"text\":\"Name\",\"index\":2,\"left\":100,\"width\":140,\"moveable\":true}],[\"listen\",\"w104\",{\"Selection\":" ++
  "true}],[\"create\",\"w105\",\"rwt.widgets.GridColumn\",{\"parent\":\"w99\",\"text\":\"Series\",\"index\":3,\"left\":240,\"width\":180,\"moveable\":true}],[\"listen\",\"w105\",{\"Selection\":true}],[\"create\",\"w106\",\"rwt.widgets.G" ++
  "ridColumn\",{\"parent\":\"w99\",\"text\":\"Group\",\"index\":4,\"left\":420,\"width\":50,\"moveable\":true}],[\"listen\",\"w106\",{\"Selection\":true}],[\"create\",\"w107\",\"rwt.widgets.GridColumn\",{\"parent\":\"w99\",\"text\":\"Perio" ++
  "d\",\"index\":5,\"left\":470,\"width\":50,\"moveable\":true}],[\"listen\",\"w107\",{\"Selection\":true}],[\"create\",\"w108\",\"rwt.widgets.GridItem\",{\"parent\":\"w99\",\"index\":0,\"texts\":[\"1\",\"H\",\"Hydrogen\",\"Nonmetal\",\"1\",\"" ++
  "1\"],\"cellBackgrounds\":[null,null,null,[138,226,52,255],null,null]}],[\"create\",\"w109\",\"rwt.widgets.GridItem\",{\"parent\":\"w99\",\"index\":1,\"texts\":[\"2\",\"He\",\"Helium\",\"Noble gas\",\"18\",\"1\"],\"cellBackgrounds\"" ++
  ":[null,null,null,[114,159,207,255],null,null]}],[\"create\",\"w110\",\"rwt.widgets.GridItem\",{\"parent\":\"w99\",\"index\":2,\"texts\":[\"3\",\"Li\",\"Lithium\",\"Alkali metal\",\"1\",\"2\"],\"cellBackgrounds\":[null,null,null," ++
  "[239,41,41,255],null,null]}],[\"create\",\"w111\",\"rwt.widgets.GridItem\",{\"parent\":\"w99\",\"index\":3,\"texts\":[\"4\",\"Be\",\"Beryllium\",\"Alkaline earth metal\",\"2\",\"2\"],\"cellBackgrounds\":[null,null,null,[233,185," ++
  "110,255],null,null]}],[\"create\",\"w112\",\"rwt.widgets.GridItem\",{\"parent\":\"w99\",\"index\":4,\"texts\":[\"5\",\"B\",\"Boron\",\"Metalloid\",\"13\",\"2\"],\"cellBackgrounds\":[null,null,null,[156,159,153,255],null,null]}]," ++
  "[\"create\",\"w113\",\"rwt.widgets.GridItem\",{\"parent\":\"w99\",\"index\":5,\"texts\":[\"6\",\"C\",\"Carbon\",\"Nonmetal\",\"14\",\"2\"],\"cellBackgrounds\":[null,null,null,[138,226,52,255],null,null]}],[\"create\",\"w114\",\"rwt.w" ++
  "idgets.GridItem\",{\"parent\":\"w99\",\"index\":6,\"texts\":[\"7\",\"N\",\"Nitrogen\",\"Nonmetal\",\"15\",\"2\"],\"cellBackgrounds\":[null,null,null,[138,226,52,255],null,null]}],[\"create\",\"w115\",\"rwt.widgets.GridItem\",{\"pa" ++
  "rent\":\"w99\",\"index\":7,\"texts\":[\"8\",\"O\",\"Oxygen\",\"Nonmetal\",\"16\",\"2\"],\"cellBackgrounds\":[null,null,null,[138,226,52,255],null,null]}],[\"create\",\"w116\",\"rwt.widgets.GridItem\",{\"parent\":\"w99\",\"index\":8,\"" ++
  "texts\":[\"9\",\"F\",\"Fluorine\",\"Halogen\",\"17\",\"2\"],\"cellBackgrounds\":[null,null,null,[252,233,79,255],null,null]}],[\"create\",\"w117\",\"rwt.widgets.GridItem\",{\"parent\":\"w99\",\"index\":9,\"texts\":[\"10\",\"Ne\",\"Neo" ++
  "n\",\"Noble gas\",\"18\",\"2\"],\"cellBackgrounds\":[null,null,null,[114,159,207,255],null,null]}],[\"create\",\"w118\",\"rwt.widgets.GridItem\",{\"parent\":\"w99\",\"index\":10,\"texts\":[\"11\",\"Na\",\"Sodium\",\"Alkali metal\"," ++
  "\"1\",\"3\"],\"cellBackgrounds\":[null,null,null,[239,41,41,255],null,null]}],[\"create\",\"w119\",\"rwt.widgets.GridItem\",{\"parent\":\"w99\",\"index\":11,\"texts\":[\"12\",\"Mg\",\"Magnesium\",\"Alkaline earth metal\",\"2\",\"3\"" ++
  "],\"cellBackgrounds\":[null,null,null,[233,185,110,255],null,null]}],[\"create\",\"w120\",\"rwt.widgets.GridItem\",{\"parent\":\"w99\",\"index\":12,\"texts\":[\"13\",\"Al\",\"Aluminium\",\"Poor metal\",\"13\",\"3\"],\"cellBackgro" ++
  "unds\":[null,null,null,[238,238,236,255],null,null]}],[\"create\",\"w121\",\"rwt.widgets.GridItem\",{\"parent\":\"w99\",\"index\":13,\"texts\":[\"14\",\"Si\",\"Silicon\",\"Metalloid\",\"14\",\"3\"],\"cellBackgrounds\":[null,null," ++
  "null,[156,159,153,255],null,null]}],[\"create\",\"w122\",\"rwt.widgets.GridItem\",{\"parent\":\"w99\",\"index\":14,\"texts\":[\"15\",\"P\",\"Phosphorus\",\"Nonmetal\",\"15\",\"3\"],\"cellBackgrounds\":[null,null,null,[138,226,52" ++
  ",255],null,null]}],[\"create\",\"w123\",\"rwt.widgets.GridItem\",{\"parent\":\"w99\",\"index\":15,\"texts\":[\"16\",\"S\",\"Sulfur\",\"Nonmetal\",\"16\",\"3\"],\"cellBackgrounds\":[null,null,null,[138,226,52,255],null,null]}],[\"" ++
  "create\",\"w124\",\"rwt.widgets.GridItem\",{\"parent\":\"w99\",\"index\":16,\"texts\":[\"17\",\"Cl\",\"Chlorine\",\"Halogen\",\"17\",\"3\"],\"cellBackgrounds\":[null,null,null,[252,233,79,255],null,null]}],[\"create\",\"w125\",\"rwt" ++
  ".widgets.GridItem\",{\"parent\":\"w99\",\"index\":17,\"texts\":[\"18\",\"Ar\",\"Argon\",\"Noble gas\",\"18\",\"3\"],\"cellBackgrounds\":[null,null,null,[114,159,207,255],null,null]}],[\"create\",\"w126\",\"rwt.widgets.GridItem\"," ++
  "{\"parent\":\"w99\",\"index\":18,\"texts\":[\"19\",\"K\",\"Potassium\",\"Alkali metal\",\"1\",\"4\"],\"cellBackgrounds\":[null,null,null,[239,41,41,255],null,null]}],[\"create\",\"w127\",\"rwt.widgets.GridItem\",{\"parent\":\"w99\"," ++
  "\"index\":19,\"texts\":[\"20\",\"Ca\",\"Calcium\",\"Alkaline earth metal\",\"2\",\"4\"],\"cellBackgrounds\":[null,null,null,[233,185,110,255],null,null]}],[\"create\",\"w128\",\"rwt.widgets.GridItem\",{\"parent\":\"w99\",\"index\"" ++
  ":20,\"texts\":[\"21\",\"Sc\",\"Scandium\",\"Transition metal\",\"3\",\"4\"],\"cellBackgrounds\":[null,null,null,[252,175,62,255],null,null]}],[\"create\",\"w129\",\"rwt.widgets.GridItem\",{\"parent\":\"w99\",\"index\":21,\"texts\"" ++
  ":[\"22\",\"Ti\",\"Titanium\",\"Transition metal\",\"4\",\"4\"],\"cellBackgrounds\":[null,null,null,[252,175,62,255],null,null]}],[\"create\",\"w130\",\"rwt.widgets.GridItem\",{\"parent\":\"w99\",\"index\":22,\"texts\":[\"23\",\"V\"," ++
  "\"Vanadium\",\"Transition metal\",\"5\",\"4\"],\"cellBackgrounds\":[null,null,null,[252,175,62,255],null,null]}],[\"create\",\"w131\",\"rwt.widgets.GridItem\",{\"parent\":\"w99\",\"index\":23,\"texts\":[\"24\",\"Cr\",\"Chromium\"," ++
  "\"Transition metal\",\"6\",\"4\"],\"cellBackgrounds\":[null,null,null,[252,175,62,255],null,null]}],[\"create\",\"w132\",\"rwt.widgets.GridItem\",{\"parent\":\"w99\",\"index\":24,\"texts\":[\"25\",\"Mn\",\"Manganese\",\"Transitio" ++
  "n metal\",\"7\",\"4\"],\"cellBackgrounds\":[null,null,null,[252,175,62,255],null,null]}],[\"create\",\"w133\",\"rwt.widgets.GridItem\",{\"parent\":\"w99\",\"index\":25,\"texts\":[\"26\",\"Fe\",\"Iron\",\"Transition metal\",\"8\",\"4" ++
  "\"],\"cellBackgrounds\":[null,null,null,[252,175,62,255],null,null]}],[\"create\",\"w134\",\"rwt.widgets.GridItem\",{\"parent\":\"w99\",\"index\":26,\"texts\":[\"27\",\"Co\",\"Cobalt\",\"Transition metal\",\"9\",\"4\"],\"cellBackg" ++
  "rounds\":[null,null,null,[252,175,62,255],null,null]}],[\"create\",\"w135\",\"rwt.widgets.GridItem\",{\"parent\":\"w99\",\"index\":27,\"texts\":[\"28\",\"Ni\",\"Nickel\",\"Transition metal\",\"10\",\"4\"],\"cellBackgrounds\":[nul" ++
  "l,null,null,[252,175,62,255],null,null]}],[\"create\",\"w136\",\"rwt.widgets.GridItem\",{\"parent\":\"w99\",\"index\":28,\"texts\":[\"29\",\"Cu\",\"Copper\",\"Transition metal\",\"11\",\"4\"],\"cellBackgrounds\":[null,null,null," ++
  "[252,175,62,255],null,null]}],[\"create\",\"w137\",\"rwt.widgets.GridItem\",{\"parent\":\"w99\",\"index\":29,\"texts\":[\"30\",\"Zn\",\"Zinc\",\"Transition metal\",\"12\",\"4\"],\"cellBackgrounds\":[null,null,null,[252,175,62,25" ++
  "5],null,null]}],[\"create\",\"w138\",\"rwt.widgets.GridItem\",{\"parent\":\"w99\",\"index\":30,\"texts\":[\"31\",\"Ga\",\"Gallium\",\"Poor metal\",\"13\",\"4\"],\"cellBackgrounds\":[null,null,null,[238,238,236,255],null,null]}]," ++
  "[\"create\",\"w139\",\"rwt.widgets.GridItem\",{\"parent\":\"w99\",\"index\":31,\"texts\":[\"32\",\"Ge\",\"Germanium\",\"Metalloid\",\"14\",\"4\"],\"cellBackgrounds\":[null,null,null,[156,159,153,255],null,null]}],[\"create\",\"w140" ++
  "\",\"rwt.widgets.GridItem\",{\"parent\":\"w99\",\"index\":32,\"texts\":[\"33\",\"As\",\"Arsenic\",\"Metalloid\",\"15\",\"4\"],\"cellBackgrounds\":[null,null,null,[156,159,153,255],null,null]}],[\"create\",\"w141\",\"rwt.widgets.Gr" ++
  "idItem\",{\"parent\":\"w99\",\"index\":33,\"texts\":[\"34\",\"Se\",\"Selenium\",\"Nonmetal\",\"16\",\"4\"],\"cellBackgrounds\":[null,null,null,[138,226,52,255],null,null]}],[\"create\",\"w142\",\"rwt.widgets.GridItem\",{\"parent\":" ++
  "\"w99\",\"index\":34,\"texts\":[\"35\",\"Br\",\"Bromine\",\"Halogen\",\"17\",\"4\"],\"cellBackgrounds\":[null,null,null,[252,233,79,255],null,null]}],[\"create\",\"w143\",\"rwt.widgets.GridItem\",{\"parent\":\"w99\",\"index\":35,\"te" ++
  "xts\":[\"36\",\"Kr\",\"Krypton\",\"Noble gas\",\"18\",\"4\"],\"cellBackgrounds\":[null,null,null,[114,159,207,255],null,null]}],[\"create\",\"w144\",\"rwt.widgets.GridItem\",{\"parent\":\"w99\",\"index\":36,\"texts\":[\"37\",\"Rb\",\"" ++
  "Rubidium\",\"Alkali metal\",\"1\",\"5\"],\"cellBackgrounds\":[null,null,null,[239,41,41,255],null,null]}],[\"create\",\"w145\",\"rwt.widgets.GridItem\",{\"parent\":\"w99\",\"index\":37,\"texts\":[\"38\",\"Sr\",\"Strontium\",\"Alka" ++
  "line earth metal\",\"2\",\"5\"],\"cellBackgrounds\":[null,null,null,[233,185,110,255],null,null]}],[\"create\",\"w146\",\"rwt.widgets.GridItem\",{\"parent\":\"w99\",\"index\":38,\"texts\":[\"39\",\"Y\",\"Yttrium\",\"Transition m" ++
  "etal\",\"3\",\"5\"],\"cellBackgrounds\":[null,null,null,[252,175,62,255],null,null]}],[\"create\",\"w147\",\"rwt.widgets.GridItem\",{\"parent\":\"w99\",\"index\":39,\"texts\":[\"40\",\"Zr\",\"Zirconium\",\"Transition metal\",\"4\"," ++
  "\"5\"],\"cellBackgrounds\":[null,null,null,[252,175,62,255],null,null]}],[\"create\",\"w148\",\"rwt.widgets.GridItem\",{\"parent\":\"w99\",\"index\":40,\"texts\":[\"41\",\"Nb\",\"Niobium\",\"Transition metal\",\"5\",\"5\"],\"cellBa" ++
  "ckgrounds\":[null,null,null,[252,175,62,255],null,null]}],[\"create\",\"w149\",\"rwt.widgets.GridItem\",{\"parent\":\"w99\",\"index\":41,\"texts\":[\"42\",\"Mo\",\"Molybdenum\",\"Transition metal\",\"6\",\"5\"],\"cellBackgrounds" ++
  "\":[null,null,null,[252,175,62,255],null,null]}],[\"create\",\"w150\",\"rwt.widgets.GridItem\",{\"parent\":\"w99\",\"index\":42,\"texts\":[\"43\",\"Tc\",\"Technetium\",\"Transition metal\",\"7\",\"5\"],\"cellBackgrounds\":[null,n" ++
  "ull,null,[252,175,62,255],null,null]}],[\"create\",\"w151\",\"rwt.widgets.GridItem\",{\"parent\":\"w99\",\"index\":43,\"texts\":[\"44\",\"Ru\",\"Ruthenium\",\"Transition metal\",\"8\",\"5\"],\"cellBackgrounds\":[null,null,null,[" ++
  "252,175,62,255],null,null]}],[\"create\",\"w152\",\"rwt.widgets.GridItem\",{\"parent\":\"w99\",\"index\":44,\"texts\":[\"45\",\"Rh\",\"Rhodium\",\"Transition metal\",\"9\",\"5\"],\"cellBackgrounds\":[null,null,null,[252,175,62,2" ++
  "55],null,null]}],[\"create\",\"w153\",\"rwt.widgets.GridItem\",{\"parent\":\"w99\",\"index\":45,\"texts\":[\"46\",\"Pd\",\"Palladium\",\"Transition metal\",\"10\",\"5\"],\"cellBackgrounds\":[null,null,null,[252,175,62,255],null," ++
  "null]}],[\"create\",\"w154\",\"rwt.widgets.GridItem\",{\"parent\":\"w99\",\"index\":46,\"texts\":[\"47\",\"Ag\",\"Silver\",\"Transition metal\",\"11\",\"5\"],\"cellBackgrounds\":[null,null,null,[252,175,62,255],null,null]}],[\"cr" ++
  "eate\",\"w155\",\"rwt.widgets.GridItem\",{\"parent\":\"w99\",\"index\":47,\"texts\":[\"48\",\"Cd\",\"Cadmium\",\"Transition metal\",\"12\",\"5\"],\"cellBackgrounds\":[null,null,null,[252,175,62,255],null,null]}],[\"create\",\"w156" ++
  "\",\"rwt.widgets.GridItem\",{\"parent\":\"w99\",\"index\":48,\"texts\":[\"49\",\"In\",\"Indium\",\"Poor metal\",\"13\",\"5\"],\"cellBackgrounds\":[null,null,null,[238,238,236,255],null,null]}],[\"create\",\"w157\",\"rwt.widgets.Gr" ++
  "idItem\",{\"parent\":\"w99\",\"index\":49,\"texts\":[\"50\",\"Sn\",\"Tin\",\"Poor metal\",\"14\",\"5\"],\"cellBackgrounds\":[null,null,null,[238,238,236,255],null,null]}],[\"create\",\"w158\",\"rwt.widgets.GridItem\",{\"parent\":\"w" ++
  "99\",\"index\":50,\"texts\":[\"51\",\"Sb\",\"Antimony\",\"Metalloid\",\"15\",\"5\"],\"cellBackgrounds\":[null,null,null,[156,159,153,255],null,null]}],[\"create\",\"w159\",\"rwt.widgets.GridItem\",{\"parent\":\"w99\",\"index\":51,\"" ++
  "texts\":[\"52\",\"Te\",\"Tellurium\",\"Metalloid\",\"16\",\"5\"],\"cellBackgrounds\":[null,null,null,[156,159,153,255],null,null]}],[\"create\",\"w160\",\"rwt.widgets.GridItem\",{\"parent\":\"w99\",\"index\":52,\"texts\":[\"53\",\"I" ++
  "\",\"Iodine\",\"Halogen\",\"17\",\"5\"],\"cellBackgrounds\":[null,null,null,[252,233,79,255],null,null]}],[\"create\",\"w161\",\"rwt.widgets.GridItem\",{\"parent\":\"w99\",\"index\":53,\"texts\":[\"54\",\"Xe\",\"Xenon\",\"Noble gas\"" ++
  ",\"18\",\"5\"],\"cellBackgrounds\":[null,null,null,[114,159,207,255],null,null]}],[\"create\",\"w162\",\"rwt.widgets.GridItem\",{\"parent\":\"w99\",\"index\":54,\"texts\":[\"55\",\"Cs\",\"Caesium\",\"Alkali metal\",\"1\",\"6\"],\"cel" ++
  "lBackgrounds\":[null,null,null,[239,41,41,255],null,null]}],[\"create\",\"w163\",\"rwt.widgets.GridItem\",{\"parent\":\"w99\",\"index\":55,\"texts\":[\"56\",\"Ba\",\"Barium\",\"Alkaline earth metal\",\"2\",\"6\"],\"cellBackgroun" ++
  "ds\":[null,null,null,[233,185,110,255],null,null]}],[\"create\",\"w164\",\"rwt.widgets.GridItem\",{\"parent\":\"w99\",\"index\":56,\"texts\":[\"57\",\"La\",\"Lanthanum\",\"Lanthanide\",\"3\",\"6\"],\"cellBackgrounds\":[null,null," ++
  "null,[173,127,168,255],null,null]}],[\"create\",\"w165\",\"rwt.widgets.GridItem\",{\"parent\":\"w99\",\"index\":57,\"texts\":[\"58\",\"Ce\",\"Cerium\",\"Lanthanide\",\"3\",\"6\"],\"cellBackgrounds\":[null,null,null,[173,127,168," ++
  "255],null,null]}],[\"create\",\"w166\",\"rwt.widgets.GridItem\",{\"parent\":\"w99\",\"index\":58,\"texts\":[\"59\",\"Pr\",\"Praseodymium\",\"Lanthanide\",\"3\",\"6\"],\"cellBackgrounds\":[null,null,null,[173,127,168,255],null,nu" ++
  "ll]}],[\"create\",\"w167\",\"rwt.widgets.GridItem\",{\"parent\":\"w99\",\"index\":59,\"texts\":[\"60\",\"Nd\",\"Neodymium\",\"Lanthanide\",\"3\",\"6\"],\"cellBackgrounds\":[null,null,null,[173,127,168,255],null,null]}],[\"create\"" ++
  ",\"w168\",\"rwt.widgets.GridItem\",{\"parent\":\"w99\",\"index\":60,\"texts\":[\"61\",\"Pm\",\"Promethium\",\"Lanthanide\",\"3\",\"6\"],\"cellBackgrounds\":[null,null,null,[173,127,168,255],null,null]}],[\"create\",\"w169\",\"rwt.w" ++
  "idgets.GridItem\",{\"parent\":\"w99\",\"index\":61,\"texts\":[\"62\",\"Sm\",\"Samarium\",\"Lanthanide\",\"3\",\"6\"],\"cellBackgrounds\":[null,null,null,[173,127,168,255],null,null]}],[\"create\",\"w170\",\"rwt.widgets.GridItem\"" ++
  ",{\"parent\":\"w99\",\"index\":62,\"texts\":[\"63\",\"Eu\",\"Europium\",\"Lanthanide\",\"3\",\"6\"],\"cellBackgrounds\":[null,null,null,[173,127,168,255],null,null]}],[\"create\",\"w171\",\"rwt.widgets.GridItem\",{\"parent\":\"w99\"" ++
  ",\"index\":63,\"texts\":[\"64\",\"Gd\",\"Gadolinium\",\"Lanthanide\",\"3\",\"6\"],\"cellBackgrounds\":[null,null,null,[173,127,168,255],null,null]}],[\"create\",\"w172\",\"rwt.widgets.GridItem\",{\"parent\":\"w99\",\"index\":64,\"t" ++
  "exts\":[\"65\",\"Tb\",\"Terbium\",\"Lanthanide\",\"3\",\"6\"],\"cellBackgrounds\":[null,null,null,[173,127,168,255],null,null]}],[\"create\",\"w173\",\"rwt.widgets.GridItem\",{\"parent\":\"w99\",\"index\":65,\"texts\":[\"66\",\"Dy\"," ++
  "\"Dysprosium\",\"Lanthanide\",\"3\",\"6\"],\"cellBackgrounds\":[null,null,null,[173,127,168,255],null,null]}],[\"create\",\"w174\",\"rwt.widgets.GridItem\",{\"parent\":\"w99\",\"index\":66,\"texts\":[\"67\",\"Ho\",\"Holmium\",\"Lan" ++
  "thanide\",\"3\",\"6\"],\"cellBackgrounds\":[null,null,null,[173,127,168,255],null,null]}],[\"create\",\"w175\",\"rwt.widgets.GridItem\",{\"parent\":\"w99\",\"index\":67,\"texts\":[\"68\",\"Er\",\"Erbium\",\"Lanthanide\",\"3\",\"6\"]," ++
  "\"cellBackgrounds\":[null,null,null,[173,127,168,255],null,null]}],[\"create\",\"w176\",\"rwt.widgets.GridItem\",{\"parent\":\"w99\",\"index\":68,\"texts\":[\"69\",\"Tm\",\"Thulium\",\"Lanthanide\",\"3\",\"6\"],\"cellBackgrounds\"" ++
  ":[null,null,null,[173,127,168,255],null,null]}],[\"create\",\"w177\",\"rwt.widgets.GridItem\",{\"parent\":\"w99\",\"index\":69,\"texts\":[\"70\",\"Yb\",\"Ytterbium\",\"Lanthanide\",\"3\",\"6\"],\"cellBackgrounds\":[null,null,nul" ++
  "l,[173,127,168,255],null,null]}],[\"create\",\"w178\",\"rwt.widgets.GridItem\",{\"parent\":\"w99\",\"index\":70,\"texts\":[\"71\",\"Lu\",\"Lutetium\",\"Lanthanide\",\"3\",\"6\"],\"cellBackgrounds\":[null,null,null,[173,127,168,2" ++
  "55],null,null]}],[\"create\",\"w179\",\"rwt.widgets.GridItem\",{\"parent\":\"w99\",\"index\":71,\"texts\":[\"72\",\"Hf\",\"Hafnium\",\"Transition metal\",\"4\",\"6\"],\"cellBackgrounds\":[null,null,null,[252,175,62,255],null,nul" ++
  "l]}],[\"create\",\"w180\",\"rwt.widgets.GridItem\",{\"parent\":\"w99\",\"index\":72,\"texts\":[\"73\",\"Ta\",\"Tantalum\",\"Transition metal\",\"5\",\"6\"],\"cellBackgrounds\":[null,null,null,[252,175,62,255],null,null]}],[\"crea" ++
  "te\",\"w181\",\"rwt.widgets.GridItem\",{\"parent\":\"w99\",\"index\":73,\"texts\":[\"74\",\"W\",\"Tungsten\",\"Transition metal\",\"6\",\"6\"],\"cellBackgrounds\":[null,null,null,[252,175,62,255],null,null]}],[\"create\",\"w182\",\"" ++
  "rwt.widgets.GridItem\",{\"parent\":\"w99\",\"index\":74,\"texts\":[\"75\",\"Re\",\"Rhenium\",\"Transition metal\",\"7\",\"6\"],\"cellBackgrounds\":[null,null,null,[252,175,62,255],null,null]}],[\"create\",\"w183\",\"rwt.widgets." ++
  "GridItem\",{\"parent\":\"w99\",\"index\":75,\"texts\":[\"76\",\"Os\",\"Osmium\",\"Transition metal\",\"8\",\"6\"],\"cellBackgrounds\":[null,null,null,[252,175,62,255],null,null]}],[\"create\",\"w184\",\"rwt.widgets.GridItem\",{\"p" ++
  "arent\":\"w99\",\"index\":76,\"texts\":[\"77\",\"Ir\",\"Iridium\",\"Transition metal\",\"9\",\"6\"],\"cellBackgrounds\":[null,null,null,[252,175,62,255],null,null]}],[\"create\",\"w185\",\"rwt.widgets.GridItem\",{\"parent\":\"w99\"" ++
  ",\"index\":77,\"texts\":[\"78\",\"Pt\",\"Platinum\",\"Transition metal\",\"10\",\"6\"],\"cellBackgrounds\":[null,null,null,[252,175,62,255],null,null]}],[\"create\",\"w186\",\"rwt.widgets.GridItem\",{\"parent\":\"w99\",\"index\":7" ++
  "8,\"texts\":[\"79\",\"Au\",\"Gold\",\"Transition metal\",\"11\",\"6\"],\"cellBackgrounds\":[null,null,null,[252,175,62,255],null,null]}],[\"create\",\"w187\",\"rwt.widgets.GridItem\",{\"parent\":\"w99\",\"index\":79,\"texts\":[\"80" ++
  "\",\"Hg\",\"Mercury\",\"Transition metal\",\"12\",\"6\"],\"cellBackgrounds\":[null,null,null,[252,175,62,255],null,null]}],[\"create\",\"w188\",\"rwt.widgets.GridItem\",{\"parent\":\"w99\",\"index\":80,\"texts\":[\"81\",\"Tl\",\"Tha" ++
  "llium\",\"Poor metal\",\"13\",\"6\"],\"cellBackgrounds\":[null,null,null,[238,238,236,255],null,null]}],[\"create\",\"w189\",\"rwt.widgets.GridItem\",{\"parent\":\"w99\",\"index\":81,\"texts\":[\"82\",\"Pb\",\"Lead\",\"Poor metal\"" ++
  ",\"14\",\"6\"],\"cellBackgrounds\":[null,null,null,[238,238,236,255],null,null]}],[\"create\",\"w190\",\"rwt.widgets.GridItem\",{\"parent\":\"w99\",\"index\":82,\"texts\":[\"83\",\"Bi\",\"Bismuth\",\"Poor metal\",\"15\",\"6\"],\"cell" ++
  "Backgrounds\":[null,null,null,[238,238,236,255],null,null]}],[\"create\",\"w191\",\"rwt.widgets.GridItem\",{\"parent\":\"w99\",\"index\":83,\"texts\":[\"84\",\"Po\",\"Polonium\",\"Metalloid\",\"16\",\"6\"],\"cellBackgrounds\":[nu" ++
  "ll,null,null,[156,159,153,255],null,null]}],[\"create\",\"w192\",\"rwt.widgets.GridItem\",{\"parent\":\"w99\",\"index\":84,\"texts\":[\"85\",\"At\",\"Astatine\",\"Halogen\",\"17\",\"6\"],\"cellBackgrounds\":[null,null,null,[252," ++
  "233,79,255],null,null]}],[\"create\",\"w193\",\"rwt.widgets.GridItem\",{\"parent\":\"w99\",\"index\":85,\"texts\":[\"86\",\"Rn\",\"Radon\",\"Noble gas\",\"18\",\"6\"],\"cellBackgrounds\":[null,null,null,[114,159,207,255],null,nu" ++
  "ll]}],[\"create\",\"w194\",\"rwt.widgets.GridItem\",{\"parent\":\"w99\",\"index\":86,\"texts\":[\"87\",\"Fr\",\"Francium\",\"Alkali metal\",\"1\",\"7\"],\"cellBackgrounds\":[null,null,null,[239,41,41,255],null,null]}],[\"create\"," ++
  "\"w195\",\"rwt.widgets.GridItem\",{\"parent\":\"w99\",\"index\":87,\"texts\":[\"88\",\"Ra\",\"Radium\",\"Alkaline earth metal\",\"2\",\"7\"],\"cellBackgrounds\":[null,null,null,[233,185,110,255],null,null]}],[\"create\",\"w196\",\"" ++
  "rwt.widgets.GridItem\",{\"parent\":\"w99\",\"index\":88,\"texts\":[\"89\",\"Ac\",\"Actinium\",\"Actinide\",\"3\",\"7\"],\"cellBackgrounds\":[null,null,null,[173,127,168,255],null,null]}],[\"create\",\"w197\",\"rwt.widgets.GridIt" ++
  "em\",{\"parent\":\"w99\",\"index\":89,\"texts\":[\"90\",\"Th\",\"Thorium\",\"Actinide\",\"3\",\"7\"],\"cellBackgrounds\":[null,null,null,[173,127,168,255],null,null]}],[\"create\",\"w198\",\"rwt.widgets.GridItem\",{\"parent\":\"w99\"" ++
  ",\"index\":90,\"texts\":[\"91\",\"Pa\",\"Protactinium\",\"Actinide\",\"3\",\"7\"],\"cellBackgrounds\":[null,null,null,[173,127,168,255],null,null]}],[\"create\",\"w199\",\"rwt.widgets.GridItem\",{\"parent\":\"w99\",\"index\":91,\"t" ++
  "exts\":[\"92\",\"U\",\"Uranium\",\"Actinide\",\"3\",\"7\"],\"cellBackgrounds\":[null,null,null,[173,127,168,255],null,null]}],[\"create\",\"w200\",\"rwt.widgets.GridItem\",{\"parent\":\"w99\",\"index\":92,\"texts\":[\"93\",\"Np\",\"Ne" ++
  "ptunium\",\"Actinide\",\"3\",\"7\"],\"cellBackgrounds\":[null,null,null,[173,127,168,255],null,null]}],[\"create\",\"w201\",\"rwt.widgets.GridItem\",{\"parent\":\"w99\",\"index\":93,\"texts\":[\"94\",\"Pu\",\"Plutonium\",\"Actinid" ++
  "e\",\"3\",\"7\"],\"cellBackgrounds\":[null,null,null,[173,127,168,255],null,null]}],[\"create\",\"w202\",\"rwt.widgets.GridItem\",{\"parent\":\"w99\",\"index\":94,\"texts\":[\"95\",\"Am\",\"Americium\",\"Actinide\",\"3\",\"7\"],\"cell" ++
  "Backgrounds\":[null,null,null,[173,127,168,255],null,null]}],[\"create\",\"w203\",\"rwt.widgets.GridItem\",{\"parent\":\"w99\",\"index\":95,\"texts\":[\"96\",\"Cm\",\"Curium\",\"Actinide\",\"3\",\"7\"],\"cellBackgrounds\":[null,n" ++
  "ull,null,[173,127,168,255],null,null]}],[\"create\",\"w204\",\"rwt.widgets.GridItem\",{\"parent\":\"w99\",\"index\":96,\"texts\":[\"97\",\"Bk\",\"Berkelium\",\"Actinide\",\"3\",\"7\"],\"cellBackgrounds\":[null,null,null,[173,127" ++
  ",168,255],null,null]}],[\"create\",\"w205\",\"rwt.widgets.GridItem\",{\"parent\":\"w99\",\"index\":97,\"texts\":[\"98\",\"Cf\",\"Californium\",\"Actinide\",\"3\",\"7\"],\"cellBackgrounds\":[null,null,null,[173,127,168,255],null," ++
  "null]}],[\"create\",\"w206\",\"rwt.widgets.GridItem\",{\"parent\":\"w99\",\"index\":98,\"texts\":[\"99\",\"Es\",\"Einsteinium\",\"Actinide\",\"3\",\"7\"],\"cellBackgrounds\":[null,null,null,[173,127,168,255],null,null]}],[\"creat" ++
  "e\",\"w207\",\"rwt.widgets.GridItem\",{\"parent\":\"w99\",\"index\":99,\"texts\":[\"100\",\"Fm\",\"Fermium\",\"Actinide\",\"3\",\"7\"],\"cellBackgrounds\":[null,null,null,[173,127,168,255],null,null]}],[\"create\",\"w208\",\"rwt.wid" ++
  "gets.GridItem\",{\"parent\":\"w99\",\"index\":100,\"texts\":[\"101\",\"Md\",\"Mendelevium\",\"Actinide\",\"3\",\"7\"],\"cellBackgrounds\":[null,null,null,[173,127,168,255],null,null]}],[\"create\",\"w209\",\"rwt.widgets.GridItem" ++
  "\",{\"parent\":\"w99\",\"index\":101,\"texts\":[\"102\",\"No\",\"Nobelium\",\"Actinide\",\"3\",\"7\"],\"cellBackgrounds\":[null,null,null,[173,127,168,255],null,null]}],[\"create\",\"w210\",\"rwt.widgets.GridItem\",{\"parent\":\"w99" ++
  "\",\"index\":102,\"texts\":[\"103\",\"Lr\",\"Lawrencium\",\"Actinide\",\"3\",\"7\"],\"cellBackgrounds\":[null,null,null,[173,127,168,255],null,null]}],[\"create\",\"w211\",\"rwt.widgets.GridItem\",{\"parent\":\"w99\",\"index\":103," ++
  "\"texts\":[\"104\",\"Rf\",\"Rutherfordium\",\"Transition metal\",\"4\",\"7\"],\"cellBackgrounds\":[null,null,null,[252,175,62,255],null,null]}],[\"create\",\"w212\",\"rwt.widgets.GridItem\",{\"parent\":\"w99\",\"index\":104,\"tex" ++
  "ts\":[\"105\",\"Db\",\"Dubnium\",\"Transition metal\",\"5\",\"7\"],\"cellBackgrounds\":[null,null,null,[252,175,62,255],null,null]}],[\"create\",\"w213\",\"rwt.widgets.GridItem\",{\"parent\":\"w99\",\"index\":105,\"texts\":[\"106\"" ++
  ",\"Sg\",\"Seaborgium\",\"Transition metal\",\"6\",\"7\"],\"cellBackgrounds\":[null,null,null,[252,175,62,255],null,null]}],[\"create\",\"w214\",\"rwt.widgets.GridItem\",{\"parent\":\"w99\",\"index\":106,\"texts\":[\"107\",\"Bh\",\"" ++
  "Bohrium\",\"Transition metal\",\"7\",\"7\"],\"cellBackgrounds\":[null,null,null,[252,175,62,255],null,null]}],[\"create\",\"w215\",\"rwt.widgets.GridItem\",{\"parent\":\"w99\",\"index\":107,\"texts\":[\"108\",\"Hs\",\"Hassium\",\"" ++
  "Transition metal\",\"8\",\"7\"],\"cellBackgrounds\":[null,null,null,[252,175,62,255],null,null]}],[\"create\",\"w216\",\"rwt.widgets.GridItem\",{\"parent\":\"w99\",\"index\":108,\"texts\":[\"109\",\"Mt\",\"Meitnerium\",\"Transit" ++
  "ion metal\",\"9\",\"7\"],\"cellBackgrounds\":[null,null,null,[252,175,62,255],null,null]}],[\"create\",\"w217\",\"rwt.widgets.GridItem\",{\"parent\":\"w99\",\"index\":109,\"texts\":[\"110\",\"Ds\",\"Darmstadtium\",\"Transition m" ++
  "etal\",\"10\",\"7\"],\"cellBackgrounds\":[null,null,null,[252,175,62,255],null,null]}],[\"create\",\"w218\",\"rwt.widgets.GridItem\",{\"parent\":\"w99\",\"index\":110,\"texts\":[\"111\",\"Rg\",\"Roentgenium\",\"Transition metal\"" ++
  ",\"11\",\"7\"],\"cellBackgrounds\":[null,null,null,[252,175,62,255],null,null]}],[\"create\",\"w219\",\"rwt.widgets.GridItem\",{\"parent\":\"w99\",\"index\":111,\"texts\":[\"112\",\"Uub\",\"Ununbium\",\"Transition metal\",\"12\",\"" ++
  "7\"],\"cellBackgrounds\":[null,null,null,[252,175,62,255],null,null]}],[\"create\",\"w220\",\"rwt.widgets.GridItem\",{\"parent\":\"w99\",\"index\":112,\"texts\":[\"113\",\"Uut\",\"Ununtrium\",\"Poor metal\",\"13\",\"7\"],\"cellBac" ++
  "kgrounds\":[null,null,null,[238,238,236,255],null,null]}],[\"create\",\"w221\",\"rwt.widgets.GridItem\",{\"parent\":\"w99\",\"index\":113,\"texts\":[\"114\",\"Uuq\",\"Ununquadium\",\"Poor metal\",\"14\",\"7\"],\"cellBackgrounds\"" ++
  ":[null,null,null,[238,238,236,255],null,null]}],[\"create\",\"w222\",\"rwt.widgets.GridItem\",{\"parent\":\"w99\",\"index\":114,\"texts\":[\"115\",\"Uup\",\"Ununpentium\",\"Poor metal\",\"15\",\"7\"],\"cellBackgrounds\":[null,nu" ++
  "ll,null,[238,238,236,255],null,null]}],[\"create\",\"w223\",\"rwt.widgets.GridItem\",{\"parent\":\"w99\",\"index\":115,\"texts\":[\"116\",\"Uuh\",\"Ununhexium\",\"Poor metal\",\"16\",\"7\"],\"cellBackgrounds\":[null,null,null,[2" ++
  "38,238,236,255],null,null]}],[\"create\",\"w224\",\"rwt.widgets.GridItem\",{\"parent\":\"w99\",\"index\":116,\"texts\":[\"117\",\"Uus\",\"Ununseptium\",\"Halogen\",\"17\",\"7\"],\"cellBackgrounds\":[null,null,null,[252,233,79,25" ++
  "5],null,null]}],[\"create\",\"w225\",\"rwt.widgets.GridItem\",{\"parent\":\"w99\",\"index\":117,\"texts\":[\"118\",\"Uuo\",\"Ununoctium\",\"Noble gas\",\"18\",\"7\"],\"cellBackgrounds\":[null,null,null,[114,159,207,255],null,nul" ++
  "l]}],[\"create\",\"w226\",\"rwt.widgets.Composite\",{\"parent\":\"w97\",\"style\":[\"BORDER\"],\"bounds\":[10,464,988,25],\"children\":[\"w227\"],\"tabIndex\":-1,\"clientArea\":[0,0,986,23]}],[\"create\",\"w227\",\"rwt.widgets.La" ++
  "bel\",{\"parent\":\"w226\",\"style\":[\"NONE\"],\"bounds\":[10,10,966,3],\"tabIndex\":-1,\"text\":\"Hydrogen (H)\"}],[\"create\",\"w228\",\"rwt.widgets.Label\",{\"parent\":\"w97\",\"style\":[\"WRAP\"],\"bounds\":[10,499,988,16],\"tabI" ++
  "ndex\":-1,\"foreground\":[150,150,150,255],\"font\":[[\"Verdana\",\"Lucida Sans\",\"Arial\",\"Helvetica\",\"sans-serif\"],10,false,false],\"text\":\"Shortcuts: [CTRL+F] - Filter | Sort by: [CTRL+R] - Number, [CTRL+Y] -" ++
  " Symbol, [CTRL+N] - Name, [CTRL+S] - Series, [CTRL+G] - Group, [CTRL+E] - Period\"}],[\"set\",\"w1\",{\"focusControl\":\"w99\"}],[\"call\",\"rwt.client.BrowserNavigation\",\"addToHistory\",{\"entries\":[[\"tableviewer\"" ++
  ",\"TableViewer\"]]}]]}"

def main() -> IO(Unit):
  do IO<Unit>:
    args : List<String> <- IO.args()
    n : Nat = Nat.mul(2000n, List.length(&1, String, args))
    IO.print(report(run(n, V{packed(RAP_BENCHMARK_MINIFIED()), Array.new(JsonValue, 10n, JNull{}), 1024, Array.new(U32, 10n, 0), 1024, True{}})))
