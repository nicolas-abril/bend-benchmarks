# Origin: written for this repository (nicolas-abril/bend-benchmarks).
# A Bend port of kostya/benchmarks @ 5bc68b3705, primes/primes.cpp (the
# Racket, JavaScript and other versions are the same program); deviations in
# kostya/README.md.
# Licence: MIT (LICENSES/kostya-benchmarks-MIT, for the program it ports).
#
# Primes: the sieve of Atkin up to UPPER_BOUND = 5,000,000, then a trie of the
# decimal digits of every prime found, then every prime in the trie that
# starts with PREFIX = 32338, found by a breadth-first walk from the prefix's
# node and sorted. Before that it checks itself on find(100, 2) = [2, 23, 29],
# as the reference does. The sieve is an Array<U32> of 0/1 cells (C++: a
# vector<bool>); the trie is a datatype with ten child slots, one per digit
# (C++: an unordered_map from the digit character to the child), rebuilt along
# the path of each insert. The program runs find 16 x length(IO.args)
# times (the reference: once) and prints the last result; see kostya/README.md.

import Base

# Sieve
# -----

def toggle.go(+n: U32, r: Array<U32> & U32) -> Array<U32>:
  (a, v) = r
  a[n] <- U32.xor(v, 1)

# prime[n] = !prime[n], when c holds
def toggle(a: Array<U32>, +n: U32, c: Bool) -> Array<U32>:
  match c:
    case True{}:
      toggle.go(n, Array.get(U32, a, n))
    case False{}:
      a

def sq(+x: U32) -> U32:
  U32.mul(x, x)

# step1, step2, step3 for one (x, y)
def steps(+lim: U32, +x: U32, +y: U32, a: Array<U32>) -> Array<U32>:
  +n1 = U32.add(U32.mul(4, sq(x)), sq(y))
  +m1 = U32.mod(n1, 12)
  +n2 = U32.add(U32.mul(3, sq(x)), sq(y))
  +n3 = U32.sub(U32.mul(3, sq(x)), sq(y))
  a1 = toggle(a, n1, U32.is_le(n1, lim) && (U32.is_eq(m1, 1) || U32.is_eq(m1, 5)))
  a2 = toggle(a1, n2, U32.is_le(n2, lim) && U32.is_eq(U32.mod(n2, 12), 7))
  toggle(a2, n3, U32.is_gt(x, y) && U32.is_le(n3, lim) && U32.is_eq(U32.mod(n3, 12), 11))

# for (y = 1; y * y < limit; ++y); n counts down beside y
def loop_y(n: Nat, +lim: U32, +x: U32, +y: U32, a: Array<U32>, go: Bool) -> Array<U32>:
  match n go:
    case 1n+p True{}:
      +y1 = U32.inc(y)
      loop_y(p, lim, x, y1, steps(lim, x, y, a), U32.is_lt(sq(y1), lim))
    case n g:
      a

# for (x = 1; x * x < limit; ++x)
def loop_x(n: Nat, +lim: U32, +x: U32, a: Array<U32>, go: Bool) -> Array<U32>:
  match n go:
    case 1n+p True{}:
      +x1 = U32.inc(x)
      loop_x(p, lim, x1, loop_y(U32.to_nat(lim), lim, x, 1, a, U32.is_lt(1, lim)), U32.is_lt(sq(x1), lim))
    case n g:
      a

# for (i = r * r; i < limit; i += r * r) prime[i] = false
def clear(n: Nat, +lim: U32, +i: U32, +step: U32, a: Array<U32>, go: Bool) -> Array<U32>:
  match n go:
    case 1n+p True{}:
      +i1 = U32.add(i, step)
      clear(p, lim, i1, step, a[i] <- 0, U32.is_lt(i1, lim))
    case n g:
      a

def omit.if(+lim: U32, +r: U32, a: Array<U32>, p: Bool) -> Array<U32>:
  match p:
    case True{}:
      clear(U32.to_nat(lim), lim, sq(r), sq(r), a, U32.is_lt(sq(r), lim))
    case False{}:
      a

def omit.at(+lim: U32, +r: U32, rv: Array<U32> & U32) -> Array<U32>:
  (a, +v) = rv
  omit.if(lim, r, a, U32.is_eq(v, 1))

# omit_squares: for (r = 5; r * r < limit; ++r) if (prime[r]) clear multiples of r * r
def omit(n: Nat, +lim: U32, +r: U32, a: Array<U32>, go: Bool) -> Array<U32>:
  match n go:
    case 1n+p True{}:
      +r1 = U32.inc(r)
      omit(p, lim, r1, omit.at(lim, r, Array.get(U32, a, r)), U32.is_lt(sq(r1), lim))
    case n g:
      a

# to_list: 2, 3, then every p in 5..limit with prime[p], in ascending order
# (walked from the top down, consing)
# p <> acc if c, else acc
def keep(+p: U32, acc: List<&2, U32>, c: Bool) -> List<&2, U32>:
  match c:
    case True{}:
      p <> acc
    case False{}:
      acc

