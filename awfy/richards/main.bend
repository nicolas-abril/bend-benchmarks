# Origin: written for this repository (nicolas-abril/bend-benchmarks).
# A Bend port of smarr/are-we-fast-yet @ f35aed0a61, benchmarks/JavaScript/richards.js
# (Are We Fast Yet, Richards: Martin Richards' OS task scheduler simulation, by
# way of Mario Wolczko's Smalltalk and AWFY's SOM versions); deviations in awfy/README.md.
# Licence: the reference's (see awfy/ORIGIN.md); not copied here.
#
# Six tasks (an idler, a worker, two handlers, two devices) pass eight packets
# among themselves under a priority scheduler until the idler has counted down
# 10,000 runs. benchmark() answers queuePacketCount and holdCount, which AWFY
# verifies as 23246 and 9297. State: the task control blocks are an Array<Task>
# indexed by task id, the packets an Array<Packet> indexed by packet id, the
# packets' four data words an Array<U32> at 4 * id; links between them are
# ids (Ref). The scheduler's counters ride in a record S beside the arrays.
# The scheduler loop and the packet-queue walk are while loops in the
# reference and are @unsafe here, as are the task functions that call back
# into the scheduler. The harness loop runs benchmark() 1,000 x length(IO.args)
# times.

import Base

# Ids: tasks 0..5 index `tasks`, packets 0..7 index `pk`; a packet's four
# data words are `pd[4p .. 4p+3]`. A Ref is a nullable id (NO_TASK, NO_WORK).
type Ref is Data:
  NoRef{}
  Ref{id: U32}

# a task's private data record, which also selects its function
type Rec is Data:
  IdleRec{control: U32, count: U32}
  WorkerRec{dest: U32, count: U32}
  HandlerRec{work_in: Ref, device_in: Ref}
  DeviceRec{pending: Ref}

# a TaskControlBlock: pp, tw, th are packetPending, taskWaiting, taskHolding
type Task is Data:
  Task{link: Ref, ident: U32, prio: U32, input: Ref, pp: Bool, tw: Bool, th: Bool, rec: Rec}

type Packet is Data:
  Packet{link: Ref, ident: U32, kind: U32, datum: U32}

# the Scheduler's fields; the current task travels beside it as an id
type S is Type:
  S{tasks: Array<Task>, pk: Array<Packet>, pd: Array<U32>, qpc: U32, hold: U32, cid: U32}

def NO_TASK_TASK() -> Task:
  Task{NoRef{}, 0, 0, NoRef{}, False{}, False{}, False{}, DeviceRec{NoRef{}}}

# Packets
# -------

def Packet.set_link(p: Packet, l: Ref) -> Packet:
  match p:
    case Packet{_, i, k, d}:
      Packet{l, i, k, d}

def Packet.link(p: Packet) -> Ref:
  match p:
    case Packet{l, _, _, _}:
      l

def Packet.datum(p: Packet) -> U32:
  match p:
    case Packet{_, _, _, d}:
      d

def Packet.kind(p: Packet) -> U32:
  match p:
    case Packet{_, _, k, _}:
      k

def Packet.ident(p: Packet) -> U32:
  match p:
    case Packet{_, i, _, _}:
      i

def Packet.set_datum(p: Packet, d: U32) -> Packet:
  match p:
    case Packet{l, i, k, _}:
      Packet{l, i, k, d}

def Packet.set_ident(p: Packet, i: U32) -> Packet:
  match p:
    case Packet{l, _, k, d}:
      Packet{l, i, k, d}

def pk.get(pk: Array<Packet>, +p: U32) -> Array<Packet> & Packet:
  Array.get(Packet, pk, p)

def pk.set_datum.at(+p: U32, v: U32, r: Array<Packet> & Packet) -> Array<Packet>:
  (pk, x) = r
  Array.set(Packet, pk, p, Packet.set_datum(x, v))

def pk.set_datum(pk: Array<Packet>, +p: U32, v: U32) -> Array<Packet>:
  pk.set_datum.at(p, v, pk.get(pk, p))

