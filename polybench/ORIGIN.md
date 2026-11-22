# Origin

The kernels of PolyBench/C 4.2.1-beta, `polybench-c-4.2.1-beta.tar.gz` from
https://sourceforge.net/projects/polybench/files/ (stamped May 10, 2016; sha256
426519ee8443a5f2175de6a3e9328cda8917a5e33053d0e8f59855ab56d689a4), by Louis-Noel
Pouchet and Tomofumi Yuki; copyright 2010-2016 Ohio State University, under the
Ohio State University licence (`LICENSES/polybench-OSU`, which allows
redistribution with its notice).

- `<name>/reference/<name>.c` and `.h`: the kernel, from its directory in the
  tarball (`linear-algebra/solvers/lu/` and so on), copied unchanged apart from a
  header.
- `reference/utilities/polybench.h` and `polybench.c`: PolyBench's harness, from
  `utilities/`, copied unchanged apart from a header.
- `dump-hash.h` and `<name>/reference/c/check.c`: written for this repository
  (MIT, `LICENSES/this-repo-MIT`); they build the unchanged kernel so that it
  prints the hash the Bend port prints. `expected.txt` is their output.
- `<name>/main.bend`: the Bend ports, written for this repository (MIT);
  `README.md` lists every deviation from PolyBench.
- `README.md`, `core.txt` and the `expected.txt` files: written for this
  repository.
