# byte-words

A copy of `byte-words/` from nicolas-abril/bend2-libs @ 6d75223
(https://github.com/nicolas-abril/bend2-libs, MIT, see `LICENSE` here and
`LICENSES/bend2-libs-MIT`): `words.bend` (bytes packed four to a `U32` word,
little-endian, in an `Array<U32>`; `byte_at`, `le32_at`, ...), `io.bend` (its
file effects) and `effs/` (the effects' C and JS). Each file is unchanged
apart from an origin header. The calx ports read their input files with
`io.bend`'s `read`, which reads a whole file into packed words in one step.
It lives under `tools/` so that `tools/run.py` does not take its files for
programs.

Re-copied at 6d75223 (2026-12-11): `effs/words_read.c` reads a file straight
into its array (sized from fstat; a pipe's array doubles as it fills) instead
of a realloc'd buffer of the whole file copied into the array, so a `read`
no longer holds the file twice; `effs/words_read.js` reads 1 MB chunks into
its array instead of `readFileSync`. The other files are as at ac0ea0f.
