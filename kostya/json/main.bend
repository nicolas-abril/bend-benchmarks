# Origin: written for this repository (nicolas-abril/bend-benchmarks).
# A Bend port of kostya/benchmarks @ 5bc68b3705, json/test.js (and the input of
# json/generate_json.rb); deviations in kostya/README.md.
# Licence: MIT (LICENSES/kostya-benchmarks-MIT, for the program it ports).
#
# json: parse a big JSON document, {"coordinates": [{"x", "y", "z", "name",
# "opts"}, ..], "info": ..}, into a tree of values (JSON.parse), then average
# the x, y and z of the coordinates. The document has the shape and the
# pretty-printing of generate_json.rb's, with 262,144 x length(IO.args)
# coordinates (the reference generates 524,288 with Ruby's unseeded rand);
# draw j of coordinate i is a 32-bit hash of 64 * i + j, and
# kostya/json/generate.py writes the same text for a reference to read. The
# program builds the document as one String, then parses it: the parser is a
# recursive descent over the rest of the input, numbers become F32 as they are
# read (Bend has no 64-bit float), objects keep their members in order. The
# averages print to four significant digits, as JavaScript's toExponential(3)
# prints the reference's doubles.

import Base

# The input
# ---------
# The document of generate_json.rb, pretty-printed as Ruby's
# JSON.pretty_generate prints it. Ruby's rand is unseeded; here draw j of
# coordinate i is a 32-bit integer hash of 64 * i + j.

def mix(+x: U32) -> U32:
  +a = U32.mul(U32.xor(x, U32.shrn(x, 16n)), 2146121005)
  +b = U32.mul(U32.xor(a, U32.shrn(a, 15n)), 2221713035)
  U32.xor(b, U32.shrn(b, 16n))

def draw(+i: U32, +j: U32) -> U32:
  mix(U32.add(U32.mul(i, 64), j))

def digit(+x: U32) -> Char:
  Chr{U32.add(48, U32.mod(x, 10))}

# n decimal digits from draws j, j+1, .., before `tail`
def digits(n: Nat, +i: U32, +j: U32, tail: String) -> String:
  match n:
    case 0n:
      tail
    case 1n+p:
      SCon{digit(draw(i, j)), digits(p, i, U32.inc(j), tail)}

def letters(n: Nat, +i: U32, +j: U32, tail: String) -> String:
  match n:
    case 0n:
      tail
    case 1n+p:
      SCon{Chr{U32.add(97, U32.mod(draw(i, j), 26))}, letters(p, i, U32.inc(j), tail)}

# a leading digit, 1 to 9
def lead(+i: U32, +j: U32) -> Char:
  digit(U32.inc(U32.mod(draw(i, j), 9)))

def coord.name(+i: U32, tail: String) -> String:
  ",\n      \"name\": \"" ++ letters(6n, i, 49, " " ++ U32.show(U32.mod(draw(i, 55), 10000)) ++
    "\",\n      \"opts\": {\n        \"1\": [\n          1,\n          true\n        ]\n      }\n    }" ++ tail)

def coord.z(+i: U32, tail: String) -> String:
  ",\n      \"z\": 0." ++ digits(16n, i, 33, coord.name(i, tail))

def coord.y(+i: U32, tail: String) -> String:
  ",\n      \"y\": " ++ SCon{lead(i, 16), "." ++ digits(16n, i, 17, "e+30" ++ coord.z(i, tail))}

# one element of "coordinates", before `tail`
def coord(+i: U32, tail: String) -> String:
  "    {\n      \"x\": -" ++ SCon{lead(i, 0), "." ++ digits(15n, i, 1, "e-30" ++ coord.y(i, tail))}

def comma(n: Nat, s: String) -> String:
  match n:
    case 0n:
      s
    case 1n+p:
      ",\n" ++ s

# the coordinates 0 .. n-1, built from the last, before `acc`
def coords(+n: Nat, acc: String) -> String:
  match n:
    case 0n:
      acc
    case 1n+p:
      coords(p, comma(p, coord(U32.from_nat(p), acc)))

def document(n: Nat) -> String:
  "{\n  \"coordinates\": [\n" ++ coords(n, "\n  ],\n  \"info\": \"some info\"\n}")

# The parser
# ----------

type Member is Type:
  Member{key: String, value: JValue}

# a parsed value; an object keeps its members in order
type JValue is Type:
  JObject{members: List<&1, Member>}
  JArray{items: List<&1, JValue>}
  JNumber{value: F32}
  JString{string: String}
  JTrue{}
  JFalse{}
  JNull{}

# a reader's answer: the value and the rest of the input, or a SyntaxError
type Res is Type:
  Res{value: JValue, rest: String}
  RFail{message: String}

type Cap is Data:
  Cap{text: String, rest: String}
  CapFail{message: String}

