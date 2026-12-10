# Origin: written for this repository (nicolas-abril/bend-benchmarks).
# A Bend port of ellipog/calx @ 662de4a008, bench/suite/logs/logs.c, its
# input generated in the program by bench/inputs.calx's access_log
# generator; deviations in calx/README.md.
# Licence: MIT (LICENSES/calx-MIT, for the program it ports).
#
# logs: log analysis. Make calx's access log (lines of a web server's
# combined log format) and take each line apart by scanning, as the C
# program does, no regular expressions: count requests by status and by
# method, requests and bytes by path (the query string dropped and a
# numeric last segment folded to {id}) and by hour, and the distinct client
# addresses (in Base's Set). Prints lines, ips, then status, method (sorted
# by name), path (by count, then name) and hour lines as the C program does.
# 400,000 lines times the length of IO.args (calx reads 1,000,000).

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

# The access log
# --------------

def nth(xs: List<String>, n: Nat) -> String:
  match xs n:
    case Nil{} _:
      ""
    case Con{h, t} 0n:
      h
    case Con{h, t} 1n+p:
      nth(t, p)

def path(+k: U32) -> String:
  nth(["/", "/index.html", "/api/items", "/api/items/", "/api/users/",
    "/static/app.js", "/static/style.css", "/login", "/search?q=",
    "/api/orders/"], U32.to_nat(k))

# the paths that end in '/' (but "/") or '=' get a number drawn
def path.id(+k: U32) -> Bool:
  U32.is_eq(k, 3) || U32.is_eq(k, 4) || U32.is_eq(k, 8) || U32.is_eq(k, 9)

def status(+k: U32) -> U32:
  Bool.pick(U32, (k < 6 : U32), 200,
    Bool.pick(U32, U32.is_eq(k, 6), 304,
    Bool.pick(U32, U32.is_eq(k, 7), 301,
    Bool.pick(U32, U32.is_eq(k, 8), 404,
    Bool.pick(U32, U32.is_eq(k, 9), 500,
    Bool.pick(U32, U32.is_eq(k, 10), 201, 204))))))

def agent(+k: U32) -> String:
  nth(["Mozilla/5.0 (Windows NT 10.0; Win64; x64)",
    "Mozilla/5.0 (X11; Linux x86_64)", "curl/8.4.0", "Go-http-client/1.1",
    "python-requests/2.32"], U32.to_nat(k))

def method(+k: U32) -> String:
  nth(["GET", "GET", "GET", "GET", "POST", "PUT", "DELETE"], U32.to_nat(k))

# x in two digits
def pad2(+x: U32) -> String:
  SCon{Chr{(48 + x / 10 : U32)}, SCon{Chr{(48 + x % 10 : U32)}, SNil{}}}

def line(+secs: U32, +a: U32, +b: U32, +c: U32, +path: String, +st: U32,
         +size: U32, +ag: U32, +m: U32) -> String:
  "10." ++ U32.show(a) ++ "." ++ U32.show(b) ++ "." ++ U32.show(c)
    ++ " - - [12/Nov/2026:" ++ pad2((secs / 3600 % 24 : U32)) ++ ":"
    ++ pad2((secs / 60 % 60 : U32)) ++ ":" ++ pad2((secs % 60 : U32))
    ++ " +0000] \"" ++ method(m) ++ " " ++ path ++ " HTTP/1.1\" "
    ++ U32.show(st) ++ " " ++ U32.show(size) ++ " \"-\" \"" ++ agent(ag)
    ++ "\"\n"

