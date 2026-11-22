// Origin: written for this repository (nicolas-abril/bend-benchmarks).
// Licence: MIT (LICENSES/this-repo-MIT).
// Runs one AWFY JavaScript benchmark the way its Bend port runs: ITERATIONS
// times innerBenchmarkLoop(INNER), each checked by the benchmark's own
// verification, then prints whether every run verified, the last result where
// the benchmark has a plain benchmark() method, and the time taken.
//
// usage: node check.js NAME [ITERATIONS [INNER]]     (defaults 1 and 1)
//   NAME is the file name: bounce, richards, deltablue, cd, havlak, json, ...
//   richards.js and deltablue.js are not copied here (see awfy/ORIGIN.md);
//   fetch them from upstream into this directory to run them.

const name = process.argv[2];
const iterations = parseInt(process.argv[3] || '1', 10);
const inner = parseInt(process.argv[4] || '1', 10);
const bench = require(`./${name}`).newInstance();

const t0 = process.hrtime.bigint();
let ok = true;
for (let i = 0; i < iterations; i += 1) {
  ok = bench.innerBenchmarkLoop(inner) && ok;
}
const t1 = process.hrtime.bigint();
process.stdout.write(`${name}: ${iterations} x innerBenchmarkLoop(${inner}) ${ok ? 'verified' : 'FAILED'}\n`);
if (Object.getPrototypeOf(bench).hasOwnProperty('benchmark')) {
  const r = bench.benchmark();
  if (typeof r === 'number' || typeof r === 'boolean') {
    process.stdout.write(`benchmark() = ${r}\n`);
  }
}
process.stdout.write(`time: ${Number(t1 - t0) / 1e9} s\n`);
