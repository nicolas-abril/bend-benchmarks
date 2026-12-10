# Origin: written for this repository (nicolas-abril/bend-benchmarks).
# A Bend port of ellipog/calx @ 662de4a008, bench/suite/csv/csv.c, its
# input generated in the program by bench/inputs.calx's sales generator;
# deviations in calx/README.md.
# Licence: MIT (LICENSES/calx-MIT, for the program it ports).
#
# csv: a CSV report. Make calx's sales file (a header, then rows of a date,
# a region, a product, a quantity and a price; some products quoted, with
# commas and doubled quotes inside), read its fields by hand as the C
# program does, and sum the rows, the quantity and the revenue (quantity
# times price) by region|product, in a list searched in order, and the
# revenue by month. Prints each group, sorted by key, as
# key|rows|quantity|revenue, then month 1 .. 12 and its revenue. Prices are
# read as whole cents, so the revenue is exact (the C sums doubles).
# 1,000,000 rows (calx's size) times the length of IO.args.

import Base

# xorshift64*, as bench/inputs.calx's Rng
# -----------------------------------------

# a 64-bit word as two U32 halves
type W is Data:
  W{hi: U32, lo: U32}

# the high half of a 32 x 32 product, from 16-bit halves
def mulhi(+a: U32, +b: U32) -> U32:
  +a0 = (a .&. 65535 : U32)
  +a1 = (a >> 16n : U32)
  +b0 = (b .&. 65535 : U32)
  +b1 = (b >> 16n : U32)
  +p01 = (a0 * b1 : U32)
  +p10 = (a1 * b0 : U32)
  +mid = (((a0 * b0 : U32) >> 16n) + (p01 .&. 65535) + (p10 .&. 65535) : U32)
  (a1 * b1 + (p01 >> 16n) + (p10 >> 16n) + (mid >> 16n) : U32)

# the state's three xorshifts: s ^= s >> 12; s ^= s << 25; s ^= s >> 27
def step(s: W) -> W:
  W{+h0, +l0} = s
  +l1 = (l0 .^. ((l0 >> 12n) .|. (h0 << 20n)) : U32)
  +h1 = (h0 .^. (h0 >> 12n) : U32)
  +h2 = (h1 .^. ((h1 << 25n) .|. (l1 >> 7n)) : U32)
  +l2 = (l1 .^. (l1 << 25n) : U32)
  +l3 = (l2 .^. ((l2 >> 27n) .|. (h2 << 5n)) : U32)
  +h3 = (h2 .^. (h2 >> 27n) : U32)
  W{h3, l3}

# the output of state s: s * 0x2545F4914F6CDD1D, the low 64 bits
def out(s: W) -> W:
  W{+h, +l} = s
  W{(mulhi(l, 1332534557) + l * 625341585 + h * 1332534557 : U32),
    (l * 1332534557 : U32)}

# (o >> 11) % n, for n below 2^17: the 53-bit value's high 21 bits, then
# its low 32 in two 16-bit steps, through Nat
def below.of(+n: Nat, o: W) -> U32:
  W{+h, +l} = o
  +lo = ((l >> 11n) .|. (h << 21n) : U32)
  +r1 = Nat.mod(U32.to_nat((h >> 11n : U32)), n)
  +r2 = Nat.mod(Nat.add(Nat.mul(r1, 65536n), U32.to_nat((lo >> 16n : U32))), n)
  U32.from_nat(Nat.mod(Nat.add(Nat.mul(r2, 65536n),
    U32.to_nat((lo .&. 65535 : U32))), n))

# rng.below(n) for the state s that rng.next() stepped to
def below(+n: Nat, s: W) -> U32:
  below.of(n, out(s))

# The sales file
# --------------

def nth(xs: List<String>, n: Nat) -> String:
  match xs n:
    case Nil{} _:
      ""
    case Con{h, t} 0n:
      h
    case Con{h, t} 1n+p:
      nth(t, p)

def region(+k: U32) -> String:
  nth(["north", "south", "east", "west", "central"], U32.to_nat(k))

def product(+k: U32) -> String:
  nth(["widget", "gadget", "\"bolt, large\"", "\"nut, small\"",
    "\"gizmo \"\"pro\"\"\"", "sprocket", "flange", "\"pipe, 2 m\""],
    U32.to_nat(k))