# n lines, the last first. A line draws, in turn, the seconds it adds, the
# address's three numbers, the path and, for some paths, its number, the
# status and, unless it is 304 or 204, the size, the agent and the method.
def gen(n: Nat, +s: W, +secs: U32, acc: List<String>) -> List<String>:
  match n:
    case 0n:
      acc
    case 1n+p:
      +s1 = step(s)
      +t = (secs + below(3n, s1) : U32)
      +s2 = step(s1)
      +s3 = step(s2)
      +s4 = step(s3)
      +s5 = step(s4)
      +pk = below(10n, s5)
      +id = path.id(pk)
      +s5b = step(s5)
      +s6 = Bool.pick(W, id, s5b, s5)
      +pa = Bool.pick(String, id, path(pk) ++ U32.show(below(5000n, s5b)),
        path(pk))
      +s7 = step(s6)
      +st = status(below(12n, s7))
      +none = U32.is_eq(st, 304) || U32.is_eq(st, 204)
      +s7b = step(s7)
      +s8 = Bool.pick(W, none, s7, s7b)
      +size = Bool.pick(U32, none, 0, (200 + below(50000n, s7b) : U32))
      +s9 = step(s8)
      +s10 = step(s9)
      gen(p, s10, t, line(t, below(4n, s2), below(256n, s3), below(256n, s4),
        pa, st, size, below(5n, s9), below(7n, s10)) <> acc)

# the lines, last first, joined in file order
def cat(xs: List<String>, acc: String) -> String:
  match xs:
    case Nil{}:
      acc
    case Con{r, t}:
      cat(t, r ++ acc)

def access_log(+n: Nat) -> String:
  cat(gen(n, W{0, 1112}, 0, Nil{}), "")

# The analysis
# ------------

# A method's or a path's requests and bytes
type Count is Data:
  Count{name: String, n: Nat, bytes: Nat}

# name's count gets a request of v bytes: the first whose name is equal,
# else a new one at the end; eq: the first count's name is name
def bump(cs: List<&2, Count>, eq: Bool, +name: String, +v: Nat) ->
  List<&2, Count>:
  match cs eq:
    case Nil{} _:
      Count{name, 1n, v} <> Nil{}
    case Con{Count{k, n, b}, t} True{}:
      Count{k, 1n+n, Nat.add(b, v)} <> t
    case Con{c, Nil{}} False{}:
      c <> (Count{name, 1n, v} <> Nil{})
    case Con{c, Con{Count{+k2, n2, b2}, t2}} False{}:
      c <> bump(Count{k2, n2, b2} <> t2, String.eq(k2, name), name, v)

def bump.start(cs: List<&2, Count>, +name: String, +v: Nat) -> List<&2, Count>:
  match cs:
    case Nil{}:
      Count{name, 1n, v} <> Nil{}
    case Con{Count{+k, n, b}, t}:
      bump(Count{k, n, b} <> t, String.eq(k, name), name, v)

# the length of the run of digits r starts with, if a '/' ends it, else 0;
# ok: the chars so far are digits
def seg(r: String, +ok: Bool, +k: Nat) -> Nat:
  match r:
    case SNil{}:
      0n
    case SCon{'/', t}:
      Bool.pick(Nat, ok, k, 0n)
    case SCon{c, t}:
      seg(t, Bool.and(ok, Char.is_digit(c)), 1n+k)

# the path from its chars, last first, its last segment folded to {id} if
# it is a number
def fold(+rev: String) -> String:
  +k = seg(rev, True{}, 0n)
  Bool.pick(String, Nat.is_eq(k, 0n), String.reverse(rev),
    String.reverse(String.drop(rev, k)) ++ "{id}")

def inc(+i: U32, r: Array<U32> & U32) -> Array<U32>:
  (a, +x) = r
  a[i] <- (x + 1 : U32)

def add(+i: U32, +v: Nat, r: Array<Nat> & Nat) -> Array<Nat>:
  (a, +x) = r
  Array.set(Nat, a, i, Nat.add(x, v))

# What the lines add up to: lines, addresses, requests by status, methods,
# paths, and requests and bytes by hour
type Acc is Type:
  Acc{lines: Nat, ips: Set(), statuses: Array<U32>, methods: List<&2, Count>,
      paths: List<&2, Count>, hn: Array<U32>, hb: Array<Nat>}

