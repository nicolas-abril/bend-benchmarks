// Origin: NIST SciMark 2.0, ANSI C version, scimark2_1c.zip from https://math.nist.gov/scimark2/
// (sha256 223464cd7e90b4c22e2af08dbae6f6faa33e65b01e1c58e5a176837bc67958be), SparseCompRow.h,
// changed for this repository: every double is a float, with float literals (1.0f)
// and float math (fabsf; sin through SIN, (float) sin(x), as Bend's F32.sin), so
// that it computes what the Bend ports compute in F32 (Random_nextDouble keeps
// its name; in array.c the double in the names became float). Built by driver.c.
// Licence: public domain (US Government work, NIST; LICENSES/scimark-public-domain)


#ifndef SPARSE_COMPROW_H
#define SPARSE_COMPROW_H

float SparseCompRow_num_flops(int N, int nz, int num_iterations);

void SparseCompRow_matmult( int M, float *y, float *val, int *row,
        int *col, float *x, int NUM_ITERATIONS);

#endif