type Items is Type:
  Items{items: List<&1, JValue>, rest: String}
  IFail{message: String}

type Members is Type:
  Members{members: List<&1, Member>, rest: String}
  MFail{message: String}

def cap.cons(c: Char, r: Cap) -> Cap:
  match r:
    case Cap{text, rest}:
      Cap{SCon{c, text}, rest}
    case CapFail{m}:
      CapFail{m}

def skip_ws(s: String) -> String:
  match s:
    case SCon{' ', t}:
      skip_ws(t)
    case SCon{'\t', t}:
      skip_ws(t)
    case SCon{'\n', t}:
      skip_ws(t)
    case SCon{'\r', t}:
      skip_ws(t)
    case s:
      s

# a string's characters after the opening quote, escapes resolved (\u is
# not needed by this document and fails)
def read_chars(s: String) -> Cap:
  match s:
    case SCon{'"', t}:
      Cap{"", t}
    case SCon{'\\', SCon{'"', t}}:
      cap.cons('"', read_chars(t))
    case SCon{'\\', SCon{'/', t}}:
      cap.cons('/', read_chars(t))
    case SCon{'\\', SCon{'\\', t}}:
      cap.cons('\\', read_chars(t))
    case SCon{'\\', SCon{'b', t}}:
      cap.cons(Chr{8}, read_chars(t))
    case SCon{'\\', SCon{'f', t}}:
      cap.cons(Chr{12}, read_chars(t))
    case SCon{'\\', SCon{'n', t}}:
      cap.cons('\n', read_chars(t))
    case SCon{'\\', SCon{'r', t}}:
      cap.cons('\r', read_chars(t))
    case SCon{'\\', SCon{'t', t}}:
      cap.cons('\t', read_chars(t))
    case SCon{'\\', t}:
      CapFail{"Bad escaped character"}
    case SCon{c, t}:
      cap.cons(c, read_chars(t))
    case SNil{}:
      CapFail{"Unterminated string"}

# Numbers
# -------
# A number is read to an F32 as it is scanned: the first nine significant
# digits are kept exactly in a U32 (m, k of them); pt counts the integer
# digits from the first significant one, lz the fraction's zeros before it,
# e the exponent. The value is m / 10^(k-1) * 10^(pt - lz - 1 +- e).

type Num is Data:
  Num{m: U32, k: U32, pt: U32, lz: U32, started: Bool, e: U32, eneg: Bool}

type NRes is Data:
  NRes{num: Num, rest: String}
  NFail{message: String}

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

def nres.end(x: Num, s: String) -> NRes:
  NRes{x, s}

def nres.fail(x: Num, s: String) -> NRes:
  match s:
    case SNil{}:
      NFail{"Unexpected end of JSON input"}
    case s:
      NFail{"Unexpected token in number"}

# while the next character is a digit: f(x, digit), then k(x, rest)
def digits.run(~f: Num -> @+d: U32 -> Num, ~k: Num -> String -> NRes, s: String, x: Num) -> NRes:
  match s:
    case SCon{'0', t}:
      digits.run(~f, ~k, t, f(x, 0))
    case SCon{'1', t}:
      digits.run(~f, ~k, t, f(x, 1))
    case SCon{'2', t}:
      digits.run(~f, ~k, t, f(x, 2))
    case SCon{'3', t}:
      digits.run(~f, ~k, t, f(x, 3))
    case SCon{'4', t}:
      digits.run(~f, ~k, t, f(x, 4))
    case SCon{'5', t}:
      digits.run(~f, ~k, t, f(x, 5))
    case SCon{'6', t}:
      digits.run(~f, ~k, t, f(x, 6))
    case SCon{'7', t}:
      digits.run(~f, ~k, t, f(x, 7))
    case SCon{'8', t}:
      digits.run(~f, ~k, t, f(x, 8))
    case SCon{'9', t}:
      digits.run(~f, ~k, t, f(x, 9))
    case s:
      k(x, s)

# one digit, required, then the run
def digits.one(~f: Num -> @+d: U32 -> Num, ~k: Num -> String -> NRes, s: String, x: Num) -> NRes:
  match s:
    case SCon{'0', t}:
      digits.run(~f, ~k, t, f(x, 0))
    case SCon{'1', t}:
      digits.run(~f, ~k, t, f(x, 1))
    case SCon{'2', t}:
      digits.run(~f, ~k, t, f(x, 2))
    case SCon{'3', t}:
      digits.run(~f, ~k, t, f(x, 3))
    case SCon{'4', t}:
      digits.run(~f, ~k, t, f(x, 4))
    case SCon{'5', t}:
      digits.run(~f, ~k, t, f(x, 5))
    case SCon{'6', t}:
      digits.run(~f, ~k, t, f(x, 6))
    case SCon{'7', t}:
      digits.run(~f, ~k, t, f(x, 7))
    case SCon{'8', t}:
      digits.run(~f, ~k, t, f(x, 8))
    case SCon{'9', t}:
      digits.run(~f, ~k, t, f(x, 9))
    case s:
      nres.fail(x, s)