# a line counted; ip, method and path come last char first
def commit(ip: String, +hour: U32, meth: String, path: String, +st: U32,
           +size: Nat, acc: Acc) -> Acc:
  Acc{l, ips, sts, ms, ps, hn, hb} = acc
  Acc{1n+l, Set.add(ips, String.reverse(ip)), inc(st, sts[st]),
    bump.start(ms, String.reverse(meth), 0n),
    bump.start(ps, fold(path), size), inc(hour, hn[hour]),
    add(hour, size, Array.get(Nat, hb, hour))}

# Where the scan of a line is: in the address, before the time's ':', at
# the hour's two digits, before the request's '"', in the method, the path
# or its query, before the closing '"', before the status, in the status,
# in the size, or in the rest of the line
type Mode is Data:
  InIp{}
  InColon{}
  InH1{}
  InH2{}
  InQuote{}
  InMeth{}
  InPath{}
  InQuery{}
  InClose{}
  InSp{}
  InStatus{}
  InSize{}
  InEol{}

def digit(+c: U32) -> U32:
  (c - 48 : U32)

# the log, a char at a time; ip, meth and path gather their chars last first
def scan(s: String, m: Mode, ip: String, +hour: U32, meth: String,
         path: String, +st: U32, +size: Nat, acc: Acc) -> Acc:
  match s m:
    case SNil{} _:
      acc
    case SCon{' ', t} InIp{}:
      scan(t, InColon{}, ip, hour, meth, path, st, size, acc)
    case SCon{c, t} InIp{}:
      scan(t, InIp{}, SCon{c, ip}, hour, meth, path, st, size, acc)
    case SCon{':', t} InColon{}:
      scan(t, InH1{}, ip, hour, meth, path, st, size, acc)
    case SCon{c, t} InColon{}:
      scan(t, InColon{}, ip, hour, meth, path, st, size, acc)
    case SCon{Chr{+c}, t} InH1{}:
      scan(t, InH2{}, ip, digit(c), meth, path, st, size, acc)
    case SCon{Chr{+c}, t} InH2{}:
      scan(t, InQuote{}, ip, (hour * 10 + digit(c) : U32), meth, path, st,
        size, acc)
    case SCon{'"', t} InQuote{}:
      scan(t, InMeth{}, ip, hour, meth, path, st, size, acc)
    case SCon{c, t} InQuote{}:
      scan(t, InQuote{}, ip, hour, meth, path, st, size, acc)
    case SCon{' ', t} InMeth{}:
      scan(t, InPath{}, ip, hour, meth, path, st, size, acc)
    case SCon{c, t} InMeth{}:
      scan(t, InMeth{}, ip, hour, SCon{c, meth}, path, st, size, acc)
    case SCon{' ', t} InPath{}:
      scan(t, InClose{}, ip, hour, meth, path, st, size, acc)
    case SCon{'?', t} InPath{}:
      scan(t, InQuery{}, ip, hour, meth, path, st, size, acc)
    case SCon{c, t} InPath{}:
      scan(t, InPath{}, ip, hour, meth, SCon{c, path}, st, size, acc)
    case SCon{' ', t} InQuery{}:
      scan(t, InClose{}, ip, hour, meth, path, st, size, acc)
    case SCon{c, t} InQuery{}:
      scan(t, InQuery{}, ip, hour, meth, path, st, size, acc)
    case SCon{'"', t} InClose{}:
      scan(t, InSp{}, ip, hour, meth, path, st, size, acc)
    case SCon{c, t} InClose{}:
      scan(t, InClose{}, ip, hour, meth, path, st, size, acc)
    case SCon{' ', t} InSp{}:
      scan(t, InSp{}, ip, hour, meth, path, st, size, acc)
    case SCon{Chr{+c}, t} InSp{}:
      scan(t, InStatus{}, ip, hour, meth, path, digit(c), size, acc)
    case SCon{' ', t} InStatus{}:
      scan(t, InSize{}, ip, hour, meth, path, st, 0n, acc)
    case SCon{Chr{+c}, t} InStatus{}:
      scan(t, InStatus{}, ip, hour, meth, path, (st * 10 + digit(c) : U32),
        size, acc)
    case SCon{' ', t} InSize{}:
      scan(t, InEol{}, ip, hour, meth, path, st, size, acc)
    case SCon{Chr{+c}, t} InSize{}:
      scan(t, InSize{}, ip, hour, meth, path, st,
        Nat.add(Nat.mul(size, 10n), U32.to_nat(digit(c))), acc)
    case SCon{'\n', t} _:
      scan(t, InIp{}, SNil{}, 0, SNil{}, SNil{}, 0, 0n,
        commit(ip, hour, meth, path, st, size, acc))
    case SCon{c, t} _:
      scan(t, InEol{}, ip, hour, meth, path, st, size, acc)

