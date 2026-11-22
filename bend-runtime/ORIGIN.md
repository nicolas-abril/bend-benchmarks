# Origin

Bend's own runtime bench suite: `bench/runtime/` of https://github.com/bendlang/bend
at commit 0e2f38f759cc830849e489307f3d256a7d148288, the 17 programs the perf gate grades. Each directory holds
the Bend program (`main.bend`) and its twins in C, TypeScript and Lean, all written
by the Bend authors. Apache-2.0. `expected.txt` is this repository's, recorded from
the Bend program's own output at the size it runs with no arguments.