def pk.set_ident_datum.at(+p: U32, i: U32, v: U32, r: Array<Packet> & Packet) -> Array<Packet>:
  (pk, x) = r
  Array.set(Packet, pk, p, Packet.set_datum(Packet.set_ident(x, i), v))

def pk.set_ident_datum(pk: Array<Packet>, +p: U32, i: U32, v: U32) -> Array<Packet>:
  pk.set_ident_datum.at(p, i, v, pk.get(pk, p))

def pk.set_link.at(+p: U32, l: Ref, r: Array<Packet> & Packet) -> Array<Packet>:
  (pk, x) = r
  Array.set(Packet, pk, p, Packet.set_link(x, l))

def pk.set_link(pk: Array<Packet>, +p: U32, l: Ref) -> Array<Packet>:
  pk.set_link.at(p, l, pk.get(pk, p))

def pk.link.at(r: Array<Packet> & Packet) -> Array<Packet> & Ref:
  (pk, x) = r
  (pk, Packet.link(x))

def pk.link(pk: Array<Packet>, +p: U32) -> Array<Packet> & Ref:
  pk.link.at(pk.get(pk, p))

# RBObject.append: walk to the last packet of the queue at `m` and link `p` after it
@unsafe def append.walk(pk: Array<Packet>, +m: U32, +p: U32) -> Array<Packet>:
  append.walk.at(m, p, pk.link(pk, m))

@unsafe def append.walk.at(+m: U32, +p: U32, r: Array<Packet> & Ref) -> Array<Packet>:
  match r:
    case (pk, NoRef{}):
      pk.set_link(pk, m, Ref{p})
    case (pk, Ref{l}):
      append.walk(pk, l, p)

@unsafe def append(pk: Array<Packet>, +p: U32, head: Ref) -> Array<Packet> & Ref:
  match head:
    case NoRef{}:
      (pk.set_link(pk, p, NoRef{}), Ref{p})
    case Ref{+h}:
      (append.walk(pk.set_link(pk, p, NoRef{}), h, p), Ref{h})

# Tasks
# -----

def tk.get(tasks: Array<Task>, +t: U32) -> Array<Task> & Task:
  Array.get(Task, tasks, t)

def tk.upd.at(~f: Task -> Task, +t: U32, r: Array<Task> & Task) -> Array<Task>:
  (tasks, x) = r
  Array.set(Task, tasks, t, f(x))

# tasks[t] = f(tasks[t])
def tk.upd(~f: Task -> Task, tasks: Array<Task>, +t: U32) -> Array<Task>:
  tk.upd.at(~f, t, tk.get(tasks, t))

def Task.set_waiting(t: Task) -> Task:
  match t:
    case Task{l, i, p, inp, pp, _, th, r}:
      Task{l, i, p, inp, pp, True{}, th, r}

def Task.set_holding(t: Task) -> Task:
  match t:
    case Task{l, i, p, inp, pp, tw, _, r}:
      Task{l, i, p, inp, pp, tw, True{}, r}

def Task.clear_holding(t: Task) -> Task:
  match t:
    case Task{l, i, p, inp, pp, tw, _, r}:
      Task{l, i, p, inp, pp, tw, False{}, r}

def Task.prio(t: Task) -> U32:
  match t:
    case Task{_, _, p, _, _, _, _, _}:
      p

def Task.link(t: Task) -> Ref:
  match t:
    case Task{l, _, _, _, _, _, _, _}:
      l

def tk.prio.at(r: Array<Task> & Task) -> Array<Task> & U32:
  (tasks, x) = r
  (tasks, Task.prio(x))

def tk.prio(tasks: Array<Task>, +t: U32) -> Array<Task> & U32:
  tk.prio.at(tk.get(tasks, t))

def tk.set_rec.at(+t: U32, rec: Rec, r: Array<Task> & Task) -> Array<Task>:
  match r:
    case (tasks, Task{l, i, p, inp, pp, tw, th, _}):
      Array.set(Task, tasks, t, Task{l, i, p, inp, pp, tw, th, rec})

