# Origin: written for this repository (nicolas-abril/bend-benchmarks).
# A Bend port of smarr/are-we-fast-yet @ f35aed0a61, benchmarks/JavaScript/bounce.js
# (Are We Fast Yet, Bounce); deviations in awfy/README.md.
# Licence: MIT (LICENSES/awfy-MIT, for the program it ports).
#
# Bounce: 100 balls with random positions and velocities (AWFY's own Random)
# move 50 steps in a 500 x 500 box; a ball that crosses a wall is put back on it
# with its velocity turned around. benchmark() answers the number of bounces,
# which AWFY verifies as 1331. The balls are an Array<Ball> of 128 cells, the
# first 100 used (the reference's `new Array(100)` of Ball objects); each step
# reads each ball, bounces it and writes it back in its cell. Positions and
# velocities are U32 in two's complement. The harness loop runs benchmark()
# 36,000 x length(IO.args) times and prints the last result if all verified.

import Base

type Ball is Data:
  Ball{x: U32, y: U32, xv: U32, yv: U32}

def Random.next(+s: U32) -> U32:
  U32.and(U32.add(U32.mul(s, 1309), 13849), 65535)

def is_neg(+v: U32) -> Bool:
  U32.is_ge(v, 2147483648)

def abs(+v: U32) -> U32:
  Bool.pick(U32, is_neg(v), U32.sub(0, v), v)

def axis.go(+p: U32, +v: U32, hi: Bool, lo: Bool) -> U32 & U32 & Bool:
  match hi lo:
    case True{} _:
      (500, U32.sub(0, abs(v)), True{})
    case False{} True{}:
      (0, abs(v), True{})
    case False{} False{}:
      (p, v, False{})

def axis(+p: U32, +v: U32) -> U32 & U32 & Bool:
  +q = U32.add(p, v)
  axis.go(q, v, U32.is_gt(q, 500) && Bool.not(is_neg(q)), is_neg(q))

def Ball.bounce.fin(rx: U32 & U32 & Bool, ry: U32 & U32 & Bool) -> Ball & Bool:
  (x, xv, bx) = rx
  (y, yv, by) = ry
  (Ball{x, y, xv, yv}, bx || by)

def Ball.bounce(b: Ball) -> Ball & Bool:
  match b:
    case Ball{+x, +y, +xv, +yv}:
      Ball.bounce.fin(axis(x, xv), axis(y, yv))

# for (i = 0; i < ballCount; i += 1) balls[i] = new Ball(random), n balls left
def make(n: Nat, +i: U32, +s: U32, balls: Array<Ball>) -> Array<Ball>:
  match n:
    case 0n:
      balls
    case 1n+p:
      +s1 = Random.next(s)
      +s2 = Random.next(s1)
      +s3 = Random.next(s2)
      +s4 = Random.next(s3)
      make(p, U32.inc(i), s4, Array.set(Ball, balls, i, Ball{U32.mod(s1, 500), U32.mod(s2, 500), U32.sub(U32.mod(s3, 300), 150), U32.sub(U32.mod(s4, 300), 150)}))

def step.put(+i: U32, balls: Array<Ball>, n: U32, r: Ball & Bool) -> Array<Ball> & U32:
  (b, bounced) = r
  (Array.set(Ball, balls, i, b), U32.add(n, Bool.to_u32(bounced)))

def step.at(+i: U32, n: U32, r: Array<Ball> & Ball) -> Array<Ball> & U32:
  (balls, b) = r
  step.put(i, balls, n, Ball.bounce(b))

# for (const ball of balls) if (ball.bounce()) bounces += 1, k balls left
def step(k: Nat, +i: U32, st: Array<Ball> & U32) -> Array<Ball> & U32:
  match k:
    case 0n:
      st
    case 1n+p:
      (balls, n) = st
      step(p, U32.inc(i), step.at(i, n, Array.get(Ball, balls, i)))

def rounds(n: Nat, +count: Nat, st: Array<Ball> & U32) -> U32:
  match n:
    case 0n:
      (balls, acc) = st
      acc
    case 1n+p:
      rounds(p, count, step(count, 0, st))

def benchmark(+balls: Nat) -> U32:
  rounds(50n, balls, (make(balls, 0, 74755, Array.new(Ball, 7n, Ball{0, 0, 0, 0})), 0))

def run(n: Nat, +balls: Nat, r: U32 & Bool) -> U32 & Bool:
  match n:
    case 0n:
      r
    case 1n+p:
      (last, ok) = r
      +x = benchmark(balls)
      run(p, balls, (x, ok && U32.is_eq(x, 1331)))

def report(r: U32 & Bool) -> String:
  (+x, ok) = r
  Bool.pick(String, ok, U32.show(x), "incorrect result: " ++ U32.show(x))

def main() -> IO(Unit):
  do IO<Unit>:
    args : List<String> <- IO.args()
    n : Nat = Nat.mul(36000n, List.length(&1, String, args))
    IO.print(report(run(n, 100n, (0, True{}))))