# x in two digits
def pad2(+x: U32) -> String:
  SCon{Chr{(48 + x / 10 : U32)}, SCon{Chr{(48 + x % 10 : U32)}, SNil{}}}

# one row: 2026-MM-DD,region,product,quantity,euros.cents
def row(+month: U32, +day: U32, +r: U32, +p: U32, +q: U32, +c: U32) -> String:
  +cents = (99 + c : U32)
  "2026-" ++ pad2((month + 1 : U32)) ++ "-" ++ pad2((day + 1 : U32)) ++ ","
    ++ region(r) ++ "," ++ product(p) ++ "," ++ U32.show((q + 1 : U32))
    ++ "," ++ U32.show((cents / 100 : U32)) ++ "." ++ pad2((cents % 100 : U32))
    ++ "\n"

# n rows, the last first, each drawing its six numbers in turn
def gen(n: Nat, +s: W, acc: List<String>) -> List<String>:
  match n:
    case 0n:
      acc
    case 1n+p:
      +s1 = step(s)
      +s2 = step(s1)
      +s3 = step(s2)
      +s4 = step(s3)
      +s5 = step(s4)
      +s6 = step(s5)
      gen(p, s6, row(below(12n, s1), below(28n, s2), below(5n, s3),
        below(8n, s4), below(50n, s5), below(99900n, s6)) <> acc)

# the rows, last first, joined in file order
def cat(xs: List<String>, acc: String) -> String:
  match xs:
    case Nil{}:
      acc
    case Con{r, t}:
      cat(t, r ++ acc)

def sales(+n: Nat) -> String:
  "date,region,product,quantity,price\n" ++ cat(gen(n, W{0, 20261112}, Nil{}), "")

# The report
# ----------

# Where a field's reader is: at its start, in its plain part, or inside
# quotes
type Mode is Data:
  Start{}
  Plain{}
  Quoted{}

# The row so far: the fields read, the month taken from the date, region
# and product joined into the key, quantity and price as whole numbers
type Row is Data:
  R0{}
  R1{month: U32}
  R2{month: U32, region: String}
  R3{month: U32, key: String}
  R4{month: U32, key: String, qty: Nat}
  R5{month: U32, key: String, qty: Nat, cents: Nat}

# A group: its key, rows, quantity and revenue in cents
type G is Data:
  G{key: String, rows: Nat, qty: Nat, rev: Nat}

type Acc is Type:
  Acc{groups: List<&2, G>, months: Array<Nat>}

# the date's month: (date[5] - '0') * 10 + (date[6] - '0')
def month(s: String) -> U32:
  match s:
    case SCon{_, SCon{_, SCon{_, SCon{_, SCon{_, SCon{Chr{+a}, SCon{Chr{+b}, _}}}}}}}:
      ((a - 48) * 10 + (b - 48) : U32)
    case _:
      0

# the digits of s as a number, a '.' skipped: atoll for the quantity, and
# the price in cents (the file's prices have two decimals)
def digits(s: String, +acc: Nat) -> Nat:
  match s:
    case SNil{}:
      acc
    case SCon{'.', t}:
      digits(t, acc)
    case SCon{Chr{+c}, t}:
      digits(t, Nat.add(Nat.mul(acc, 10n), U32.to_nat((c - 48 : U32))))

# a field read: the row takes it
def put(r: Row, f: String) -> Row:
  match r:
    case R0{}:
      R1{month(f)}
    case R1{m}:
      R2{m, f}
    case R2{m, g}:
      R3{m, g ++ "|" ++ f}
    case R3{m, k}:
      R4{m, k, digits(f, 0n)}
    case R4{m, k, q}:
      R5{m, k, q, digits(f, 0n)}
    case R5{m, k, q, c}:
      R5{m, k, q, c}

# the group of key gets the row: the first whose key is equal, else a new
# one at the end; eq: the first group's key is key
def bump(gs: List<&2, G>, eq: Bool, +key: String, +q: Nat, +v: Nat) ->
  List<&2, G>:
  match gs eq:
    case Nil{} _:
      G{key, 1n, q, v} <> Nil{}
    case Con{G{k, r, a, b}, t} True{}:
      G{k, 1n+r, Nat.add(a, q), Nat.add(b, v)} <> t
    case Con{g, Nil{}} False{}:
      g <> (G{key, 1n, q, v} <> Nil{})
    case Con{g, Con{G{+k2, r2, a2, b2}, t2}} False{}:
      g <> bump(G{k2, r2, a2, b2} <> t2, String.eq(k2, key), key, q, v)