def tk.set_rec(tasks: Array<Task>, +t: U32, rec: Rec) -> Array<Task>:
  tk.set_rec.at(t, rec, tk.get(tasks, t))

# The Scheduler's operations
# --------------------------
# Each takes the scheduler and the current task, and answers the scheduler
# and the next task to run, as the reference's methods answer a task.

# markWaiting
def mark_waiting(s: S, +t: U32) -> S & Ref:
  match s:
    case S{tasks, pk, pd, qpc, hold, cid}:
      (S{tk.upd(~Task.set_waiting, tasks, t), pk, pd, qpc, hold, cid}, Ref{t})

def hold_self.at(pk: Array<Packet>, pd: Array<U32>, qpc: U32, hold: U32, cid: U32, +t: U32,
                 r: Array<Task> & Task) -> S & Ref:
  match r:
    case (tasks, Task{+l, i, p, inp, pp, tw, _, rc}):
      (S{Array.set(Task, tasks, t, Task{l, i, p, inp, pp, tw, True{}, rc}), pk, pd, qpc, U32.inc(hold), cid}, l)

# holdSelf
def hold_self(s: S, +t: U32) -> S & Ref:
  match s:
    case S{tasks, pk, pd, qpc, hold, cid}:
      hold_self.at(pk, pd, qpc, hold, cid, t, tk.get(tasks, t))

def pick(+a: U32, +b: U32, +pa: U32, +pb: U32) -> Ref:
  Ref{Bool.pick(U32, U32.is_gt(pa, pb), a, b)}

def release.at(+t: U32, +id: U32, +pid: U32, r: Array<Task> & U32) -> Array<Task> & Ref:
  (tasks, +pt) = r
  (tasks, pick(id, t, pid, pt))

def release.go(+t: U32, +id: U32, r: Array<Task> & Task) -> Array<Task> & Ref:
  match r:
    case (tasks, Task{l, i, +p, inp, pp, tw, _, rc}):
      release.at(t, id, p, tk.prio(Array.set(Task, tasks, id, Task{l, i, p, inp, pp, tw, False{}, rc}), t))

def with_tasks(pk: Array<Packet>, pd: Array<U32>, qpc: U32, hold: U32, cid: U32,
               r: Array<Task> & Ref) -> S & Ref:
  (tasks, next) = r
  (S{tasks, pk, pd, qpc, hold, cid}, next)

# release: findTask never fails here (the table holds all six tasks)
def release(s: S, +t: U32, +id: U32) -> S & Ref:
  match s:
    case S{tasks, pk, pd, qpc, hold, cid}:
      with_tasks(pk, pd, qpc, hold, cid, release.go(t, id, tk.get(tasks, id)))

# addInputAndCheckPriority, on the task `tt` the packet goes to
@unsafe def add_input.at(+tt: U32, +p: U32, +old: U32, pk: Array<Packet>, r: Array<Task> & Task) ->
  Array<Task> & Array<Packet> & Ref:
  match r:
    case (tasks, Task{l, i, +pr, NoRef{}, _, tw, th, rc}):
      add_input.prio(tt, pr, pk, tk.prio(Array.set(Task, tasks, tt, Task{l, i, pr, Ref{p}, True{}, tw, th, rc}), old), old)
    case (tasks, Task{l, i, pr, Ref{q}, pp, tw, th, rc}):
      add_input.app(tasks, tt, Task{l, i, pr, NoRef{}, pp, tw, th, rc}, old, append(pk, p, Ref{q}))

def add_input.prio(+tt: U32, +pr: U32, pk: Array<Packet>, r: Array<Task> & U32, +old: U32) ->
  Array<Task> & Array<Packet> & Ref:
  (tasks, +po) = r
  (tasks, pk, pick(tt, old, pr, po))

def add_input.app(tasks: Array<Task>, +tt: U32, x: Task, +old: U32, r: Array<Packet> & Ref) ->
  Array<Task> & Array<Packet> & Ref:
  match x:
    case Task{l, i, pr, _, pp, tw, th, rc}:
      (pk, inp) = r
      (Array.set(Task, tasks, tt, Task{l, i, pr, inp, pp, tw, th, rc}), pk, Ref{old})