# the exponent, after the e
def num.sign(x: Num, s: String) -> NRes:
  match s:
    case SCon{'+', t}:
      digits.one(~num.exp, ~nres.end, t, x)
    case SCon{'-', t}:
      digits.one(~num.exp, ~nres.end, t, num.eneg(x))
    case s:
      digits.one(~num.exp, ~nres.end, s, x)

def num.exponent(x: Num, s: String) -> NRes:
  match s:
    case SCon{'e', t}:
      num.sign(x, t)
    case SCon{'E', t}:
      num.sign(x, t)
    case s:
      NRes{x, s}

def num.fraction(x: Num, s: String) -> NRes:
  match s:
    case SCon{'.', t}:
      digits.one(~num.frac, ~num.exponent, t, x)
    case s:
      num.exponent(x, s)

def num.zero() -> Num:
  Num{0, 0, 0, 0, False{}, 0, False{}}

# the integer part: a 0 stands alone, any other digit starts a run
def num.first(s: String) -> NRes:
  match s:
    case SCon{'0', t}:
      num.fraction(num.zero(), t)
    case s:
      digits.one(~num.int, ~num.fraction, s, num.zero())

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

def num.wrap(neg: Bool, r: NRes) -> Res:
  match neg r:
    case False{} NRes{x, rest}:
      Res{JNumber{num.f32(x)}, rest}
    case True{} NRes{x, rest}:
      Res{JNumber{F32.neg(num.f32(x))}, rest}
    case _ NFail{m}:
      RFail{m}

def str.wrap(r: Cap) -> Res:
  match r:
    case Cap{text, rest}:
      Res{JString{text}, rest}
    case CapFail{m}:
      RFail{m}

# The recursive descent: readers call each other on the rest of the input,
# which is not a structural part of their argument, so they are @unsafe.

@unsafe def read_value(s: String) -> Res:
  match s:
    case SCon{'n', SCon{'u', SCon{'l', SCon{'l', t}}}}:
      Res{JNull{}, t}
    case SCon{'t', SCon{'r', SCon{'u', SCon{'e', t}}}}:
      Res{JTrue{}, t}
    case SCon{'f', SCon{'a', SCon{'l', SCon{'s', SCon{'e', t}}}}}:
      Res{JFalse{}, t}
    case SCon{'"', t}:
      str.wrap(read_chars(t))
    case SCon{'[', t}:
      read_array(skip_ws(t))
    case SCon{'{', t}:
      read_object(skip_ws(t))
    case SCon{'-', t}:
      num.wrap(True{}, num.first(t))
    case SNil{}:
      RFail{"Unexpected end of JSON input"}
    case s:
      num.wrap(False{}, num.first(s))

@unsafe def read_array(s: String) -> Res:
  match s:
    case SCon{']', t}:
      Res{JArray{[]}, t}
    case s:
      arr.close(arr.items(s))

@unsafe def arr.items(s: String) -> Items:
  arr.item(read_value(skip_ws(s)))

@unsafe def arr.item(r: Res) -> Items:
  match r:
    case Res{v, rest}:
      arr.next(v, skip_ws(rest))
    case RFail{m}:
      IFail{m}

@unsafe def arr.next(v: JValue, s: String) -> Items:
  match s:
    case SCon{',', t}:
      arr.cons(v, arr.items(t))
    case s:
      Items{[v], s}

def arr.cons(v: JValue, r: Items) -> Items:
  match r:
    case Items{vs, rest}:
      Items{v <> vs, rest}
    case IFail{m}:
      IFail{m}

def arr.close(r: Items) -> Res:
  match r:
    case Items{vs, SCon{']', t}}:
      Res{JArray{vs}, t}
    case Items{vs, t}:
      RFail{"Expected ',' or ']'"}
    case IFail{m}:
      RFail{m}

@unsafe def read_object(s: String) -> Res:
  match s:
    case SCon{'}', t}:
      Res{JObject{[]}, t}
    case s:
      obj.close(obj.members(s))

@unsafe def obj.members(s: String) -> Members:
  match s:
    case SCon{'"', t}:
      obj.name(read_chars(t))
    case s:
      MFail{"Expected property name"}

@unsafe def obj.name(r: Cap) -> Members:
  match r:
    case Cap{name, rest}:
      obj.colon(name, skip_ws(rest))
    case CapFail{m}:
      MFail{m}

@unsafe def obj.colon(name: String, s: String) -> Members:
  match s:
    case SCon{':', t}:
      obj.value(name, read_value(skip_ws(t)))
    case s:
      MFail{"Expected ':'"}

