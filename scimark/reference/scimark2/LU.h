// Origin: NIST SciMark 2.0, ANSI C version, scimark2_1c.zip from https://math.nist.gov/scimark2/
// (sha256 223464cd7e90b4c22e2af08dbae6f6faa33e65b01e1c58e5a176837bc67958be), LU.h
// Licence: public domain (US Government work, NIST; LICENSES/scimark-public-domain)
// Copied unchanged apart from this header. Build: cc -O3 *.c -lm -o scimark2

#ifndef LU_H
#define LU_H

double LU_num_flops(int N);
void LU_copy_matrix(int M, int N, double **lu, double **A);
int LU_factor(int M, int N, double **A, int *pivot);


#endif