def queue.fin(pd: Array<U32>, qpc: U32, hold: U32, cid: U32,
              r: Array<Task> & Array<Packet> & Ref) -> S & Ref:
  (tasks, pk, next) = r
  (S{tasks, pk, pd, qpc, hold, cid}, next)

@unsafe def queue.at(tasks: Array<Task>, pd: Array<U32>, qpc: U32, hold: U32, +cid: U32, +t: U32, +p: U32,
             r: Array<Packet> & Packet) -> S & Ref:
  match r:
    case (pk, Packet{_, +tt, k, d}):
      queue.fin(pd, U32.inc(qpc), hold, cid,
        add_input.at(tt, p, t, Array.set(Packet, pk, p, Packet{NoRef{}, cid, k, d}), tk.get(tasks, tt)))

# queuePacket: findTask never fails here
@unsafe def queue_packet(s: S, +t: U32, +p: U32) -> S & Ref:
  match s:
    case S{tasks, pk, pd, qpc, hold, cid}:
      queue.at(tasks, pd, qpc, hold, cid, t, p, pk.get(pk, p))

def set_rec(s: S, +t: U32, rec: Rec) -> S:
  match s:
    case S{tasks, pk, pd, qpc, hold, cid}:
      S{tk.set_rec(tasks, t, rec), pk, pd, qpc, hold, cid}

# The four task functions
# -----------------------

# the device: hold the packet it is given, send it back on the next run
@unsafe def device_fn(s: S, +t: U32, work: Ref, pending: Ref) -> S & Ref:
  match work pending:
    case NoRef{} NoRef{}:
      mark_waiting(s, t)
    case NoRef{} Ref{+p}:
      queue_packet(set_rec(s, t, DeviceRec{NoRef{}}), t, p)
    case Ref{w} _:
      hold_self(set_rec(s, t, DeviceRec{Ref{w}}), t)

# the handler, after the packet it was given is queued on workIn or deviceIn
@unsafe def handler_go(s: S, +t: U32, wi: Ref, di: Ref) -> S & Ref:
  match s wi:
    case _ NoRef{}:
      mark_waiting(set_rec(s, t, HandlerRec{NoRef{}, di}), t)
    case S{tasks, pk, pd, qpc, hold, cid} Ref{+w}:
      handler_count(t, w, di, tasks, pd, qpc, hold, cid, pk.get(pk, w))

@unsafe def handler_count(+t: U32, +w: U32, di: Ref, tasks: Array<Task>, pd: Array<U32>, qpc: U32, hold: U32,
                  cid: U32, r: Array<Packet> & Packet) -> S & Ref:
  match r:
    case (pk, Packet{+l, i, k, +count}):
      handler_full(t, w, l, count, di, S{tasks, pk, pd, qpc, hold, cid}, U32.is_ge(count, 4))

@unsafe def handler_full(+t: U32, +w: U32, l: Ref, +count: U32, di: Ref, s: S, full: Bool) -> S & Ref:
  match di s full:
    case _ _ True{}:
      queue_packet(set_rec(s, t, HandlerRec{l, di}), t, w)
    case NoRef{} _ False{}:
      mark_waiting(set_rec(s, t, HandlerRec{Ref{w}, NoRef{}}), t)
    case Ref{+d} S{tasks, pk, pd, qpc, hold, cid} False{}:
      handler_send(t, w, d, count, tasks, qpc, hold, cid, pk.link(pk, d), pd[U32.add(U32.mul(w, 4), count)])

@unsafe def handler_send(+t: U32, +w: U32, +d: U32, +count: U32, tasks: Array<Task>, qpc: U32, hold: U32,
                 cid: U32, rl: Array<Packet> & Ref, rd: Array<U32> & U32) -> S & Ref:
  (pk, dl) = rl
  (pd, v) = rd
  pk1 = pk.set_datum(pk, d, v)
  pk2 = pk.set_datum(pk1, w, U32.inc(count))
  queue_packet(S{tk.set_rec(tasks, t, HandlerRec{Ref{w}, dl}), pk2, pd, qpc, hold, cid}, t, d)

