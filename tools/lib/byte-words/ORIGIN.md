# byte-words

A copy of `byte-words/` from nicolas-abril/bend2-libs @ ac0ea0f
(https://github.com/nicolas-abril/bend2-libs, MIT, see `LICENSE` here and
`LICENSES/bend2-libs-MIT`): `words.bend` (bytes packed four to a `U32` word,
little-endian, in an `Array<U32>`; `byte_at`, `le32_at`, ...), `io.bend` (its
file effects) and `effs/` (the effects' C and JS). Each file is unchanged
apart from an origin header. The calx ports read their input files with
`io.bend`'s `read`, which reads a whole file into packed words in one step.
It lives under `tools/` so that `tools/run.py` does not take its files for
programs.
