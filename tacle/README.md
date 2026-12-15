# TACLeBench in Bend

Ports of two programs of TACLeBench (https://github.com/tacle/tacle-bench at
c6a0d73e47; see `ORIGIN.md`), David Bourgin's Huffman encoder and decoder
(1994). TACLeBench is a suite for worst-case execution time analysis: each
program runs once on a fixed input and checks its own result. Here each port
runs its program many times and prints a byte count and a hash of everything
it wrote. They were added for their hot `match`es on a datatype's tag whose
outcome has no pattern: the encoder sorts a list mixing leaves and inner nodes
by weight, and the decoder walks a Huffman tree by the bits of compressed data.
Times are one M4 core: Bend at `+RTS --threads 1 --gpu off -RTS` built with
`cc -std=c11 -O3`, the references with `cc -O2`.

| program | core | follows | size (no arguments) | Bend, 1 thread | reference |
|---|---|---|---|---:|---:|
| `huff_enc` | yes | `huff_enc/huff_enc.c` | TACLeBench's 600-character text, rotated, 32,000 encodes | 0.97 s | 0.33 s (`huff_enc_total.c`) |
| `huff_dec` | yes | `huff_dec/huff_dec.c` | TACLeBench's 419 encoded bytes, 48,000 decodes | 1.04 s | 0.16 s (`huff_dec_driver.c`) |

`core.txt` holds both: they share the format and the text, but one builds and
sorts a tree and the other walks one.

## huff_enc

Counts the bytes of the text (plus an end mark, 256, of weight 1); makes a leaf
per byte that occurs; links the two lightest trees into an inner node until one
tree is left, sorting the list again after each link; reads each byte's code
(its path from the root, 1 for left) off the tree; writes a header (a bitmap
of the bytes that occur, each one's code length and its code), the text's
codes and the end mark's code, as bytes. The C does this on fixed arrays: a
heap of 514 nodes and a table of pointers into it that its own quicksort sorts
by weight; here leaves and inner nodes are `Tree` constructors, each with its
weight and the heap slot the C gives it (bytes 0..256 for leaves, 257 on for
inner nodes), in a `List` that a merge sort sorts. The sort's comparison reads
both trees' weight and slot, so it matches on each tree's tag, and the list
mixes the two kinds in no order. Codes and lengths are `Array`s (the C's code
table); the header and output go through a writer that packs bits into bytes.

Deviations:
- Equal weights: the C's quicksort is not stable and its comparison sees only
  weights, so which of two equal-weight trees it links first depends on its
  partition steps. The port and `reference/huff_enc/huff_enc_total.c` order
  equal weights by heap slot, greater first, a total order any sort agrees
  on. The codes, and so the bytes from the 36th on, differ from TACLeBench's
  (`huff_enc_total.c` says where on stderr); the work is the same.
- Run k (0, 1, ..) encodes the text rotated by k mod 600 characters, from a
  fresh writer: the same counts and tree on every run, so the tree's work is
  the same and the bit stream differs.
- The output is not kept: its bytes are folded into an FNV-1a hash and a
  count, which the program prints with the run count.
- `huff_enc.c`'s `main` returns whether its output matches a stored encoding
  (it does, 0); the port has no such check, its `expected.txt` is
  `huff_enc_total.c`'s output at the same run count.

## huff_dec

Reads the header (bitmap, lengths, codes) of TACLeBench's 419 encoded bytes;
builds the decoding tree by inserting each byte's code as a path from the
root (1 for left); then from the root, reads a bit, goes left or right, and on
a leaf writes its byte and goes back to the root, until the end mark's leaf.
The C allocates tree nodes from a fixed array of 514; here they are `Tree`
constructors (`Empty`, `Leaf{byte}`, `Node{left, right}`). The encoded bytes are
an `Array<U32>` (the C's input array), read through a reader that keeps the
C's bit buffer and its quirks (`huff_dec_read_code_1bit` and
`huff_dec_read_code_nbits` exactly). Each decode walks 3 to 10 nodes per byte
(39 symbols), and each step matches on a node whose kind the bits decide.

Deviations:
- Every run decodes the same bytes from a fresh reader; the output is folded
  into an FNV-1a hash and a count, printed with the run count.
- `huff_dec.c`'s `main` returns whether the output equals the text (it does,
  0); the port has no such check, its `expected.txt` is
  `reference/huff_dec/huff_dec_driver.c`'s output at the same run count
  (which checks, on stderr, that the first run equals the text).