@unsafe def handler_in.work(tasks: Array<Task>, pd: Array<U32>, qpc: U32, hold: U32, cid: U32, +t: U32,
                           di: Ref, r: Array<Packet> & Ref) -> S & Ref:
  (pk, wi) = r
  handler_go(S{tasks, pk, pd, qpc, hold, cid}, t, wi, di)

@unsafe def handler_in.dev(tasks: Array<Task>, pd: Array<U32>, qpc: U32, hold: U32, cid: U32, +t: U32,
                          wi: Ref, r: Array<Packet> & Ref) -> S & Ref:
  (pk, di) = r
  handler_go(S{tasks, pk, pd, qpc, hold, cid}, t, wi, di)

@unsafe def handler_in(s: S, +t: U32, +w: U32, wi: Ref, di: Ref, is_work: Bool) -> S & Ref:
  match s is_work:
    case S{tasks, pk, pd, qpc, hold, cid} True{}:
      handler_in.work(tasks, pd, qpc, hold, cid, t, di, append(pk, w, wi))
    case S{tasks, pk, pd, qpc, hold, cid} False{}:
      handler_in.dev(tasks, pd, qpc, hold, cid, t, wi, append(pk, w, di))

@unsafe def handler_kind(tasks: Array<Task>, pd: Array<U32>, qpc: U32, hold: U32, cid: U32, +t: U32, +w: U32,
                 wi: Ref, di: Ref, r: Array<Packet> & Packet) -> S & Ref:
  (pk, x) = r
  handler_in(S{tasks, pk, pd, qpc, hold, cid}, t, w, wi, di, U32.is_eq(Packet.kind(x), 1))

@unsafe def handler_fn(s: S, +t: U32, work: Ref, wi: Ref, di: Ref) -> S & Ref:
  match s work:
    case _ NoRef{}:
      handler_go(s, t, wi, di)
    case S{tasks, pk, pd, qpc, hold, cid} Ref{+w}:
      handler_kind(tasks, pd, qpc, hold, cid, t, w, wi, di, pk.get(pk, w))

# the idler: count down, releasing device A or B by the low bit of `control`
@unsafe def idle_fn(s: S, +t: U32, +control: U32, +count: U32, zero: Bool) -> S & Ref:
  match zero:
    case True{}:
      hold_self(set_rec(s, t, IdleRec{control, count}), t)
    case False{}:
      idle_release(s, t, control, count, U32.is_zero(U32.and(control, 1)))

@unsafe def idle_release(s: S, +t: U32, +control: U32, +count: U32, even: Bool) -> S & Ref:
  match even:
    case True{}:
      release(set_rec(s, t, IdleRec{U32.shr(control), count}), t, 4)
    case False{}:
      release(set_rec(s, t, IdleRec{U32.xor(U32.shr(control), 53256), count}), t, 5)

# the worker: fill the packet with the next four letters and send it to the
# other handler
def worker_fill(+w: U32, n: Nat, +i: U32, +count: U32, pd: Array<U32>) -> Array<U32> & U32:
  match n:
    case 0n:
      (pd, count)
    case 1n+p:
      +c = Bool.pick(U32, U32.is_gt(U32.inc(count), 26), 1, U32.inc(count))
      worker_fill(w, p, U32.inc(i), c, pd[U32.add(U32.mul(w, 4), i)] <- U32.add(64, c))

@unsafe def worker_send(+t: U32, +w: U32, +d: U32, tasks: Array<Task>, pk: Array<Packet>, qpc: U32, hold: U32,
                        cid: U32, r: Array<U32> & U32) -> S & Ref:
  (pd, c) = r
  queue_packet(S{tk.set_rec(tasks, t, WorkerRec{d, c}), pk, pd, qpc, hold, cid}, t, w)

