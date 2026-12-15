# Origin

Two programs of TACLeBench (Falk et al., WCET 2016;
https://github.com/tacle/tacle-bench), from `bench/sequential/` at commit
c6a0d73e47bbd2bc86e34637156fb26dd4d5cf08 (2025-10-25): `huff_enc` and
`huff_dec`, David Bourgin's Huffman encoder and decoder (`codhuff.c` and
`dcodhuff.c`, 1994), which TACLeBench changed to read and write char arrays,
to allocate tree nodes from a fixed array and (the encoder) to sort with its
own quicksort (their `ChangeLog.txt`). TACLeBench carries no licence of its
own for them; their headers carry Bourgin's conditions, copied to
`LICENSES/tacle-huffman-Bourgin`: the sources may be used in any program,
with his name in the header of each source file that includes them (every
file here that ports or copies them names him). Their `compress.txt`, a
document with a non-commercial licence, is not copied.

- `reference/huff_enc/huff_enc.c`, `reference/huff_dec/huff_dec.c` and their
  `ChangeLog.txt`: copied unchanged apart from an origin header on the `.c`.
- `reference/huff_enc/huff_enc_total.c` and `reference/huff_dec/huff_dec_driver.c`:
  the same programs, changed for this repository and saying so in their header
  (Bourgin's conditions): a main that runs the program a given number of times
  and prints what the Bend port prints; the encoder also orders equal weights
  (see `README.md`). The `expected.txt` files are their output.
- `<program>/main.bend`: the Bend ports, written for this repository (MIT,
  `LICENSES/this-repo-MIT`; the programs they port are Bourgin's, used under his
  conditions); `README.md` lists every deviation.
- `README.md`, `core.txt` and the `expected.txt` files: written for this
  repository.