def bump.start(gs: List<&2, G>, +key: String, +q: Nat, +v: Nat) -> List<&2, G>:
  match gs:
    case Nil{}:
      G{key, 1n, q, v} <> Nil{}
    case Con{G{+k, r, a, b}, t}:
      bump(G{k, r, a, b} <> t, String.eq(k, key), key, q, v)

def month.add(+m: U32, +v: Nat, r: Array<Nat> & Nat) -> Array<Nat>:
  (ms, +x) = r
  Array.set(Nat, ms, m, Nat.add(x, v))

# a whole row counted: its group, and its month's revenue
def commit(r: Row, acc: Acc) -> Acc:
  match r:
    case R5{+m, +k, +q, +c}:
      Acc{gs, ms} = acc
      +v = Nat.mul(q, c)
      Acc{bump.start(gs, k, q, v), month.add(m, v, Array.get(Nat, ms, m))}
    case _:
      acc

# the rows after the header, a char at a time: a field ends at a ',' or a
# '\n' (which also ends the row); a '"' at a field's start opens quotes, in
# which "" is a '"' and a lone '"' closes them. buf: the field's chars so
# far, last first.
def parse(s: String, m: Mode, buf: String, r: Row, acc: Acc) -> Acc:
  match s m:
    case SNil{} _:
      commit(put(r, String.reverse(buf)), acc)
    case SCon{'"', SCon{'"', t}} Quoted{}:
      parse(t, Quoted{}, SCon{'"', buf}, r, acc)
    case SCon{'"', t} Quoted{}:
      parse(t, Plain{}, buf, r, acc)
    case SCon{c, t} Quoted{}:
      parse(t, Quoted{}, SCon{c, buf}, r, acc)
    case SCon{'"', t} Start{}:
      parse(t, Quoted{}, buf, r, acc)
    case SCon{',', t} _:
      parse(t, Start{}, SNil{}, put(r, String.reverse(buf)), acc)
    case SCon{'\n', t} _:
      parse(t, Start{}, SNil{}, R0{},
        commit(put(r, String.reverse(buf)), acc))
    case SCon{c, t} _:
      parse(t, Plain{}, SCon{c, buf}, r, acc)

# the text after the first '\n'
def skip_line(s: String) -> String:
  match s:
    case SNil{}:
      SNil{}
    case SCon{'\n', t}:
      t
    case SCon{c, t}:
      skip_line(t)

# cents as euros.cents
def money(+c: Nat) -> String:
  Nat.show(Nat.div(c, 100n)) ++ "." ++ pad2(U32.from_nat(Nat.mod(c, 100n)))

def g.le(a: G, b: G) -> Bool:
  match a b:
    case G{k1, r1, q1, v1} G{k2, r2, q2, v2}:
      String.is_le(k1, k2)

def groups.show(gs: List<&2, G>) -> String:
  match gs:
    case Nil{}:
      ""
    case Con{G{k, r, q, v}, t}:
      k ++ "|" ++ Nat.show(r) ++ "|" ++ Nat.show(q) ++ "|" ++ money(v) ++ "\n"
        ++ groups.show(t)

# months i .. 12 of the list of the 16 months' slots, from slot i
def months.show(xs: List<Nat>, +i: Nat) -> String:
  match xs:
    case Nil{}:
      ""
    case Con{+v, t}:
      Bool.pick(String, Nat.is_le(i, 12n),
        "month " ++ Nat.show(i) ++ " " ++ money(v) ++ "\n", "")
        ++ months.show(t, 1n+i)

def drop1(xs: List<Nat>) -> List<Nat>:
  match xs:
    case Nil{}:
      Nil{}
    case Con{h, t}:
      t

def report(acc: Acc) -> String:
  Acc{gs, ms} = acc
  groups.show(List.sort(~G, ~g.le, gs))
    ++ months.show(drop1(Array.to_list(~Nat, ms)), 1n)

def main() -> IO(Unit):
  do IO<Unit>:
    args : List<String> <- IO.args()
    +n : Nat = Nat.mul(1000000n, List.length(&1, String, args))
    IO.write(report(parse(skip_line(sales(n)), Start{}, SNil{}, R0{},
      Acc{Nil{}, Array.new(Nat, 4n, 0n)})))