@unsafe def worker_fn(s: S, +t: U32, work: Ref, +dest: U32, count: U32) -> S & Ref:
  match s work:
    case _ NoRef{}:
      mark_waiting(s, t)
    case S{tasks, pk, pd, qpc, hold, cid} Ref{+w}:
      +d = Bool.pick(U32, U32.is_eq(dest, 2), 3, 2)
      worker_send(t, w, d, tasks, pk.set_ident_datum(pk, w, d, 0), qpc, hold, cid, worker_fill(w, 4n, 0, count, pd))

@unsafe def run_fn(s: S, +t: U32, work: Ref, rec: Rec) -> S & Ref:
  match rec:
    case IdleRec{control, +count}:
      idle_fn(s, t, control, U32.sub(count, 1), U32.is_eq(count, 1))
    case WorkerRec{dest, count}:
      worker_fn(s, t, work, dest, count)
    case HandlerRec{wi, di}:
      handler_fn(s, t, work, wi, di)
    case DeviceRec{pending}:
      device_fn(s, t, work, pending)

# The scheduler loop
# ------------------

# the task with its new input queue: running() if it is empty, else packetPending()
def Task.dequeued(x: Task, inp: Ref, pp: Bool) -> Task:
  match x:
    case Task{l, i, p, _, _, _, _, rc}:
      Task{l, i, p, inp, pp, False{}, False{}, rc}

def dequeue.at(+t: U32, x: Task, r: Array<Packet> & Ref) -> Array<Packet> & Task:
  match r:
    case (pk, NoRef{}):
      (pk, Task.dequeued(x, NoRef{}, False{}))
    case (pk, Ref{n}):
      (pk, Task.dequeued(x, Ref{n}, True{}))

# runTask, for a task waiting with a packet: take the first packet off its
# input queue; the task is running if the queue is now empty, else it still
# has a packet pending
@unsafe def run_task.msg(tasks: Array<Task>, pd: Array<U32>, qpc: U32, hold: U32, cid: U32, +t: U32, +m: U32,
                         r: Array<Packet> & Task) -> S & Ref:
  match r:
    case (pk, Task{l, i, p, inp, pp, tw, th, +rc}):
      run_fn(S{Array.set(Task, tasks, t, Task{l, i, p, inp, pp, tw, th, rc}), pk, pd, qpc, hold, cid}, t, Ref{m}, rc)

@unsafe def run_task(s: S, +t: U32, x: Task, wwp: Bool) -> S & Ref:
  match s x wwp:
    case S{tasks, pk, pd, qpc, hold, cid} Task{l, i, p, Ref{+m}, pp, tw, th, rc} True{}:
      run_task.msg(tasks, pd, qpc, hold, cid, t, m,
        dequeue.at(t, Task{l, i, p, Ref{m}, pp, tw, th, rc}, pk.link(pk, m)))
    case _ Task{l, i, p, NoRef{}, pp, tw, th, rc} True{}:
      run_fn(s, t, NoRef{}, rc)
    case _ Task{l, i, p, inp, pp, tw, th, rc} False{}:
      run_fn(s, t, NoRef{}, rc)

@unsafe def schedule(r: S & Ref) -> S:
  match r:
    case (s, NoRef{}):
      s
    case (S{tasks, pk, pd, qpc, hold, cid}, Ref{+t}):
      schedule.at(pk, pd, qpc, hold, cid, t, tk.get(tasks, t))

@unsafe def schedule.at(pk: Array<Packet>, pd: Array<U32>, qpc: U32, hold: U32, cid: U32, +t: U32,
                        r: Array<Task> & Task) -> S:
  match r:
    case (tasks, Task{l, +i, p, inp, +pp, +tw, +th, rc}):
      schedule.run(S{tasks, pk, pd, qpc, hold, cid}, t, Task{l, i, p, inp, pp, tw, th, rc},
        th || (Bool.not(pp) && tw), pp && tw && Bool.not(th))