# r holds the array and prime[p]; n counts down with p to 5
def to_list(n: Nat, +p: U32, r: Array<U32> & U32, acc: List<&2, U32>) -> List<&2, U32>:
  match n:
    case 0n:
      2 <> 3 <> acc
    case 1n+k:
      (a, +v) = r
      +q = U32.sub(p, 1)
      to_list(k, q, Array.get(U32, a, q), keep(p, acc, U32.is_eq(v, 1)))

# the depth of an array of at least `cells` cells
def depth(n: Nat, +cells: U32, +d: Nat, +cap: U32, done: Bool) -> Nat:
  match n done:
    case 1n+p False{}:
      +c2 = U32.shl(cap)
      depth(p, cells, 1n+d, c2, U32.is_ge(c2, cells))
    case n t:
      d

# Sieve(limit).calc().to_list()
def sieve(+lim: U32) -> List<&2, U32>:
  +d = depth(32n, U32.inc(lim), 0n, 1, False{})
  a0 = loop_x(U32.to_nat(lim), lim, 1, [0 : U32^d], U32.is_lt(1, lim))
  a1 = omit(U32.to_nat(lim), lim, 5, a0, U32.is_lt(25, lim))
  to_list(U32.to_nat(U32.sub(lim, 4)), lim, Array.get(U32, a1, lim), [])

# Trie
# ----

# a trie node: terminal, and one child per digit 0..9 (TLeaf: none)
type Trie is Data:
  TLeaf{}
  TNode{term: Bool, k0: Trie, k1: Trie, k2: Trie, k3: Trie, k4: Trie, k5: Trie, k6: Trie, k7: Trie, k8: Trie, k9: Trie}

def empty() -> Trie:
  TNode{False{}, TLeaf{}, TLeaf{}, TLeaf{}, TLeaf{}, TLeaf{}, TLeaf{}, TLeaf{}, TLeaf{}, TLeaf{}, TLeaf{}}

# a child slot as a node: an absent child is a new node
def open(t: Trie) -> Trie:
  match t:
    case TLeaf{}:
      empty()
    case t:
      t

# insert the digits ds below node t (always a TNode): find or add the child
# of each digit, and mark the last node terminal
def insert(ds: List<Nat>, t: Trie) -> Trie:
  match ds t:
    case [] TNode{_, k0, k1, k2, k3, k4, k5, k6, k7, k8, k9}:
      TNode{True{}, k0, k1, k2, k3, k4, k5, k6, k7, k8, k9}
    case 0n <> r TNode{e, k0, k1, k2, k3, k4, k5, k6, k7, k8, k9}:
      TNode{e, insert(r, open(k0)), k1, k2, k3, k4, k5, k6, k7, k8, k9}
    case 1n <> r TNode{e, k0, k1, k2, k3, k4, k5, k6, k7, k8, k9}:
      TNode{e, k0, insert(r, open(k1)), k2, k3, k4, k5, k6, k7, k8, k9}
    case 2n <> r TNode{e, k0, k1, k2, k3, k4, k5, k6, k7, k8, k9}:
      TNode{e, k0, k1, insert(r, open(k2)), k3, k4, k5, k6, k7, k8, k9}
    case 3n <> r TNode{e, k0, k1, k2, k3, k4, k5, k6, k7, k8, k9}:
      TNode{e, k0, k1, k2, insert(r, open(k3)), k4, k5, k6, k7, k8, k9}
    case 4n <> r TNode{e, k0, k1, k2, k3, k4, k5, k6, k7, k8, k9}:
      TNode{e, k0, k1, k2, k3, insert(r, open(k4)), k5, k6, k7, k8, k9}
    case 5n <> r TNode{e, k0, k1, k2, k3, k4, k5, k6, k7, k8, k9}:
      TNode{e, k0, k1, k2, k3, k4, insert(r, open(k5)), k6, k7, k8, k9}
    case 6n <> r TNode{e, k0, k1, k2, k3, k4, k5, k6, k7, k8, k9}:
      TNode{e, k0, k1, k2, k3, k4, k5, insert(r, open(k6)), k7, k8, k9}
    case 7n <> r TNode{e, k0, k1, k2, k3, k4, k5, k6, k7, k8, k9}:
      TNode{e, k0, k1, k2, k3, k4, k5, k6, insert(r, open(k7)), k8, k9}
    case 8n <> r TNode{e, k0, k1, k2, k3, k4, k5, k6, k7, k8, k9}:
      TNode{e, k0, k1, k2, k3, k4, k5, k6, k7, insert(r, open(k8)), k9}
    case _ <> r TNode{e, k0, k1, k2, k3, k4, k5, k6, k7, k8, k9}:
      TNode{e, k0, k1, k2, k3, k4, k5, k6, k7, k8, insert(r, open(k9))}
    case ds TLeaf{}:
      TLeaf{}

