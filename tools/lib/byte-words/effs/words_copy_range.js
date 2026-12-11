// Origin: nicolas-abril/bend2-libs @ ac0ea0f, byte-words/effs/words_copy_range.js
// Licence: MIT (LICENSES/bend2-libs-MIT; tools/lib/byte-words/LICENSE)
// Copied unchanged apart from this header.
// Copy packed bytes between two Arrays.
function words_copy_range(src, srcAt, dst, dstAt, n) {
  for (let i = 0; i < n; i += 4) {
    dst[(dstAt + i) >> 2] = src[(srcAt + i) >> 2];
  }
  return io_tup(src, dst);
}

io_eff(CID(copy_range), words_copy_range);