@unsafe def schedule.run(s: S, +t: U32, x: Task, hw: Bool, wwp: Bool) -> S:
  match s x hw:
    case _ Task{l, i, p, inp, pp, tw, th, rc} True{}:
      schedule((s, l))
    case S{tasks, pk, pd, qpc, hold, cid} Task{l, +i, p, inp, pp, tw, th, rc} False{}:
      schedule(run_task(S{tasks, pk, pd, qpc, hold, i}, t, Task{l, i, p, inp, pp, tw, th, rc}, wwp))

# Setup: Scheduler.start
# ----------------------

def packets() -> Array<Packet>:
  pk = Array.new(Packet, 3n, Packet{NoRef{}, 0, 0, 0})
  pk = Array.set(Packet, pk, 0, Packet{NoRef{}, 1, 1, 0})
  pk = Array.set(Packet, pk, 1, Packet{Ref{0}, 1, 1, 0})
  pk = Array.set(Packet, pk, 2, Packet{NoRef{}, 4, 0, 0})
  pk = Array.set(Packet, pk, 3, Packet{Ref{2}, 4, 0, 0})
  pk = Array.set(Packet, pk, 4, Packet{Ref{3}, 4, 0, 0})
  pk = Array.set(Packet, pk, 5, Packet{NoRef{}, 5, 0, 0})
  pk = Array.set(Packet, pk, 6, Packet{Ref{5}, 5, 0, 0})
  Array.set(Packet, pk, 7, Packet{Ref{6}, 5, 0, 0})

def tasks(+idle_count: U32) -> Array<Task>:
  ts = Array.new(Task, 3n, NO_TASK_TASK())
  ts = Array.set(Task, ts, 0, Task{NoRef{}, 0, 0, NoRef{}, False{}, False{}, False{}, IdleRec{1, idle_count}})
  ts = Array.set(Task, ts, 1, Task{Ref{0}, 1, 1000, Ref{1}, True{}, True{}, False{}, WorkerRec{2, 0}})
  ts = Array.set(Task, ts, 2, Task{Ref{1}, 2, 2000, Ref{4}, True{}, True{}, False{}, HandlerRec{NoRef{}, NoRef{}}})
  ts = Array.set(Task, ts, 3, Task{Ref{2}, 3, 3000, Ref{7}, True{}, True{}, False{}, HandlerRec{NoRef{}, NoRef{}}})
  ts = Array.set(Task, ts, 4, Task{Ref{3}, 4, 4000, NoRef{}, False{}, True{}, False{}, DeviceRec{NoRef{}}})
  Array.set(Task, ts, 5, Task{Ref{4}, 5, 5000, NoRef{}, False{}, True{}, False{}, DeviceRec{NoRef{}}})

def counts(s: S) -> U32 & U32:
  match s:
    case S{tasks, pk, pd, qpc, hold, cid}:
      (qpc, hold)

def benchmark(+idle_count: U32) -> U32 & U32:
  counts(schedule((S{tasks(idle_count), packets(), [0 : U32*32n], 0, 0, 0}, Ref{5})))

# Richards.verifyResult: start() answers queuePacketCount == 23246 && holdCount == 9297
def verify(r: U32 & U32 & Bool, x: U32 & U32) -> U32 & U32 & Bool:
  (q0, h0, ok) = r
  (+q, +h) = x
  (q, h, ok && U32.is_eq(q, 23246) && U32.is_eq(h, 9297))

def run(n: Nat, +idle_count: U32, r: U32 & U32 & Bool) -> U32 & U32 & Bool:
  match n:
    case 0n:
      r
    case 1n+p:
      run(p, idle_count, verify(r, benchmark(idle_count)))

def report(r: U32 & U32 & Bool) -> String:
  (q, h, ok) = r
  Bool.pick(String, ok, "", "incorrect result: ") ++ "queuePacketCount " ++ U32.show(q) ++ ", holdCount " ++ U32.show(h)

def main() -> IO(Unit):
  do IO<Unit>:
    args : List<String> <- IO.args()
    n : Nat = Nat.mul(1000n, List.length(&1, String, args))
    IO.print(report(run(n, 10000, (0, 0, True{}))))