# std::to_string: the decimal digits of v, most significant first
def digits(n: Nat, +v: U32, acc: List<Nat>, last: Bool) -> List<Nat>:
  match n last:
    case 1n+p False{}:
      +q = U32.div(v, 10)
      digits(p, q, U32.to_nat(U32.sub(v, U32.mul(q, 10))) <> acc, U32.is_lt(q, 10))
    case n l:
      U32.to_nat(v) <> acc

def trie(ps: List<&2, U32>, t: Trie) -> Trie:
  match ps:
    case []:
      t
    case +p <> rest:
      trie(rest, insert(digits(10n, p, [], U32.is_lt(p, 10)), t))

# Find
# ----

# head = head->children[ch]
def child(t: Trie, d: Nat) -> Trie:
  match t d:
    case TNode{_, k0, _, _, _, _, _, _, _, _, _} 0n:
      k0
    case TNode{_, _, k1, _, _, _, _, _, _, _, _} 1n:
      k1
    case TNode{_, _, _, k2, _, _, _, _, _, _, _} 2n:
      k2
    case TNode{_, _, _, _, k3, _, _, _, _, _, _} 3n:
      k3
    case TNode{_, _, _, _, _, k4, _, _, _, _, _} 4n:
      k4
    case TNode{_, _, _, _, _, _, k5, _, _, _, _} 5n:
      k5
    case TNode{_, _, _, _, _, _, _, k6, _, _, _} 6n:
      k6
    case TNode{_, _, _, _, _, _, _, _, k7, _, _} 7n:
      k7
    case TNode{_, _, _, _, _, _, _, _, _, k8, _} 8n:
      k8
    case TNode{_, _, _, _, _, _, _, _, _, _, k9} 9n+_:
      k9
    case TLeaf{} _:
      TLeaf{}

def walk(ds: List<Nat>, t: Trie) -> Trie:
  match ds:
    case []:
      t
    case d <> r:
      walk(r, child(t, d))

# the BFS queue: a front list and a reversed back list of (node, number)
type Q is Type:
  Q{front: List<(Trie & U32)>, back: List<(Trie & U32)>}

def push(q: Q, t: Trie, +v: U32, +d: U32) -> Q:
  match q t:
    case q TLeaf{}:
      q
    case Q{f, b} t:
      Q{f, (t, U32.add(U32.mul(v, 10), d)) <> b}

# while (!queue.empty()): pop the front; keep its number if terminal; push
# its children, digit 0 to 9
@unsafe def bfs(q: Q, acc: List<&2, U32>) -> List<&2, U32>:
  match q:
    case Q{[], []}:
      acc
    case Q{[], b}:
      bfs(Q{List.reverse(&1, Trie & U32, b), []}, acc)
    case Q{(TNode{+e, k0, k1, k2, k3, k4, k5, k6, k7, k8, k9}, +v) <> f, b}:
      q0 = push(Q{f, b}, k0, v, 0)
      q1 = push(q0, k1, v, 1)
      q2 = push(q1, k2, v, 2)
      q3 = push(q2, k3, v, 3)
      q4 = push(q3, k4, v, 4)
      q5 = push(q4, k5, v, 5)
      q6 = push(q5, k6, v, 6)
      q7 = push(q6, k7, v, 7)
      q8 = push(q7, k8, v, 8)
      bfs(push(q8, k9, v, 9), keep(v, acc, e))
    case Q{(TLeaf{}, v) <> f, b}:
      bfs(Q{f, b}, acc)

def find.go(+prefix: U32, head: Trie) -> List<&2, U32>:
  match head:
    case TLeaf{}:
      []
    case head:
      List.sort(~U32, ~U32.is_le, bfs(Q{[(head, prefix)], []}, []))

def find(+upper: U32, +prefix: U32) -> List<&2, U32>:
  find.go(prefix, walk(digits(10n, prefix, [], U32.is_lt(prefix, 10)), trie(sieve(upper), empty())))

def show.go(xs: List<&2, U32>) -> String:
  match xs:
    case []:
      "]"
    case x <> t:
      ", " ++ U32.show(x) ++ show.go(t)

# the C++ to_string: "[a, b, c]"
def show(xs: List<&2, U32>) -> String:
  match xs:
    case []:
      "[]"
    case x <> t:
      "[" ++ U32.show(x) ++ show.go(t)

def repeat(n: Nat, last: List<&2, U32>) -> List<&2, U32>:
  match n:
    case 0n:
      last
    case 1n+p:
      repeat(p, find(5000000, 32338))

def main() -> IO(Unit):
  do IO<Unit>:
    args : List<String> <- IO.args()
    ok : Bool = String.eq(show(find(100, 2)), "[2, 23, 29]")
    IO.print(Bool.pick(String, ok, "", "verify failed\n") ++ show(repeat(Nat.mul(16n, List.length(&1, String, args)), [])))