# The report
# ----------

def count.le(a: Count, b: Count) -> Bool:
  match a b:
    case Count{k1, n1, b1} Count{k2, n2, b2}:
      String.is_le(k1, k2)

# by count, more first, then by name
def count.before(a: Count, b: Count) -> Bool:
  match a b:
    case Count{k1, +n1, b1} Count{k2, +n2, b2}:
      Nat.is_gt(n1, n2) || (Nat.is_eq(n1, n2) && String.is_le(k1, k2))

def methods.show(cs: List<&2, Count>) -> String:
  match cs:
    case Nil{}:
      ""
    case Con{Count{k, n, b}, t}:
      "method " ++ k ++ " " ++ Nat.show(n) ++ "\n" ++ methods.show(t)

def paths.show(cs: List<&2, Count>) -> String:
  match cs:
    case Nil{}:
      ""
    case Con{Count{k, n, b}, t}:
      "path " ++ k ++ " " ++ Nat.show(n) ++ " " ++ Nat.show(b) ++ "\n"
        ++ paths.show(t)

# the statuses counted, from status i
def statuses.show(xs: List<U32>, +i: U32) -> String:
  match xs:
    case Nil{}:
      ""
    case Con{+n, t}:
      Bool.pick(String, U32.is_zero(n), "",
        "status " ++ U32.show(i) ++ " " ++ U32.show(n) ++ "\n")
        ++ statuses.show(t, (i + 1 : U32))

# hours i .. 23
def hours.show(ns: List<U32>, bs: List<Nat>, +i: U32) -> String:
  match ns bs:
    case Con{+n, t} Con{+b, u}:
      Bool.pick(String, (i < 24 : U32),
        "hour " ++ pad2(i) ++ " " ++ U32.show(n) ++ " " ++ Nat.show(b) ++ "\n",
        "") ++ hours.show(t, u, (i + 1 : U32))
    case _ _:
      ""

def report(acc: Acc) -> String:
  Acc{l, ips, sts, ms, ps, hn, hb} = acc
  "lines " ++ Nat.show(l) ++ "\nips " ++ Nat.show(Set.size(ips)) ++ "\n"
    ++ statuses.show(Array.to_list(~U32, sts), 0)
    ++ methods.show(List.sort(~Count, ~count.le, ms))
    ++ paths.show(List.sort(~Count, ~count.before, ps))
    ++ hours.show(Array.to_list(~U32, hn), Array.to_list(~Nat, hb), 0)

def main() -> IO(Unit):
  do IO<Unit>:
    args : List<String> <- IO.args()
    +n : Nat = Nat.mul(400000n, List.length(&1, String, args))
    IO.write(report(scan(access_log(n), InIp{}, SNil{}, 0, SNil{}, SNil{}, 0,
      0n, Acc{0n, Set.new(), [0 : U32^10n], Nil{}, Nil{}, [0 : U32^5n],
      Array.new(Nat, 5n, 0n)})))