@unsafe def obj.value(name: String, r: Res) -> Members:
  match r:
    case Res{v, rest}:
      obj.next(Member{name, v}, skip_ws(rest))
    case RFail{m}:
      MFail{m}

@unsafe def obj.next(x: Member, s: String) -> Members:
  match s:
    case SCon{',', t}:
      obj.cons(x, obj.members(skip_ws(t)))
    case s:
      Members{[x], s}

def obj.cons(x: Member, r: Members) -> Members:
  match r:
    case Members{xs, rest}:
      Members{x <> xs, rest}
    case MFail{m}:
      MFail{m}

def obj.close(r: Members) -> Res:
  match r:
    case Members{xs, SCon{'}', t}}:
      Res{JObject{xs}, t}
    case Members{xs, t}:
      RFail{"Expected ',' or '}'"}
    case MFail{m}:
      RFail{m}

def parse.eot(v: JValue, s: String) -> Res:
  match s:
    case SNil{}:
      Res{v, SNil{}}
    case s:
      RFail{"Unexpected non-whitespace character after JSON"}

def parse.end(r: Res) -> Res:
  match r:
    case Res{v, rest}:
      parse.eot(v, skip_ws(rest))
    case RFail{m}:
      RFail{m}

# JSON.parse
@unsafe def parse(s: String) -> Res:
  parse.end(read_value(skip_ws(s)))

# calc
# ----

# the three sums, the count, or an error
type Sums is Data:
  Sums{x: F32, y: F32, z: F32, len: U32}
  SFail{message: String}

def num.of(v: JValue) -> F32:
  match v:
    case JNumber{x}:
      x
    case v:
      F32.div(0.0, 0.0)

type XYZ is Data:
  XYZ{x: F32, y: F32, z: F32}

# coord['x'], coord['y'], coord['z']: one walk over the members, the last
# member of each name wins, as in JSON.parse; a missing one is NaN
def xyz(ms: List<&1, Member>, acc: XYZ) -> XYZ:
  match ms acc:
    case [] acc:
      acc
    case Member{SCon{'x', SNil{}}, v} <> t XYZ{x, y, z}:
      xyz(t, XYZ{num.of(v), y, z})
    case Member{SCon{'y', SNil{}}, v} <> t XYZ{x, y, z}:
      xyz(t, XYZ{x, num.of(v), z})
    case Member{SCon{'z', SNil{}}, v} <> t XYZ{x, y, z}:
      xyz(t, XYZ{x, y, num.of(v)})
    case m <> t acc:
      xyz(t, acc)

def add(s: Sums, p: XYZ) -> Sums:
  match s p:
    case Sums{x, y, z, n} XYZ{a, b, c}:
      Sums{F32.add(x, a), F32.add(y, b), F32.add(z, c), U32.inc(n)}
    case s _:
      s

def nan() -> F32:
  F32.div(0.0, 0.0)

def coord.xyz(v: JValue) -> XYZ:
  match v:
    case JObject{ms}:
      xyz(ms, XYZ{nan(), nan(), nan()})
    case v:
      XYZ{nan(), nan(), nan()}

# for (coord of coordinates) { x += coord['x']; ... }
def sum(cs: List<&1, JValue>, s: Sums) -> Sums:
  match cs:
    case []:
      s
    case c <> t:
      sum(t, add(s, coord.xyz(c)))

# jobj['coordinates']: the members' walk carries the last key test, so it
# stops one member after the key
def coordinates(ms: List<&1, Member>, v: JValue, here: Bool) -> Sums:
  match ms v here:
    case _ JArray{cs} True{}:
      sum(cs, Sums{0.0, 0.0, 0.0, 0})
    case _ v True{}:
      SFail{"coordinates is not an array"}
    case [] v False{}:
      SFail{"no coordinates"}
    case Member{key, w} <> t v False{}:
      coordinates(t, w, String.eq(key, "coordinates"))

def calc.of(r: Res) -> Sums:
  match r:
    case Res{JObject{ms}, rest}:
      coordinates(ms, JNull{}, False{})
    case Res{v, rest}:
      SFail{"not an object"}
    case RFail{m}:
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
def calc(text: String) -> Sums:
  calc.avg(calc.of(parse(text)))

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

def main() -> IO(Unit):
  do IO<Unit>:
    args : List<String> <- IO.args()
    n : Nat = Nat.mul(262144n, List.length(&1, String, args))
    ok : Bool = selftest(calc("{\"coordinates\":[{\"x\":2.0,\"y\":0.5,\"z\":0.25}]}")) && selftest(calc("{\"coordinates\":[{\"y\":0.5,\"x\":2.0,\"z\":0.25}]}"))
    IO.print(Bool.pick(String, ok, show(calc(document(n))), "calc failed its self-test"))
